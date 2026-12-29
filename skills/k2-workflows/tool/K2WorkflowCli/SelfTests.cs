using System;
using System.Collections.Generic;
using System.Linq;
using System.Net;
using System.Xml.Linq;
using Newtonsoft.Json.Linq;

namespace K2WorkflowCli
{
    internal static class SelfTests
    {
        public static void Run()
        {
            TestSmartBoxReview();
            TestDispatchDeadline();
            TestStageWorkflows();
            TestDesignerIpcFixtures();
            TestImporterAttachment();
            var task = new UserTaskSettings { Assignees = new List<string> { "$originator", "K2:DOMAIN\\approvers" } };
            string title;
            var direct = WorkflowJsonBuilder.BuildTaskDestinationItems(task, null, out title);
            Assert(title == "Manifest Assignees" && direct.Count == 2, "direct destination count");
            Assert((string)direct[0]["smartFields"][0]["fieldName"] == "ProcessOriginatorFQN" && (bool)direct[0]["isDynamic"], "originator destination");
            Assert((string)direct[1]["smartFields"][0]["text"] == "K2:DOMAIN\\approvers" && !(bool)direct[1]["isDynamic"], "literal K2 destination");

            var matrix = WorkflowJsonBuilder.BuildTaskDestinationItems(new UserTaskSettings { Assignees = new List<string>() }, 3, out title);
            Assert(title == "Approval Matrix Approver" && matrix.Count == 1, "matrix destination count");
            Assert(Convert.ToString(matrix[0]["smartFields"][0]["dataFieldReference"]).EndsWith("[{\"internalId\":3}]", StringComparison.Ordinal), "matrix data-field destination");
            var workflow = new WorkflowSettings { Name = "Parent", DataFields = new List<WorkflowDataFieldSettings> { new WorkflowDataFieldSettings { Name = "CaseStageInstanceId", Type = "text" } }, CallSubWorkflow = new CallSubWorkflowSettings { Workflow = "App WFs\\Child", WorkflowId = 42, Account = "Originator", WaitFor = "all", Inputs = new Dictionary<string,string> { { "CaseStageInstanceId", "CaseStageInstanceId" } } } };
            var root = JObject.Parse(WorkflowJsonBuilder.BuildCallSubWorkflow(workflow));
            var call = (JObject)root["nodes"][1]["children"][0];
            Assert((int)call["componentId"] == 30021, "Call Sub Workflow component");
            Assert(call["configuration"]["waitMode"] == null && (bool)call["configuration"]["synchronous"], "single IPC uses native synchronous flag");
            Assert((int)call["wizardId"] == 3004 && (string)root["nodes"][1]["ui"]["template"] == "SubWorkflowStep", "native IPC wizard and activity template");
            Assert(call["configuration"]["processSendFields"]["09dfaa24-ac04-4827-8082-646bc8918f80"] != null, "native child folio mapping");
            Assert((string)call["configuration"]["selectedWorkflowFullName"] == "App WFs\\Child", "Call Sub Workflow target");
            Assert(call["configuration"]["selectedWorkflowId"] == null, "native static IPC selects the full workflow name, not a serialized Designer ID");
            var send = (JObject)call["configuration"]["processSendFields"]["CaseStageInstanceId"];
            Assert((string)send["value"]["smartFields"][0]["customTitle"] == "CaseStageInstanceId", "Call Sub Workflow scalar input mapping");
            workflow.CallSubWorkflow.Outputs = new Dictionary<string, string> { { "ChildResult", "CaseStageInstanceId" } };
            var output = JObject.Parse(WorkflowJsonBuilder.BuildCallSubWorkflow(workflow))["nodes"][1]["children"][0]["configuration"]["processReturnFields"]["ChildResult"];
            Assert((int?)output["componentId"] == 10008 && output["value"] == null, "primitive IPC return uses Expression directly");
            Assert(WorkflowManager.ParseCategoryResponse("{}") == null && WorkflowManager.ParseCategoryResponse("{\"id\":null}") == null, "missing category responses are absent");
            Assert((int)WorkflowManager.ParseCategoryResponse("{\"id\":4}")["id"] == 4, "existing category identity retained");
            Assert(WorkflowManager.CategoryMatchesCleanup(459, @"K2 Skills\APP.Loans\APP.Loans_WFs", 459, @"K2 Skills\APP.Loans\APP.Loans WFs"), "cleanup resolves sanitized workflow category by authoritative ID");
            Assert(!WorkflowManager.CategoryMatchesCleanup(460, @"K2 Skills\APP.Loans\APP.Loans WFs", 459, @"K2 Skills\APP.Loans\APP.Loans WFs"), "cleanup cannot substitute another category when ID is known");
            Assert(WorkflowManager.IsOwnedWorkflowCategoryLink("Workflow", @"APP.Loans WFs\APP.Test", "APP.Test", @"APP.Loans WFs\APP.Test", "APP.Test"), "exact stale workflow category link recognized");
            Assert(!WorkflowManager.IsOwnedWorkflowCategoryLink("Form", @"APP.Loans WFs\APP.Test", "APP.Test", @"APP.Loans WFs\APP.Test", "APP.Test"), "cleanup retains other artifact kinds");
            Assert(!WorkflowManager.IsOwnedWorkflowCategoryLink("Workflow", @"APP.Loans WFs\APP.Foreign", "APP.Foreign", @"APP.Loans WFs\APP.Test", "APP.Test"), "cleanup retains undeclared workflow links");
            Assert(WorkflowImporter.IsConverter("ConvertWorkflow") && WorkflowImporter.IsConverter("ConvertWorkflows") &&
                !WorkflowImporter.IsConverter("ConvertWorkflowTest"), "exact supported converter names");
            Assert(WorkflowJsonBuilder.OutcomeTitle("Resolve") == "Resolve" &&
                WorkflowJsonBuilder.OutcomeTitle("Approve") == "Approved", "custom workflow decisions");
            var stageNames = new List<string>();
            var stageIds = new Dictionary<string, int>();
            for (var index = 0; index < 8; index++)
            {
                var stageName = "APP.Application WFs\\APP Stage " + (index + 1);
                stageNames.Add(stageName);
                stageIds.Add(stageName, 100 + index);
            }
            var lifecycleSettings = new CaseLifecycleSettings
            {
                ResolverCaseIdInput = "ResolverCaseId",
                StateCaseIdInput = "StateCaseId",
                CaseIdDataField = "CaseId",
                StageInstanceProperty = "CaseStageInstanceId",
                StageWorkflowProperty = "StageWorkflowName",
                IsTerminalProperty = "IsTerminal",
                ChildStageInstanceInput = "CaseStageInstanceId",
                StageWorkflows = stageNames,
                WorkflowIds = stageIds
            };
            var lifecycleMethod = new SmartObjectMethodDescriptor
            {
                SystemName = "APP_State",
                DisplayName = "APP State",
                MethodSystemName = "Read",
                MethodDisplayName = "Read",
                MethodType = "read",
                Inputs = new List<SmartObjectInputDescriptor>
                {
                    new SmartObjectInputDescriptor { InternalId = 1, SystemName = "ResolverCaseId", DisplayName = "ResolverCaseId", Type = "Number", IsRequired = true },
                    new SmartObjectInputDescriptor { InternalId = 2, SystemName = "StateCaseId", DisplayName = "StateCaseId", Type = "Number", IsRequired = true }
                },
                Returns = new List<SmartObjectInputDescriptor>
                {
                    new SmartObjectInputDescriptor { InternalId = 1, SystemName = "CaseStageInstanceId", DisplayName = "CaseStageInstanceId", Type = "Number" },
                    new SmartObjectInputDescriptor { InternalId = 2, SystemName = "StageWorkflowName", DisplayName = "StageWorkflowName", Type = "Text" },
                    new SmartObjectInputDescriptor { InternalId = 3, SystemName = "IsTerminal", DisplayName = "IsTerminal", Type = "YesNo" }
                }
            };
            var lifecycleRoot = JObject.Parse(WorkflowJsonBuilder.BuildCaseLifecycle(
                new WorkflowSettings { Name = "APP Lifecycle", CaseLifecycle = lifecycleSettings },
                lifecycleMethod,
                lifecycleMethod));
            var lifecycleCalls = lifecycleRoot["nodes"]
                .Children<JObject>()
                .SelectMany(x => x["children"] == null ? Enumerable.Empty<JObject>() : x["children"].Children<JObject>())
                .Where(x => (int?)x["componentId"] == 30021)
                .ToArray();
            var lifecycleResolveEvents = lifecycleRoot["nodes"][1]["children"].Children<JObject>().ToArray();
            Assert(lifecycleResolveEvents[0]["configuration"]["controlValues"]["pmInputs"]["values"]["ResolverCaseId"] != null,
                "case lifecycle resolver-specific case input");
            Assert(lifecycleResolveEvents[1]["configuration"]["controlValues"]["pmInputs"]["values"]["StateCaseId"] != null,
                "case lifecycle state-specific case input");
            Assert(lifecycleCalls.Length == 8, "case lifecycle stage call count");
            for (var index = 0; index < lifecycleCalls.Length; index++)
            {
                Assert((string)lifecycleCalls[index]["configuration"]["selectedWorkflowFullName"] == stageNames[index], "case lifecycle ordered stage target");
                Assert(lifecycleCalls[index]["configuration"]["selectedWorkflowId"] == null, "case lifecycle keeps Designer IDs out of the native static IPC payload");
            }
            var terminalDecision = (JObject)lifecycleRoot["nodes"][2];
            Assert((string)terminalDecision["configuration"]["outcomeRule"]["statements"][0]["IfExpressions"][0]["expressions"][0]["rightExpression"]["value"]["smartFields"][0]["text"] == "true",
                "case lifecycle terminal flag decision");
            var application = new ApplicationSettings
            {
                RootCategoryPath = @"K2 Skills\APP.Application\\",
                WorkflowCategoryName = "APP.Application WFs"
            };
            var leafOnly = WorkflowManager.CleanupCategoryPaths(application, false);
            Assert(leafOnly.Count == 1 && leafOnly[0] == @"K2 Skills\APP.Application\APP.Application WFs",
                "standalone cleanup owns only the workflow category");
            var complete = WorkflowManager.CleanupCategoryPaths(application, true);
            Assert(complete.Count == 2 && complete[1] == @"K2 Skills\APP.Application",
                "builder cleanup deletes the application root last");
            var defaults = new K2Settings();
            Assert(defaults.Integrated
                && defaults.Port == 5555
                && defaults.WorkflowPort == 5252
                && defaults.SecurityLabel == "K2",
                "integrated connection defaults");
            var k2sql = new K2Settings
            {
                Integrated = false,
                SecurityLabel = "K2SQL",
                UserName = "K2Admin",
                PasswordEnvironmentVariable = "K2_DEPLOYMENT_PASSWORD"
            };
            Assert(
                K2Connection.DescribeIdentity(k2sql) == "K2SQL:K2Admin",
                "non-integrated author identity");
            K2Connection.AssertAuthenticationContract(true, true, true, "K2", defaults, "test");
            Assert(WorkflowManager.CategoryDisplayPath(@"K2 Skills\APP.Application", "APP.Application_WFs", "APP.Application WFs")
                == @"K2 Skills\APP.Application\APP.Application WFs", "sanitized category keeps its display path");
            Assert(WorkflowManager.CategoryDisplayPath("Root/", "Native", null) == @"Root\Native", "category native-name fallback");
            K2Connection.AssertAuthenticationContract(true, true, false, "K2SQL", k2sql, "test");
            AssertRejected(delegate { K2Connection.AssertAuthenticationContract(false, false, true, "K2", defaults, "test"); }, "unauthenticated connection");
            AssertRejected(delegate { K2Connection.AssertAuthenticationContract(true, true, false, "K2", defaults, "test"); }, "wrong authentication mode");
            AssertRejected(delegate { K2Connection.AssertAuthenticationContract(true, true, true, null, defaults, "test"); }, "empty security label");
            AssertRejected(delegate { K2Connection.AssertAuthenticationContract(true, true, true, "K2SQL", defaults, "test"); }, "wrong security label");
            var invalidChildren = JObject.Parse(WorkflowJsonBuilder.BuildStartEnd("Test"));
            invalidChildren["nodes"][0]["children"] = new JArray(JValue.CreateNull());
            AssertRejected(delegate { WorkflowJsonBuilder.ParseAndValidate(invalidChildren.ToString(), "Test"); }, "null workflow child");
            var referenceCandidates = new JArray(
                new JObject(new JProperty("smartObjectName", "Navigation"), new JProperty("primary", true), new JProperty("smartObjectMethodName", "Load")),
                new JObject(new JProperty("smartObjectName", "Request"), new JProperty("smartObjectMethodName", "Load"), new JProperty("primaryReference", "Navigation")));
            var selectedReference = SmartFormsIntegrationManager.SelectPrimaryReference(referenceCandidates, "Request");
            Assert((bool)selectedReference["primary"] && selectedReference["primaryReference"] == null
                && referenceCandidates[1]["primaryReference"] != null, "request reference selected independently of navigation without mutating inputs");
            referenceCandidates.Add(referenceCandidates[1].DeepClone());
            AssertRejected(delegate { SmartFormsIntegrationManager.SelectPrimaryReference(referenceCandidates, "Request"); }, "ambiguous request reference");
            var referenceWorkflow = new WorkflowSettings { Name = "Approval", ProcessFolderName = "APP WFs", RequestStatusUpdate = new RequestStatusUpdateSettings { SmartObject = "Request" }, SmartForms = new SmartFormsSettings { StartOnly = true } };
            var referenceXml = "<Form><Action><Properties><Property><Name>Method</Name><Value>StartProcess</Value></Property><Property><Name>ProcessName</Name><Value>APP WFs\\Approval</Value></Property></Properties><Parameters><Parameter TargetType='ProcessItemReference' TargetID='Request'/></Parameters></Action></Form>";
            SmartFormsIntegrationManager.VerifyWorkflowReferenceBindings(referenceXml, referenceWorkflow);
            AssertRejected(delegate { SmartFormsIntegrationManager.VerifyWorkflowReferenceBindings(referenceXml.Replace("TargetID='Request'", "TargetID='Navigation'"), referenceWorkflow); }, "navigation bound as the workflow request");
            var presentationXml = referenceXml
                .Replace("<Form>", "<Form xmlns='urn:test'><Controls><Control ID='button' Type='Button'><Properties><Property><Name>Text</Name><Value>Submit</Value></Property></Properties></Control></Controls><Events><Event SourceType='Control' SourceID='button'><Handlers><Handler><Actions><Action Type='ShowMessage'><Parameters><Parameter TargetType='MessageProperty' TargetID='Body'><SourceValue><Source SourceType='Value'>Saved.</Source></SourceValue></Parameter></Parameters></Action>")
                .Replace("</Form>", "</Actions></Handler></Handlers></Event></Events></Form>");
            var hidden = new WorkflowSettings { Name = "Approval", SmartForms = new SmartFormsSettings { Form = "Requests", StartState = "Approval Start" } };
            if (!(WorkflowManifest.FindHiddenStart(hidden) ?? "").Contains("_state=Approval%20Start")) throw new CliException("A start that ordinary links miss needs a warning.");
            hidden.SmartForms.MakeStartStateDefault = true;
            if (WorkflowManifest.FindHiddenStart(hidden) != null) throw new CliException("A default Start state needs no warning.");
            referenceWorkflow.SmartForms.StartButtonText = "Submit";
            referenceWorkflow.SmartForms.StartSuccessMessageBody = "Saved.";
            SmartFormsIntegrationManager.VerifyWorkflowReferenceBindings(presentationXml, referenceWorkflow);
            AssertRejected(delegate { SmartFormsIntegrationManager.VerifyWorkflowReferenceBindings(presentationXml.Replace(">Submit<", ">Save Draft<"), referenceWorkflow); }, "wrong submission caption");
            AssertRejected(delegate { SmartFormsIntegrationManager.VerifyWorkflowReferenceBindings(presentationXml.Replace(">Saved.<", ">Draft only<"), referenceWorkflow); }, "wrong submission message");
            var requestFields = new List<SmartObjectInputDescriptor> {
                new SmartObjectInputDescriptor { InternalId = 1, SystemName = "Id", DisplayName = "Id", Type = "number", IsRequired = true },
                new SmartObjectInputDescriptor { InternalId = 2, SystemName = "Status", DisplayName = "Status", Type = "text" },
                new SmartObjectInputDescriptor { InternalId = 3, SystemName = "Title", DisplayName = "Title", Type = "text", IsRequired = true },
                new SmartObjectInputDescriptor { InternalId = 4, SystemName = "CreatedOn", DisplayName = "Created On", Type = "dateTime" }
            };
            var requestObject = new SmartObjectDescriptor { SystemName = "Request", DisplayName = "Request", MethodSystemName = "Save", MethodDisplayName = "Save", MethodType = "update", DefaultLoadMethod = "Load", ReadMethodSystemName = "Load", ReadMethodDisplayName = "Load", Inputs = requestFields, ReadReturns = requestFields, Identifier = requestFields[0], Status = requestFields[1] };
            var approval = new WorkflowSettings { Name = "Approval", RequestStatusUpdate = new RequestStatusUpdateSettings { IdentifierProperty = "Id", IdentifierDataField = "Id", StatusProperty = "Status", StatusValue = "Pending", ApprovedStatusValue = "Approved", RejectedStatusValue = "Rejected" }, Email = new EmailSettings { Name = "Update", From = "$environment:From Address", To = new List<string> { "$originator" }, Subject = "Update", Body = "Update" }, UserTask = new UserTaskSettings { Name = "Review", Instructions = "Review", Assignees = new List<string> { "$originator" }, Actions = new List<string> { "Approve", "Reject" } }, SmartForms = new SmartFormsSettings { TaskState = "Task" } };
            var approvalForm = new SmartFormsIntegrationDescriptor { FormId = Guid.NewGuid().ToString(), SystemName = "Form", DisplayName = "Form", PrimaryItemReference = new JObject() };
            var approvalJson = JObject.Parse(WorkflowJsonBuilder.BuildRequestApproval(approval, requestObject, approvalForm, null));
            var statusMappings = approvalJson["nodes"].Children<JObject>()
                .SelectMany(x => x["children"] is JArray ? x["children"].Children<JObject>() : Enumerable.Empty<JObject>())
                .Where(x => (int?)x["componentId"] == 30011).Select(x => x["configuration"]["controlValues"]["pmInputs"]["values"]).ToArray();
            Assert(statusMappings.Length == 3 && statusMappings.All(x => x["Title"] != null && x["CreatedOn"] == null), "all outcome status events supply required fields without writing optional empty dates");
            Assert(statusMappings.All(x => (int?)x["Id"]["value"]["smartFields"][0]["componentId"] == 10011), "SmartForms status identifiers come from the primary request reference");
            approval.Email.Enabled=false;
            approval.SmartForms.StartState="Submit";
            approval.UserTask.Actions=new List<string>{"Advance","Return"};
            approval.ReviewCycle=new ReviewCycleSettings{
                CorrectionStatus="Correction", FinalStatus="Final", CorrectionState="Correct", FinalState="Decide",
                Correction=new UserTaskSettings{Name="Correct", Instructions="Correct",Assignees=new List<string>{"$originator"},Actions=new List<string>{"Resubmit","Withdraw"}},
                FinalReview=new UserTaskSettings{Name="Decide", Instructions="Decide",Assignees=new List<string>{"$role:TST.Coordinators"},Actions=new List<string>{"Approve","Reject"}}
            };
            approval.ReviewCycle.Validate(approval);
            var cycle=JObject.Parse(WorkflowJsonBuilder.BuildRequestApproval(approval,requestObject,approvalForm,null));
            WorkflowJsonBuilder.VerifyReviewCycle(cycle,approval);
            foreach(var change in new Action<JObject>[] {
                o=>o["links"][11]["toInternalId"]=3,
                o=>o["nodes"][6]["children"][0]["configuration"]["destinationSets"][0]["destinationItems"][0]["type"]="User",
                o=>o["nodes"][8]["children"][0]["configuration"]["controlValues"]["pmInputs"]["values"]["Status"]["value"]["smartFields"][0]["text"]="Rejected",
                o=>o["nodes"][7]["configuration"]["outcomes"][0]["title"]="Reject"
            }){
                var altered=(JObject)cycle.DeepClone();
                change(altered);
                bool rejected=false;
                try{WorkflowJsonBuilder.VerifyReviewCycle(altered,approval);}catch(CliException){rejected=true;}
                Assert(rejected,"review cycle drift");
            }
            Console.WriteLine("SELFTEST review cycle: three tasks, role, outcome, status and loop drift passed.");
            Console.WriteLine("SELFTEST SUCCEEDED: task routing, lifecycle generation, authentication guards, category display paths, submission presentation verification, request-reference binding, child-component validation, and required status inputs without optional dates");
        }

        private static void Assert(bool condition, string name)
        {
            if (!condition) throw new CliException("Self-test failed: " + name + ".");
        }

        private static void TestImporterAttachment()
        {
            const string name = "Test + % 中";
            const string text = "æ + % 中\r\n";
            var graph = WorkflowJsonBuilder.ParseAndValidate(WorkflowJsonBuilder.BuildStartEnd(name), name);
            graph["roundtrip"] = new JArray(JValue.CreateNull(), new JValue(false), new JValue(1.25),
                new JValue(text), new JArray(), new JObject(), new JValue(string.Empty));
            var document = XElement.Parse(WorkflowImporter.CreateInputPayload(name, graph, 20));
            Assert(document.Name == "K2SkillsWorkflow" &&
                (string)document.Attribute("version") == "1" && (int)document.Attribute("categoryId") == 20 &&
                WebUtility.UrlDecode((string)document.Attribute("name")) == name, "import envelope identity and category");
            var entries = document.Element("Graph").Elements("Entry");
            Assert(!entries.Any(x => new[] { "componentId", "title", "systemName" }.Contains((string)x.Attribute("key"))) &&
                (int)graph["componentId"] == 50001, "import rebuilds metadata without changing rendered graph");
            var values = entries.Single(x => (string)x.Attribute("key") == "roundtrip").Elements("Entry").ToArray();
            Assert(values.Select(x => (string)x.Attribute("type")).SequenceEqual(
                new[] { "null", "boolean", "number", "string", "array", "object", "string" }) &&
                (string)values[1].Attribute("value") == "false" && (string)values[2].Attribute("value") == "1.25" &&
                WebUtility.UrlDecode((string)values[3].Attribute("value")) == text &&
                (string)values[6].Attribute("value") == "", "import attachment preserves JSON value types and escaping");
            Console.WriteLine("SELFTEST Workflow Importer attachment contract passed.");
        }

        private static void TestStageWorkflows()
        {
            var taskWorkflow = new WorkflowSettings {
                Name = "APP.Stage", Kind = "stage-task", StageTask = new StageTaskSettings { RequestIdField = "LoanId", OutcomeField = "Result" },
                UserTask = new UserTaskSettings { Name = "Credit", Instructions = "Select a result", FormUrl = "https://example.invalid/task", RequestIdParameter = "LoanId", Assignees = new List<string> { "$originator" }, Actions = new List<string> { "Approve", "Reject", "Request Additional Info" } }
            };
            var manifest = new WorkflowManifest { SchemaVersion = 1, Application = new ApplicationSettings { RootCategoryPath = @"K2 Skills\APP.Application" }, Workflow = taskWorkflow };
            ValidateManifest(manifest);
            var root = JObject.Parse(WorkflowJsonBuilder.BuildStageTask(taskWorkflow));
            WorkflowJsonBuilder.VerifyStageWorkflow(root, taskWorkflow);
            Assert(root["nodes"].Children<JObject>().SelectMany(x => (x["children"] as JArray ?? new JArray()).Children<JObject>()).Count(x => (int?)x["componentId"] == 30000) == 3, "three explicit task-result assignments");
            var broken = (JObject)root.DeepClone();
            broken["nodes"][1]["children"][0]["configuration"]["actions"][2]["actionTitle"] = "Approve";
            AssertThrows(delegate { WorkflowJsonBuilder.VerifyStageWorkflow(broken, taskWorkflow); }, "saved action drift rejected");
            taskWorkflow.UserTask.Actions.Add("approve");
            AssertThrows(delegate { ValidateManifest(manifest); }, "duplicate action rejected"); taskWorkflow.UserTask.Actions.RemoveAt(3);
            taskWorkflow.UserTask.Actions = new List<string> { "Complete" }; ValidateManifest(manifest);
            WorkflowJsonBuilder.VerifyStageWorkflow(JObject.Parse(WorkflowJsonBuilder.BuildStageTask(taskWorkflow)), taskWorkflow);
            taskWorkflow.UserTask.Actions = new List<string>(); AssertThrows(delegate { ValidateManifest(manifest); }, "empty actions rejected");

            var settings = new StageRouterSettings { InitialStage = "Stage0", RequestIdField = "LoanId", OutcomeField = "Result", TerminalResults = new List<string> { "Completed", "Rejected" }, Stages = new List<RouterStageSettings>(),
                ExceptionTask = new UserTaskSettings { Name = "Investigate", Instructions = "Repair and Retry", FormUrl = "https://example.invalid/task", Assignees = new List<string> { "$originator" }, Actions = new List<string> { "Retry" } } };
            for (var index = 0; index < 6; index++) settings.Stages.Add(new RouterStageSettings { Key = "Stage" + index, Workflow = @"APP.Application WFs\APP.Child" + index, WorkflowId = 100 + index, RequestIdInput = "LoanId", OutcomeOutput = "Result",
                Transitions = new Dictionary<string, string> { { "Complete", index == 5 ? "$end:Completed" : "Stage" + (index + 1) }, { "Reject", "$end:Rejected" } } });
            settings.Stages[3].Transitions["Rework"] = "Stage2";
            var parent = new WorkflowSettings { Name = "APP.Router", Kind = "stage-router", StageRouter = settings };
            manifest.Workflow = parent; ValidateManifest(manifest);
            var router = JObject.Parse(WorkflowJsonBuilder.BuildStageRouter(parent));
            WorkflowJsonBuilder.VerifyStageWorkflow(router, parent);
            var calls = router["nodes"].Children<JObject>().SelectMany(x => (x["children"] as JArray ?? new JArray()).Children<JObject>()).Where(x => (int?)x["componentId"] == 30021).ToArray();
            Assert(calls.Length == 6, "six-stage router independent of canonical eight-stage lifecycle");
            Assert(calls.All(x => (bool?)x["configuration"]["synchronous"] == true && (int?)x["wizardId"] == 3004), "all children use native synchronous IPC");
            Assert(calls.All(x => (int?)x["configuration"]["processReturnFields"]["Result"]["componentId"] == 10008), "IPC output is a native Expression, not a SmartObject property-mapper row");
            Assert(calls.All(x => (string)x["configuration"]["processReturnFields"]["Result"]["smartFields"][0]["designTimeValue"] == "root.configuration.dataFields[{\"internalId\":2}]"), "IPC output targets parent scalar field");
            var bad = (JObject)router.DeepClone(); bad["links"][0]["toInternalId"] = 99999;
            AssertThrows(delegate { WorkflowJsonBuilder.VerifyStageWorkflow(bad, parent); }, "saved connector drift rejected");
            settings.Stages[0].Transitions["Complete"] = "Missing";
            AssertThrows(delegate { ValidateManifest(manifest); }, "unknown transition rejected"); settings.Stages[0].Transitions["Complete"] = "Stage1";
            settings.Stages[5].Transitions["Complete"] = "Stage5"; settings.Stages[5].Transitions.Remove("Reject");
            AssertThrows(delegate { ValidateManifest(manifest); }, "closed cycle without terminal rejected");
            Console.WriteLine("SELFTEST stage workflows: six-stage rework routing, one/three-action tasks, native IPC returns, contract drift and invalid topology guards passed.");
        }

        private static void ValidateManifest(WorkflowManifest manifest)
        {
            var path = System.IO.Path.GetTempFileName();
            try { System.IO.File.WriteAllText(path, Newtonsoft.Json.JsonConvert.SerializeObject(manifest)); WorkflowManifest.Load(path); }
            finally { System.IO.File.Delete(path); }
        }

        private static void TestDesignerIpcFixtures()
        {
            JObject native;
            using (var stream = typeof(SelfTests).Assembly.GetManifestResourceStream("K2WorkflowCli.DesignerIpcFixtures.json"))
            using (var reader = new System.IO.StreamReader(stream)) native = JObject.Parse(reader.ReadToEnd());
            var settings = new CallSubWorkflowSettings { Workflow = "Example\\Child", WaitFor = "all", Account = "Originator", CallType = "single", Folio = "Child folio", Inputs = new Dictionary<string,string> { { "Dummy", "Return Var" } }, Outputs = new Dictionary<string,string> { { "Dummy", "Return Var" } } };
            var workflow = new WorkflowSettings { Name = "APP.IPC", CallSubWorkflow = settings, DataFields = new List<WorkflowDataFieldSettings> { new WorkflowDataFieldSettings { Name = "Return Var", Type = "text" } } };
            var generated = JObject.Parse(WorkflowJsonBuilder.BuildCallSubWorkflow(workflow));
            var owner = generated["nodes"][1]; var child = owner["children"][0]; var config = child["configuration"];
            var expected = native["single"]["children"][0];
            Assert(JToken.DeepEquals(child["wizardId"], expected["wizardId"]) && JToken.DeepEquals(child["ui"], expected["ui"]), "IPC wizard/UI matches user-authored Designer example");
            Assert(JToken.DeepEquals(owner["configuration"], native["single"]["configuration"]), "IPC parent activity configuration matches native example");
            Assert((string)owner["ui"]["template"] == (string)native["single"]["ui"]["template"], "IPC activity is SubWorkflowStep");
            Assert(JToken.DeepEquals(config["selectedWorkflow"], expected["configuration"]["selectedWorkflow"]), "native selected workflow full name and display title");
            Assert(JToken.DeepEquals(config["processReturnFields"], expected["configuration"]["processReturnFields"]), "native IPC result mapper matches Designer output expression");
            Assert((bool)config["synchronous"] && config["waitMode"] == null, "single wait uses synchronous flag");
            settings.CallType = "multiple"; settings.InstanceData = "A;B;C"; settings.Outputs = null;
            config = JObject.Parse(WorkflowJsonBuilder.BuildCallSubWorkflow(workflow))["nodes"][1]["children"][0]["configuration"];
            Assert((int)config["subWorkflowCallType"] == (int)native["multiple"]["children"][0]["configuration"]["subWorkflowCallType"], "native multiple IPC mode");
            Assert((bool)config["synchronous"] && (int)config["waitMode"] == 1, "Multiple/All must persist both synchronous=true and waitMode=1");
            Assert((string)config["slotInstanceData"]["smartFields"][0]["text"] == "A;B;C", "multiple IPC list is a native delimited expression");
            settings.WaitFor = "none";
            config = JObject.Parse(WorkflowJsonBuilder.BuildCallSubWorkflow(workflow))["nodes"][1]["children"][0]["configuration"];
            Assert(!(bool)config["synchronous"] && (int)config["waitMode"] == 0, "Multiple/None native defaults");
            var manifest = new WorkflowManifest { SchemaVersion = 1, Application = new ApplicationSettings { RootCategoryPath = @"K2 Skills\APP.Application" }, Workflow = workflow };
            workflow.Kind = "call-subworkflow"; settings.WaitFor = "all"; settings.Outputs = new Dictionary<string,string> { { "Dummy", "Return Var" } };
            AssertThrows(delegate { ValidateManifest(manifest); }, "Multiple/All must not expose scalar result mapper hidden by native Designer");
            Console.WriteLine("SELFTEST native Designer fixtures: IPC wizard, activity, folio/result mapping and coupled multiple wait flags passed.");
        }

        private static void TestDispatchDeadline()
        {
            Func<string,List<SmartObjectInputDescriptor>> cols=text=>text.Split(' ')
                .Select((n,i)=>new SmartObjectInputDescriptor{SystemName=n,DisplayName=n,Type="text",InternalId=i+1}).ToList();
            Func<string,SmartObjectMethodDescriptor> method=returns=>new SmartObjectMethodDescriptor{SystemName="EXM_Dispatch",DisplayName="EXM Dispatch",
                MethodSystemName="Execute",MethodDisplayName="Execute",MethodType="list",Inputs=cols("LaunchRef Signal InstanceNo Origin PriorWork"),Returns=cols(returns)};
            var workflow=new WorkflowSettings{Kind="dispatch",Name="EXM.Route work",Dispatch=new DispatchSettings{SmartObject="EXM_Dispatch",Method="Execute"},
                UserTask=new UserTaskSettings{Name="EXM.Review work",Assignees=new List<string>{"$resolver"},Actions=new List<string>{"Confirm"},
                    RequestIdParameter="WorkId",Instructions="Check the work",FormUrl="https://localhost/Runtime/Form/EXM.Task/"}};
            var plain=JObject.Parse(WorkflowJsonBuilder.BuildDispatch(workflow,method("WorkId Assignee Finished")));
            WorkflowJsonBuilder.VerifyDispatch(plain,workflow);
            foreach(var clock in new[]{"elapsed","working"})
            {
                workflow.Dispatch.Due=new DispatchDueSettings{Clock=clock};
                AssertThrows(()=>WorkflowJsonBuilder.BuildDispatch(workflow,method("WorkId Assignee Finished")),"a deadline without DueMinutes");
                var timed=WorkflowJsonBuilder.ParseAndValidate(WorkflowJsonBuilder.BuildDispatch(workflow,method("WorkId Assignee Finished DueMinutes")),workflow.Name);
                WorkflowJsonBuilder.VerifyDispatch(timed,workflow);
                Assert((string)timed["nodes"][4]["systemName"]=="Task 5","task activity name");
                AssertThrows(()=>WorkflowJsonBuilder.VerifyDispatch(plain,workflow),"missing dispatch deadline");
                timed["nodes"][4]["configuration"]["deadline"]["expressMinutes"]["smartFields"][0]["dataFieldReference"]="other";
                AssertThrows(()=>WorkflowJsonBuilder.VerifyDispatch(timed,workflow),"changed dispatch deadline");
            }
            Assert(WorkflowManifest.FindLocalTaskLink(workflow)=="EXM.Review work","a task at localhost gets a note");
            workflow.UserTask.FormUrl="https://k2.example.test/Runtime/Form/EXM.Task/";
            Assert(WorkflowManifest.FindLocalTaskLink(workflow)==null,"a task at the Runtime address is fine");
            workflow.UserTask.FormUrl="https://localhost/Runtime/Form/EXM.Task/";
            workflow.Dispatch.Due=null;
            Assert(JToken.DeepEquals(plain,JObject.Parse(WorkflowJsonBuilder.BuildDispatch(workflow,method("WorkId Assignee Finished")))),"dispatch without a deadline is unchanged");
        }

        private static void TestSmartBoxReview()
        {
            Func<string,string,UserTaskSettings> task=(name,actor)=>new UserTaskSettings{
                Name="EXM."+name,Assignees=new List<string>{actor},Instructions="Check "+name,
                Actions=(name=="Correction"?new[]{"Respond","Withdraw"}:new[]{"Approve","Query","Decline"}).ToList(),
                RequestIdParameter="WorkId",FormUrl="https://localhost/Runtime/Form/EXM."+name+"/"};
            var workflow=new WorkflowSettings{Kind="smartbox-review",Name="EXM.Review expenses",
              SmartBoxReview=new SmartBoxReviewSettings{Code="EXM",Categories=new List<string>{"Rail","Food"},
                Ceiling="250.00",Manager=task("Manager","$role:EXM.Managers"),Finance=task("Finance","$role:EXM.Finance"),
                Correction=task("Correction","$originator")}};
            // Deliberately model distinct list inputs, single-row keys and auto-generated outputs.
            Func<string,List<SmartObjectInputDescriptor>> cols=text=>text.Split(new[]{' '},StringSplitOptions.RemoveEmptyEntries)
                .Select((n,i)=>new SmartObjectInputDescriptor{SystemName=n,DisplayName=n,Type="text",InternalId=i+1}).ToList();
            var fields=new Dictionary<string,string>{
                {"Claim","ClaimId Purpose CostCentre"},{"Ticket","ClaimId Purpose"},{"Round","RoundId ClaimId ProcessId"},
                {"Review","ClaimId ProcessId Stage Status Claimant Total Purpose CostCentre RoundId Basis NeedsFinance ReviewBy"},
                {"Policy","Category FinanceFrom"},{"Line","LineId Category Amount ExpenseDate Description Receipt"},
                {"Entry","EntryId RoundId ClaimId LineId Category Amount ExpenseDate Description Receipt"},
                {"Route","RoundId ClaimId Total NeedsFinance Basis OverallFrom Limit1 Limit2 Sum1 Sum2"}};
            Func<string,string,SmartObjectMethodDescriptor> loader=(name,method)=>{
                var n=name.Substring(4);
                bool query=method=="List";
                var inputs=query?(n=="Evaluate"?"Batch Limit1 Limit2":n=="ReviewClock"?"ClaimKey":"ClaimKey Previous"):
                    method=="Load"?fields[n].Split(' ')[0]:fields[n];
                var outputs=query?(n=="Evaluate"?"Total NeedsFinance Basis Checks Sum1 Sum2":n=="ReviewClock"?"ManagerDue FinanceDue":"NextId"):
                    method=="Load"?fields[n]:n=="Round"?"RoundId":"";
                return new SmartObjectMethodDescriptor{SystemName=name,DisplayName=name,MethodSystemName=method,
                    MethodDisplayName=method,MethodType=query?"list":method=="Load"?"read":method=="Save"?"update":"create",
                    Inputs=cols(inputs),Returns=cols(outputs)};
            };
            var reviewer=task("Dispatch","$role:EXM.Dispatchers");
            reviewer.Notification=new TaskNotificationSettings{Enabled=false};
            var flow=new SmartBoxFlowSettings{Code="EXM",Start="fetch",Steps=new List<BoxStep>{
                new BoxStep{Id="fetch",Call="EXM_Ticket.Load",Inputs=new Dictionary<string,string>{{"ClaimId","LaunchRef"}},
                    Outputs=new Dictionary<string,string>{{"Purpose","Reason"}},Next="check"},
                new BoxStep{Id="check",When="Reason",Test="Urgent",Yes="assign",No="end"},
                new BoxStep{Id="assign",Task=reviewer,Routes=new Dictionary<string,string>{{"Approve","save"},{"Query","fetch"},{"Decline","end"}}},
                new BoxStep{Id="save",Call="EXM_Review.Create",Inputs=new Dictionary<string,string>{{"ClaimId","LaunchRef"},{"Status","#Assigned"}},Next="end"}}};
            var custom=new WorkflowSettings{Kind="smartbox-flow",Name="EXM.Dispatch work",SmartBoxFlow=flow};
            WorkflowManifest.ValidateBoxFlow(custom,"EXM.Work");
            if(WorkflowManifest.FindUnguardedStart(custom)!=null)throw new Exception("A status written after a task needs no start guard.");
            var fetchStatus=new BoxStep{Id="a",Call="EXM_Ticket.Load",Inputs=new Dictionary<string,string>{{"ClaimId","LaunchRef"}},
                Outputs=new Dictionary<string,string>{{"Status","Current"},{"Purpose","Reason"}},Next="c"};
            var statusTest=new BoxStep{Id="b",When="Current",Test="Draft",Yes="c",No="end"};
            var mark=new BoxStep{Id="c",Call="EXM_Ticket.Save",Inputs=new Dictionary<string,string>{{"ClaimId","LaunchRef"},{"Status","#Pending"}},Next="end"};
            var starting=new WorkflowSettings{SmartBoxFlow=new SmartBoxFlowSettings{Start="a",Steps=new List<BoxStep>{fetchStatus,statusTest,mark}}};
            if(WorkflowManifest.FindUnguardedStart(starting)!=mark)throw new Exception("Missed a status write with no test.");
            fetchStatus.Next="b";
            if(WorkflowManifest.FindUnguardedStart(starting)!=null)throw new Exception("Reported a guarded status write.");
            statusTest.When="Reason";
            if(WorkflowManifest.FindUnguardedStart(starting)!=mark)throw new Exception("An unrelated decision does not guard the status.");
            var assignment=flow.Steps[2];
            assignment.Label="Dispatch to review";
            WorkflowManifest.ValidateBoxFlow(custom,"EXM.Work");
            if(assignment.Title!=reviewer.Name)throw new Exception("The plan label changed the K2 task name.");
            assignment.Label="Untrusted\ntext";
            AssertThrows(()=>WorkflowManifest.ValidateBoxFlow(custom,"EXM.Work"),"task label with line break");
            assignment.Label="Route by policy, then notify";
            AssertThrows(()=>WorkflowManifest.ValidateBoxFlow(custom,"EXM.Work"),"label punctuation");
            assignment.Label="Review A-2 (primary)";
            WorkflowManifest.ValidateBoxFlow(custom,"EXM.Work");
            assignment.Label="Dispatch to review";
            reviewer.Notification.Enabled=true;
            AssertThrows(()=>WorkflowManifest.ValidateBoxFlow(custom,"EXM.Work"),"notifications must remain disabled");
            reviewer.Notification.Enabled=false;
            assignment.Routes.Remove("Approve");
            AssertThrows(()=>WorkflowManifest.ValidateBoxFlow(custom,"EXM.Work"),"missing task outcome route");
            assignment.Routes.Add("Approve","save");
            var live=WorkflowJsonBuilder.ParseAndValidate(WorkflowJsonBuilder.BuildBoxFlow(custom,loader),custom.Name);
            WorkflowJsonBuilder.CheckBoxFlow(live,custom);
            var plain=WorkflowJsonBuilder.BuildBoxFlow(custom,loader);
            assignment.Due=new TaskDueSettings{Hours=4,Clock="elapsed",Next="save"};
            foreach(var clock in new[]{"elapsed","working"})
            {
                assignment.Due.Clock=clock;
                WorkflowManifest.ValidateBoxFlow(custom,"EXM.Work");
                var timed=WorkflowJsonBuilder.ParseAndValidate(WorkflowJsonBuilder.BuildBoxFlow(custom,loader),custom.Name);
                WorkflowJsonBuilder.CheckBoxFlow(timed,custom);
                if(((JArray)timed["nodes"]).Count!=((JArray)live["nodes"]).Count+1)throw new Exception("Every action needs its own test when a task can expire.");
                AssertThrows(()=>WorkflowJsonBuilder.CheckBoxFlow(live,custom),"missing deadline in the saved workflow");
                assignment.Due.Minutes=5;
                AssertThrows(()=>WorkflowJsonBuilder.CheckBoxFlow(timed,custom),"changed deadline");
                assignment.Due.Minutes=0;
            }
            assignment.Due.Clock="daily";
            AssertThrows(()=>WorkflowManifest.ValidateBoxFlow(custom,"EXM.Work"),"unknown clock");
            assignment.Due.Clock="elapsed";assignment.Due.Hours=0;
            AssertThrows(()=>WorkflowManifest.ValidateBoxFlow(custom,"EXM.Work"),"zero deadline");
            assignment.Due.Minutes=60;
            AssertThrows(()=>WorkflowManifest.ValidateBoxFlow(custom,"EXM.Work"),"minutes overflow");
            assignment.Due.Minutes=1;assignment.Due.Next="unknown";
            AssertThrows(()=>WorkflowManifest.ValidateBoxFlow(custom,"EXM.Work"),"missing deadline destination");
            assignment.Due.Next=null;
            AssertThrows(()=>WorkflowManifest.ValidateBoxFlow(custom,"EXM.Work"),"no deadline destination");
            assignment.Due=new TaskDueSettings{Days=1,Clock="elapsed",Next="save"};
            reviewer.Actions[2]="Expired";assignment.Routes.Remove("Decline");assignment.Routes.Add("Expired","end");
            AssertThrows(()=>WorkflowManifest.ValidateBoxFlow(custom,"EXM.Work"),"reserved outcome name");
            reviewer.Actions[2]="Decline";assignment.Routes.Remove("Expired");assignment.Routes.Add("Decline","end");
            assignment.Due=null;
            if(WorkflowJsonBuilder.BuildBoxFlow(custom,loader)!=plain)throw new Exception("A flow without a deadline changed.");
            flow.Steps[1].Yes="unknown";
            AssertThrows(()=>WorkflowManifest.ValidateBoxFlow(custom,"EXM.Work"),"missing decision destination");
            flow.Steps[1].Yes="assign";
            flow.Start="check";
            AssertThrows(()=>WorkflowManifest.ValidateBoxFlow(custom,"EXM.Work"),"use before definition on initial pass");
            flow.Start="fetch";
            var save=flow.Steps[3];
            save.Inputs["Status"]="MissingStatus";
            save.Inputs["ClaimId"]="MissingClaim";
            try
            {
                WorkflowManifest.ValidateBoxFlow(custom,"EXM.Work");
                throw new Exception("Missing variables passed validation.");
            }
            catch(CliException ex)
            {
                if(!ex.Message.Contains("fetch -> check -> assign -> save") ||
                    !ex.Message.Contains("MissingClaim") || !ex.Message.Contains("MissingStatus"))
                    throw new Exception("Show a route and each missing variable.");
            }
            save.Inputs["Status"]="#Assigned";
            save.Inputs["ClaimId"]="LaunchRef";
            flow.Steps[2].Routes["Approve"]="end";
            AssertThrows(()=>WorkflowJsonBuilder.CheckBoxFlow(live,custom),"task outcome changed");
            flow.Steps[2].Routes["Approve"]="save";
            flow.Steps[1].Test="Ordinary";
            AssertThrows(()=>WorkflowJsonBuilder.CheckBoxFlow(live,custom),"decision value changed");
            Console.WriteLine("SELFTEST custom SmartBox workflow, loop, decisions and task route validation passed.");
            var json=WorkflowJsonBuilder.BuildSmartBoxReview(workflow,loader);
            var root=WorkflowJsonBuilder.ParseAndValidate(json,workflow.Name);
            WorkflowJsonBuilder.CheckSmartBoxGraph(root,workflow);
            var wrong=(JObject)root.DeepClone();
            wrong["nodes"].Single(x=>(string)x["title"]=="EXM.Finance")["children"][0]["configuration"]["sendNotification"]=true;
            AssertThrows(()=>WorkflowJsonBuilder.CheckSmartBoxGraph(wrong,workflow),"no email on native review");
            wrong=(JObject)root.DeepClone();
            var id=(int)wrong["nodes"].Single(x=>(string)x["title"]=="Finance needed")["internalId"];
            wrong["links"].First(x=>(int)x["fromInternalId"]==id)["toInternalId"]=1;
            AssertThrows(()=>WorkflowJsonBuilder.CheckSmartBoxGraph(wrong,workflow),"Finance cannot be bypassed");
            Console.WriteLine("SELFTEST native SmartBox review, item copy loop, three recipients, matrix input and route drift passed.");
        }

        private static void AssertThrows(Action action, string name)
        {
            try { action(); } catch (CliException) { return; }
            throw new CliException("Self-test failed: " + name + " did not reject the invalid contract.");
        }

        private static void AssertRejected(Action operation, string name)
        {
            try { operation(); }
            catch (CliException) { return; }
            throw new CliException("Self-test accepted " + name + ".");
        }
    }
}
