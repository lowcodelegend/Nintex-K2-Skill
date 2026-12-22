using System;
using System.IO;
using System.Linq;
using System.Text.RegularExpressions;
using System.Collections.Generic;
using Newtonsoft.Json;

namespace K2WorkflowCli
{
    internal sealed partial class WorkflowManifest
    {
        [JsonProperty("schemaVersion"),ManifestField(Required=true,Min=1,Max=1)] public int SchemaVersion { get; set; }
        [JsonProperty("dataAccessManifest")] public string DataAccessManifest { get; set; }
        [JsonProperty("name")] public string Name { get; set; }
        [JsonProperty("k2")] public K2Settings K2 { get; set; }
        [JsonProperty("application"),ManifestField(Required=true)] public ApplicationSettings Application { get; set; }
        [JsonProperty("workflow"),ManifestField(Required=true)] public WorkflowSettings Workflow { get; set; }
        [JsonIgnore] public string ManifestDirectory { get; private set; }

        public static WorkflowManifest Load(string path)
        {
            var fullPath = Path.GetFullPath(path);
            if (!File.Exists(fullPath)) throw new CliException("Manifest not found: " + fullPath);
            WorkflowManifest manifest;
            try { manifest = JsonConvert.DeserializeObject<WorkflowManifest>(File.ReadAllText(fullPath)); }
            catch (Exception ex) { throw new CliException("Invalid manifest JSON: " + ex.Message); }
            if (manifest == null) throw new CliException("Manifest is empty.");
            manifest.ManifestDirectory = Path.GetDirectoryName(fullPath);
            manifest.Validate();
            return manifest;
        }

        private void Validate()
        {
            if (SchemaVersion != 1) throw new CliException("schemaVersion must be 1.");
            if (K2 == null) K2 = new K2Settings();
            if (string.IsNullOrWhiteSpace(K2.DesignerHost)) K2.DesignerHost = "smartforms";
            if (string.IsNullOrWhiteSpace(K2.Host)) K2.Host = "localhost";
            if (K2.Port == 0) K2.Port = 5555;
            if (K2.WorkflowPort == 0) K2.WorkflowPort = 5252;
            if (string.IsNullOrWhiteSpace(K2.SecurityLabel)) K2.SecurityLabel = "K2";
            if (K2.Port < 1 || K2.Port > 65535)
                throw new CliException("k2.port must be between 1 and 65535.");
            if (K2.WorkflowPort < 1 || K2.WorkflowPort > 65535)
                throw new CliException("k2.workflowPort must be between 1 and 65535.");
            if (!K2.Integrated)
            {
                Required(K2.UserName, "k2.userName");
                Required(
                    K2.PasswordEnvironmentVariable,
                    "k2.passwordEnvironmentVariable");
            }
            if (!string.Equals(K2.DesignerHost, "smartforms", StringComparison.OrdinalIgnoreCase))
                throw new CliException("k2.designerHost must be 'smartforms' for the installed K2 Five HTML5 Workflow Designer environment.");
            if (Application == null || string.IsNullOrWhiteSpace(Application.RootCategoryPath))
                throw new CliException("application.rootCategoryPath is required.");
            ValidateNoVersion(Application.RootCategoryPath, "application.rootCategoryPath");
            if (Application.RootCategoryPath.Split(new[] { '\\', '/' }, StringSplitOptions.RemoveEmptyEntries)
                .Any(x => string.Equals(x, "Workflow", StringComparison.OrdinalIgnoreCase) || string.Equals(x, "Workflows", StringComparison.OrdinalIgnoreCase)))
                throw new CliException("application.rootCategoryPath must not contain a category named Workflow or Workflows.");
            if (string.IsNullOrWhiteSpace(Application.WorkflowCategoryName))
                Application.WorkflowCategoryName = Application.RootLeafName + " WFs";
            ValidateNoVersion(Application.WorkflowCategoryName, "application.workflowCategoryName");
            if (Application.WorkflowCategoryName.IndexOfAny(new[] { '\\', '/' }) >= 0)
                throw new CliException("application.workflowCategoryName must be a leaf name.");
            if (string.Equals(Application.WorkflowCategoryName, "Workflow", StringComparison.OrdinalIgnoreCase) ||
                string.Equals(Application.WorkflowCategoryName, "Workflows", StringComparison.OrdinalIgnoreCase))
                throw new CliException("application.workflowCategoryName must be solution-specific and end in ' WFs'; do not use Workflow or Workflows.");
            var expectedWorkflowCategory = Application.RootLeafName + " WFs";
            if (!string.Equals(Application.WorkflowCategoryName, expectedWorkflowCategory, StringComparison.Ordinal))
                throw new CliException("application.workflowCategoryName must be '<application root leaf> WFs': " + expectedWorkflowCategory);
            if (Workflow == null || string.IsNullOrWhiteSpace(Workflow.Name)) throw new CliException("workflow.name is required.");
            Workflow.ProcessFolderName = Application.WorkflowCategoryName;
            ValidateNoVersion(Workflow.Name, "workflow.name");
            if (Workflow.Name.IndexOfAny(new[] { '\\', '/' }) >= 0) throw new CliException("workflow.name must be a leaf name.");
            if (string.IsNullOrWhiteSpace(Workflow.Kind)) Workflow.Kind = "start-end";
            if (!string.Equals(Workflow.Kind, "start-end", StringComparison.OrdinalIgnoreCase) &&
                !string.Equals(Workflow.Kind, "request-approval", StringComparison.OrdinalIgnoreCase) &&
                !string.Equals(Workflow.Kind, "call-subworkflow", StringComparison.OrdinalIgnoreCase) &&
                !string.Equals(Workflow.Kind, "case-lifecycle", StringComparison.OrdinalIgnoreCase) &&
                !string.Equals(Workflow.Kind, "stage-router", StringComparison.OrdinalIgnoreCase) &&
                !string.Equals(Workflow.Kind, "dispatch", StringComparison.OrdinalIgnoreCase) &&
                Workflow.Kind!="smartbox-review" && Workflow.Kind!="smartbox-flow" &&
                !string.Equals(Workflow.Kind, "stage-task", StringComparison.OrdinalIgnoreCase) &&
                !string.Equals(Workflow.Kind, "json-file", StringComparison.OrdinalIgnoreCase))
                throw new CliException("workflow.kind must be 'start-end', 'request-approval', 'call-subworkflow', 'case-lifecycle', 'stage-router', 'stage-task', 'dispatch', 'smartbox-review', 'smartbox-flow', or 'json-file'.");
            if (string.Equals(Workflow.Kind, "json-file", StringComparison.OrdinalIgnoreCase) && string.IsNullOrWhiteSpace(Workflow.DefinitionFile))
                throw new CliException("workflow.definitionFile is required when workflow.kind is 'json-file'.");
            if (string.Equals(Workflow.Kind, "request-approval", StringComparison.OrdinalIgnoreCase)) ValidateRequestApproval();
            if(Workflow.ReviewCycle!=null){
                if(!string.Equals(Workflow.Kind,"request-approval",StringComparison.OrdinalIgnoreCase))throw new CliException("reviewCycle requires request-approval.");
                Workflow.ReviewCycle.Validate(Workflow);
            }
            if (string.Equals(Workflow.Kind, "call-subworkflow", StringComparison.OrdinalIgnoreCase)) ValidateCallSubWorkflow();
            if (string.Equals(Workflow.Kind, "case-lifecycle", StringComparison.OrdinalIgnoreCase)) ValidateCaseLifecycle();
            if (string.Equals(Workflow.Kind, "stage-router", StringComparison.OrdinalIgnoreCase)) ValidateStageRouter();
            if (string.Equals(Workflow.Kind, "stage-task", StringComparison.OrdinalIgnoreCase)) ValidateStageTask();
            if(Workflow.Kind=="smartbox-flow")ValidateBoxFlow();
            else if(Workflow.SmartBoxFlow!=null)throw new CliException("smartBoxFlow requires kind smartbox-flow.");
            if(Workflow.Kind=="smartbox-review")ValidateSmartBoxReview();
            else if(Workflow.SmartBoxReview!=null)throw new CliException("smartBoxReview settings require kind smartbox-review.");
            if (string.Equals(Workflow.Kind, "dispatch", StringComparison.OrdinalIgnoreCase)) ValidateDispatch();
            else if(Workflow.Dispatch!=null)throw new CliException("dispatch settings require kind dispatch.");
        }

        private void ValidateCaseLifecycle()
        {
            var value = Workflow.CaseLifecycle;
            if (value == null) throw new CliException("workflow.caseLifecycle is required for case-lifecycle.");
            Required(value.ResolverSmartObject, "workflow.caseLifecycle.resolverSmartObject");
            Required(value.ResolverMethod, "workflow.caseLifecycle.resolverMethod");
            Required(value.StateSmartObject, "workflow.caseLifecycle.stateSmartObject");
            Required(value.StateMethod, "workflow.caseLifecycle.stateMethod");
            if (string.IsNullOrWhiteSpace(value.ResolverCaseIdInput)) value.ResolverCaseIdInput = value.CaseIdInput;
            if (string.IsNullOrWhiteSpace(value.StateCaseIdInput)) value.StateCaseIdInput = value.CaseIdInput;
            Required(value.ResolverCaseIdInput, "workflow.caseLifecycle.resolverCaseIdInput");
            Required(value.StateCaseIdInput, "workflow.caseLifecycle.stateCaseIdInput");
            Required(value.StageInstanceProperty, "workflow.caseLifecycle.stageInstanceProperty");
            Required(value.StageWorkflowProperty, "workflow.caseLifecycle.stageWorkflowProperty");
            Required(value.IsTerminalProperty, "workflow.caseLifecycle.isTerminalProperty");
            if (string.IsNullOrWhiteSpace(value.CaseIdDataField)) value.CaseIdDataField = "CaseId";
            if (string.IsNullOrWhiteSpace(value.ChildStageInstanceInput)) value.ChildStageInstanceInput = "CaseStageInstanceId";
            if (value.StageWorkflows == null || value.StageWorkflows.Count != 8)
                throw new CliException("workflow.caseLifecycle.stageWorkflows must contain the eight exact child workflow full names in lifecycle order.");
            if (value.StageWorkflows.Any(string.IsNullOrWhiteSpace) || value.StageWorkflows.Any(x => x.IndexOf('\\') < 1))
                throw new CliException("Each workflow.caseLifecycle.stageWorkflows entry must be '<category>\\<workflow>'.");
            if (value.StageWorkflows.Distinct(StringComparer.Ordinal).Count() != 8)
                throw new CliException("workflow.caseLifecycle.stageWorkflows entries must be unique.");
            if (value.WorkflowIds == null || value.WorkflowIds.Count != 8 ||
                value.StageWorkflows.Any(x => !value.WorkflowIds.ContainsKey(x)) ||
                value.WorkflowIds.Any(x => x.Value <= 0))
                throw new CliException("workflow.caseLifecycle.workflowIds must map every ordered stage workflow to its positive deployed Designer JSON process ID.");
            if (Workflow.SmartForms != null)
            {
                Required(Workflow.SmartForms.Form, "workflow.smartForms.form");
                if (!Workflow.SmartForms.StartOnly) throw new CliException("case-lifecycle SmartForms integration must set startOnly=true.");
                Required(Workflow.SmartForms.PrimarySmartObject, "workflow.smartForms.primarySmartObject");
                if (string.IsNullOrWhiteSpace(Workflow.SmartForms.StartState)) Workflow.SmartForms.StartState = Workflow.Name + " Start";
                if (string.IsNullOrWhiteSpace(Workflow.SmartForms.StartRuleContains)) Workflow.SmartForms.StartRuleContains = "Save draft and review";
                ValidateNoVersion(Workflow.SmartForms.StartState, "workflow.smartForms.startState");
            }
        }

        private void ValidateCallSubWorkflow()
        {
            if (Workflow.CallSubWorkflow == null) throw new CliException("workflow.callSubWorkflow is required for call-subworkflow.");
            Required(Workflow.CallSubWorkflow.Workflow, "workflow.callSubWorkflow.workflow");
            if (Workflow.CallSubWorkflow.Workflow.IndexOf('\\') < 1)
                throw new CliException("workflow.callSubWorkflow.workflow must be the deployed workflow full name '<category>\\<workflow>'.");
            if (string.IsNullOrWhiteSpace(Workflow.CallSubWorkflow.Account)) Workflow.CallSubWorkflow.Account = "Originator";
            if (string.IsNullOrWhiteSpace(Workflow.CallSubWorkflow.WaitFor)) Workflow.CallSubWorkflow.WaitFor = "all";
            if (string.IsNullOrWhiteSpace(Workflow.CallSubWorkflow.CallType)) Workflow.CallSubWorkflow.CallType = "single";
            Workflow.CallSubWorkflow.CallType = Workflow.CallSubWorkflow.CallType.ToLowerInvariant();
            Workflow.CallSubWorkflow.WaitFor = Workflow.CallSubWorkflow.WaitFor.ToLowerInvariant();
            if (!new[] { "single", "multiple" }.Contains(Workflow.CallSubWorkflow.CallType, StringComparer.OrdinalIgnoreCase))
                throw new CliException("workflow.callSubWorkflow.callType must be single or multiple.");
            if (Workflow.CallSubWorkflow.CallType == "multiple" && string.IsNullOrWhiteSpace(Workflow.CallSubWorkflow.InstanceData) && string.IsNullOrWhiteSpace(Workflow.CallSubWorkflow.InstanceDataField))
                throw new CliException("Multiple IPC requires instanceData (semicolon-delimited values) or instanceDataField; a numeric value is one list item, not an instance count.");
            if (!string.IsNullOrWhiteSpace(Workflow.CallSubWorkflow.InstanceData) && !string.IsNullOrWhiteSpace(Workflow.CallSubWorkflow.InstanceDataField))
                throw new CliException("Choose literal instanceData or instanceDataField, not both.");
            if (!new[] { "none", "all", "first" }.Contains(Workflow.CallSubWorkflow.WaitFor, StringComparer.OrdinalIgnoreCase))
                throw new CliException("workflow.callSubWorkflow.waitFor must be 'none', 'all', or 'first'.");
            var declared = Workflow.DataFields ?? new List<WorkflowDataFieldSettings>();
            if (declared.Any(x => x == null || string.IsNullOrWhiteSpace(x.Name)) || declared.Select(x => x.Name).Distinct(StringComparer.OrdinalIgnoreCase).Count() != declared.Count)
                throw new CliException("workflow.dataFields must have unique nonblank names.");
            if (declared.Any(x => !new[] { "text", "number", "boolean" }.Contains(x.Type ?? "text", StringComparer.OrdinalIgnoreCase)))
                throw new CliException("workflow.dataFields types must be text, number or boolean.");
            foreach (var mapping in (Workflow.CallSubWorkflow.Inputs ?? new Dictionary<string, string>()).Concat(Workflow.CallSubWorkflow.Outputs ?? new Dictionary<string, string>()))
                if (string.IsNullOrWhiteSpace(mapping.Key) || !declared.Any(x => string.Equals(x.Name, mapping.Value, StringComparison.OrdinalIgnoreCase)))
                    throw new CliException("Every Call Sub Workflow input/output must name a child field and a declared parent data field.");
            if (Workflow.CallSubWorkflow.Outputs != null && Workflow.CallSubWorkflow.Outputs.Count > 0 && string.Equals(Workflow.CallSubWorkflow.WaitFor, "none", StringComparison.OrdinalIgnoreCase))
                throw new CliException("Call Sub Workflow outputs require waiting for child completion.");
            if (Workflow.CallSubWorkflow.CallType == "multiple" && Workflow.CallSubWorkflow.WaitFor == "all" && Workflow.CallSubWorkflow.Outputs != null && Workflow.CallSubWorkflow.Outputs.Count > 0)
                throw new CliException("Native Multiple/All hides the scalar return mapper. Use Multiple/First for a scalar child result or persist per-child results separately.");
            if (Workflow.CallSubWorkflow.CallType == "single" && Workflow.CallSubWorkflow.WaitFor == "first")
                throw new CliException("waitFor=first applies only to multiple child calls.");
            foreach (var field in new[] { Workflow.CallSubWorkflow.FolioDataField, Workflow.CallSubWorkflow.InstanceDataField }.Where(x => !string.IsNullOrWhiteSpace(x)))
                if (!declared.Any(x => string.Equals(x.Name, field, StringComparison.OrdinalIgnoreCase))) throw new CliException("IPC data field is not declared: " + field);
        }

        private void ValidateRequestApproval()
        {
            var update = Workflow.RequestStatusUpdate;
            if (update == null) throw new CliException("workflow.requestStatusUpdate is required for request-approval.");
            Required(update.SmartObject, "workflow.requestStatusUpdate.smartObject");
            Required(update.Method, "workflow.requestStatusUpdate.method");
            Required(update.IdentifierProperty, "workflow.requestStatusUpdate.identifierProperty");
            Required(update.StatusProperty, "workflow.requestStatusUpdate.statusProperty");
            Required(update.StatusValue, "workflow.requestStatusUpdate.statusValue");
            if (string.IsNullOrWhiteSpace(update.ApprovedStatusValue)) update.ApprovedStatusValue = "Approved";
            if (string.IsNullOrWhiteSpace(update.RejectedStatusValue)) update.RejectedStatusValue = "Rejected";
            if (string.IsNullOrWhiteSpace(update.IdentifierDataField)) update.IdentifierDataField = update.IdentifierProperty;

            var email = Workflow.Email;
            if (email == null) throw new CliException("workflow.email is required for request-approval.");
            if (!email.Enabled.HasValue || email.Enabled.Value)
            {
                Required(email.Name, "workflow.email.name");
                if (string.IsNullOrWhiteSpace(email.From)) email.From = "$environment:From Address";
                Required(email.Subject, "workflow.email.subject"); Required(email.Body, "workflow.email.body");
                if (email.To == null || email.To.Count == 0) email.To = new List<string> { "$originator" };
                if (email.To.Any(string.IsNullOrWhiteSpace))
                    throw new CliException("workflow.email.to must contain at least one recipient.");
            }

            var task = Workflow.UserTask;
            if (task == null) throw new CliException("workflow.userTask is required for request-approval.");
            Required(task.Name, "workflow.userTask.name"); Required(task.Instructions, "workflow.userTask.instructions");
            if (task.Assignees == null) task.Assignees = new List<string>();
            if (Workflow.ApprovalMatrix == null)
            {
                if (task.Assignees.Count == 0 || task.Assignees.Any(string.IsNullOrWhiteSpace))
                    throw new CliException("workflow.userTask.assignees must explicitly contain at least one K2 user/group identity for direct routing.");
                var unsupportedAssignee = task.Assignees.FirstOrDefault(x => x.StartsWith("$", StringComparison.Ordinal) && !(Workflow.ReviewCycle!=null && ReviewCycleSettings.IsRole(x)) && !string.Equals(x, "$originator", StringComparison.OrdinalIgnoreCase));
                if (unsupportedAssignee != null)
                    throw new CliException("Unsupported workflow.userTask.assignees token '" + unsupportedAssignee + "'. Direct routing supports $originator or explicit K2 identity strings.");
            }
            else if (task.Assignees.Count > 0)
                throw new CliException("workflow.userTask.assignees must be omitted when workflow.approvalMatrix is authoritative.");
            if (task.Actions == null || task.Actions.Count == 0 || task.Actions.Any(string.IsNullOrWhiteSpace))
                throw new CliException("workflow.userTask.actions must contain at least one action.");
            if (task.Actions.Distinct(StringComparer.OrdinalIgnoreCase).Count() != task.Actions.Count)
                throw new CliException("workflow.userTask.actions must be unique.");
            if (string.IsNullOrWhiteSpace(task.RequestIdParameter)) task.RequestIdParameter = update.IdentifierDataField;
            if (task.Notification != null && task.Notification.Enabled)
            {
                if (string.IsNullOrWhiteSpace(task.Notification.From)) task.Notification.From = email.From;
                Required(task.Notification.Subject, "workflow.userTask.notification.subject");
                Required(task.Notification.Body, "workflow.userTask.notification.body");
                if (Workflow.SmartForms == null &&
                    (task.Notification.Subject.IndexOf("{{request.", StringComparison.OrdinalIgnoreCase) >= 0 ||
                     task.Notification.Body.IndexOf("{{request.", StringComparison.OrdinalIgnoreCase) >= 0))
                    throw new CliException("Task notification request-property tokens require workflow.smartForms and its primary item reference.");
            }

            if (Workflow.SmartForms != null)
            {
                Required(Workflow.SmartForms.Form, "workflow.smartForms.form");
                if (string.IsNullOrWhiteSpace(Workflow.SmartForms.StartState)) Workflow.SmartForms.StartState = Workflow.Name + " Start";
                if (string.IsNullOrWhiteSpace(Workflow.SmartForms.TaskState)) Workflow.SmartForms.TaskState = Workflow.Name + " Task";
                if (string.IsNullOrWhiteSpace(Workflow.SmartForms.StartRuleContains)) Workflow.SmartForms.StartRuleContains = "Create Button";
                ValidateNoVersion(Workflow.SmartForms.StartState, "workflow.smartForms.startState");
                ValidateNoVersion(Workflow.SmartForms.TaskState, "workflow.smartForms.taskState");
                if (task.Actions.Count != 2)
                    throw new CliException("SmartForms request-approval requires exactly two actions for decision routing.");
            }
            else
            {
                Required(task.FormUrl, "workflow.userTask.formUrl");
                Uri uri;
                if (!Uri.TryCreate(task.FormUrl, UriKind.Absolute, out uri) || (uri.Scheme != Uri.UriSchemeHttp && uri.Scheme != Uri.UriSchemeHttps))
                    throw new CliException("workflow.userTask.formUrl must be an absolute HTTP(S) URL when workflow.smartForms is omitted.");
            }

            if (Workflow.ApprovalMatrix != null) ValidateApprovalMatrix(Workflow.ApprovalMatrix);
        }

        private void ValidateApprovalMatrix(ApprovalMatrixSettings matrix)
        {
            if (Workflow.SmartForms == null) throw new CliException("workflow.approvalMatrix requires workflow.smartForms so request properties can be mapped into the resolver.");
            if (string.IsNullOrWhiteSpace(matrix.Name)) matrix.Name = Workflow.Name + " Resolve Approval Matrix";
            Required(matrix.SmartObject, "workflow.approvalMatrix.smartObject");
            if (string.IsNullOrWhiteSpace(matrix.Method)) matrix.Method = "List";
            Required(matrix.MatrixCode, "workflow.approvalMatrix.matrixCode");
            if (string.IsNullOrWhiteSpace(matrix.MatrixCodeInput)) matrix.MatrixCodeInput = "MatrixCodeInput";
            Required(matrix.AmountProperty, "workflow.approvalMatrix.amountProperty");
            if (string.IsNullOrWhiteSpace(matrix.AmountInput)) matrix.AmountInput = "AmountInput";
            if (string.IsNullOrWhiteSpace(matrix.CurrentStageInput)) matrix.CurrentStageInput = "CurrentStageInput";
            if (string.IsNullOrWhiteSpace(matrix.HasApproverProperty)) matrix.HasApproverProperty = "HasApprover";
            if (string.IsNullOrWhiteSpace(matrix.StageProperty)) matrix.StageProperty = "StageNumber";
            if (string.IsNullOrWhiteSpace(matrix.ApproverProperty)) matrix.ApproverProperty = "ApproverValue";
            if (string.IsNullOrWhiteSpace(matrix.ApproverTypeProperty)) matrix.ApproverTypeProperty = "ApproverType";
            if (matrix.Dimensions == null) matrix.Dimensions = new List<ApprovalMatrixInputMapping>();
            var inputNames = new HashSet<string>(StringComparer.OrdinalIgnoreCase);
            foreach (var dimension in matrix.Dimensions)
            {
                if (dimension == null) throw new CliException("workflow.approvalMatrix.dimensions entries cannot be null.");
                Required(dimension.RequestProperty, "workflow.approvalMatrix.dimensions.requestProperty");
                Required(dimension.InputProperty, "workflow.approvalMatrix.dimensions.inputProperty");
                if (!inputNames.Add(dimension.InputProperty)) throw new CliException("workflow.approvalMatrix dimension inputProperty values must be unique: " + dimension.InputProperty);
            }
        }

        private static void Required(string value, string field)
        {
            if (string.IsNullOrWhiteSpace(value)) throw new CliException(field + " is required.");
        }

        private static void ValidateNoVersion(string value, string field)
        {
            if (Regex.IsMatch(value, @"(^|[\\/\s_-])v?\d+\.\d+(?:\.\d+)?($|[\\/\s_-])", RegexOptions.IgnoreCase))
                throw new CliException(field + " must not contain a version. K2 versions workflows internally.");
        }
    }

    internal sealed class K2Settings
    {
        [JsonProperty("designerHost")] public string DesignerHost { get; set; }
        [JsonProperty("host")] public string Host { get; set; }
        [JsonProperty("port")] public int Port { get; set; }
        [JsonProperty("workflowPort")] public int WorkflowPort { get; set; }
        [JsonProperty("integrated")] public bool Integrated { get; set; }
        [JsonProperty("securityLabel")] public string SecurityLabel { get; set; }
        [JsonProperty("domain")] public string Domain { get; set; }
        [JsonProperty("userName")] public string UserName { get; set; }
        [JsonProperty("passwordEnvironmentVariable")]
        public string PasswordEnvironmentVariable { get; set; }

        public K2Settings()
        {
            DesignerHost = "smartforms";
            Host = "localhost";
            Port = 5555;
            WorkflowPort = 5252;
            Integrated = true;
            SecurityLabel = "K2";
        }
    }

    internal sealed class ApplicationSettings
    {
        [JsonProperty("rootCategoryPath"),ManifestField(Required=true)] public string RootCategoryPath { get; set; }
        [JsonProperty("workflowCategoryName")] public string WorkflowCategoryName { get; set; }
        [JsonIgnore] public string RootLeafName { get { return RootCategoryPath.Split(new[] { '\\', '/' }, StringSplitOptions.RemoveEmptyEntries).Last(); } }
        [JsonIgnore] public string WorkflowCategoryPath { get { return RootCategoryPath.TrimEnd('\\', '/') + "\\" + WorkflowCategoryName; } }
    }

    internal sealed class WorkflowSettings
    {
        [JsonProperty("name"),ManifestField(Required=true)] public string Name { get; set; }
        [JsonProperty("kind"),ManifestField(Options="start-end|request-approval|call-subworkflow|case-lifecycle|stage-router|dispatch|smartbox-review|smartbox-flow|stage-task|json-file")] public string Kind { get; set; }
        [JsonProperty("definitionFile")] public string DefinitionFile { get; set; }
        [JsonProperty("publish")] public bool Publish { get; set; }
        [JsonProperty("replaceExisting")] public bool ReplaceExisting { get; set; }
        [JsonProperty("comment")] public string Comment { get; set; }
        [JsonProperty("requestStatusUpdate")] public RequestStatusUpdateSettings RequestStatusUpdate { get; set; }
        [JsonProperty("email")] public EmailSettings Email { get; set; }
        [JsonProperty("userTask")] public UserTaskSettings UserTask { get; set; }
        [JsonProperty("approvalMatrix")] public ApprovalMatrixSettings ApprovalMatrix { get; set; }
        [JsonProperty("smartForms")] public SmartFormsSettings SmartForms { get; set; }
        [JsonProperty("callSubWorkflow")] public CallSubWorkflowSettings CallSubWorkflow { get; set; }
        [JsonProperty("caseLifecycle")] public CaseLifecycleSettings CaseLifecycle { get; set; }
        [JsonProperty("dataFields")] public List<WorkflowDataFieldSettings> DataFields { get; set; }
        [JsonProperty("stageRouter")] public StageRouterSettings StageRouter { get; set; }
        [JsonProperty("reviewCycle")] public ReviewCycleSettings ReviewCycle { get; set; }
        [JsonProperty("smartBoxReview")] public SmartBoxReviewSettings SmartBoxReview { get; set; }
        [JsonProperty("smartBoxFlow")] public SmartBoxFlowSettings SmartBoxFlow { get; set; }
        [JsonProperty("dispatch")] public DispatchSettings Dispatch { get; set; }
        [JsonProperty("stageTask")] public StageTaskSettings StageTask { get; set; }
        [JsonIgnore] public string ProcessFolderName { get; set; }
        [JsonIgnore] public string ProcessFullName { get { return ProcessFolderName + "\\" + Name; } }
    }

    internal sealed class WorkflowDataFieldSettings
    {
        [JsonProperty("name")] public string Name { get; set; }
        [JsonProperty("type")] public string Type { get; set; }
        [JsonProperty("hidden")] public bool Hidden { get; set; }
    }

    internal sealed class CaseLifecycleSettings
    {
        [JsonProperty("resolverSmartObject")] public string ResolverSmartObject { get; set; }
        [JsonProperty("resolverMethod")] public string ResolverMethod { get; set; }
        [JsonProperty("stateSmartObject")] public string StateSmartObject { get; set; }
        [JsonProperty("stateMethod")] public string StateMethod { get; set; }
        [JsonProperty("caseIdInput")] public string CaseIdInput { get; set; }
        [JsonProperty("resolverCaseIdInput")] public string ResolverCaseIdInput { get; set; }
        [JsonProperty("stateCaseIdInput")] public string StateCaseIdInput { get; set; }
        [JsonProperty("caseIdDataField")] public string CaseIdDataField { get; set; }
        [JsonProperty("stageInstanceProperty")] public string StageInstanceProperty { get; set; }
        [JsonProperty("stageWorkflowProperty")] public string StageWorkflowProperty { get; set; }
        [JsonProperty("isTerminalProperty")] public string IsTerminalProperty { get; set; }
        [JsonProperty("childStageInstanceInput")] public string ChildStageInstanceInput { get; set; }
        [JsonProperty("stageWorkflows")] public List<string> StageWorkflows { get; set; }
        [JsonProperty("workflowIds")] public Dictionary<string, int> WorkflowIds { get; set; }
    }

    internal sealed class CallSubWorkflowSettings
    {
        [JsonProperty("callType")] public string CallType { get; set; }
        [JsonProperty("instanceData")] public string InstanceData { get; set; }
        [JsonProperty("instanceDataField")] public string InstanceDataField { get; set; }
        [JsonProperty("folio")] public string Folio { get; set; }
        [JsonProperty("folioDataField")] public string FolioDataField { get; set; }
        [JsonProperty("workflow")] public string Workflow { get; set; }
        [JsonProperty("workflowId")] public int? WorkflowId { get; set; }
        [JsonProperty("account")] public string Account { get; set; }
        [JsonProperty("waitFor")] public string WaitFor { get; set; }
        [JsonProperty("workflowDataField")] public string WorkflowDataField { get; set; }
        [JsonProperty("inputs")] public Dictionary<string, string> Inputs { get; set; }
        [JsonProperty("outputs")] public Dictionary<string, string> Outputs { get; set; }
    }

    internal sealed class RequestStatusUpdateSettings
    {
        [JsonProperty("name")] public string Name { get; set; }
        [JsonProperty("smartObject")] public string SmartObject { get; set; }
        [JsonProperty("method")] public string Method { get; set; }
        [JsonProperty("identifierProperty")] public string IdentifierProperty { get; set; }
        [JsonProperty("identifierDataField")] public string IdentifierDataField { get; set; }
        [JsonProperty("statusProperty")] public string StatusProperty { get; set; }
        [JsonProperty("expectedInitialStatus")] public string ExpectedInitialStatus { get; set; }
        [JsonProperty("statusValue")] public string StatusValue { get; set; }
        [JsonProperty("approvedStatusValue")] public string ApprovedStatusValue { get; set; }
        [JsonProperty("rejectedStatusValue")] public string RejectedStatusValue { get; set; }
    }

    internal sealed class EmailSettings
    {
        [JsonProperty("enabled")] public bool? Enabled { get; set; }
        [JsonProperty("name")] public string Name { get; set; }
        [JsonProperty("from")] public string From { get; set; }
        [JsonProperty("to")] public List<string> To { get; set; }
        [JsonProperty("subject")] public string Subject { get; set; }
        [JsonProperty("body")] public string Body { get; set; }
        [JsonProperty("html")] public bool Html { get; set; }
    }

    internal sealed class ReviewCycleSettings
    {
        [JsonProperty("correction")] public UserTaskSettings Correction { get; set; }
        [JsonProperty("finalReview")] public UserTaskSettings FinalReview { get; set; }
        [JsonProperty("correctionState")] public string CorrectionState { get; set; }
        [JsonProperty("finalState")] public string FinalState { get; set; }
        [JsonProperty("correctionStatus")] public string CorrectionStatus { get; set; }
        [JsonProperty("finalStatus")] public string FinalStatus { get; set; }
        public void Validate(WorkflowSettings w)
        {
            var f=w.SmartForms; var u=w.RequestStatusUpdate;
            if(f==null || f.StartOnly || u==null || w.ApprovalMatrix!=null || w.Email==null || w.Email.Enabled!=false)
                throw new CliException("reviewCycle requires a direct SmartForms request-approval with email disabled.");
            var tasks=new[]{w.UserTask,FinalReview,Correction};
            if(tasks.Any(t=>t==null || String.IsNullOrWhiteSpace(t.Name) || String.IsNullOrWhiteSpace(t.Instructions) ||
               t.Actions==null || t.Actions.Count!=2 || t.Actions.Any(String.IsNullOrWhiteSpace) ||
               t.Actions.Distinct(StringComparer.OrdinalIgnoreCase).Count()!=2 || t.Assignees==null || t.Assignees.Count!=1 ||
               (t.Notification!=null && t.Notification.Enabled) || t.Assignees.Any(x=>String.IsNullOrWhiteSpace(x) ||
                 (x!="$originator" && !IsRole(x) && (x.StartsWith("$") || !x.Contains(":"))))))
                throw new CliException("Each reviewCycle task requires one qualified recipient, two distinct actions and no notification.");
            if(Correction.Assignees[0]!="$originator")throw new CliException("Correction must return to $originator.");
            foreach(var group in new[]{new[]{f.StartState,f.TaskState,FinalState,CorrectionState},
                new[]{u.StatusValue,FinalStatus,CorrectionStatus,u.ApprovedStatusValue,u.RejectedStatusValue},tasks.Select(t=>t.Name).ToArray()})
                if(group.Any(String.IsNullOrWhiteSpace)||group.Distinct(StringComparer.OrdinalIgnoreCase).Count()!=group.Length)
                    throw new CliException("reviewCycle requires distinct task names, states and status values.");
        }
        public static bool IsRole(string x)
        {
            return x!=null && System.Text.RegularExpressions.Regex.IsMatch(x,@"^\$role:[A-Z]{3,4}\.[a-zA-Z][a-zA-Z0-9 .-]{0,90}$");
        }
    }

    internal sealed class UserTaskSettings
    {
        [JsonProperty("name"),ManifestField(Required=true,Min=1)] public string Name { get; set; }
        [JsonProperty("assignees"),ManifestField(Help="SmartBox flow takes one $role:CODE.Role or $originator. Other tasks use assignees unless using an approval matrix.")] public List<string> Assignees { get; set; }
        [JsonProperty("instructions"),ManifestField(Required=true,Min=1)] public string Instructions { get; set; }
        [JsonProperty("actions"),ManifestField(Required=true,Min=1)] public List<string> Actions { get; set; }
        [JsonProperty("formUrl"),ManifestField(Help="Absolute task Form URL when no SmartForms binding supplies it.")] public string FormUrl { get; set; }
        [JsonProperty("requestIdParameter"),ManifestField(Help="Use WorkId for a SmartBox flow.")] public string RequestIdParameter { get; set; }
        [JsonProperty("notification"),ManifestField(Help="SmartBox flow tasks require enabled=false.")] public TaskNotificationSettings Notification { get; set; }
    }

    internal sealed class TaskNotificationSettings
    {
        [JsonProperty("enabled")] public bool Enabled { get; set; }
        [JsonProperty("from")] public string From { get; set; }
        [JsonProperty("subject")] public string Subject { get; set; }
        [JsonProperty("body")] public string Body { get; set; }
        [JsonProperty("richText")] public bool RichText { get; set; }
    }

    internal sealed class ApprovalMatrixSettings
    {
        [JsonProperty("name")] public string Name { get; set; }
        [JsonProperty("smartObject"),ManifestField(Required=true)] public string SmartObject { get; set; }
        [JsonProperty("method")] public string Method { get; set; }
        [JsonProperty("matrixCode"),ManifestField(Required=true)] public string MatrixCode { get; set; }
        [JsonProperty("matrixCodeInput")] public string MatrixCodeInput { get; set; }
        [JsonProperty("amountProperty"),ManifestField(Required=true)] public string AmountProperty { get; set; }
        [JsonProperty("amountInput")] public string AmountInput { get; set; }
        [JsonProperty("currentStageInput")] public string CurrentStageInput { get; set; }
        [JsonProperty("hasApproverProperty")] public string HasApproverProperty { get; set; }
        [JsonProperty("stageProperty")] public string StageProperty { get; set; }
        [JsonProperty("approverProperty")] public string ApproverProperty { get; set; }
        [JsonProperty("approverTypeProperty")] public string ApproverTypeProperty { get; set; }
        [JsonProperty("dimensions")] public List<ApprovalMatrixInputMapping> Dimensions { get; set; }
    }

    internal sealed class ApprovalMatrixInputMapping
    {
        [JsonProperty("requestProperty")] public string RequestProperty { get; set; }
        [JsonProperty("inputProperty")] public string InputProperty { get; set; }
    }

    internal sealed class SmartFormsSettings
    {
        [JsonProperty("form")] public string Form { get; set; }
        [JsonProperty("startState")] public string StartState { get; set; }
        [JsonProperty("taskState")] public string TaskState { get; set; }
        [JsonProperty("startRuleContains")] public string StartRuleContains { get; set; }
        [JsonProperty("lockAfterSave")] public bool LockAfterSave { get; set; }
        [JsonProperty("startButtonText")] public string StartButtonText { get; set; }
        [JsonProperty("startSuccessMessageTitle")] public string StartSuccessMessageTitle { get; set; }
        [JsonProperty("startSuccessMessageBody")] public string StartSuccessMessageBody { get; set; }
        [JsonProperty("makeStartStateDefault")] public bool MakeStartStateDefault { get; set; }
        [JsonProperty("workflowStripLocation")] public string WorkflowStripLocation { get; set; }
        [JsonProperty("startOnly")] public bool StartOnly { get; set; }
        [JsonProperty("primarySmartObject")] public string PrimarySmartObject { get; set; }
    }
}
