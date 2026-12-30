using System;
using System.Collections.Generic;
using System.Linq;
using System.Xml.Linq;

namespace K2SmartFormsCli
{
    internal static class SelfTests
    {
        private static void TestServerLoad()
        {
            var v=new ViewDefinition {Name="TST.Roles",Type="list",DefaultListMethod="List"};
            var f=new FormDefinition {Views=new List<string>{v.Name},Tabs=new List<FormTabDefinition>()};
            var app=new ApplicationOptions {Views=new List<ViewDefinition>{v},Forms=new List<FormDefinition>{f}};
            var id=Guid.NewGuid();
            string xml="<View ID='"+id+"'><Events><Event Type='User' SourceType='View'><Name>Init</Name><Handlers><Handler><Actions><Action Type='Execute'><Properties><Property><Name>Method</Name><Value>List</Value></Property></Properties></Action></Actions></Handler></Handlers></Event></Events></View>";
            var server=RuntimeState.ServerLoad(xml,app,v);
            var rule=XDocument.Parse(server).Descendants("Event").Single(e=>e.Element("Name").Value=="ServerPreRender");
            Assert(rule.Descendants("Action").Count()==1 && XDocument.Parse(server).Descendants("Action").Count()==1,"one server list");
            var instance=Guid.NewGuid();
            var form="<Form ID='"+Guid.NewGuid()+"'><Name>TST.Home</Name><States><State><Events/></State></States><Item ID='"+instance+"' ViewID='"+id+"' ViewName='TST.Roles'/></Form>";
            var built=XDocument.Parse(RuntimeState.ServerLoad(form,app,null,g=>server));
            rule.SetAttributeValue("InstanceID",instance);
            built.Descendants("Events").First().Add(rule);
            RuntimeState.VerifyServerCalls(built.ToString(),app);
            built.Descendants("Action").First().Remove();
            AssertThrows(()=>RuntimeState.VerifyServerCalls(built.ToString(),app),"exactly one server call");
            Assert(RuntimeState.ServerLoad(xml.Replace("<Properties>","<Parameter/><Properties>"),app,v).IndexOf("ServerPreRender")<0,"mapped list stays client");
            f.Tabs.Add(new FormTabDefinition{Views=new List<string>{v.Name}});
            Assert(RuntimeState.ServerLoad(xml,app,v)==xml,"preserve deferred tab");
            f.Tabs.Clear();
            app.Initialization="client";
            Assert(RuntimeState.ServerLoad(xml,app,v)==xml,"client compatibility");
        }

        private static void TestAdaptiveWorkspace()
        {
            var spec=new ViewDefinition {Name="TST.Workspace",RoleMenu=new Dictionary<string,string>{
                {"Requester","TST.Mine"},{"Manager","TST.Totals"}}};
            const string root="https://example.invalid/Runtime";
            const string shell="<Views><View ID='sample'><Name>TST.Workspace</Name><Controls/><Events/><Sections><Section Type='Body'><Control><Columns><Column/></Columns><Rows/></Control></Section></Sections></View></Views>";
            var editor=new ViewDefinition {BatchEditor=true};
            var batch=RuntimeState.Batch(shell,editor,false);
            RuntimeState.Batch(batch,editor,true);
            bool failed=false;
            try{RuntimeState.Batch(batch.Replace("TargetID=\"Command\"","TargetID=\"Wrong\""),editor,true);}
            catch(CliException){failed=true;}
            if(!failed)throw new Exception("Batch mapping drift went undetected.");
            var built=RuntimeState.Workspace(shell,spec,root,false);
            RuntimeState.Workspace(built,spec,root,true);
            var doc=XDocument.Parse(built);
            var bindings=doc.Descendants("Parameter").Where(p=>(string)p.Attribute("TargetID")=="IsEnabled").ToArray();
            Assert(bindings.Length==3,"workspace initial, save and refresh access checks");
            bindings[0].SetAttributeValue("SourceID","wrong-role");
            var rejected=false;
            try{RuntimeState.Workspace(doc.ToString(),spec,root,true);}
            catch(CliException){rejected=true;}
            Assert(rejected,"workspace rejects permission drift");
            Console.WriteLine("Adaptive workspace: permission mapping, navigation and drift checks passed.");
        }

        static void TestRoleGate()
        {
            const string root="https://example.invalid/Runtime";
            var form=new FormDefinition{Name="LAB.Approvals",Views=new List<string>{"LAB.Edit","LAB.List"},AllowedRoles=new List<string>{"LAB.Managers","LAB.SiteAuditors"}};
            var landing=new FormDefinition{Name="LAB.Home",AllowedRoles=new List<string>{"*"}};
            var app=new ApplicationOptions{SolutionCode="LAB",Forms=new List<FormDefinition>{form,landing},
                RoleAccess=new RoleAccess{SmartObject="LAB_CurrentRoles",UserProperty="Operator",ShowCurrent=true,HomeForm="LAB.Home"}};
            var source=new RoleSource{Id=Guid.NewGuid().ToString(),Name="LAB_CurrentRoles",Display="Roles",Method="List",RoleType="Text"};
            RuntimeState.CheckRoles(app);
            string a=Guid.NewGuid().ToString(),b=Guid.NewGuid().ToString(),load="<Action Type='Execute' InstanceID='"+a+"'/>";
            var xml="<Root><Form ID='"+Guid.NewGuid()+"'><Name>LAB.Approvals</Name><Controls>"+
                "<Control ID='"+a+"' Type='AreaItem'><Name>one</Name><Properties/></Control><Control ID='"+b+"' Type='AreaItem'><Name>two</Name></Control></Controls>"+
                "<Panels><Panel><Areas><Area><Items><Item ID='"+a+"' ViewID='"+Guid.NewGuid()+"' ViewName='LAB.Edit'/><Item ID='"+b+"' ViewID='"+Guid.NewGuid()+"' ViewName='LAB.List'/></Items></Area></Areas></Panel></Panels>"+
                "<States><State IsBase='True'><Events><Event Type='User' SourceType='Form'><Name>Init</Name><Handlers><Handler><Actions>"+load+"</Actions></Handler></Handlers></Event></Events></State></States></Form></Root>";
            var gated=RuntimeState.RoleGate(xml,form,app,source,root);
            var handlers=XDocument.Parse(gated).Descendants("Handler").ToList();
            Assert(handlers.Count==6 && handlers[5].Value.Contains(root+"/Form/LAB.Home/") && (string)handlers[1].Descendants("Action").Last().Attribute("Type")=="Exit" && handlers[1].Descendants("IsBlank").Any() &&
                handlers[3].Descendants("Action").Count()==1,"The role check runs and stops before any load");
            Assert(gated.Contains("It is for Managers or Site auditors.") && gated.Contains("CurrentUserFQN"),"Refusal text and signed-in user");
            var plain=XDocument.Parse(RuntimeState.VerifyRoleGate(gated,form,app,source,root));
            Assert(plain.Descendants("Action").Count(x=>(string)x.Attribute("Type")!="ApplyStyle")==1,"Other verifiers see the original rules");
            Action<Action<XDocument>,string> tamper=(change,message)=>{
                var d=XDocument.Parse(gated);change(d);AssertThrows(()=>RuntimeState.VerifyRoleGate(d.ToString(SaveOptions.DisableFormatting),form,app,source,root),message);
            };
            tamper(d=>d.Descendants("Action").Single(x=>(string)x.Attribute("Type")=="Exit").Remove(),"changed at step 2");
            tamper(d=>{var f=d.Descendants("Property").First(p=>(string)p.Element("Name")=="Filter").Element("Value");f.Value=f.Value.Replace("LAB.SiteAuditors","LAB.Everyone");},"changed at step 1");
            tamper(d=>d.Descendants("Property").Where(p=>(string)p.Element("Name")=="IsVisible" && p.Ancestors("Control").Any(c=>(string)c.Attribute("ID")==b)).Remove(),"hidden until");
            tamper(d=>{var first=d.Descendants("Handler").First();first.Remove();d.Descendants("Handlers").First().Add(first);},"changed at step");
            tamper(d=>{var v=d.Descendants("SourceValue").Single(x=>x.Value.Contains("/Form/LAB.Home/"));v.Element("Source").Value=root+"/Form/LAB.Other/";},"wrong way back");
            landing.AllowedRoles=new List<string>{"LAB.Managers"};
            AssertThrows(()=>RuntimeState.CheckRoles(app),"homeForm");
            landing.AllowedRoles=new List<string>{"*"};
            form.AllowedRoles=new List<string>{"*"};
            RuntimeState.CheckRoles(app);
            Assert(RuntimeState.RoleGate(xml,form,app,source,root)==xml,"An open page is unchanged");
            AssertThrows(()=>RuntimeState.VerifyRoleGate(gated,form,app,source,root),"undeclared");
            foreach(var bad in new[]{null,new List<string>(),new List<string>{"*","A"},new List<string>{"A","a"},new List<string>{" A"}})
            {
                form.AllowedRoles=bad;
                AssertThrows(()=>RuntimeState.CheckRoles(app),"allowedRoles");
            }
            form.AllowedRoles=new List<string>{"A"};app.RoleAccess=null;
            AssertThrows(()=>RuntimeState.CheckRoles(app),"needs application.roleAccess");
        }

        public static void Run()
        {
            RuntimeState.TestChangedPanelFlags();
            RuntimeState.TestPanelActionValidation();
            RuntimeState.TestPanelSources();
            RuntimeState.TestTypedKeys();
            RuntimeState.TestListClickRules();
            RuntimeState.TestUnlinkedForms();
            RuntimeState.TestDesignWarnings();
            RuntimeState.TestLinkValues();
            RuntimeState.TestPanelFlags();
            RuntimeState.TestTaskLists();
            RuntimeState.TestRequiredSources();
            TestManifestErrors();
            Assert(decimal.Parse("6.25") == 6.25m,
                "CLI numeric parsing uses K2 invariant wire format independently of Windows regional settings");
            TestServerLoad();
            TestRoleGate();
            TestAdaptiveWorkspace();
            TestListSearch();
            TestListExperience();
            TestIdentityNormalization();
            TestCategoryCleanupPaths();
            TestViewOwnedMasterDetailRules();
            TestMasterDetailValidationComposition();
            TestFormRuleReferenceScopes();
            TestReusableViewValidationPatternOwnership();
            TestMissingOptionalControlMappings();
            TestRequiredReadOnlyCreateInputGate();
            TestLookupAndDefaultValueRoundTrip();
            TestNativeSmartBoxReadOnlyIdentity();
            TestNativeAdminCrudRoles();
            TestNativeLabelWrapping();
            TestGovernedLookupValidationComposition();
            TestMasterButtonSuppression();
            TestNativeChartComposition();
            TestMetricCardComposition();
            TestLifecycleComposition();
            TestGuidedJourneyComposition();
            TestGuidedJourneyCompletionComposition();
            TestWorkflowStartActionAlignment();
            TestFormControlAvailability();
            TestFormBooleanControlProperties();
            TestModernWebComponentComposition();
            TestHiddenPropertyComposition();
            TestLabelAboveHiddenCellComposition();
            TestResponsiveGroupedItemView();
            TestEditableListHiddenPropertyComposition();
            TestEditableListFileValidationControl();
            TestMalformedEditableListRejected();
            TestViewIdentityRebase();
            TestViewConsumerBinding();
            TestFlatFormViewOrdering();
            TestTypedFlatFormViewOrdering();
            TestConditionalFormFrameworkSelection();
            TestRedundantFormFrameworkRemoval();
            TestAuthoringThemeAssignment();
            TestFormPreFillRules();
            TestReplacementRecoveryClassifier();
            TestMultiTableWorkflowStateReconciliation();
            Console.WriteLine("SELFTEST SUCCEEDED: identity normalization, bounded bottom-up category cleanup paths, View-owned master-detail event seams, mutually exclusive native If/Else Save branching, post-Create master hydration and Form method-action rejection, master-detail field-validation composition, reusable-View validation-pattern cleanup ownership, orphan optional control mappings, lookup/detail List classification, governed lookup-domain validation, required/read-only gate, live lookup placement, literal Create defaults, responsive two-column label-above sections, colon labels, semantic TextBox inputs, native max-length/validation-pattern contracts, must-be-true checkbox validation groups, required controls, help popups, semantic native action-cell alignment, master-detail buttons, native chart, metric-card, lifecycle, Form-supported guided-journey progress/current-screen navigation and workflow-free completion validation, Form-level control-metadata availability and browser Boolean property triples, modern Web Component full-body placement, capture and editable-list hidden-property composition, editable-list File edit-template validation, label-above hidden-cell preservation, editable-list add-row default, editable-list structural rejection, identity-preserving View repair rebase, flat Form ordering, conditional per-Form framework selection, redundant profile/header/footer removal, constraint-aware test-data Pre-fill, multi-table workflow-state reconciliation");
        }

        private static void TestCategoryCleanupPaths()
        {
            var application = new ApplicationOptions { RootCategoryPath = @"K2 Skills\APP.Application\\" };
            var leafOnly = SmartFormsManager.CleanupCategoryPaths(application, false);
            Assert(leafOnly.SequenceEqual(new[]
            {
                @"K2 Skills\APP.Application\Admin\Forms",
                @"K2 Skills\APP.Application\Admin\Views",
                @"K2 Skills\APP.Application\Admin",
                @"K2 Skills\APP.Application\Forms",
                @"K2 Skills\APP.Application\Views"
            }), "standalone cleanup owns only fixed SmartForms category descendants");
            var complete = SmartFormsManager.CleanupCategoryPaths(application, true);
            Assert(complete.Last() == @"K2 Skills\APP.Application" && complete.Count == 6,
                "builder cleanup deletes the application root last");
        }

        private static void TestNativeLabelWrapping()
        {
            const string xml = "<Definitions xmlns='urn:k2-label-wrap'><View><Controls>" +
                "<Control ID='caption' Type='Label'><Properties><Property><Name>Text</Name><Value>Long source-derived explanation</Value></Property>" +
                "<Property><Name>WrapText</Name><DisplayValue>false</DisplayValue><NameValue>false</NameValue><Value>false</Value></Property></Properties></Control>" +
                "<Control ID='input' Type='TextBox'><Properties/></Control></Controls></View>" +
                "<Form><Controls><Control ID='heading' Type='Label'><Properties/></Control></Controls></Form></Definitions>";
            var transformed = LabelWrappingDefinition.Apply(xml);
            LabelWrappingDefinition.Verify(transformed);
            Assert(transformed == LabelWrappingDefinition.Apply(transformed), "native Label wrapping is idempotent");
            var document = XDocument.Parse(transformed);
            var labels = document.Descendants().Where(x => x.Name.LocalName == "Control" && (string)x.Attribute("Type") == "Label").ToList();
            Assert(labels.Count == 2 && labels.All(x => x.Descendants().Any(p => p.Name.LocalName == "Name" && p.Value == "WrapText")),
                "both View and Form Labels receive native wrapping defaults");
            Assert(!document.Descendants().Single(x => x.Name.LocalName == "Control" && (string)x.Attribute("ID") == "input")
                .Descendants().Any(x => x.Name.LocalName == "Name" && x.Value == "WrapText"),
                "Label wrapping leaves unrelated controls unchanged");
            Assert(document.Descendants().Any(x => x.Name.LocalName == "Value" && x.Value == "Long source-derived explanation"),
                "wrapping retains the source explanation text");
            var wrapping = labels[0].Descendants().Single(x => x.Name.LocalName == "Property" &&
                x.Elements().Any(child => child.Name.LocalName == "Name" && child.Value == "WrapText"));
            wrapping.Elements().Single(x => x.Name.LocalName == "NameValue").Value = "";
            AssertThrows(delegate { LabelWrappingDefinition.Verify(document.ToString()); }, "Boolean property triple");
        }

        private static void TestNativeSmartBoxReadOnlyIdentity()
        {
            var view = NewView("Native identity", "NativeObject", "capture", "RecordId");
            view.ReadOnlyProperties.Add("RecordId");
            const string xml = "<View><Fields><Field ID='key' DataType='AutoGuid'><Name>Record ID</Name><FieldName>RecordId</FieldName></Field></Fields>" +
                "<Controls><Control ID='key-control' Type='DataLabel' FieldID='key'><Name>Record ID Data Label</Name><Properties/></Control></Controls>" +
                "<Layout><Control ID='key-control'/></Layout></View>";
            var sources = new Dictionary<string, LookupRuntimeSource>();
            var transformed = ViewLookupDefinition.Apply(xml, view, sources);
            ViewLookupDefinition.Verify(transformed, view, sources);
            Assert(!XDocument.Parse(transformed).Descendants("Property").Any(x => (string)x.Element("Name") == "IsReadOnly"),
                "native identity DataLabels remain intrinsically read-only without unsupported control properties");
            var missing = XDocument.Parse(xml);
            missing.Descendants("Control").Where(x => x.Attribute("Type") != null).Remove();
            AssertThrows(delegate { ViewLookupDefinition.Verify(missing.ToString(), view, sources); }, "no field");
        }

        private static void TestNativeAdminCrudRoles()
        {
            foreach (var updateMethod in new[] { "Save", "Update" })
            {
                var editor = NewView("APP.Editor", "APP_Lookup", "capture", "Code");
                editor.Area = "admin";
                editor.Options.Add("editable");
                editor.Methods.AddRange(new[] { "Create", "Load", updateMethod, "Delete" });
                var list = NewView("APP.List", "APP_Lookup", "list", "Code");
                list.Area = "admin";
                list.DefaultListMethod = "GetList";
                var form = new FormDefinition { Name = "APP.Admin", Area = "admin" };
                form.Views.AddRange(new[] { editor.Name, list.Name });
                var manifest = new SmartFormsManifest { Name = "Native admin" };
                manifest.Application.RootCategoryPath = @"K2 Skills\APP.Native admin";
                manifest.Application.Theme = "Lithium";
                manifest.Application.Views.AddRange(new[] { editor, list });
                manifest.Application.Forms.Add(form);
                manifest.Application.Lookups.Add(new LookupSourceDefinition
                {
                    Name = "Native lookup", SmartObject = "APP_Lookup", Method = "GetList",
                    ValueProperty = "Code", DisplayProperty = "Code", AdminForm = form.Name
                });
                var path = System.IO.Path.GetTempFileName();
                try
                {
                    var serializer = new System.Web.Script.Serialization.JavaScriptSerializer();
                    System.IO.File.WriteAllText(path, serializer.Serialize(manifest));
                    SmartFormsManifest.Load(path);
                    editor.Methods.Remove(updateMethod);
                    System.IO.File.WriteAllText(path, serializer.Serialize(manifest));
                    AssertThrows(delegate { SmartFormsManifest.Load(path); }, "CRUD capture");
                    editor.Methods.Add(updateMethod);
                    var broken=NewView("APP.Unknown","APP_Other","invalid","Name");
                    manifest.Application.Views.Add(broken);
                    form.CommandFlow=new CommandFlow{SmartBox=true,View="Missing panel"};
                    System.IO.File.WriteAllText(path,serializer.Serialize(manifest));
                    AssertThrows(()=>SmartFormsManifest.Load(path),"application.views[2]");
                    AssertThrows(()=>SmartFormsManifest.Load(path),"application.forms[0]");
                    form.Views.Add(broken.Name);
                    System.IO.File.WriteAllText(path,serializer.Serialize(manifest));
                    try { SmartFormsManifest.Load(path); throw new Exception("Accepted an invalid View."); }
                    catch(CliException e)
                    {
                        Assert(e.Message.Contains("application.views[2]") && !e.Message.Contains("application.forms[0]"),
                            "Only validate independent Forms when a View failed.");
                    }
                }
                finally { System.IO.File.Delete(path); }
            }
        }

        private static void TestReplacementRecoveryClassifier()
        {
            Assert(SmartFormsManager.IsKnownStaleReplacementFailure(
                    new NullReferenceException()),
                "replacement recovery recognizes a direct stale-session null reference");
            Assert(SmartFormsManager.IsKnownStaleReplacementFailure(
                    new InvalidOperationException("wrapped",
                        new NullReferenceException())),
                "replacement recovery recognizes a wrapped stale-session null reference");
            Assert(!SmartFormsManager.IsKnownStaleReplacementFailure(
                    new InvalidOperationException("authorization failed")),
                "replacement recovery does not hide unrelated deployment failures");
        }

        private static void TestReusableViewValidationPatternOwnership()
        {
            var manifest = new SmartFormsManifest();
            var owned = new ViewDefinition { Name = "Owned View" };
            owned.Validations.Add(new FieldValidationDefinition
            {
                Property = "Email",
                Pattern = @"^[^@\s]+@[^@\s]+\.[^@\s]+$"
            });
            var reusable = new ViewDefinition { Name = "Reusable View", ReuseExisting = true };
            reusable.Validations.Add(new FieldValidationDefinition
            {
                Property = "Narrative",
                Pattern = @".+"
            });
            manifest.Application.Views.Add(owned);
            manifest.Application.Views.Add(reusable);

            var manager = new SmartFormsManager(manifest);
            Assert(manager.PatternValidations().Count() == 2,
                "verification includes validation-pattern contracts declared by reusable Views");
            var cleanupContracts = manager.PatternValidations(false).ToList();
            Assert(cleanupContracts.Count == 1 && cleanupContracts[0].Key == owned,
                "cleanup owns validation patterns only for Views that the manifest owns");
        }

        private static void TestConditionalFormFrameworkSelection()
        {
            var application = new ApplicationOptions { StyleProfile = "Application Style" };
            var form = new FormDefinition { Name = "Plain Form" };
            Assert(FormFrameworkUsage.UsesStyleProfile(application, form),
                "an explicitly selected application Style Profile applies by default");
            Assert(!FormFrameworkUsage.UsesCommonHeader(application, form),
                "an environment-selected common header does not leak into an undeclared Form");
            Assert(!FormFrameworkUsage.UsesCommonFooter(application, form, true),
                "an environment-selected common footer does not leak into an undeclared Form");

            form.UseStyleProfile = false;
            form.UseCommonHeader = true;
            form.UseCommonFooter = false;
            Assert(!FormFrameworkUsage.UsesStyleProfile(application, form),
                "a Form can explicitly decline the application Style Profile");
            Assert(FormFrameworkUsage.UsesCommonHeader(application, form),
                "a Form can explicitly opt into the environment common header");
            Assert(!FormFrameworkUsage.UsesCommonFooter(application, form, true),
                "a Form can use the header without the footer");

            application.CommonHeader = new CommonHeaderDefinition { Enabled = true };
            var inherited = new FormDefinition { Name = "Inherited Framework Form" };
            Assert(FormFrameworkUsage.UsesCommonHeader(application, inherited),
                "an explicitly selected application common header applies by default");
            Assert(FormFrameworkUsage.UsesCommonFooter(application, inherited, true),
                "the selected application footer applies by default when available");
            inherited.UseCommonHeader = false;
            Assert(!FormFrameworkUsage.UsesCommonFooter(application, inherited, true),
                "declining the header also declines the footer");
        }

        private static void TestAuthoringThemeAssignment()
        {
            var form = new SourceCode.Forms.Authoring.Form("TypedThemeTest", "Typed Theme Test");
            var control = new SourceCode.Forms.Authoring.Control("TypedThemeTest", "Form");
            form.Controls.Add(control);
            var id = Guid.NewGuid();
            FormThemeDefinition.ConfigureGeneratedForm(form, false, id, "New Style");
            var xml = form.ToXml();
            var profile = FormThemeDefinition.ReadStyleProfile(xml);
            Assert(profile != null && profile.Guid == id && profile.Name == "New Style" &&
                FormThemeDefinition.ReadUseLegacyTheme(xml) == false, "typed authoring sets the theme and Style Profile");
            FormThemeDefinition.ConfigureGeneratedForm(form, true, null, null);
            xml = form.ToXml();
            Assert(FormThemeDefinition.ReadStyleProfile(xml) == null &&
                FormThemeDefinition.ReadUseLegacyTheme(xml) == true, "typed authoring clears the Style Profile and updates legacy mode");
        }

        private static void TestRedundantFormFrameworkRemoval()
        {
            var headerGuid = Guid.Parse("71000000-0000-0000-0000-000000000001");
            var footerGuid = Guid.Parse("71000000-0000-0000-0000-000000000002");
            var styleGuid = Guid.Parse("71000000-0000-0000-0000-000000000003");
            var xml = "<Forms><Form ID='form-id'><Name>Conditional Framework Form</Name>" +
                "<Controls><Control ID='form-control' Type='Form'><Properties><Property><Name>StyleProfile</Name><DisplayValue>Old Style</DisplayValue><NameValue>Old Style</NameValue><Value>" + styleGuid + "</Value></Property></Properties></Control>" +
                "<Control ID='header-area' Type='Area'/><Control ID='header-instance' Type='AreaItem'/>" +
                "<Control ID='body-area' Type='Area'/><Control ID='body-instance' Type='AreaItem'/>" +
                "<Control ID='footer-area' Type='Area'/><Control ID='footer-instance' Type='AreaItem'/></Controls>" +
                "<Panels><Panel ID='panel'><Areas>" +
                "<Area ID='header-area'><Items><Item ID='header-instance' ViewID='" + headerGuid + "' ViewName='Shared Header'/></Items></Area>" +
                "<Area ID='body-area'><Items><Item ID='body-instance' ViewID='72000000-0000-0000-0000-000000000001' ViewName='Business View'/></Items></Area>" +
                "<Area ID='footer-area'><Items><Item ID='footer-instance' ViewID='" + footerGuid + "' ViewName='Shared Footer'/></Items></Area>" +
                "</Areas></Panel></Panels>" +
                "<States><State><Events>" +
                "<Event ID='header-rule' Type='User' SourceType='View' InstanceID='header-instance'><Handlers><Handler><Actions/></Handler></Handlers></Event>" +
                "<Event ID='form-rule' Type='User' SourceType='Form'><Handlers><Handler><Actions>" +
                "<Action ID='header-call' Type='Execute' InstanceID='header-instance'/>" +
                "<Action ID='footer-transfer' Type='Transfer'><Parameters><Parameter TargetInstanceID='footer-instance'/></Parameters></Action>" +
                "<Action ID='business-action' Type='Execute' InstanceID='body-instance'/></Actions></Handler></Handlers></Event>" +
                "</Events></State></States></Form></Forms>";

            bool styleChanged;
            var withoutStyle = FormThemeDefinition.RemoveStyleProfile(xml, out styleChanged);
            Assert(styleChanged && FormThemeDefinition.ReadStyleProfile(withoutStyle) == null,
                "redundant Style Profile property is removed");

            bool frameworkChanged;
            var reconciled = FormLayoutDefinition.RemoveFrameworkViews(withoutStyle,
                new[] { headerGuid, footerGuid }, out frameworkChanged);
            Assert(frameworkChanged, "redundant header/footer are removed");
            var document = XDocument.Parse(reconciled);
            Assert(!document.Descendants("Item").Any(x =>
                string.Equals((string)x.Attribute("ViewID"), headerGuid.ToString(), StringComparison.OrdinalIgnoreCase) ||
                string.Equals((string)x.Attribute("ViewID"), footerGuid.ToString(), StringComparison.OrdinalIgnoreCase)),
                "removed framework Views have no remaining layout instances");
            Assert(!document.Descendants("Control").Any(x =>
                new[] { "header-area", "header-instance", "footer-area", "footer-instance" }
                    .Contains((string)x.Attribute("ID"), StringComparer.OrdinalIgnoreCase)),
                "removed framework Views have no orphan Form controls");
            Assert(!document.Descendants("Event").Any(x => (string)x.Attribute("ID") == "header-rule") &&
                !document.Descendants("Action").Any(x =>
                    (string)x.Attribute("ID") == "header-call" || (string)x.Attribute("ID") == "footer-transfer"),
                "removed framework Views have no orphan lifecycle rules or actions");
            Assert(document.Descendants("Item").Any(x => (string)x.Attribute("ViewName") == "Business View") &&
                document.Descendants("Action").Any(x => (string)x.Attribute("ID") == "business-action"),
                "business layout and actions survive framework cleanup");
            FormLayoutDefinition.VerifyFrameworkViewsAbsent(reconciled, new[] { headerGuid, footerGuid },
                "Conditional Framework Form");

            bool changedAgain;
            var secondPass = FormLayoutDefinition.RemoveFrameworkViews(reconciled,
                new[] { headerGuid, footerGuid }, out changedAgain);
            Assert(!changedAgain && string.Equals(reconciled, secondPass, StringComparison.Ordinal),
                "framework cleanup is idempotent");
        }

        private static void TestModernWebComponentComposition()
        {
            var view = new ViewDefinition { Name = "Northstar Home", Type = "capture" };
            view.WebComponents.Add(new ViewWebComponentDefinition
            {
                Name = "Northstar Command Palette",
                ControlType = "northstar-command-palette",
                ReplaceBody = true,
                Properties = new Dictionary<string, string>
                {
                    { "Suggestions", "[]" },
                    { "Value", "" },
                    { "TagName", "northstar-command-palette" },
                    { "RuntimeScriptFileNames", "northstar-command-runtime.js" },
                    { "DesigntimeScriptFileNames", "northstar-command-designtime.js" }
                },
                DataBinding = new ViewWebComponentDataBindingDefinition
                {
                    Property = "Suggestions",
                    Method = "List",
                    ServerUserScoped = true
                },
                Events = new List<ViewWebComponentEventDefinition>
                {
                    new ViewWebComponentEventDefinition
                    {
                        Name = "Navigate",
                        Action = "navigate",
                        SourceProperty = "Value",
                        Target = "_self"
                    }
                }
            });
            var xml = "<Views><View ID='" + Guid.NewGuid() + "'><Name>Northstar Home</Name><DisplayName>Northstar Home</DisplayName>" +
                "<Controls><Control ID='view-control' Type='View'/><Control ID='table-control' Type='Table'/></Controls>" +
                "<Canvas><Sections><Section ID='toolbar' Type='ToolBar'><Control ID='toolbar-table'/></Section>" +
                "<Section ID='body' Type='Body'><Control ID='table-control'><Rows/></Control></Section></Sections></Canvas>" +
                "<Sources><Source ID='source' SourceID='11111111-1111-1111-1111-111111111111' SourceName='NorthstarSuggestions' SourceDisplayName='Northstar Suggestions' SourceType='Object' ContextType='Primary'><Fields>" +
                "<Field ID='suggestion-code' Type='ObjectProperty' DataType='Text'><Name>NorthstarSuggestions.SuggestionCode</Name><FieldName>SuggestionCode</FieldName><FieldDisplayName>Suggestion code</FieldDisplayName></Field>" +
                "</Fields></Source></Sources><Events/></View></Views>";
            var transformed = ViewWebComponentLayoutDefinition.Apply(xml, view);
            ViewWebComponentLayoutDefinition.Verify(transformed, view);
            view.WebComponents[0].DataBinding.LoadOnVisible=true;
            var deferred=ViewWebComponentLayoutDefinition.Apply(xml,view);
            ViewWebComponentLayoutDefinition.Verify(deferred,view);
            Assert(deferred.Contains("LoadRequested"),"deferred data rule");
            view.WebComponents[0].DataBinding.LoadOnVisible=false;
            var document = XDocument.Parse(transformed);
            Assert(document.Descendants("Section").Count() == 1 &&
                (string)document.Descendants("Section").Single().Attribute("Type") == "Body",
                "Web Component removes generated toolbar placement");
            Assert(document.Descendants("Control").Count(control =>
                (string)control.Attribute("Type") == "northstar-command-palette") == 1,
                "Web Component is represented by its registered custom-element type");
            var custom = document.Descendants("Control").Single(control =>
                (string)control.Attribute("Type") == "northstar-command-palette");
            var customId = (string)custom.Attribute("ID");
            Assert(document.Descendants("Source").Count(source =>
                (string)source.Attribute("ContextType") == "Association" &&
                (string)source.Attribute("ContextID") == customId) == 1,
                "Web Component has one Designer-hydratable SmartObject association");
            var fieldIds = document.Descendants("Field").Where(field => field.Attribute("ID") != null)
                .Select(field => ((string)field.Attribute("ID")).ToLowerInvariant()).ToList();
            Assert(fieldIds.Count == fieldIds.Distinct().Count(),
                "Web Component SmartObject association has unique View Field IDs");
            Assert(document.Descendants("Event").Count(rule =>
                (string)rule.Attribute("SourceType") == "View" &&
                (string)rule.Element("Name") == "Init" &&
                rule.Descendants("Action").Count(action =>
                    (string)action.Attribute("Type") == "Execute" &&
                    ReadActionProperty(action, "ControlID") == customId &&
                    ReadActionProperty(action, "Method") == "List") == 1) == 1,
                "Web Component has one View Init list-data action");
            Assert(document.Descendants("Event").All(rule =>
                (string)rule.Attribute("SourceID") != customId ||
                (string)rule.Element("Name") != "Initializing"),
                "Web Component does not depend on a synthetic Initializing control event");
            Assert(document.Descendants("Event").Count(rule =>
                (string)rule.Attribute("SourceID") == customId &&
                (string)rule.Element("Name") == "Navigate" &&
                rule.Descendants("Action").Any(action => (string)action.Attribute("Type") == "Navigate")) == 1,
                "Web Component event drives one native Navigate action");
        }

        private static void TestListExperience()
        {
            var list=new ViewDefinition {Name="YRD.Items",Type="list",SmartObject="YRD_Items",DefaultListMethod="GetList",
                Properties=new List<string>{"RecordId","Title"},ListSettings=new ListSettings{Paging=false,Filtering=false,MultiSelect=false}};
            var raw=XDocument.Parse("<Views><View><Controls><Control Type='View'><Properties>"+
                "<Property><Name>PageSize</Name><Value>10</Value></Property><Property><Name>FilterDisplay</Name><Value>true</Value></Property>"+
                "<Property><Name>Other</Name><Value>keep</Value></Property></Properties></Control></Controls></View></Views>");
            ListSettings.Apply(raw,list,false);
            ListSettings.Apply(raw,list,true);
            Assert(!raw.ToString().Contains("PageSize") && !raw.ToString().Contains("FilterDisplay") && raw.ToString().Contains("keep"),"compact list");
            list.ListSettings.PageSize=20;
            AssertThrows(()=>ListSettings.Validate(list),"Omit");
            list.ListSettings.Paging=true;
            list.ListSettings.Filtering=true;
            AssertThrows(()=>ListSettings.Apply(raw,list,true),"FilterDisplay");
            ListSettings.Apply(raw,list,false);
            ListSettings.Apply(raw,list,true);
            Assert(raw.ToString().Contains("20"),"explicit page size");
            list.ListSettings.PageSize=0;
            AssertThrows(()=>ListSettings.Validate(list),"pageSize");
            list.ListSettings.PageSize=10;
            list.ListSettings.EditOnDoubleClick=true;
            AssertThrows(()=>ListSettings.Validate(list),"capture-list");
            list.ListSettings.EditOnDoubleClick=false;
            var panel=new ViewInstanceSettings {Collapsed=true};
            var parent=new FormDefinition {Name="YRD.Home",Views=new List<string>{list.Name},
                ViewSettings=new Dictionary<string,ViewInstanceSettings>{{list.Name,panel}}};
            ViewInstanceSettings.Validate(parent);
            Assert(ViewInstanceSettings.Properties(parent,list.Name).Count(p=>p.Value=="true")==2,"collapse on arrival");
            panel.Collapsible=false;
            AssertThrows(()=>ViewInstanceSettings.Validate(parent),"way to expand");
            panel.Collapsed=false;
            parent.UntitledViews.Add(list.Name,"Includes a visible label");
            Assert(ViewInstanceSettings.Properties(parent,list.Name).Count(p=>p.Value=="false")==2,"remove the title bar");
            panel.Collapsible=true;
            AssertThrows(()=>ViewInstanceSettings.Validate(parent),"visible title");
            panel.Collapsible=false;
            parent.Connections=new List<ViewConnection>{new ViewConnection {Source=list.Name,Event="ListClick",
                Actions=new List<ViewCall>{new ViewCall {View=list.Name,Panel="collapse"}}}};
            AssertThrows(()=>FormPreFillRules.CheckConnections(parent,new[]{list}),"expand button");
            parent.Connections=null;
            var detail=new ViewDefinition {Name="YRD.Fields",Type="capture",SmartObject=list.SmartObject,LayoutColumns=4,
                Properties=list.Properties,ReadOnlyProperties=new List<string>{"RecordId"},Methods=new List<string>{"Load","Save"}};
            var child=new FormDefinition {Name="YRD.Editor",Views=new List<string>{detail.Name},PreFill=new FormPreFillDefinition { Enabled=false }};
            parent.SubformEditor=new SubformEditor {Source=list.Name,Target=child.Name,Key="RecordId",Heading="Edit"};
            var app=new ApplicationOptions {Views=new List<ViewDefinition>{list,detail},Forms=new List<FormDefinition>{child,parent}};
            SubformEditor.Validate(app);
            Assert(SmartFormsManager.RemovalOrder(app).First()==parent,"delete referring Form before child");
            detail.ReadOnlyProperties.Clear();
            AssertThrows(()=>SubformEditor.Validate(app),"read-only");
            detail.ReadOnlyProperties.Add("RecordId");
            list.ListSettings.MultiSelect=true;
            AssertThrows(()=>SubformEditor.Validate(app),"single-selection");
            list.ListSettings.MultiSelect=false;
            app.Forms.Reverse();
            AssertThrows(()=>SubformEditor.Validate(app),"before");
            Console.WriteLine("List headers, paging, selection, subform guards and removal order passed.");
        }
        private static void TestListSearch()
        {
            var view = new ViewDefinition { Name = "TV.Shows", SmartObject = "TV_Shows", Type = "list", DefaultListMethod = "SearchShows" };
            view.Properties.Add("Title");
            var properties = new Dictionary<string,string> { { "Query", "Text" } };
            var parameters = new Dictionary<string,string> { { "ShowId", "Number" } };
            Action bind = delegate { ListSearchRules.Bind(view, properties, properties.Keys, parameters, parameters.Keys); };
            AssertThrows(bind, "property Query");
            ListSearchRules.Bind(view, properties, new string[0], parameters, new string[0]);
            Assert(ListSearchRules.Apply("unchanged", view) == "unchanged", "ordinary List keeps auto-load");
            var query = new ListSearchInput { Target = "Query", Label = "Search shows" };
            view.ListSearch = new ListSearchDefinition { ButtonText = "Search", Inputs = new List<ListSearchInput> { query } };
            ListSearchRules.ValidateManifest(view);
            AssertThrows(bind, "parameter ShowId");
            view.ListSearch.Inputs.Add(query);
            AssertThrows(delegate { ListSearchRules.ValidateManifest(view); }, "Duplicate");
            view.ListSearch.Inputs[1] = new ListSearchInput { Target = "ShowId", TargetType = "parameter", Label = "Show ID" };
            ListSearchRules.ValidateManifest(view);
            bind();
            const string native = @"<Views><View ID='v'><Controls/><Canvas><Section Type='ToolBar'><Cell/></Section></Canvas>
                <Sources><Source ContextType='Primary'><Fields><Field ID='title'><Name>Title</Name></Field></Fields></Source></Sources><Events><Event SourceType='View'><Name>Init</Name><Handlers><Handler>
                <Actions><Action Type='Execute'><Properties><Property><Name>ViewID</Name><Value>v</Value></Property>
                <Property><Name>Method</Name><Value>SearchShows</Value></Property></Properties>
                <Results><Result SourceType='ObjectProperty' SourceID='Title' TargetType='ViewField' TargetID='title'/></Results>
                </Action><Action Type='Calculate'/></Actions></Handler></Handlers></Event></Events></View></Views>";
            var xml = ListSearchRules.Apply(native, view);
            ListSearchRules.Verify(xml, view);
            Assert(xml.Contains("Calculate") && xml.Contains("MethodParameter"), "preserved Init and parameter mapping");
            AssertThrows(delegate { ListSearchRules.Verify(xml.Replace("TargetID=\"Query\"", "TargetID=\"Bad\""), view); }, "Invalid search mapping");
            AssertThrows(delegate { ListSearchRules.Verify(xml.Replace("TargetID=\"title\"", "TargetID=\"Bad\""), view); }, "grid result");
            var doc = XDocument.Parse(xml);
            doc.Descendants("Parameter").Remove();
            AssertThrows(delegate { ListSearchRules.Verify(doc.ToString(), view); }, "mapping count");
            doc = XDocument.Parse(xml);
            doc.Descendants("Actions").First().Add(new XElement(doc.Descendants("Action").First(a => (string)a.Attribute("Type") == "Execute")));
            AssertThrows(delegate { ListSearchRules.Verify(doc.ToString(), view); }, "no automatic List");
            // Native JSSP results include the required input even if the grid does not display it.
            view.ListSearch.Inputs.RemoveAt(1);
            ListSearchRules.Bind(view, properties, properties.Keys, new Dictionary<string,string>(), new string[0]);
            var jssp = XDocument.Parse(ListSearchRules.Apply(native, view));
            jssp.Descendants("Sources").Single().ReplaceWith(XElement.Parse(
                @"<Sources><Source ContextType='Primary'><Fields>
                <Field ID='query'><Name>Search text</Name><FieldName>Query</FieldName></Field>
                <Field ID='show'><Name>Show ID</Name><FieldName>ShowId</FieldName></Field>
                <Field ID='title'><Name>Show title</Name><FieldName>Title</FieldName></Field>
                </Fields></Source></Sources>"));
            jssp.Descendants("Results").Single().Add(XElement.Parse(
                @"<Result SourceType='ObjectProperty' SourceID='Query' TargetType='ViewField' TargetID='query'/>"),
                XElement.Parse(@"<Result SourceType='ObjectProperty' SourceID='ShowId' TargetType='ViewField' TargetID='show'/>"));
            view.Properties.Add("ShowId");
            ListSearchRules.Verify(jssp.ToString(), view);
            view.Properties.Add("Query");
            ListSearchRules.Verify(jssp.ToString(), view);
            var echoed = jssp.Descendants("Result").Single(r => (string)r.Attribute("SourceID") == "Query");
            var duplicate = new XElement(echoed);
            echoed.AddAfterSelf(duplicate);
            AssertThrows(delegate { ListSearchRules.Verify(jssp.ToString(), view); }, "property 'Query', found 2");
            duplicate.Remove();
            var wrong = jssp.Descendants("Field").Single(f => (string)f.Attribute("ID") == "show");
            wrong.SetElementValue("Name", "ShowId");
            wrong.SetElementValue("FieldName", "PersonId");
            AssertThrows(delegate { ListSearchRules.Verify(jssp.ToString(), view); }, "maps to field 'PersonId'");
            var nativeList=new ViewDefinition{Name="QRY.Summary", Type="list", DefaultListMethod="List",
                FormDrivenList=true, FormListParameter="ClaimKey"};
            var dual=new Dictionary<string,string>{{"ClaimKey","Number"}};
            ListSearchRules.Bind(nativeList,dual,dual.Keys,dual,dual.Keys);
            AssertThrows(()=>ListSearchRules.Bind(nativeList,dual,new[]{"ClaimKey","Other"},dual,dual.Keys),"Other");
            nativeList.FormDrivenList=false;
            AssertThrows(()=>ListSearchRules.Bind(nativeList,dual,dual.Keys,dual,dual.Keys),"Form-owned");
            wrong.SetElementValue("FieldName", "ShowId");
            jssp.Descendants("Result").Single(r => (string)r.Attribute("SourceID") == "ShowId").Remove();
            AssertThrows(delegate { ListSearchRules.Verify(jssp.ToString(), view); }, "property 'ShowId', found 0");
            view.Properties=new List<string>{"Title"};
            var search=view.ListSearch;
            search.AutoLoad=true;
            search.Presets.Add(new ListSearchPreset { Text="News",Values=new Dictionary<string,string>{{"Query","Daily"}} });
            search.Presets.Add(new ListSearchPreset { Text="All",Values=new Dictionary<string,string>() });
            ListSearchRules.ValidateManifest(view);
            AssertThrows(()=>ListSearchRules.Bind(view,properties,properties.Keys,new Dictionary<string,string>(),new string[0]),"Required List");
            ListSearchRules.Bind(view,properties,new string[0],new Dictionary<string,string>(),new string[0]);
            view.ListSettings=new ListSettings { ToolbarLabel="Search catalogue" };
            var presets=ListSearchRules.Apply(native,view);
            ListSearchRules.Verify(presets,view);
            Assert(presets.Contains("Daily") && presets.Contains("Search catalogue"),"Preset and label");
            AssertThrows(()=>ListSearchRules.Verify(presets.Replace("Daily","Other"),view),"preset");
            search.Presets[1].Values["Unknown"]="x";
            AssertThrows(()=>ListSearchRules.ValidateManifest(view),"Preset");
            search.Presets.RemoveAt(1);
            search.AutoLoad=false;
            query.PresetOnly=true;
            search.ButtonText=null;
            ListSearchRules.ValidateManifest(view);
            ListSearchRules.Bind(view,properties,properties.Keys,new Dictionary<string,string>(),new string[0]);
            var fixedOnly=ListSearchRules.Apply(native,view);
            ListSearchRules.Verify(fixedOnly,view);
            Assert(!fixedOnly.Contains("TextBox") && fixedOnly.Contains("Daily"),"button-only search");
            search.Inputs.Clear();
            search.Presets[0].Values.Clear();
            search.Presets[0].Text="All records";
            AssertThrows(()=>ListSearchRules.ValidateManifest(view),"single reset");
            search.AutoLoad=true;
            ListSearchRules.ValidateManifest(view);
            AssertThrows(()=>ListSearchRules.Bind(view,properties,properties.Keys,new Dictionary<string,string>(),new string[0]),"Required List");
            ListSearchRules.Bind(view,properties,new string[0],new Dictionary<string,string>(),new string[0]);
            var resetOnly=ListSearchRules.Apply(native,view);
            ListSearchRules.Verify(resetOnly,view);
            Assert(!resetOnly.Contains("TextBox") && resetOnly.Contains("All records"),"reset after chart selection");
            search.Presets[0].Values["Unknown"]="x";
            AssertThrows(()=>ListSearchRules.ValidateManifest(view),"Preset");
            Console.WriteLine("JSSP grid results: system names, display labels, echoed inputs and invalid targets passed.");
            Console.WriteLine("List search: required properties, method parameters, manual execution and grid mappings passed.");
        }
        private static void TestIdentityNormalization()
        {
            Assert(ResolvedMasterDetailRules.NormalizeConditionDataType("AutoNumber") == "Number", "AutoNumber normalization");
            Assert(ResolvedMasterDetailRules.NormalizeConditionDataType("Autonumber") == "Number", "Autonumber normalization");
            Assert(ResolvedMasterDetailRules.NormalizeConditionDataType("AutoGuid") == "Guid", "AutoGuid normalization");
        }

        private static void TestViewOwnedMasterDetailRules()
        {
            var masterGuid = Guid.Parse("10000000-0000-0000-0000-000000000010");
            var detailGuid = Guid.Parse("20000000-0000-0000-0000-000000000010");
            var createDefinition = "30000000-0000-0000-0000-000000000010";
            var updateDefinition = "30000000-0000-0000-0000-000000000020";
            var detailCreateDefinition = "40000000-0000-0000-0000-000000000010";
            var detailUpdateDefinition = "40000000-0000-0000-0000-000000000020";
            var detailDeleteDefinition = "40000000-0000-0000-0000-000000000030";
            var contract = new MasterDetailFormDefinition
            {
                MasterView = "Claim",
                MasterKeyProperty = "ClaimId",
                MasterCreateMethod = "Create",
                MasterUpdateMethod = "Update",
                MasterReadMethod = "Read"
            };
            var childDefinition = new MasterDetailChildDefinition
            {
                View = "Claim Lines",
                ForeignKeyProperty = "ClaimId",
                CreateMethod = "Create",
                UpdateMethod = "Update",
                DeleteMethod = "Delete",
                ListMethod = "List"
            };
            contract.Details.Add(childDefinition);
            var formDefinition = new FormDefinition { Name = "Claim Form", MasterDetail = contract };
            var resolved = new ResolvedMasterDetailRules
            {
                Definition = contract,
                MasterViewGuid = masterGuid,
                MasterViewName = "Claim",
                MasterKey = new ResolvedViewField { Id = "claim-key", Name = "ClaimId", DisplayName = "Claim ID", DataType = "Number" },
                MasterCreateAction = TestViewAction(createDefinition, masterGuid, "Claim", "Create", null, true),
                MasterUpdateAction = TestViewAction(updateDefinition, masterGuid, "Claim", "Update", null, false),
                MasterCreateEvent = new ResolvedViewEvent { DefinitionId = createDefinition, DisplayName = "K2Skills.MasterDetail.Create.ClaimId" },
                MasterUpdateEvent = new ResolvedViewEvent { DefinitionId = updateDefinition, DisplayName = "K2Skills.MasterDetail.Update.ClaimId" },
                RequiredControls = new List<ResolvedRequiredControl>
                {
                    new ResolvedRequiredControl { Property = "Title", ControlId = "title-control", ControlName = "Title Text Box", ControlDisplayName = "Title", IsRequired = true },
                    new ResolvedRequiredControl { Property = "Accepted", ControlId = "accepted-control", ControlName = "Accepted Check Box", ControlDisplayName = "Accepted", IsRequired = true, MustBeTrue = true },
                    new ResolvedRequiredControl { Property = "Amount", ControlId = "amount-control", ControlName = "Amount Text Box", ControlDisplayName = "Amount", Minimum = 0 }
                },
                Details = new List<ResolvedMasterDetailChild>
                {
                    new ResolvedMasterDetailChild
                    {
                        Definition = childDefinition,
                        ViewGuid = detailGuid,
                        ViewName = "Claim Lines",
                        ViewDisplayName = "Claim Lines",
                        CreateAction = TestViewAction(detailCreateDefinition, detailGuid, "Claim Lines", "Create", "Added", false),
                        UpdateAction = TestViewAction(detailUpdateDefinition, detailGuid, "Claim Lines", "Update", "Changed", false),
                        DeleteAction = TestViewAction(detailDeleteDefinition, detailGuid, "Claim Lines", "Delete", "Removed", false),
                        SaveEvent = new ResolvedViewEvent { DefinitionId = detailCreateDefinition, DisplayName = "Save ToolBar Button" },
                        LoadEvent = new ResolvedViewEvent { DefinitionId = "40000000-0000-0000-0000-000000000040", DisplayName = "K2Skills.MasterDetail.Load.ClaimId" },
                        KeyParameterName = "ClaimId"
                    }
                }
            };
            var xml = "<Form ID='form-id'><Name>Claim Form</Name><Controls/>" +
                "<Areas><Area><Items><Item ID='master-instance' ViewID='" + masterGuid + "' ViewName='Claim'/></Items></Area>" +
                "<Area><Items><Item ID='detail-instance' ViewID='" + detailGuid + "' ViewName='Claim Lines'/></Items></Area></Areas>" +
                "<States><State><Events><Event><Handlers><Handler><Actions>" +
                "<Action ID='read-id' DefinitionID='50000000-0000-0000-0000-000000000010' Type='Execute' ExecutionType='Synchronous' InstanceID='master-instance'>" +
                "<Properties><Property><Name>Method</Name><Value>Read</Value></Property></Properties></Action>" +
                "</Actions></Handler></Handlers></Event></Events></State></States></Form>";
            var transformed = MasterDetailRules.Apply(xml, formDefinition, resolved);
            MasterDetailRules.Verify(transformed, formDefinition, resolved);
            var document = XDocument.Parse(transformed);
            var withPanels=transformed.Replace("<Areas>","<Panels><Panel><Areas>").Replace("</Areas>","</Areas></Panel></Panels>");
            var stateful=RuntimeState.Form(withPanels,formDefinition,resolved,true);
            RuntimeState.Verify(stateful,"Form",true);
            MasterDetailRules.Verify(stateful,formDefinition,resolved);
            Assert(stateful.Contains("SourceName=\"dlbMasterId\""),"saved Form label distributes parent key");
            AssertThrows(delegate {RuntimeState.Verify(stateful.Replace("showDebugTables","broken"),"Form",true);},"diagnostic defaults");
            var group = document.Descendants("ValidationGroup").Single();
            Assert(group.Descendants("Item").Where(x => (string)x.Attribute("SourceType") == "Control")
                .All(x => (string)x.Attribute("SourceInstanceID") == "master-instance"),
                "Form Boolean, numeric and optional-blank validation expression sources carry the master View instance");
            FormRuleReferenceDefinition.Verify(transformed, formDefinition.Name);
            var unscopedValidation = XDocument.Parse(transformed);
            unscopedValidation.Descendants("ValidationGroup").Single().Descendants("Item")
                .First(x => (string)x.Attribute("SourceType") == "Control").Attribute("SourceInstanceID").Remove();
            AssertThrows(delegate { FormRuleReferenceDefinition.Verify(unscopedValidation.ToString(), formDefinition.Name); },
                "explicit valid SourceInstanceID");
            Assert((string)group.Element("Name") == "ValidationGroupForEvent", "native validation-group name");
            var saveEvent = document.Descendants("Event").Single(x => (string)x.Attribute("SourceName") == "btnSave");
            var saveButtonId = (string)saveEvent.Attribute("SourceID");
            Assert(ReadButtonCellAlignment(document, saveButtonId) == FormActionAlignment.Right,
                "master-detail Save uses native right-aligned Table-cell styling");
            Assert(document.Descendants("Event").Count(x =>
                (string)x.Attribute("Type") == "System" &&
                (string)x.Attribute("SourceType") == "Control" &&
                (string)x.Attribute("SourceID") == saveButtonId &&
                (string)x.Element("Name") == "OnClick") == 1,
                "Form Save button has the canonical K2 system OnClick declaration");
            Assert(saveEvent.Descendants("Condition").All(x =>
                ReadActionProperty(x, "Name") == "AdvancedCondition" &&
                ReadActionProperty(x, "Location") == "Form" &&
                x.Attribute("InstanceID") == null),
                "Form Save branches use canonical local AdvancedCondition shapes");
            Assert(!saveEvent.Descendants("Action").Any(x => !string.IsNullOrWhiteSpace(ReadMethod(x))),
                "Form Save rule contains no embedded View method actions");
            Assert(saveEvent.Descendants("Action").Count(x => ReadActionProperty(x, "EventID") == createDefinition) == 1,
                "master Create is a View-event call");
            var saveHandlers = saveEvent.Element("Handlers").Elements("Handler").ToList();
            Assert(saveHandlers.Count == 2 &&
                ReadActionProperty(saveHandlers[0], "HandlerName") == "IfLogicalHandler" &&
                (string)saveHandlers[1].Attribute("Type") == "Else" &&
                ReadActionProperty(saveHandlers[1], "HandlerName") == "ElseLogicalHandler" &&
                saveHandlers[1].Element("Conditions") == null,
                "blank-key Create and nonblank-key Update are one native mutually exclusive If/Else pair");
            Assert(saveHandlers[0].Descendants("Action").Count(x =>
                    ReadActionProperty(x, "EventID") == createDefinition) == 1 &&
                !saveHandlers[0].Descendants("Action").Any(x =>
                    ReadActionProperty(x, "EventID") == updateDefinition),
                "blank-key Save invokes Create exactly once and Update zero times");
            Assert(saveHandlers[1].Descendants("Action").Count(x =>
                    ReadActionProperty(x, "EventID") == updateDefinition) == 1 &&
                !saveHandlers[1].Descendants("Action").Any(x =>
                    ReadActionProperty(x, "EventID") == createDefinition),
                "nonblank-key Save invokes Update exactly once and Create zero times");
            Assert(saveHandlers[0].Descendants("Action").Last().Attribute("Type").Value == "ShowMessage" &&
                (string)saveHandlers[1].Descendants("Action").Last().Attribute("Type") == "ShowMessage",
                "dismissing either terminal success popup cannot enter the other branch");
            foreach (var seamCall in saveEvent.Descendants("Action").Where(x =>
                ReadActionProperty(x, "EventID") == createDefinition ||
                ReadActionProperty(x, "EventID") == updateDefinition))
            {
                var previous = seamCall.ElementsBeforeSelf("Action").LastOrDefault();
                Assert(previous != null && (string)previous.Attribute("Type") == "Validate" &&
                    ReadActionProperty(previous, "GroupID") == (string)group.Attribute("ID"),
                    "Form validation runs immediately before each master persistence seam");
            }
            Assert(group.Descendants("ValidationGroupControl").Any(x =>
                (string)x.Attribute("ControlID") == "accepted-control" &&
                x.Element("Conditions") != null &&
                x.Descendants("Equals").Any(e => e.Elements("Item").All(i =>
                    (string)i.Attribute("DataType") == "Boolean"))),
                "Form validation retains must-be-true condition");
            Assert(group.Descendants("ValidationGroupControl").Any(x =>
                (string)x.Attribute("ControlID") == "amount-control" &&
                x.Element("Conditions") != null &&
                x.Descendants("GreaterThanEquals").Any() &&
                x.Descendants("Item").Where(i => (string)i.Attribute("SourceID") == "amount-control")
                    .All(i => (string)i.Attribute("DataType") == "Number")),
                "Form validation retains inclusive numeric minimum condition");
            Assert(saveEvent.Descendants("Action").Count(x => ReadActionProperty(x, "EventID") == detailCreateDefinition) == 2,
                "detail Save View event is called once in each branch");
            Assert(saveEvent.Descendants("Parameter").Count(x => (string)x.Attribute("TargetType") == "ViewParameter" &&
                (string)x.Attribute("TargetInstanceID") == "detail-instance" &&
                (string)x.Attribute("TargetID") == "ClaimId") == 2, "master key is transferred to the detail View parameter");

            var missingSystemEvent = XDocument.Parse(transformed);
            missingSystemEvent.Descendants("Event").Single(x =>
                (string)x.Attribute("Type") == "System" &&
                (string)x.Attribute("SourceID") == saveButtonId &&
                (string)x.Element("Name") == "OnClick").Remove();
            AssertThrows(delegate { MasterDetailRules.Verify(missingSystemEvent.ToString(), formDefinition, resolved); },
                "must contain exactly one K2 system OnClick declaration");

            var malformedSystemEvent = XDocument.Parse(transformed);
            malformedSystemEvent.Descendants("Event").Single(x =>
                (string)x.Attribute("Type") == "System" &&
                (string)x.Attribute("SourceID") == saveButtonId &&
                (string)x.Element("Name") == "OnClick")
                .Descendants("Action").Single().SetAttributeValue("Type", "Transfer");
            AssertThrows(delegate { MasterDetailRules.Verify(malformedSystemEvent.ToString(), formDefinition, resolved); },
                "has a malformed K2 system OnClick declaration");

            var unsupportedCondition = XDocument.Parse(transformed);
            var unsupportedName = unsupportedCondition.Descendants("Event").Single(x =>
                (string)x.Attribute("SourceName") == "btnSave").Descendants("Condition").First()
                .Descendants("Property").Single(x => (string)x.Element("Name") == "Name");
            unsupportedName.Element("Value").Value = "SimpleBlankViewFieldCondition";
            AssertThrows(delegate { MasterDetailRules.Verify(unsupportedCondition.ToString(), formDefinition, resolved); },
                "not a canonical mutually exclusive native If/Else pair");

            var siblingConditions = XDocument.Parse(transformed);
            var siblingSave = siblingConditions.Descendants("Event").Single(x =>
                (string)x.Attribute("SourceName") == "btnSave");
            var siblingHandlers = siblingSave.Element("Handlers").Elements("Handler").ToList();
            siblingHandlers[1].Attribute("Type").Remove();
            siblingHandlers[1].Descendants("Property").First(x =>
                (string)x.Element("Name") == "HandlerName").Element("Value").Value = "IfLogicalHandler";
            var notBlank = new XElement(siblingHandlers[0].Element("Conditions"));
            notBlank.Descendants("IsBlank").Single().Name = "IsNotBlank";
            siblingHandlers[1].AddFirst(notBlank);
            AssertThrows(delegate { MasterDetailRules.Verify(siblingConditions.ToString(), formDefinition, resolved); },
                "not a canonical mutually exclusive native If/Else pair");

            var corrupt = saveEvent.Descendants("Action").First(x => ReadActionProperty(x, "EventID") == detailCreateDefinition);
            corrupt.Element("Properties").Add(XElement.Parse("<Property><Name>Method</Name><Value>Create</Value></Property>"));
            AssertThrows(delegate { MasterDetailRules.Verify(document.ToString(), formDefinition, resolved); },
                "embeds a View method action");

            var detailView = "<View ID='" + detailGuid + "'><Name>Claim Lines</Name>" +
                "<Fields><Field ID='claim-field' DataType='Number'><Name>ClaimId</Name><FieldName>ClaimId</FieldName></Field></Fields><Events>" +
                "<Event ID='save-event' DefinitionID='41000000-0000-0000-0000-000000000010'><Handlers><Handler><Actions>" +
                TestViewAction(detailCreateDefinition, detailGuid, "Claim Lines", "Create", "Added", false) +
                TestViewAction(detailUpdateDefinition, detailGuid, "Claim Lines", "Update", "Changed", false) +
                TestViewAction(detailDeleteDefinition, detailGuid, "Claim Lines", "Delete", "Removed", false) +
                "</Actions></Handler></Handlers></Event><Event ID='list-event' DefinitionID='41000000-0000-0000-0000-000000000020'><Handlers><Handler><Actions>" +
                TestViewAction("42000000-0000-0000-0000-000000000010", detailGuid, "Claim Lines", "List", null, false) +
                "</Actions></Handler></Handlers></Event></Events></View>";
            var configured = MasterDetailRules.ConfigureViewRuleSeams(detailView, "Claim Lines",
                new MasterDetailFormDefinition[0], new[] { childDefinition }, new MasterDetailReviewDefinition[0]);
            MasterDetailRules.VerifyDetailViewLoads(configured, "Claim Lines", new[] { childDefinition });
            var configuredDocument = XDocument.Parse(configured);
            Assert(configuredDocument.Descendants("Parameter").Any(x => (string)x.Attribute("DataType") == "Number" &&
                (string)x.Element("Name") == "ClaimId"), "detail key View parameter emitted");
            Assert(configuredDocument.Descendants("Action").Count(x => ReadMethod(x) == "List") == 1,
                "only the View-owned filtered List action remains");

            var masterView = "<View ID='" + masterGuid + "'><Name>Claim</Name>" +
                "<Fields><Field ID='claim-key' DataType='Number'><Name>ClaimId</Name><FieldName>ClaimId</FieldName></Field>" +
                "<Field ID='language-field' DataType='Text'><Name>PreferredLanguageCode</Name><FieldName>PreferredLanguageCode</FieldName></Field>" +
                "<Field ID='nda-field' DataType='Text'><Name>NDAContentVersion</Name><FieldName>NDAContentVersion</FieldName></Field>" +
                "<Field ID='channel-field' DataType='Text'><Name>SubmissionChannelCode</Name><FieldName>SubmissionChannelCode</FieldName></Field></Fields>" +
                "<Controls><Control ID='claim-control' FieldID='claim-key' Type='TextBox'/>" +
                "<Control ID='language-control' FieldID='language-field' Type='TextBox'/>" +
                "<Control ID='nda-control' FieldID='nda-field' Type='TextBox'/>" +
                "<Control ID='channel-control' FieldID='channel-field' Type='TextBox'/></Controls><Events>" +
                "<Event ID='create-event' DefinitionID='43000000-0000-0000-0000-000000000010' SourceType='Control'><Handlers><Handler><Actions>" +
                TestViewAction(createDefinition, masterGuid, "Claim", "Create", null, true) +
                "</Actions></Handler></Handlers></Event>" +
                "<Event ID='update-event' DefinitionID='43000000-0000-0000-0000-000000000020' SourceType='Control'><Handlers><Handler><Actions>" +
                TestViewAction(updateDefinition, masterGuid, "Claim", "Update", null, false) +
                "</Actions></Handler></Handlers></Event>" +
                "<Event ID='read-event' DefinitionID='43000000-0000-0000-0000-000000000030' SourceType='Control'><Handlers><Handler><Actions>" +
                TestViewAction("30000000-0000-0000-0000-000000000030", masterGuid, "Claim", "Read", null, false) +
                "</Actions></Handler></Handlers></Event></Events></View>";
            var masterViewDocument = XDocument.Parse(masterView);
            var defaults = new[]
            {
                new[] { "PreferredLanguageCode", "language-field", "language-control", "en" },
                new[] { "NDAContentVersion", "nda-field", "nda-control", "FTA-WB-2022-04" },
                new[] { "SubmissionChannelCode", "channel-field", "channel-control", "PUBLIC_WEB" }
            };
            var sourceCreate = masterViewDocument.Descendants("Action").Single(x => ReadMethod(x) == "Create");
            var sourceUpdate = masterViewDocument.Descendants("Action").Single(x => ReadMethod(x) == "Update");
            var sourceRead = masterViewDocument.Descendants("Action").Single(x => ReadMethod(x) == "Read");
            foreach (var value in defaults)
            {
                sourceCreate.Element("Parameters").Add(new XElement("Parameter",
                    new XAttribute("SourceID", "Sources"), new XAttribute("SourceType", "Value"),
                    new XAttribute("TargetID", value[0]), new XAttribute("TargetType", "ObjectProperty"),
                    new XElement("SourceValue", value[3])));
                sourceUpdate.Element("Parameters").Add(new XElement("Parameter",
                    new XAttribute("SourceID", value[1]), new XAttribute("SourceType", "ViewField"),
                    new XAttribute("TargetID", value[0]), new XAttribute("TargetType", "ObjectProperty")));
                var results = sourceRead.Element("Results");
                if (results == null) { results = new XElement("Results"); sourceRead.Add(results); }
                results.Add(new XElement("Result",
                    new XAttribute("SourceID", value[0]), new XAttribute("SourceType", "ObjectProperty"),
                    new XAttribute("TargetID", value[2]), new XAttribute("TargetType", "Control")));
            }
            var configuredMaster = MasterDetailRules.ConfigureViewRuleSeams(
                masterViewDocument.ToString(SaveOptions.DisableFormatting), "Claim",
                new[] { contract }, new MasterDetailChildDefinition[0], new MasterDetailReviewDefinition[0]);
            MasterDetailRules.VerifyMasterViewRules(configuredMaster, "Claim", new[] { contract });
            var configuredMasterDocument = XDocument.Parse(configuredMaster);
            var masterRuleNames = configuredMasterDocument.Descendants("Event")
                .Where(x => (string)x.Attribute("SourceType") == "Rule")
                .Select(x => ReadActionProperty(x, "RuleName")).ToList();
            Assert(masterRuleNames.Contains("K2Skills.MasterDetail.Create.ClaimId"),
                "master Create custom rule emitted");
            Assert(masterRuleNames.Contains("K2Skills.MasterDetail.Update.ClaimId"),
                "master Update custom rule emitted");
            Assert(configuredMasterDocument.Descendants("Event")
                .Where(x => (string)x.Attribute("SourceType") == "Rule")
                .SelectMany(x => x.Descendants("Action"))
                .All(x => string.IsNullOrWhiteSpace((string)x.Attribute("IsReference")) &&
                    string.IsNullOrWhiteSpace((string)x.Attribute("IsInherited"))),
                "master persistence wrappers contain no inheritance metadata");
            Assert(configuredMasterDocument.Descendants("Event")
                .Where(x => (string)x.Attribute("SourceType") == "Rule")
                .SelectMany(x => x.Elements("Handlers").Elements("Handler"))
                .All(x => ReadActionProperty(x, "Location") == "view"),
                "custom View rule handlers use the canonical view context");
            var createSeam = configuredMasterDocument.Descendants("Event").Single(x =>
                ReadActionProperty(x, "RuleName") == "K2Skills.MasterDetail.Create.ClaimId");
            Assert(createSeam.Descendants("Action").Select(ReadMethod)
                .SequenceEqual(new[] { "Create", "Read" }),
                "master Create seam synchronously re-reads the persisted master");
            foreach (var value in defaults)
                Assert(createSeam.Descendants("Action").Single(x => ReadMethod(x) == "Read")
                    .Descendants("Result").Any(x =>
                        (string)x.Attribute("SourceID") == value[0] &&
                        (string)x.Attribute("TargetID") == value[2]),
                    "post-Create Read hydrates " + value[0] + " for a later intentional Update");
            var missingHydration = XDocument.Parse(configuredMaster);
            missingHydration.Descendants("Event").Single(x =>
                ReadActionProperty(x, "RuleName") == "K2Skills.MasterDetail.Create.ClaimId")
                .Descendants("Action").Single(x => ReadMethod(x) == "Read")
                .Descendants("Result").Single(x =>
                    (string)x.Attribute("SourceID") == "PreferredLanguageCode").Remove();
            AssertThrows(delegate
            {
                MasterDetailRules.VerifyMasterViewRules(missingHydration.ToString(), "Claim", new[] { contract });
            }, "does not hydrate Update View field 'PreferredLanguageCode'");
            var invalidMaster = XDocument.Parse(configuredMaster);
            invalidMaster.Descendants("Event").First(x =>
                ReadActionProperty(x, "RuleName") == "K2Skills.MasterDetail.Create.ClaimId")
                .SetAttributeValue("SourceType", "Control");
            AssertThrows(delegate
            {
                MasterDetailRules.VerifyMasterViewRules(invalidMaster.ToString(), "Claim", new[] { contract });
            }, "must contain exactly one View-owned persistence rule");
            invalidMaster = XDocument.Parse(configuredMaster);
            var invalidHandler = invalidMaster.Descendants("Event").First(x =>
                ReadActionProperty(x, "RuleName") == "K2Skills.MasterDetail.Create.ClaimId")
                .Descendants("Handler").First();
            invalidHandler.Descendants("Property").First(x =>
                (string)x.Element("Name") == "Location").Element("Value").Value = "Claim";
            AssertThrows(delegate
            {
                MasterDetailRules.VerifyMasterViewRules(invalidMaster.ToString(), "Claim", new[] { contract });
            }, "canonical Handler Location 'view'");
        }

        private static void TestFormRuleReferenceScopes()
        {
            const string xml = "<Form xmlns='urn:scope-regression' ID='form'><Name>Scoped Form</Name>" +
                "<Controls><Control ID='local' Type='TextBox'/></Controls>" +
                "<Items><Item ID='view-instance' ViewID='view'/><Item ID='other-instance' ViewID='other-view'/></Items>" +
                "<States><State><Events><Event><Handlers><Handler><Actions>" +
                "<Action Type='Transfer' InstanceID='view-instance'><Properties>" +
                "<Property><Name>DesignTemplate</Name><Value>SetControlProperties</Value></Property>" +
                "<Property><Name>ViewID</Name><Value>view</Value></Property>" +
                "<Property><Name>ControlID</Name><Value>view-control</Value></Property></Properties>" +
                "<Parameters><Parameter TargetInstanceID='view-instance' TargetPath='view-control' TargetType='ControlProperty'/></Parameters>" +
                "</Action></Actions></Handler></Handlers></Event></Events></State></States>" +
                "<ValidationGroups><ValidationGroup><ValidationGroupControls>" +
                "<ValidationGroupControl ControlID='view-control' InstanceID='view-instance'><Conditions><Equals>" +
                "<Item SourceType='Control' SourceID='view-control' SourceInstanceID='view-instance'/>" +
                "<Item SourceType='Value'>True</Item></Equals></Conditions></ValidationGroupControl>" +
                "</ValidationGroupControls></ValidationGroup></ValidationGroups></Form>";
            FormRuleReferenceDefinition.Verify(xml, "Scoped Form");
            var document = XDocument.Parse(xml);
            var viewProperty = document.Descendants().Single(x => x.Name.LocalName == "Property" &&
                x.Elements().Any(y => y.Name.LocalName == "Name" && y.Value == "ViewID"));
            viewProperty.Remove();
            AssertThrows(delegate { FormRuleReferenceDefinition.Verify(document.ToString(), "Scoped Form"); }, "owning ViewID");
            document = XDocument.Parse(xml);
            document.Descendants().Single(x => x.Name.LocalName == "Action").Elements().First(x => x.Name.LocalName == "Properties")
                .Add(new XElement(document.Root.Name.Namespace + "Property",
                    new XElement(document.Root.Name.Namespace + "Name", "FormID"),
                    new XElement(document.Root.Name.Namespace + "Value", "form")));
            AssertThrows(delegate { FormRuleReferenceDefinition.Verify(document.ToString(), "Scoped Form"); }, "not FormID");
            document = XDocument.Parse(xml);
            document.Descendants().Single(x => x.Name.LocalName == "Parameter").SetAttributeValue("TargetInstanceID", "other-instance");
            AssertThrows(delegate { FormRuleReferenceDefinition.Verify(document.ToString(), "Scoped Form"); }, "conflicting View instance");
            document = XDocument.Parse(xml);
            var source = document.Descendants().Single(x => x.Name.LocalName == "Item" && (string)x.Attribute("SourceType") == "Control");
            source.Attribute("SourceInstanceID").Remove();
            AssertThrows(delegate { FormRuleReferenceDefinition.Verify(document.ToString(), "Scoped Form"); }, "explicit valid SourceInstanceID");
            var member = source.Ancestors().Single(x => x.Name.LocalName == "ValidationGroupControl");
            FormRuleReferenceDefinition.ScopeValidationSources(member, "view-instance");
            FormRuleReferenceDefinition.Verify(document.ToString(), "Scoped Form");
            Assert(member.Descendants().Single(x => x.Name.LocalName == "Item" && (string)x.Attribute("SourceType") == "Value")
                .Attribute("SourceInstanceID") == null, "scoping validation sources leaves literal constants unchanged");
            source.SetAttributeValue("SourceInstanceID", "deleted-instance");
            AssertThrows(delegate { FormRuleReferenceDefinition.Verify(document.ToString(), "Scoped Form"); }, "explicit valid SourceInstanceID");
            source.SetAttributeValue("SourceInstanceID", "other-instance");
            FormRuleReferenceDefinition.Verify(document.ToString(), "Scoped Form");
            source.Attribute("SourceInstanceID").Remove(); source.SetAttributeValue("SourceID", "local");
            FormRuleReferenceDefinition.Verify(document.ToString(), "Scoped Form");
        }

        private static void TestMasterDetailValidationComposition()
        {
            var masterGuid = Guid.Parse("11000000-0000-0000-0000-000000000010");
            var detailGuid = Guid.Parse("21000000-0000-0000-0000-000000000010");
            var contract = new MasterDetailFormDefinition
            {
                MasterView = "Submission",
                MasterKeyProperty = "ClaimId",
                MasterCreateMethod = "Create",
                MasterUpdateMethod = "Update",
                MasterReadMethod = "Read"
            };
            var child = new MasterDetailChildDefinition
            {
                View = "Evidence",
                ForeignKeyProperty = "ClaimId",
                CreateMethod = "Create",
                UpdateMethod = "Update",
                DeleteMethod = "Delete",
                ListMethod = "List"
            };
            contract.Details.Add(child);

            var masterDefinition = NewView("Submission", "Submission", "capture",
                "ClaimId", "EmailAddress", "Narrative", "Amount", "Accepted");
            masterDefinition.Methods.AddRange(new[] { "Create", "Read", "Update" });
            masterDefinition.RequiredProperties.AddRange(new[] { "EmailAddress", "Narrative", "Accepted" });
            masterDefinition.Validations.Add(new FieldValidationDefinition
            {
                Property = "EmailAddress", Required = true, MaxLength = 320, Format = "email",
                Message = "Enter a valid email address.",
                ValidationPatternGuid = Guid.Parse("aaaaaaaa-aaaa-aaaa-aaaa-aaaaaaaaaaa1"),
                ValidationPatternName = "K2Skills.Submission.EmailAddress"
            });
            masterDefinition.Validations.Add(new FieldValidationDefinition
            {
                Property = "Narrative", Required = true, MinLength = 100, MaxLength = 2000,
                Message = "Enter at least 100 characters.",
                ValidationPatternGuid = Guid.Parse("aaaaaaaa-aaaa-aaaa-aaaa-aaaaaaaaaaa2"),
                ValidationPatternName = "K2Skills.Submission.Narrative"
            });
            masterDefinition.Validations.Add(new FieldValidationDefinition
            {
                Property = "Amount", Minimum = 0, Message = "Amount cannot be negative."
            });
            masterDefinition.Validations.Add(new FieldValidationDefinition
            {
                Property = "Accepted", Required = true, MustBeTrue = true,
                Message = "Accept before continuing."
            });

            var masterDocument = new XDocument(new XElement("View", new XAttribute("ID", masterGuid),
                new XElement("Name", "Submission"),
                new XElement("Fields",
                    TestField("claim-key", "ClaimId", "Number"),
                    TestField("email-field", "EmailAddress", "Text"),
                    TestField("narrative-field", "Narrative", "Memo"),
                    TestField("amount-field", "Amount", "Decimal"),
                    TestField("accepted-field", "Accepted", "YesNo")),
                new XElement("Controls",
                    FieldControlDefinition("claim-control", "TextBox", "claim-key"),
                    FieldControlDefinition("email-control", "TextBox", "email-field"),
                    FieldControlDefinition("narrative-control", "TextArea", "narrative-field"),
                    FieldControlDefinition("amount-control", "TextBox", "amount-field"),
                    FieldControlDefinition("accepted-control", "CheckBox", "accepted-field")),
                new XElement("Events",
                    TestMethodEvent("master-create-event",
                        TestViewAction("31000000-0000-0000-0000-000000000010", masterGuid,
                            "Submission", "Create", null, true)),
                    TestMethodEvent("master-update-event",
                        TestViewAction("31000000-0000-0000-0000-000000000020", masterGuid,
                            "Submission", "Update", null, false)),
                    TestMethodEvent("master-read-event",
                        TestViewAction("31000000-0000-0000-0000-000000000030", masterGuid,
                            "Submission", "Read", null, false)))));
            FieldValidationDefinitionXml.Apply(masterDocument, masterDefinition);
            var configuredMaster = MasterDetailRules.ConfigureViewRuleSeams(
                masterDocument.ToString(SaveOptions.DisableFormatting), "Submission",
                new[] { contract }, new MasterDetailChildDefinition[0], new MasterDetailReviewDefinition[0]);
            var configuredMasterDocument = XDocument.Parse(configuredMaster);
            FieldValidationDefinitionXml.Verify(configuredMasterDocument, masterDefinition);
            MasterDetailRules.VerifyMasterViewRules(configuredMaster, "Submission", new[] { contract });
            Assert(configuredMasterDocument.Descendants("Action").Count(
                MasterDetailRules.IsMasterPersistenceSeamAction) == 3,
                "master Create, post-Create Read, and Update seam actions are recognized as Form-validated internal paths");
            Assert(configuredMasterDocument.Descendants("Control").Single(x =>
                (string)x.Attribute("ID") == "email-control").Descendants("Property").Any(x =>
                    (string)x.Element("Name") == "MaxLength" && (string)x.Element("Value") == "320"),
                "master seam composition preserves native MaxLength");
            var masterGroup = configuredMasterDocument.Descendants("ValidationGroup").Single(x =>
                (string)x.Element("Name") == FieldValidationDefinitionXml.GroupName);
            Assert(masterGroup.Descendants("ValidationGroupControl").Any(x =>
                (string)x.Attribute("ControlID") == "accepted-control" &&
                x.Element("Conditions") != null &&
                x.Descendants("Equals").Any(e => e.Elements("Item").All(i =>
                    (string)i.Attribute("DataType") == "Boolean"))),
                "master seam composition preserves must-be-true condition");
            Assert(masterGroup.Descendants("ValidationGroupControl").Any(x =>
                (string)x.Attribute("ControlID") == "amount-control" &&
                x.Element("Conditions") != null &&
                x.Descendants("GreaterThanEquals").Any()),
                "master seam composition preserves numeric minimum condition");

            var detailDefinition = NewView("Evidence", "Evidence", "capture-list",
                "EvidenceId", "ClaimId", "Title", "FileContent");
            detailDefinition.Methods.AddRange(new[] { "Create", "Update", "Delete", "List" });
            detailDefinition.RequiredProperties.AddRange(new[] { "Title", "FileContent" });
            detailDefinition.Validations.Add(new FieldValidationDefinition
                { Property = "Title", Required = true, MaxLength = 300 });
            detailDefinition.Validations.Add(new FieldValidationDefinition
                { Property = "FileContent", Required = true });
            var detailDocument = new XDocument(new XElement("View", new XAttribute("ID", detailGuid),
                new XElement("Name", "Evidence"),
                new XElement("Fields",
                    TestField("evidence-field", "EvidenceId", "Number"),
                    TestField("detail-submission-field", "ClaimId", "Number"),
                    TestField("title-field", "Title", "Text"),
                    TestField("file-field", "FileContent", "File")),
                new XElement("Controls",
                    FieldControlDefinition("evidence-control", "TextBox", "evidence-field"),
                    FieldControlDefinition("detail-submission-control", "TextBox", "detail-submission-field"),
                    FieldControlDefinition("title-control", "TextBox", "title-field"),
                    FieldControlDefinition("file-control", "File", "file-field")),
                new XElement("Events",
                    TestAcceptEvent("Added"), TestAcceptEvent("Changed"),
                    TestMethodEvent("detail-save-event",
                        TestViewAction("41000000-0000-0000-0000-000000000010", detailGuid,
                            "Evidence", "Create", "Added", false),
                        TestViewAction("41000000-0000-0000-0000-000000000020", detailGuid,
                            "Evidence", "Update", "Changed", false),
                        TestViewAction("41000000-0000-0000-0000-000000000030", detailGuid,
                            "Evidence", "Delete", "Removed", false)),
                    TestMethodEvent("detail-list-event",
                        TestViewAction("41000000-0000-0000-0000-000000000040", detailGuid,
                            "Evidence", "List", null, false)))));
            FieldValidationDefinitionXml.Apply(detailDocument, detailDefinition);
            var configuredDetail = MasterDetailRules.ConfigureViewRuleSeams(
                detailDocument.ToString(SaveOptions.DisableFormatting), "Evidence",
                new MasterDetailFormDefinition[0], new[] { child }, new MasterDetailReviewDefinition[0]);
            var configuredDetailDocument = XDocument.Parse(configuredDetail);
            FieldValidationDefinitionXml.Verify(configuredDetailDocument, detailDefinition);
            MasterDetailRules.VerifyDetailViewLoads(configuredDetail, "Evidence", new[] { child });
            var detailGroup = configuredDetailDocument.Descendants("ValidationGroup").Single(x =>
                (string)x.Element("Name") == FieldValidationDefinitionXml.GroupName);
            Assert(detailGroup.Descendants("ValidationGroupControl").Any(x =>
                (string)x.Attribute("ControlID") == "file-control" &&
                (string)x.Attribute("IsRequired") == "True"),
                "capture-list detail keeps required native File validation");
        }

        private static XElement TestField(string id, string name, string dataType)
        {
            return new XElement("Field", new XAttribute("ID", id), new XAttribute("DataType", dataType),
                new XElement("Name", name), new XElement("FieldName", name),
                new XElement("FieldDisplayName", name));
        }

        private static XElement TestMethodEvent(string id, params string[] actions)
        {
            return new XElement("Event", new XAttribute("ID", id),
                new XElement("Handlers", new XElement("Handler",
                    new XElement("Actions", actions.Select(XElement.Parse)))));
        }

        private static string ReadActionProperty(XElement action, string name)
        {
            var property = action.Descendants("Property").FirstOrDefault(x => (string)x.Element("Name") == name);
            return property == null ? null : (string)property.Element("Value");
        }

        private static string TestViewAction(string definitionId, Guid viewId, string viewName, string method, string itemState, bool includeKeyResult)
        {
            var state = itemState == null ? string.Empty : " ItemState='" + itemState + "'";
            var results = includeKeyResult
                ? "<Results><Result SourceID='ClaimId' SourceType='ObjectProperty' TargetID='claim-key' TargetType='ViewField'/></Results>"
                : string.Equals(method, "Read", StringComparison.OrdinalIgnoreCase)
                    ? "<Results><Result SourceID='ClaimId' SourceType='ObjectProperty' TargetID='claim-control' TargetType='Control'/></Results>"
                    : string.Empty;
            return "<Action ID='prototype-id' DefinitionID='" + definitionId + "' Type='Execute' ExecutionType='Synchronous'" + state + ">" +
                "<Properties><Property><Name>Location</Name><Value>View</Value></Property>" +
                "<Property><Name>Method</Name><Value>" + method + "</Value></Property>" +
                "<Property><Name>ViewID</Name><DisplayValue>" + viewName + "</DisplayValue><Value>" + viewId + "</Value></Property></Properties>" +
                "<Parameters><Parameter SourceID='claim-key' SourceName='ClaimId' SourceType='ViewField' TargetID='ClaimId' TargetType='ObjectProperty'/>" +
                "<Parameter SourceID='title-control' SourceName='Title' SourceType='Control' TargetID='Title' TargetType='ObjectProperty'/></Parameters>" +
                results + "</Action>";
        }

        private static void TestMissingOptionalControlMappings()
        {
            var view = new ViewDefinition { Name = "Claim" };
            view.Properties.Add("CaseId");
            view.HiddenProperties.Add("CaseId");
            var hidden = XDocument.Parse(
                "<View><Fields><Field ID='case-field'><Name>CaseId</Name><FieldName>CaseId</FieldName><FieldDisplayName>Case ID</FieldDisplayName></Field></Fields>" +
                "<Controls><Control ID='case-control' Type='DropDownList' FieldID='case-field'/></Controls><Events><Event><Handlers><Handler><Actions><Action><Parameters>" +
                "<Parameter SourceType='Control' SourceID='case-control' SourceName='CaseId Drop-Down List' TargetID='CaseId'/>" +
                "</Parameters></Action></Actions></Handler></Handlers></Event></Events></View>");
            ViewPresentationDefinition.RewriteHiddenControlMappings(hidden, view);
            var rewritten = hidden.Descendants("Parameter").Single();
            Assert((string)rewritten.Attribute("SourceType") == "ViewField", "hidden control mapping rewritten to ViewField");
            Assert((string)rewritten.Attribute("SourceID") == "case-field", "hidden control mapping uses field identity");

            var document = XDocument.Parse(
                "<View><Controls><Control ID='present' Type='TextBox'/></Controls><Events><Event><Handlers><Handler><Actions><Action><Parameters>" +
                "<Parameter SourceType='Control' SourceID='present' SourceName='Present' TargetID='Present'/>" +
                "<Parameter SourceType='Control' SourceID='missing' SourceName='Missing optional' TargetID='Optional'/>" +
                "</Parameters></Action></Actions></Handler></Handlers></Event></Events></View>");
            ViewPresentationDefinition.PruneMissingOptionalControlMappings(document, view);
            Assert(document.Descendants("Parameter").Count() == 1, "orphan optional control mapping pruned");
            Assert((string)document.Descendants("Parameter").Single().Attribute("SourceID") == "present", "valid control mapping retained");

            var required = XDocument.Parse(
                "<View><Controls/><Events><Event><Handlers><Handler><Actions><Action><Parameters>" +
                "<Parameter SourceType='Control' SourceID='missing' SourceName='Missing required' TargetName='Required' IsRequired='True'/>" +
                "</Parameters></Action></Actions></Handler></Handlers></Event></Events></View>");
            AssertThrows(delegate { ViewPresentationDefinition.PruneMissingOptionalControlMappings(required, view); },
                "references a removed control");
        }

        private static void TestRequiredReadOnlyCreateInputGate()
        {
            var view = NewView("Claim Editor", "Claim", "capture", "Status");
            view.ReadOnlyProperties.Add("Status");
            AssertThrows(delegate
            {
                SmartFormsManager.ValidateRequiredReadOnlyCreateInputs(view, "Create", "Create", new[] { "Status" }, new string[0]);
            }, "read-only without a supplied value");
            view.DefaultValues["Status"] = "Draft";
            SmartFormsManager.ValidateRequiredReadOnlyCreateInputs(view, "Create", "Create", new[] { "Status" }, new string[0]);
            view.DefaultValues.Clear();
            SmartFormsManager.ValidateRequiredReadOnlyCreateInputs(view, "Update", "Update", new[] { "Status" }, new string[0]);
        }

        private static void TestLookupAndDefaultValueRoundTrip()
        {
            var view = NewView("Claim Lines", "ExpenseLine", "capture-list", "CategoryCode", "Status");
            view.LookupControls.Add(new LookupControlDefinition { Property = "CategoryCode", Lookup = "Category", AllowEmptySelection = false });
            view.ReadOnlyProperties.Add("Status");
            view.DefaultValues["Status"] = "Draft";
            var source = new LookupRuntimeSource
            {
                Name = "Category",
                SmartObjectGuid = Guid.Parse("11111111-1111-1111-1111-111111111111"),
                SmartObjectSystemName = "EXP_Category",
                SmartObjectDisplayName = "Expense Category",
                MethodName = "List",
                MethodDisplayName = "List",
                ValuePropertyName = "CategoryCode",
                ValuePropertyDisplayName = "Category Code",
                ValuePropertyType = "Text",
                DisplayPropertyName = "CategoryName",
                DisplayPropertyDisplayName = "Category Name",
                DisplayPropertyType = "Text"
            };
            var sources = new Dictionary<string, LookupRuntimeSource>(StringComparer.OrdinalIgnoreCase) { { "Category", source } };
            var xml = ViewLookupDefinition.Apply(ViewXml(), view, sources);
            ViewLookupDefinition.Verify(xml, view, sources);

            var document = XDocument.Parse(xml);
            var lookup = document.Descendants("Control").Single(x => (string)x.Attribute("ID") == "categoryControl" && x.Attribute("Type") != null);
            Assert(lookup.Descendants("Property").Any(x => (string)x.Element("Name") == "OriginalProperty" &&
                (string)x.Element("Value") == "CategoryCode"), "lookup original property preserved");
            var population = document.Descendants("Event").Single(x => (string)x.Element("Name") == "Init")
                .Descendants("Action").Single(x => (string)x.Attribute("Type") == "Execute" &&
                    x.Descendants("Property").Any(p => (string)p.Element("Name") == "ControlID" &&
                        (string)p.Element("Value") == "categoryControl"));
            Assert(population.Descendants("Property").Any(x => (string)x.Element("Name") == "ObjectID" &&
                (string)x.Element("Value") == source.SmartObjectGuid.ToString()), "lookup population source rewritten");
            Assert(population.Descendants("Result").Any(x => (string)x.Attribute("SourceID") == source.SmartObjectGuid.ToString() &&
                (string)x.Attribute("TargetID") == "categoryControl"), "lookup List result populates dropdown");
            var lookupSource = document.Descendants("Source").Single(x =>
                (string)x.Attribute("ContextType") == "Association" &&
                (string)x.Attribute("ContextID") == "categoryControl");
            Assert((string)lookupSource.Attribute("SourceID") == source.SmartObjectGuid.ToString(),
                "lookup SmartObject registered as the control association source");
            Assert(lookupSource.Descendants("Field").Count(x =>
                (string)x.Element("FieldName") == "CategoryCode" &&
                (string)x.Attribute("DataType") == "Text") == 1, "lookup value field registered");
            Assert(lookupSource.Descendants("Field").Count(x =>
                (string)x.Element("FieldName") == "CategoryName" &&
                (string)x.Attribute("DataType") == "Text") == 1, "lookup display field registered");
            var secondPass = ViewLookupDefinition.Apply(xml, view, sources);
            Assert(string.Equals(xml, secondPass, StringComparison.Ordinal), "lookup population transformation is idempotent");

            var child = new MasterDetailChildDefinition { View = view.Name, ListMethod = "List" };
            var suppressed = MasterDetailRules.SuppressUnfilteredDetailLoads(xml, view.Name, new[] { child });
            ViewLookupDefinition.Verify(suppressed, view, sources);
            var suppressedDocument = XDocument.Parse(suppressed);
            Assert(suppressedDocument.Descendants("Action").Count(x => (string)x.Attribute("Type") == "Execute" &&
                x.Descendants("Property").Any(p => (string)p.Element("Name") == "Method" && (string)p.Element("Value") == "List") &&
                x.Descendants("Property").Any(p => (string)p.Element("Name") == "ControlID" && (string)p.Element("Value") == "categoryControl")) == 1,
                "master-detail suppression preserves dropdown population");
            Assert(!suppressedDocument.Descendants("Action").Any(x => (string)x.Attribute("ID") == "unfiltered-detail-list"),
                "master-detail suppression removes only the unfiltered detail load");

            population.Remove();
            AssertThrows(delegate { ViewLookupDefinition.Verify(document.ToString(), view, sources); }, "population actions");
            document = XDocument.Parse(xml);
            document.Descendants("Source").Single(x =>
                (string)x.Attribute("ContextType") == "Association" &&
                (string)x.Attribute("ContextID") == "categoryControl").Remove();
            AssertThrows(delegate { ViewLookupDefinition.Verify(document.ToString(), view, sources); }, "association sources");
            document = XDocument.Parse(xml);
            document.Descendants("Layout").Elements("Control").Remove();
            AssertThrows(delegate { ViewLookupDefinition.Verify(document.ToString(), view, sources); }, "not placed in the live View layout");
        }

        private static void TestMasterButtonSuppression()
        {
            var view = NewView("Claim Editor", "Claim", "list");
            var xml = "<View><Controls>" +
                "<Control ID='create' Type='Button'><Name>Create</Name><Properties><Property><Name>Text</Name><Value>Create</Value></Property></Properties></Control>" +
                "<Control ID='save' Type='ToolBarButton'><Name>Save</Name><Properties><Property><Name>Text</Name><Value>Save</Value></Property></Properties></Control>" +
                "</Controls></View>";
            var transformed = ViewPresentationDefinition.Apply(xml, view, true, false);
            ViewPresentationDefinition.Verify(transformed, view, true, false);
            var document = XDocument.Parse(transformed);
            var hidden = 0;
            foreach (var control in document.Descendants("Control"))
                foreach (var property in control.Descendants("Property"))
                    if ((string)property.Element("Name") == "IsVisible" && (string)property.Element("Value") == "false") hidden++;
            Assert(hidden == 2, "Button and ToolBarButton suppression");
        }

        private static void TestMultiTableWorkflowStateReconciliation()
        {
            var masterGuid = Guid.Parse("10000000-0000-0000-0000-000000000001");
            var firstGuid = Guid.Parse("20000000-0000-0000-0000-000000000001");
            var secondGuid = Guid.Parse("30000000-0000-0000-0000-000000000001");
            var contract = new MasterDetailFormDefinition { MasterView = "Request", MasterKeyProperty = "RequestId", MasterReadMethod = "Read" };
            var first = new MasterDetailChildDefinition { View = "Lines", ForeignKeyProperty = "RequestId", ListMethod = "List" };
            var second = new MasterDetailChildDefinition { View = "Attachments", ForeignKeyProperty = "RequestId", ListMethod = "List" };
            contract.Details.Add(first); contract.Details.Add(second);
            var form = new FormDefinition { Name = "Request Form", MasterDetail = contract };
            var resolved = new ResolvedMasterDetailRules
            {
                Definition = contract, MasterViewGuid = masterGuid, MasterViewName = "Request",
                MasterKey = new ResolvedViewField { Id = "requestIdField", Name = "RequestId", DisplayName = "Request ID", DataType = "Number" },
                Details = new List<ResolvedMasterDetailChild>
                {
                    new ResolvedMasterDetailChild { Definition = first, ViewGuid = firstGuid, ViewName = "Lines", ViewDisplayName = "Lines",
                        LoadEvent = new ResolvedViewEvent { DefinitionId = "60000000-0000-0000-0000-000000000010", DisplayName = "Load Lines" },
                        KeyParameterName = "RequestId" },
                    new ResolvedMasterDetailChild { Definition = second, ViewGuid = secondGuid, ViewName = "Attachments", ViewDisplayName = "Attachments",
                        LoadEvent = new ResolvedViewEvent { DefinitionId = "60000000-0000-0000-0000-000000000020", DisplayName = "Load Attachments" },
                        KeyParameterName = "RequestId" }
                }
            };
            var xml = "<Form><Items>" +
                "<Item ID='master' ViewID='" + masterGuid + "' ViewName='Request'/>" +
                "<Item ID='lines' ViewID='" + firstGuid + "' ViewName='Lines'/>" +
                "<Item ID='attachments' ViewID='" + secondGuid + "' ViewName='Attachments'/>" +
                "</Items><States>" + WorkflowStateXml("base", "StartProcess").Replace("</Events>",
                    "<Event SourceType='Rule'><Properties><Property><Name>RuleName</Name><Value>K2Skills.MasterDetail.Create.CaseId</Value></Property></Properties>" +
                    "<Handlers><Handler><Actions><Action Type='Execute' InstanceID='master'><Properties><Property><Name>Method</Name><Value>Read</Value></Property></Properties></Action></Actions></Handler></Handlers></Event></Events>") +
                WorkflowStateXml("task", "ActionProcess") + "</States></Form>";
            bool changed;
            var reconciled = MasterDetailRules.ReconcileDetailLoads(xml, form, resolved, out changed);
            Assert(changed, "workflow integration drift must be reconciled");
            var document = XDocument.Parse(reconciled);
            Assert(document.Descendants("Action").Count(x => (string)x.Attribute("Type") == "StartProcess") == 1, "StartProcess action preserved");
            Assert(document.Descendants("Action").Count(x => (string)x.Attribute("Type") == "ActionProcess") == 1, "ActionProcess action preserved");
            Assert(document.Descendants("Action").Count(x => (string)x.Attribute("Type") == "Execute" &&
                (ReadActionProperty(x, "EventID") == "60000000-0000-0000-0000-000000000010" ||
                 ReadActionProperty(x, "EventID") == "60000000-0000-0000-0000-000000000020")) == 2,
                "two View-owned filtered detail load events on the base-state master Read path");
            Assert(document.Descendants("Action").Count(x => (string)x.Attribute("Type") == "Execute" &&
                ReadMethod(x) == "List" &&
                x.Descendants("Property").Any(p => (string)p.Element("Name") == "ControlID" && (string)p.Element("Value") == "line-type-lookup")) == 2,
                "inherited lookup population actions preserved and excluded from detail data loads");
            bool changedAgain;
            var secondPass = MasterDetailRules.ReconcileDetailLoads(reconciled, form, resolved, out changedAgain);
            Assert(!changedAgain && string.Equals(reconciled, secondPass, StringComparison.Ordinal), "master-detail reconciliation is idempotent");
        }

        private static void TestPanelChartPaths(ViewDefinition source,ViewDefinition list,ViewConnection link)
        {
            var filter=NewView("Choose period","Options","capture","ID");
            var select=new PanelControl{Name="selPeriod",Kind="DropDown",Label="Period",Choices=new List<string>{"Jan","Feb"}};
            var apply=new PanelControl{Name="btnApply",Kind="Button",Label="Apply"};
            var reset=new PanelControl{Name="btnReset",Kind="Button",Label="Reset"};
            filter.CommandPanel=new CommandPanel{Method="Load",Rows=new List<PanelRow>{
                new PanelRow{Cells=new List<PanelControl>{select,apply,reset}}}};
            filter.Responsive=true;
            RuntimeState.ValidatePanel(filter);
            var single=new PanelControl{Name="btnAlone",Kind="Button",Label="Alone"};
            filter.CommandPanel.Rows.Add(new PanelRow{Cells=new List<PanelControl>{single}});
            var composed=XDocument.Parse(RuntimeState.ComposePanel(
                "<SourceCode.Forms><Views><View ID='v'><Controls><Control ID='c' Type='Column'><Name>c</Name><Properties/></Control></Controls>"+
                "<Canvas><Sections><Section Type='Body'><Control ID='t'><Columns><Column ID='c' Size='100%'/></Columns><Rows/></Control></Section></Sections></Canvas>"+
                "<Events/></View></Views></SourceCode.Forms>",filter,false));
            Func<string,string> edge=name=>ReadButtonCellAlignment(composed,(string)composed.Descendants("Control")
                .Single(c=>(string)c.Element("Name")==name && (string)c.Attribute("Type")=="Button").Attribute("ID"));
            Assert(edge("btnReset")==FormActionAlignment.Right,"a button in the last panel column ends at the right edge");
            Assert(edge("btnApply")==null && edge("btnAlone")==null,"other panel buttons keep their native alignment");
            filter.CommandPanel.Rows.RemoveAt(1);
            // A drop-down filled from stored records.
            AssertThrows(()=>{select.Lookup="Period";RuntimeState.ValidatePanel(filter);},"without choices");
            select.Choices=null;RuntimeState.ValidatePanel(filter);
            var periods=new Dictionary<string,LookupRuntimeSource>(StringComparer.OrdinalIgnoreCase){{"Period",new LookupRuntimeSource{
                Name="Period",SmartObjectGuid=Guid.Parse("11111111-1111-1111-1111-111111111111"),SmartObjectSystemName="T_Period",SmartObjectDisplayName="T Period",
                MethodName="GetList",MethodDisplayName="Get List",ValuePropertyName="PeriodId",ValuePropertyDisplayName="Period Id",ValuePropertyType="AutoNumber",
                DisplayPropertyName="Title",DisplayPropertyDisplayName="Title",DisplayPropertyType="Text"}}};
            var bare=RuntimeState.ComposePanel(
                "<SourceCode.Forms><Views><View ID='v'><Name>v</Name><Controls><Control ID='c' Type='Column'><Name>c</Name><Properties/></Control></Controls>"+
                "<Canvas><Sections><Section Type='Body'><Control ID='t'><Columns><Column ID='c' Size='100%'/></Columns><Rows/></Control></Section></Sections></Canvas>"+
                "<Events/></View></Views></SourceCode.Forms>",filter,false);
            AssertThrows(()=>ViewLookupDefinition.Panel(bare,filter,periods,true),"wrong DataSourceType");
            var filled=ViewLookupDefinition.Panel(bare,filter,periods,false);
            ViewLookupDefinition.Panel(filled,filter,periods,true);
            RuntimeState.ComposePanel(filled,filter,true);
            var unfilled=XDocument.Parse(filled);
            unfilled.Descendants("Action").Single(a=>(string)a.Attribute("Type")=="Execute").Remove();
            AssertThrows(()=>ViewLookupDefinition.Panel(unfilled.ToString(),filter,periods,true),"population actions");
            select.Lookup=null;select.Choices=new List<string>{"Jan","Feb"};
            filter.Methods.Add("Load");
            AssertThrows(()=>RuntimeState.ValidatePanel(filter),"Set methods=[]");
            filter.Methods.Clear();
            filter.DefaultValues=new Dictionary<string,string>{{"ID","1"}};
            AssertThrows(()=>RuntimeState.ValidatePanel(filter),"Remove defaultValues");
            filter.DefaultValues.Clear();
            filter.LookupControls=new List<LookupControlDefinition>{new LookupControlDefinition()};
            AssertThrows(()=>RuntimeState.ValidatePanel(filter),"Remove lookupControls");
            filter.LookupControls.Clear();
            filter.Charts.Add(new ViewChartDefinition());
            AssertThrows(()=>RuntimeState.ValidatePanel(filter),"separate View for charts");
            filter.Charts.Clear();
            filter.CommandPanel.Rows.Add(new PanelRow());
            AssertThrows(()=>RuntimeState.ValidatePanel(filter),"commandPanel.rows[1].cells");
            filter.CommandPanel.Rows.RemoveAt(1);
            var choose=new CommandRule{Source=apply.Name};
            var clear=new CommandRule{Source=reset.Name};
            choose.Refresh[list.Name]="Period=selPeriod";
            clear.Refresh[list.Name]="";
            var views=new[]{filter,source,list};
            var form=new FormDefinition{Name="Analysis",Views=views.Select(x=>x.Name).ToList(),
                Connections=new List<ViewConnection>{link},CommandFlow=new CommandFlow{
                    SmartBox=true,View=filter.Name,Rules=new List<CommandRule>{new CommandRule{Source="Init"},choose,clear}}};
            Action validate=()=>{
                FormPreFillRules.CheckConnections(form,views);
                RuntimeState.CheckCommands(form,views,new[]{form});
            };
            validate();
            choose.Start=true;
            choose.Required.Add(select.Name);
            choose.Guidance="Select a period.";
            form.CommandFlow.Process="LAB.Jobs WFs\\LAB.Start";
            Action checkStart=()=>RuntimeState.CheckCommands(form,views,new[]{form});
            AssertThrows(checkStart,"map LaunchTicket");
            form.CommandFlow.Outputs["LaunchTicket"]=select.Name;
            checkStart();
            form.CommandFlow.SmartBox=false;
            filter.CommandPanel.Method="Execute";
            AssertThrows(checkStart,"map RecordKey");
            form.CommandFlow.SmartBox=true;
            filter.CommandPanel.Method="Load";
            form.HiddenVariables=new List<HiddenVariableDefinition>{new HiddenVariableDefinition{Name="dlbKey"}};
            form.CommandFlow.Outputs["LaunchTicket"]="dlbKey";
            AssertThrows(checkStart,"Move dlbKey to hiddenVariables");
            filter.HiddenVariables.Add(form.HiddenVariables[0]);
            form.HiddenVariables.Clear();
            choose.Required.Clear();
            choose.Required.Add("dlbKey");
            checkStart();
            choose.Start=false;
            choose.Required.Clear();
            choose.Guidance=null;
            form.CommandFlow.Process=null;
            form.CommandFlow.Outputs.Clear();
            filter.HiddenVariables.Clear();
            choose.Refresh[list.Name]="Period=#Jan";
            validate();
            choose.Refresh[list.Name]="Subject=#Jan";
            AssertThrows(validate,"ListClick route");
            choose.Refresh[list.Name]="Period=btnReset";
            AssertThrows(validate,"ListClick route");
            choose.Refresh[list.Name]="Period=selPeriod";
            clear.Refresh.Clear();
            AssertThrows(validate,"ListClick route");
            clear.Refresh[list.Name]="";
            choose.Start=true;
            AssertThrows(validate,"ListClick route");
            choose.Start=false;
            var parameterView=NewView("By period","Filtered","list","Period","Subject");
            parameterView.DefaultListMethod="List";
            parameterView.FormDrivenList=true;
            parameterView.FormListParameter="PeriodIn";
            form.Views.Add(parameterView.Name);
            views=new[]{filter,source,list,parameterView};
            var byInput=new ViewConnection{Source=source.Name,Chart=link.Chart,Event="ChartClick",
                Actions=new List<ViewCall>{new ViewCall{View=parameterView.Name,Method="List",FilterParameter="PeriodIn"}}};
            form.Connections=new List<ViewConnection>{byInput};
            var sibling=NewView("Totals","Totals","list","Count");
            sibling.DefaultListMethod="List";
            sibling.FormDrivenList=true;
            sibling.FormListParameter="YearIn";
            form.Views.Add(sibling.Name);
            Action checkInitial=()=>RuntimeState.CheckCommands(form,views.Concat(new[]{sibling}),new[]{form});
            AssertThrows(checkInitial,"By period (PeriodIn), Totals (YearIn)");
            form.CommandFlow.Rules[0].Refresh[sibling.Name]="YearIn=#0";
            AssertThrows(checkInitial,"By period (PeriodIn)");
            form.CommandFlow.Rules[0].Refresh[parameterView.Name]="PeriodIn=#";
            checkInitial();
            form.CommandFlow.Rules[0].Refresh=null;
            AssertThrows(checkInitial,"Init.refresh must be a map");
            form.CommandFlow.Rules[0].Refresh=new Dictionary<string,string>{{parameterView.Name,"PeriodIn=#"}};
            form.Views.Remove(sibling.Name);
            choose.Refresh[parameterView.Name]="PeriodIn=selPeriod";
            clear.Refresh[parameterView.Name]="PeriodIn=#";
            validate();
            var opening=form.CommandFlow.Rules[0].Refresh;
            clear.Refresh[parameterView.Name]="PeriodIn=#Any";
            AssertThrows(validate,"same literal as Init.refresh");
            opening[parameterView.Name]="PeriodIn=#Any";
            validate();
            choose.Refresh[parameterView.Name]="PeriodIn=#Any";
            AssertThrows(validate,"filter parameter");
            choose.Refresh[parameterView.Name]="PeriodIn=#Jan";
            validate();
            clear.Start=true;
            AssertThrows(validate,"filter parameter");
            clear.Start=false;
            clear.Refresh[parameterView.Name]="PeriodIn=selPeriod";
            opening[parameterView.Name]="PeriodIn=selPeriod";
            AssertThrows(validate,"filter parameter");
            choose.Refresh[parameterView.Name]="PeriodIn=selPeriod";
            clear.Refresh[parameterView.Name]=opening[parameterView.Name]="PeriodIn=#";
            validate();
            byInput.Actions[0].Fields=new Dictionary<string,string>{{"Period","Period"}};
            AssertThrows(validate,"both fields and filterParameter");
            byInput.Actions[0].Fields=null;
            var rowClick=new ViewConnection{Source=list.Name,Event="ListClick",Actions=byInput.Actions};
            form.Connections.Add(rowClick);
            AssertThrows(validate,"outside ChartClick");
            form.Connections.Remove(rowClick);
            byInput.Actions[0].FilterParameter="Caller";
            AssertThrows(validate,"filter parameter");
        }

        private static void TestNativeChartComposition()
        {
            var view = NewView("Case Trend", "CaseMetrics", "capture", "Period", "Count");
            view.DefaultListMethod = "List";
            view.Charts.Add(new ViewChartDefinition { Name = "chtCaseTrend", Title = "Case intake trend", Type = "line", CategoryProperty = "Period", ValueProperty = "Count", Height = 240 });
            var xml = "<Views><View ID='view-id'><Name>Case Trend</Name><Controls/><Canvas><Sections><Section Type='Body'><Control LayoutType='Grid'><Columns><Column/><Column/></Columns><Rows><Row ID='existing'><Cells><Cell/><Cell/></Cells></Row></Rows></Control></Section></Sections></Canvas><Sources><Source ID='src-id' SourceID='object-id' SourceName='CaseMetrics' ContextType='Primary'><Fields><Field ID='fld'><FieldName>Period</FieldName></Field><Field ID='fld2'><FieldName>Count</FieldName></Field></Fields></Source></Sources><Events><Event Type='User' SourceID='view-id' SourceType='View'><Name>Init</Name><Handlers><Handler><Actions><Action ID='a' DefinitionID='d' Type='Execute' ExecutionType='Synchronous'><Properties>" +
                "<Property><Name>Location</Name><Value>View</Value></Property><Property><Name>Method</Name><DisplayValue>List</DisplayValue><NameValue>List</NameValue><Value>List</Value></Property>" +
                "<Property><Name>ViewID</Name><DisplayValue>Case Trend</DisplayValue><NameValue>Case Trend</NameValue><Value>view-id</Value></Property>" +
                "<Property><Name>ObjectID</Name><DisplayValue>Case Metrics</DisplayValue><NameValue>CaseMetrics</NameValue><Value>object-id</Value></Property></Properties><Results/></Action></Actions></Handler></Handlers></Event></Events></View></Views>";
            var transformed = ViewChartLayoutDefinition.Apply(xml, view);
            ViewChartLayoutDefinition.Verify(transformed, view);
            var summary=NewView("Totals","CaseMetrics","list","Period","Count");
            var list=NewView("Cases","Case","list","Period","Subject");
            list.DefaultListMethod="GetList";
            var call=new ViewCall { View=list.Name,Method="GetList",Fields=new Dictionary<string,string>{{"Period","Period"}} };
            var chartLink=new ViewConnection {Source=view.Name,Chart="chtCaseTrend",Event="ChartClick",Actions=new List<ViewCall>{call}};
            var summaryLink=new ViewConnection {Source=summary.Name,Event="ListClick",Actions=new List<ViewCall>{call}};
            var dashboard=new FormDefinition {Name="Home",Views=new List<string>{summary.Name,list.Name,view.Name},
                Connections=new List<ViewConnection>{chartLink}};
            var embedded=new[]{summary,view,list};
            TestPanelChartPaths(view,list,chartLink);
            AssertThrows(()=>FormPreFillRules.CheckConnections(dashboard,embedded),"ListClick route");
            dashboard.Connections.Add(summaryLink);
            summary.DefaultListMethod="List";
            summary.SmartObject="DifferentMetrics";
            AssertThrows(()=>FormPreFillRules.CheckConnections(dashboard,embedded),"ListClick route");
            summary.SmartObject=view.SmartObject;
            summary.Properties.Remove("Count");
            AssertThrows(()=>FormPreFillRules.CheckConnections(dashboard,embedded),"ListClick route");
            summary.Properties.Add("Count");
            FormPreFillRules.CheckConnections(dashboard,embedded);
            FormPreFillRules.CheckChartCoverage(dashboard,embedded,true);
            var tracked=new ViewCall { View=list.Name,ClearSearch="Search property Subject",TrackSelection=true };
            list.ListSearch=new ListSearchDefinition{Inputs=new List<ListSearchInput>{
                new ListSearchInput{Target="Subject",TargetType="property",Label="Subject"}}};
            chartLink.Actions.Add(tracked);
            AssertThrows(()=>FormPreFillRules.CheckConnections(dashboard,embedded),"text filter variables");
            list.HiddenVariables.Add(new HiddenVariableDefinition{Name="dlbFilterSource"});
            list.HiddenVariables.Add(new HiddenVariableDefinition{Name="dlbFilterValue"});
            FormPreFillRules.CheckConnections(dashboard,embedded);
            chartLink.Actions.Reverse();
            AssertThrows(()=>FormPreFillRules.CheckConnections(dashboard,embedded),"after its List read");
            chartLink.Actions.Remove(tracked);
            list.ListSearch=null;
            list.HiddenVariables.Clear();
            // A second breakdown may use any names and even reuse a control name in a different View.
            var regions=NewView("Geography","SalesAreas","capture","Region","Orders");
            regions.DefaultListMethod="List";
            var plot=new ViewChartDefinition {Name=chartLink.Chart,Title="Orders by region",CategoryProperty="Region",ValueProperty="Orders"};
            regions.Charts.Add(plot);
            var areaTotals=NewView("Areas","SalesAreas","list","Region","Orders");
            areaTotals.DefaultListMethod="List";
            list.Properties.Add("Region");
            var extra=embedded.Concat(new[]{regions,areaTotals}).ToArray();
            var combined=new FormDefinition {Name="Operations",Views=extra.Select(v=>v.Name).ToList(),Connections=dashboard.Connections.ToList()};
            AssertThrows(()=>FormPreFillRules.CheckChartCoverage(combined,extra,true),"Region");
            plot.InformationOnlyReason=" ";
            AssertThrows(()=>FormPreFillRules.CheckChartCoverage(combined,extra,true),"informationOnlyReason");
            plot.InformationOnlyReason="Benchmark across service regions. The list contains shipments only.";
            FormPreFillRules.CheckChartCoverage(combined,extra,true);
            var areaRead=new ViewCall{View=list.Name,Method="GetList",Fields=new Dictionary<string,string>{{"Region","Region"}}};
            combined.Connections.Add(new ViewConnection{Source=regions.Name,Chart=plot.Name,Event="ChartClick",Actions=new List<ViewCall>{areaRead}});
            AssertThrows(()=>FormPreFillRules.CheckChartCoverage(combined,extra,true),"interactive chart");
            plot.InformationOnlyReason=null;
            AssertThrows(()=>FormPreFillRules.CheckConnections(combined,extra),"ListClick route");
            combined.Connections.Add(new ViewConnection{Source=areaTotals.Name,Event="ListClick",Actions=new List<ViewCall>{areaRead}});
            FormPreFillRules.CheckConnections(combined,extra);
            FormPreFillRules.CheckChartCoverage(combined,extra,true);
            list.Properties.Remove("Region");
            var category=FormPreFillRules.ChartParameter(chartLink.Chart,"chart-control","chart-instance","list-instance",call);
            Assert((string)category.Attribute("SourceID")=="CategoryValue"&&(string)category.Attribute("TargetType")=="ObjectProperty"&&
                (string)category.Attribute("SourcePath")=="chart-control","category, never metric, is the drill key");
            chartLink.Actions[0]=new ViewCall{View=list.Name,Method="GetList",FilterParameter="Caller"};
            AssertThrows(()=>FormPreFillRules.CheckConnections(dashboard,embedded),"filter parameter");
            chartLink.Actions[0].FilterParameter="StateIn";
            var filterRule=new CommandRule{Source="Button",Refresh=new Dictionary<string,string>{{list.Name,"StateIn=@Period"}}};
            dashboard.CommandFlow=new CommandFlow{Rules=new List<CommandRule>{filterRule}};
            AssertThrows(()=>FormPreFillRules.CheckConnections(dashboard,embedded),"filter parameter");
            filterRule.Source=summary.Name;
            FormPreFillRules.CheckConnections(dashboard,embedded);
            chartLink.Chart="notAChart";
            AssertThrows(()=>FormPreFillRules.CheckConnections(dashboard,embedded),"source event");
            var document = XDocument.Parse(transformed);
            var related=document.Descendants("Source").Single(x=>(string)x.Attribute("ContextType")=="Association");
            Assert(related.Descendants("Field").Count()==2,"Chart has associated fields");
            var changed=new XDocument(document);
            changed.Descendants("Source").Single(x=>(string)x.Attribute("ContextType")=="Association").Remove();
            AssertThrows(()=>ViewChartLayoutDefinition.Verify(changed.ToString(),view),"properties");
            related.Descendants("Field").First().SetAttributeValue("ID","fld");
            AssertThrows(()=>ViewChartLayoutDefinition.Verify(document.ToString(),view),"properties");
            Assert(document.Descendants("Control").Any(x => (string)x.Attribute("Type") == "GenericChart" && (string)x.Element("Name") == "chtCaseTrend"), "native GenericChart emitted");
            Assert(document.Descendants("Cell").Any(x => (string)x.Attribute("ColumnSpan") == "2"), "chart spans generated grid");
            AssertThrows(()=>ViewChartLayoutDefinition.Verify(transformed.Replace("<Name>CategoryAxisProperty</Name>","<Name>WrongAxis</Name>"),view),"properties");
            view.Charts.Single().ControlType="DynamicChart";
            view.Charts.Single().ShowLabels=true;
            view.Charts.Single().ValueDecimals=2;
            var schema=new Dictionary<string,string>{{"Period","Text"},{"Count","Decimal"}};
            ViewChartLayoutDefinition.ValidateColumns(view,schema);
            schema["Count"]="Text";
            AssertThrows(()=>ViewChartLayoutDefinition.ValidateColumns(view,schema),"numeric");
            schema["Count"]="Number";
            schema["Period"]="DateTime";
            AssertThrows(()=>ViewChartLayoutDefinition.ValidateColumns(view,schema),"text category");
            var native=ViewChartLayoutDefinition.Apply(xml,view);
            ViewChartLayoutDefinition.Verify(native,view);
            AssertThrows(()=>ViewChartLayoutDefinition.Verify(native.Replace("ContextType=\"Association\"","ContextType=\"Detached\""),view),"properties");
            AssertThrows(()=>ViewChartLayoutDefinition.Verify(native.Replace("{0:n2}","{0:n3}"),view),"properties");
            AssertThrows(()=>ViewChartLayoutDefinition.Verify(native.Replace("<Name>DatasourceValueAxis</Name>",
                "<Name>DatasourceSeries</Name><Value/></Property><Property><Name>DatasourceValueAxis</Name>"),view),"properties");
            Assert(native.Contains("DatasourceCategoryAxis") && native.Contains("DatasourceValueAxis") && native.Contains("DynamicChart"), "Dynamic Chart axes");
            AssertThrows(()=>ViewChartLayoutDefinition.Verify(native.Replace("TargetType=\"Control\"","TargetType=\"None\""), view),"properties");
            chartLink.Chart="chtCaseTrend";
            AssertThrows(()=>FormPreFillRules.CheckConnections(dashboard,embedded),"matching field");
        }

        private static void TestMetricCardComposition()
        {
            var view=NewView("Operations KPIs","DashboardSummary","capture","OpenCaseCount","SLAAtRiskCount");view.DefaultListMethod="List";
            view.MetricCards.Add(new ViewMetricCardDefinition{Property="OpenCaseCount",Label="Open cases",Tone="neutral"});
            view.MetricCards.Add(new ViewMetricCardDefinition{Property="SLAAtRiskCount",Label="SLA at risk",Tone="warning"});
            var xml="<Views><View ID='view-id'><Name>Operations KPIs</Name><Controls/><Canvas><Sections><Section Type='Body'><Control LayoutType='Grid'><Columns><Column/><Column/></Columns><Rows><Row><Cells><Cell/><Cell/></Cells></Row></Rows></Control></Section></Sections></Canvas>"+
                "<Sources><Source SourceID='object-id' SourceName='DashboardSummary' ContextType='Primary'><Fields><Field><FieldName>OpenCaseCount</FieldName></Field><Field><FieldName>SLAAtRiskCount</FieldName></Field></Fields></Source></Sources>"+
                "<Events><Event Type='System' SourceType='View'><Name>Init</Name><Handlers><Handler><Actions><Action ID='a' DefinitionID='d' Type='Execute'><Properties><Property><Name>Method</Name><Value>List</Value></Property></Properties></Action></Actions></Handler></Handlers></Event></Events></View></Views>";
            var transformed=ViewMetricCardLayoutDefinition.Apply(xml,view);ViewMetricCardLayoutDefinition.Verify(transformed,view);var document=XDocument.Parse(transformed);
            Assert(document.Descendants("Control").Count(x=>(string)x.Attribute("Type")=="DataLabel")==2,"metric-card data labels emitted");
            Assert(document.Descendants("Result").Count(x=>((string)x.Attribute("TargetName")??string.Empty).StartsWith("dlb"))==2,"metric-card results mapped");
            Assert(document.Descendants("Action").Count()==1,"one metric query");
            Assert(document.Descendants("Color").Count()==1,"neutral card inherits profile color");
            AssertThrows(()=>ViewMetricCardLayoutDefinition.Verify(transformed.Replace("SourceID=\"OpenCaseCount\"","SourceID=\"Wrong\""),view),"source mapping");
            AssertThrows(()=>ViewMetricCardLayoutDefinition.Verify(transformed.Replace("Open cases","Unrelated"),view),"label");
        }

        private static void TestLifecycleComposition()
        {
            var view = NewView("Case Header", "Case", "capture", "CaseNumber", "CurrentStageCode");
            var tracker = new ViewLifecycleDefinition { Name = "Case Lifecycle", Property = "CurrentStageCode" };
            tracker.Stages.Add(new ViewLifecycleStageDefinition { Code = "CAPTURE", Label = "Capture" });
            tracker.Stages.Add(new ViewLifecycleStageDefinition { Code = "INVESTIGATE", Label = "Investigate" });
            tracker.Stages.Add(new ViewLifecycleStageDefinition { Code = "CLOSE", Label = "Close" });
            view.LifecycleTrackers.Add(tracker);
            var xml = "<View><Fields><Field ID='case'><FieldName>CaseNumber</FieldName></Field><Field ID='stage'><FieldName>CurrentStageCode</FieldName></Field></Fields><Controls><Control ID='case-control' Type='TextBox' FieldID='case'><Name>CaseNumber</Name><Properties/></Control><Control ID='stage-control' Type='TextBox' FieldID='stage'><Name>CurrentStageCode</Name><Properties/></Control></Controls><Layout><Control ID='case-control'/><Control ID='stage-control'/></Layout></View>";
            var transformed = ViewLifecycleLayoutDefinition.Apply(xml, view);
            ViewLifecycleLayoutDefinition.Verify(transformed, view);
            var document = XDocument.Parse(transformed);
            var progress = document.Descendants("Control").Single(x => (string)x.Attribute("ID") == "stage-control" && x.Attribute("Type") != null);
            Assert((string)progress.Attribute("Type") == "Progress", "lifecycle property control transformed to native Progress");
            Assert((string)progress.Attribute("FieldID") == "stage", "lifecycle SmartObject field binding preserved");
        }

        private static void TestGuidedJourneyComposition()
        {
            var form = new FormDefinition { Name = "New Case" };
            form.Tabs.Add(new FormTabDefinition { Name = "What happened", Views = new List<string> { "Case Entry" } });
            form.Tabs.Add(new FormTabDefinition { Name = "Evidence", Views = new List<string> { "Evidence" } });
            form.Tabs.Add(new FormTabDefinition { Name = "Review", Views = new List<string> { "Case Review" } });
            form.WorkflowStartButton = new WorkflowStartButtonDefinition { Name = "btnSubmitCase", Text = "Submit case", Tab = "Review" };
            form.MasterDetail = new MasterDetailFormDefinition
            {
                MasterView = "Case Entry",
                MasterKeyProperty = "CaseId",
                Review = new MasterDetailReviewDefinition { View = "Case Review", KeyProperty = "CaseId", Tab = "Review" }
            };
            form.MasterDetail.Details.Add(new MasterDetailChildDefinition { View = "Evidence", ForeignKeyProperty = "CaseId" });
            form.GuidedJourney = new GuidedJourneyDefinition
            {
                Title = "Report a concern",
                Description = "Tell us what happened, attach evidence, and review before submitting."
            };
            form.GuidedJourney.Steps.Add(new GuidedJourneyStepDefinition
            {
                Code = "INCIDENT", Label = "Describe", Title = "What happened?",
                Description = "Describe the concern in your own words.",
                Tab = "What happened", Advance = "continue"
            });
            form.GuidedJourney.Steps.Add(new GuidedJourneyStepDefinition
            {
                Code = "EVIDENCE", Label = "Evidence", Description = "Add any files or supporting details.",
                Tab = "Evidence", Advance = "save"
            });
            form.GuidedJourney.Steps.Add(new GuidedJourneyStepDefinition
            {
                Code = "REVIEW", Label = "Review", Description = "Check the report before submitting it.",
                Tab = "Review", Advance = "submit"
            });

            var xml = "<Forms><Form ID='form-id'><Name>New Case</Name><Controls>" +
                "<Control ID='entry-area' Type='Area'/><Control ID='entry-item' Type='AreaItem'/>" +
                "<Control ID='evidence-area' Type='Area'/><Control ID='evidence-item' Type='AreaItem'/>" +
                "<Control ID='review-area' Type='Area'/><Control ID='review-item' Type='AreaItem'/>" +
                "<Control ID='save-area' Type='Area'/><Control ID='save-item' Type='AreaItem'/>" +
                "<Control ID='submit-area' Type='Area'/><Control ID='submit-item' Type='AreaItem'/>" +
                "<Control ID='save' Type='Button'><Name>btnSave</Name><Properties><Property><Name>Text</Name><Value>Save draft and review</Value></Property></Properties></Control>" +
                "<Control ID='submit' Type='Button'><Name>btnSubmitCase</Name><Properties><Property><Name>Text</Name><Value>Submit case</Value></Property></Properties></Control>" +
                "</Controls><ValidationGroups><ValidationGroup ID='validation-group'><Name>ValidationGroupForEvent</Name></ValidationGroup></ValidationGroups>" +
                "<Panels>" +
                "<Panel ID='p1'><Name>What happened</Name><Areas><Area ID='entry-area'><Items><Item ID='entry-item' ViewName='Case Entry'/></Items></Area></Areas></Panel>" +
                "<Panel ID='p2'><Name>Evidence</Name><Areas><Area ID='evidence-area'><Items><Item ID='evidence-item' ViewName='Evidence'/></Items></Area><Area ID='save-area'><Items><Item ID='save-item'><Canvas><Control ID='save'/></Canvas></Item></Items></Area></Areas></Panel>" +
                "<Panel ID='p3'><Name>Review</Name><Areas><Area ID='review-area'><Items><Item ID='review-item' ViewName='Case Review'/></Items></Area><Area ID='submit-area'><Items><Item ID='submit-item'><Canvas><Control ID='submit'/></Canvas></Item></Items></Area></Areas></Panel>" +
                "</Panels><States><State><Events/></State></States></Form></Forms>";
            var transformed = GuidedJourneyRules.Apply(xml, form, null);
            GuidedJourneyRules.Verify(transformed, form, null);
            var document = XDocument.Parse(transformed);
            Assert(document.Descendants("Control").Count(x =>
                    (string)x.Attribute("Type") == "DataLabel" &&
                    ((string)x.Element("Name") ?? string.Empty).StartsWith(
                        "prgJourneyStep", StringComparison.Ordinal)) == 3 &&
                !document.Descendants("Control").Any(x =>
                    (string)x.Attribute("Type") == "Progress"),
                "guided journey emits one Form-supported textual progress indicator per screen");
            var firstProgress = document.Descendants("Control").Single(x =>
                (string)x.Element("Name") == "prgJourneyStep1");
            Assert(firstProgress.Descendants("Property").Any(x =>
                    (string)x.Element("Name") == "Text" &&
                    (string)x.Element("Value") == "Step 1 of 3: Describe"),
                "guided journey progress indicator states the current position and short label");
            var journeyTextControls = document.Descendants("Control").Where(x =>
                new[] { "Label", "DataLabel" }.Contains((string)x.Attribute("Type")) &&
                new[] { "lblJourneyTitle", "dlbJourneyDescription", "prgJourneyStep",
                    "lblJourneyStepHeading", "dlbJourneyStepDescription" }.Any(prefix =>
                        ((string)x.Element("Name") ?? string.Empty).StartsWith(
                            prefix, StringComparison.Ordinal))).ToList();
            Assert(journeyTextControls.Count == 15 &&
                journeyTextControls.All(control => control.Descendants("Property").Any(property =>
                    (string)property.Element("Name") == "LiteralVal" &&
                    (string)property.Element("DisplayValue") == "false" &&
                    (string)property.Element("NameValue") == "false" &&
                    (string)property.Element("Value") == "false")),
                "guided journey Form-level Label/DataLabel controls emit complete LiteralVal Boolean triples");
            Assert(document.Descendants("Control").Count(x =>
                    ((string)x.Element("Name") ?? string.Empty).StartsWith("lblJourneyTitle", StringComparison.Ordinal)) == 3 &&
                document.Descendants("Control").Count(x =>
                    ((string)x.Element("Name") ?? string.Empty).StartsWith("dlbJourneyDescription", StringComparison.Ordinal)) == 3,
                "guided journey emits its native title and description on every screen");
            var firstScreenHeading = document.Descendants("Control").Single(x =>
                (string)x.Element("Name") == "lblJourneyStepHeading1");
            Assert(firstScreenHeading.Descendants("Property").Any(x =>
                    (string)x.Element("Name") == "Text" &&
                    (string)x.Element("Value") == "What happened?"),
                "guided journey separates the short step label from the content-card title");
            var continueRule = document.Descendants("Event").Single(x => (string)x.Attribute("Type") == "User" &&
                (string)x.Attribute("SourceName") == "btnJourneyContinue1");
            var actions = continueRule.Descendants("Action").ToList();
            Assert(actions.Count == 2 && (string)actions[0].Attribute("Type") == "Validate" &&
                (string)actions[1].Attribute("Type") == "Focus",
                "Continue validates the visible screen before focusing the next step");
            var backRules = document.Descendants("Event").Where(x => (string)x.Attribute("Type") == "User" &&
                ((string)x.Attribute("SourceName") ?? string.Empty).StartsWith("btnJourneyBack", StringComparison.Ordinal)).ToList();
            Assert(backRules.Count == 2 && backRules.All(x => x.Descendants("Action").Count() == 1 &&
                (string)x.Descendants("Action").Single().Attribute("Type") == "Focus"),
                "Back navigation is non-destructive and does not validate");
            var continueButton = document.Descendants("Control").Single(x =>
                (string)x.Attribute("Type") == "Button" &&
                (string)x.Element("Name") == "btnJourneyContinue1");
            var backButton = document.Descendants("Control").First(x =>
                (string)x.Attribute("Type") == "Button" &&
                ((string)x.Element("Name") ?? string.Empty).StartsWith("btnJourneyBack", StringComparison.Ordinal));
            Assert(ReadButtonCellAlignment(document, (string)continueButton.Attribute("ID")) ==
                    FormActionAlignment.Right &&
                ReadButtonCellAlignment(document, (string)backButton.Attribute("ID")) ==
                    FormActionAlignment.Left,
                "guided Continue and Back use native semantic right/left Cell alignment");
            var drifted = XDocument.Parse(transformed);
            RemoveButtonCellAlignment(drifted, (string)continueButton.Attribute("ID"));
            AssertThrows(delegate { GuidedJourneyRules.Verify(
                    drifted.ToString(SaveOptions.DisableFormatting), form, null); },
                "native Table cell alignment");
        }

        private static void TestGuidedJourneyCompletionComposition()
        {
            var form = new FormDefinition { Name = "New Draft Case" };
            form.Tabs.Add(new FormTabDefinition { Name = "Details", Views = new List<string> { "Case Entry" } });
            form.Tabs.Add(new FormTabDefinition { Name = "Evidence", Views = new List<string> { "Evidence" } });
            form.Tabs.Add(new FormTabDefinition { Name = "Review & Finish", Views = new List<string> { "Case Review" } });
            form.CompletionButton = new CompletionButtonDefinition
            {
                Name = "btnFinishDraft",
                Text = "Finish",
                Tab = "Review & Finish",
                MessageTitle = "Draft complete",
                MessageBody = "Your draft is saved. It has not been submitted."
            };
            form.MasterDetail = new MasterDetailFormDefinition
            {
                MasterView = "Case Entry",
                MasterKeyProperty = "CaseId",
                Review = new MasterDetailReviewDefinition
                {
                    View = "Case Review", KeyProperty = "CaseId", Tab = "Review & Finish"
                }
            };
            form.MasterDetail.Details.Add(new MasterDetailChildDefinition { View = "Evidence", ForeignKeyProperty = "CaseId" });
            form.GuidedJourney = new GuidedJourneyDefinition
            {
                Title = "Prepare a case",
                Description = "Complete the screens, save the draft, and review it."
            };
            form.GuidedJourney.Steps.Add(new GuidedJourneyStepDefinition
            {
                Code = "DETAILS", Label = "Details", Description = "Describe the case.",
                Tab = "Details", Advance = "continue"
            });
            form.GuidedJourney.Steps.Add(new GuidedJourneyStepDefinition
            {
                Code = "EVIDENCE", Label = "Evidence", Description = "Add supporting records.",
                Tab = "Evidence", Advance = "save"
            });
            form.GuidedJourney.Steps.Add(new GuidedJourneyStepDefinition
            {
                Code = "REVIEW", Label = "Review", Description = "Review the saved draft.",
                Tab = "Review & Finish", Advance = "complete"
            });

            var xml = "<Forms><Form ID='form-id'><Name>New Draft Case</Name><Controls>" +
                "<Control ID='entry-area' Type='Area'/><Control ID='entry-item' Type='AreaItem'/>" +
                "<Control ID='evidence-area' Type='Area'/><Control ID='evidence-item' Type='AreaItem'/>" +
                "<Control ID='review-area' Type='Area'/><Control ID='review-item' Type='AreaItem'/>" +
                "<Control ID='save-area' Type='Area'/><Control ID='save-item' Type='AreaItem'/>" +
                "<Control ID='save' Type='Button'><Name>btnSave</Name><Properties><Property><Name>Text</Name><Value>Save draft and review</Value></Property></Properties></Control>" +
                "</Controls><ValidationGroups><ValidationGroup ID='validation-group'><Name>ValidationGroupForEvent</Name></ValidationGroup></ValidationGroups>" +
                "<Panels>" +
                "<Panel ID='p1'><Name>Details</Name><Areas><Area ID='entry-area'><Items><Item ID='entry-item' ViewName='Case Entry'/></Items></Area></Areas></Panel>" +
                "<Panel ID='p2'><Name>Evidence</Name><Areas><Area ID='evidence-area'><Items><Item ID='evidence-item' ViewName='Evidence'/></Items></Area><Area ID='save-area'><Items><Item ID='save-item'><Canvas><Control ID='save'/></Canvas></Item></Items></Area></Areas></Panel>" +
                "<Panel ID='p3'><Name>Review &amp; Finish</Name><Areas><Area ID='review-area'><Items><Item ID='review-item' ViewName='Case Review'/></Items></Area></Areas></Panel>" +
                "</Panels><States><State><Events/></State></States></Form></Forms>";
            var transformed = GuidedJourneyRules.Apply(xml, form, null);
            GuidedJourneyRules.Verify(transformed, form, null);
            var document = XDocument.Parse(transformed);
            var finish = document.Descendants("Control").Single(x =>
                (string)x.Attribute("Type") == "Button" &&
                (string)x.Element("Name") == "btnFinishDraft");
            Assert(finish.Descendants("Property").Any(x =>
                (string)x.Element("Name") == "ButtonStyle" &&
                (string)x.Element("Value") == "mainaction"),
                "workflow-free completion is the final primary action");
            var finishRule = document.Descendants("Event").Single(x =>
                (string)x.Attribute("Type") == "User" &&
                (string)x.Attribute("SourceName") == "btnFinishDraft");
            Assert(finishRule.Descendants("Action").Count() == 1 &&
                (string)finishRule.Descendants("Action").Single().Attribute("Type") == "ShowMessage",
                "workflow-free completion is an explicit native saved-draft confirmation");
            Assert(document.Descendants("Event").Any(x =>
                (string)x.Attribute("Type") == "System" &&
                (string)x.Attribute("SourceID") == (string)finish.Attribute("ID") &&
                (string)x.Element("Name") == "OnClick"),
                "workflow-free completion retains the Designer-hydratable system event");
            Assert(ReadButtonCellAlignment(document, (string)finish.Attribute("ID")) ==
                FormActionAlignment.Right,
                "workflow-free Finish uses native right-aligned Table-cell styling");
        }

        private static void TestWorkflowStartActionAlignment()
        {
            var definition = new FormDefinition { Name = "Submit Probe" };
            definition.Views.Add("Review View");
            definition.Tabs.Add(new FormTabDefinition
            {
                Name = "Review",
                Views = new List<string> { "Review View" }
            });
            definition.WorkflowStartButton = new WorkflowStartButtonDefinition
            {
                Name = "btnSubmitCase", Text = "Submit case", Tab = "Review"
            };
            var xml = "<Forms><Form ID='form'><Name>Submit Probe</Name><Controls>" +
                "<Control ID='old-panel' Type='Panel'><Name>Old</Name><Properties/></Control>" +
                "<Control ID='view-area' Type='Area'><Name>View Area</Name><Properties/></Control>" +
                "<Control ID='view-item' Type='AreaItem'><Name>Review View</Name><Properties/></Control>" +
                "</Controls><Panels><Panel ID='old-panel'><Name>Old</Name><Areas>" +
                "<Area ID='view-area'><Items><Item ID='view-item' ViewID='view-id' ViewName='Review View'/></Items></Area>" +
                "</Areas></Panel></Panels><States><State><Events/></State></States></Form></Forms>";
            var transformed = FormLayoutDefinition.Apply(xml, definition, null,
                new Dictionary<string, string>(), new Dictionary<Guid, ResolvedHeaderControlTransfer>());
            FormLayoutDefinition.Verify(transformed, definition, null,
                new Dictionary<string, string>(), new Dictionary<Guid, ResolvedHeaderControlTransfer>());
            var document = XDocument.Parse(transformed);
            var submit = document.Descendants("Control").Single(x =>
                (string)x.Attribute("Type") == "Button" &&
                (string)x.Element("Name") == "btnSubmitCase");
            Assert(ReadButtonCellAlignment(document, (string)submit.Attribute("ID")) ==
                FormActionAlignment.Right,
                "workflow Submit uses native right-aligned Table-cell styling");
            RemoveButtonCellAlignment(document, (string)submit.Attribute("ID"));
            AssertThrows(delegate
            {
                FormLayoutDefinition.Verify(document.ToString(SaveOptions.DisableFormatting),
                    definition, null, new Dictionary<string, string>(),
                    new Dictionary<Guid, ResolvedHeaderControlTransfer>());
            }, "native Table cell alignment");
        }

        private static void TestFormControlAvailability()
        {
            const string formWithProgress =
                "<Forms><Form ID='form'><Controls>" +
                "<Control ID='progress' Type='Progress'><Name>prgJourneyStep1</Name></Control>" +
                "<Control ID='cell' Type='Cell'><Name>Action Cell</Name><Styles>" +
                "<Style IsDefault='True'><Text><Align>Right</Align></Text></Style>" +
                "</Styles></Control></Controls></Form></Forms>";
            var flags = new Dictionary<string, string>(StringComparer.OrdinalIgnoreCase)
            {
                { "Progress", "UnavailableOnFormLevel" },
                { "Cell", "None" }
            };
            AssertThrows(delegate
            {
                SmartFormsManager.VerifyFormControlAvailability(
                    formWithProgress, "Availability Probe", flags);
            }, "UnavailableOnFormLevel");

            const string formWithSupportedControls =
                "<Forms><Form ID='form'><Controls>" +
                "<Control ID='progress' Type='DataLabel'><Name>prgJourneyStep1</Name></Control>" +
                "<Control ID='cell' Type='Cell'><Name>Action Cell</Name><Styles>" +
                "<Style IsDefault='True'><Text><Align>Right</Align></Text></Style>" +
                "</Styles></Control></Controls></Form></Forms>";
            flags["DataLabel"] = "None";
            SmartFormsManager.VerifyFormControlAvailability(
                formWithSupportedControls, "Availability Probe", flags);
        }

        private static void TestFormBooleanControlProperties()
        {
            var metadata = SmartFormsManager.ReadBooleanControlProperties(
                "<Properties><Prop ID='Title' type='string'/>" +
                "<Prop ID='IsVisible' type='bool'><Value>true</Value></Prop></Properties>");
            Assert(metadata.SetEquals(new[] { "IsVisible" }),
                "installed control metadata identifies Boolean properties");
            var booleanProperties = new Dictionary<string, ISet<string>>(StringComparer.OrdinalIgnoreCase)
            {
                { "Panel", metadata }
            };
            const string malformed =
                "<Forms><Form ID='form'><Controls><Control ID='review' Type='Panel'>" +
                "<Name>Review</Name><Properties><Property><Name>IsVisible</Name>" +
                "<DisplayValue>false</DisplayValue><NameValue/><Value>false</Value>" +
                "</Property></Properties></Control></Controls></Form></Forms>";
            AssertThrows(delegate
            {
                SmartFormsManager.VerifyFormBooleanControlProperties(
                    malformed, "Boolean Probe", booleanProperties);
            }, "Boolean DisplayValue/NameValue/Value triple");

            var panel = XElement.Parse(
                "<Control ID='review' Type='Panel'><Name>Review</Name><Properties/></Control>");
            MasterDetailRules.SetElementProperty(panel, "IsVisible", "false");
            var valid = "<Forms><Form ID='form'><Controls>" +
                panel.ToString(SaveOptions.DisableFormatting) +
                "</Controls></Form></Forms>";
            SmartFormsManager.VerifyFormBooleanControlProperties(
                valid, "Boolean Probe", booleanProperties);
            var property = panel.Descendants("Property").Single();
            Assert((string)property.Element("DisplayValue") == "false" &&
                (string)property.Element("NameValue") == "false" &&
                (string)property.Element("Value") == "false",
                "master-detail review visibility emits a complete Boolean property triple");

            const string labelMetadata =
                "<Properties><Prop ID='LiteralVal' type='bool'>" +
                "<InitialValue>false</InitialValue></Prop></Properties>";
            var initial = SmartFormsManager.ReadInitialBooleanControlProperties(labelMetadata);
            Assert(initial.SetEquals(new[] { "LiteralVal" }),
                "installed control metadata identifies design-time initialized Boolean properties");
            var labelBooleans = new Dictionary<string, ISet<string>>(StringComparer.OrdinalIgnoreCase)
            {
                { "Label", SmartFormsManager.ReadBooleanControlProperties(labelMetadata) }
            };
            var initialLabelBooleans = new Dictionary<string, ISet<string>>(StringComparer.OrdinalIgnoreCase)
            {
                { "Label", initial }
            };
            const string missingInitial =
                "<Forms><Form ID='form'><Controls><Control ID='title' Type='Label'>" +
                "<Name>Title</Name><Properties><Property><Name>Text</Name><Value>Title</Value>" +
                "</Property></Properties></Control></Controls></Form></Forms>";
            AssertThrows(delegate
            {
                SmartFormsManager.VerifyFormBooleanControlProperties(
                    missingInitial, "Boolean Probe", labelBooleans, initialLabelBooleans);
            }, "metadata-initialized Boolean property");

            const string completeInitial =
                "<Forms><Form ID='form'><Controls><Control ID='title' Type='Label'>" +
                "<Name>Title</Name><Properties><Property><Name>LiteralVal</Name>" +
                "<DisplayValue>false</DisplayValue><NameValue>false</NameValue><Value>false</Value>" +
                "</Property></Properties></Control></Controls></Form></Forms>";
            SmartFormsManager.VerifyFormBooleanControlProperties(
                completeInitial, "Boolean Probe", labelBooleans, initialLabelBooleans);
        }

        private static void TestTypedFlatFormViewOrdering()
        {
            var definition = new FormDefinition { Name = "Typed Layout" };
            definition.Views.AddRange(new[] { "Summary", "Details" });
            definition.ViewTitles.Add("Summary", "Summary caption");
            var form = new SourceCode.Forms.Authoring.Form("Typed Layout", "Typed Layout");
            var panel = form.Panels.Add("Main");
            foreach (var name in definition.Views.AsEnumerable().Reverse())
            {
                var view = new SourceCode.Forms.Authoring.View(name, name);
                var area = panel.Areas.Add();
                var item = area.Items.Add(view);
                item.ViewName = name;
                var control = new SourceCode.Forms.Authoring.Control(name, "AreaItem") { Guid = item.Guid };
                form.Controls.Add(control);
            }
            FormLayoutDefinition.ConfigureGeneratedLayout(form, definition);
            var xml = form.ToXml();
            FormLayoutDefinition.Verify(xml, definition, null,
                new Dictionary<string, string>(), new Dictionary<Guid, ResolvedHeaderControlTransfer>());

            var listClick = new SourceCode.Forms.Authoring.Eventing.Event
            {
                Name = "ListClick",
                SourceName = "Summary",
                InstanceGuid = form.Panels[0].Areas[0].Items[0].Guid,
                SourceType = SourceCode.Forms.Authoring.Eventing.EventSourceType.View,
                EventType = SourceCode.Forms.Authoring.Eventing.EventType.User
            };
            var handler = new SourceCode.Forms.Authoring.Eventing.Handler();
            var read = new SourceCode.Forms.Authoring.Eventing.Action
            {
                ActionType = SourceCode.Forms.Authoring.Eventing.ActionType.Execute
            };
            read.Properties.Add(new SourceCode.Forms.Authoring.Property("Method", "Read"));
            handler.Actions.Add(read);
            listClick.Handlers.Add(handler);
            form.Events.Add(listClick);
            definition.ListClickTabNavigation.Add(new ListClickTabNavigationDefinition { SourceView = "Summary", TargetTab = "Second" });
            definition.Tabs.Add(new FormTabDefinition { Name = "First", Views = new List<string> { "Summary" } });
            definition.Tabs.Add(new FormTabDefinition { Name = "Second", Views = new List<string> { "Details" } });
            FormLayoutDefinition.ConfigureGeneratedLayout(form, definition);
            FormLayoutDefinition.Verify(form.ToXml(), definition, null,
                new Dictionary<string, string>(), new Dictionary<Guid, ResolvedHeaderControlTransfer>());
        }

        private static void TestFlatFormViewOrdering()
        {
            var definition = new FormDefinition { Name = "Operations" };
            definition.Views.Add("KPIs");
            definition.Views.Add("Chart");
            definition.Views.Add("Chart Data");
            var xml = "<Forms><Form ID='form'><Controls>" +
                "<Control ID='kpis' Type='AreaItem'><Properties/></Control>" +
                "<Control ID='chart' Type='AreaItem'><Properties/></Control>" +
                "<Control ID='data' Type='AreaItem'><Properties/></Control>" +
                "</Controls><Panels><Panel><Areas>" +
                "<Area><Items><Item ID='data' ViewID='3' ViewName='Chart Data'/></Items></Area>" +
                "<Area><Items><Item ID='chart' ViewID='2' ViewName='Chart'/></Items></Area>" +
                "<Area><Items><Item ID='kpis' ViewID='1' ViewName='KPIs'/></Items></Area>" +
                "</Areas></Panel></Panels></Form></Forms>";
            var transformed = FormLayoutDefinition.Apply(xml, definition, null,
                new Dictionary<string, string>(), new Dictionary<Guid, ResolvedHeaderControlTransfer>());
            FormLayoutDefinition.Verify(transformed, definition, null,
                new Dictionary<string, string>(), new Dictionary<Guid, ResolvedHeaderControlTransfer>());
            var actual = XDocument.Parse(transformed).Descendants("Item").Select(x => (string)x.Attribute("ViewName")).ToList();
            Assert(actual.SequenceEqual(definition.Views), "flat Form areas follow manifest order");
        }

        private static void TestHiddenPropertyComposition()
        {
            foreach (var type in new[] { "list", "content", "capture-list" })
            {
                var lines = NewView("Lines", "Line", type, "LineId", "Item");
                ViewPresentationDefinition.CheckHiddenProperties(lines);
                lines.HiddenProperties.Add("LineId");
                if (type == "capture-list") ViewPresentationDefinition.CheckHiddenProperties(lines);
                else AssertThrows(() => ViewPresentationDefinition.CheckHiddenProperties(lines), "\"selectionOnly\": [\"LineId\"]");
            }
            var view = NewView("Case Entry", "Case", "capture", "CaseId", "Title");
            view.Options.Add("labels-left");
            view.HiddenProperties.Add("CaseId");
            view.PropertyLabels["Title"] = "Case title";
            var xml = "<View><Fields><Field ID='case-id'><FieldName>CaseId</FieldName></Field><Field ID='title'><FieldName>Title</FieldName></Field></Fields><Controls>" +
                "<Control ID='case-label' Type='Label'><Properties><Property><Name>Text</Name><Value>Case Id</Value></Property></Properties></Control>" +
                "<Control ID='case-control' Type='TextBox' FieldID='case-id'><Properties/></Control>" +
                "<Control ID='title-label' Type='Label'><Properties><Property><Name>Text</Name><Value>Title</Value></Property></Properties></Control>" +
                "<Control ID='title-control' Type='TextBox' FieldID='title'><Properties/></Control></Controls>" +
                "<Canvas><Sections><Section Type='Body'><Control LayoutType='Grid'><Columns><Column ID='column-1'/><Column ID='column-2'/></Columns><Rows>" +
                "<Row><Cells><Cell><Control ID='case-label'/></Cell><Cell><Control ID='case-control'/></Cell></Cells></Row>" +
                "<Row><Cells><Cell><Control ID='title-label'/></Cell><Cell><Control ID='title-control'/></Cell></Cells></Row>" +
                "</Rows></Control></Section></Sections></Canvas></View>";
            var transformed = ViewPresentationDefinition.Apply(xml, view, false, false);
            ViewPresentationDefinition.Verify(transformed, view, false, false);
            var document = XDocument.Parse(transformed);
            Assert(!document.Descendants("Row").Any(row => row.Descendants("Control").Any(control => (string)control.Attribute("ID") == "case-control")), "hidden property row removed");
            Assert(document.Descendants("Row").Any(row => row.Descendants("Control").Any(control => (string)control.Attribute("ID") == "title-control")), "visible property row retained");
            Assert(document.Descendants("Control").Any(control => (string)control.Attribute("ID") == "title-label" && control.Descendants("Property").Any(property => (string)property.Element("Name") == "Text" && (string)property.Element("Value") == "Case title:")), "friendly property label and default colon applied");
        }

        private static void TestResponsiveGroupedItemView()
        {
            var view = NewView("Public Intake", "Submission", "capture", "EmailAddress", "PhoneNumber", "Narrative", "NDAAccepted");
            Assert(view.LayoutColumns == 2 && view.Responsive &&
                !view.Options.Contains("labels-left", StringComparer.OrdinalIgnoreCase) &&
                view.Options.Contains("colon-labels", StringComparer.OrdinalIgnoreCase),
                "two-column label-above responsive Item View defaults");
            view.RequiredProperties.Add("EmailAddress");
            view.RequiredProperties.Add("NDAAccepted");
            view.Methods.Add("Create");
            view.Validations.Add(new FieldValidationDefinition
            {
                Property = "EmailAddress", Required = true, MinLength = 6, MaxLength = 120,
                Format = "email", Message = "Enter a valid email address.",
                ValidationPatternGuid = Guid.Parse("aaaaaaaa-aaaa-aaaa-aaaa-aaaaaaaaaaaa"),
                ValidationPatternName = "K2Skills.PublicIntake.EmailAddress"
            });
            view.Validations.Add(new FieldValidationDefinition { Property = "Narrative", MaxLength = 2000 });
            view.Validations.Add(new FieldValidationDefinition
            {
                Property = "NDAAccepted", Required = true, MustBeTrue = true
            });
            view.PropertyLabels["EmailAddress"] = "Email address";
            view.PropertyLabels["Narrative"]="What happened?";
            view.Sections.Add(new ViewSectionDefinition { Title = "Contact", Subtitle="Best way to reach you", Properties = new List<string> { "EmailAddress", "PhoneNumber" } });
            view.Sections.Add(new ViewSectionDefinition { Title = "Report", Properties = new List<string> { "Narrative", "NDAAccepted" } });
            view.Help.Add(new ViewHelpDefinition { Property = "NDAAccepted", LinkText = "Read the NDA", Title = "NDA", Body = "Approved terms." });

            var fields = new XElement("Fields");
            var controls = new XElement("Controls", ControlDefinition("body", "Table", null),
                ControlDefinition("column-1", "Column", "50%"), ControlDefinition("column-2", "Column", "50%"));
            var rows = new XElement("Rows");
            var names = new[] { "EmailAddress", "PhoneNumber", "Narrative", "NDAAccepted" };
            var types = new[] { "TextArea", "TextBox", "TextArea", "CheckBox" };
            XElement currentCells = null;
            for (var i = 0; i < names.Length; i++)
            {
                var key = "p" + i;
                var field = new XElement("Field", new XAttribute("ID", "field-" + key), new XElement("FieldName", names[i]));
                var labelControl = FieldControlDefinition("label-" + key, "Label", "field-" + key);
                if (i < 2)
                {
                    // Native SmartBox labels are unbound and named using captions,
                    // while both properties can occupy the same generated row.
                    var caption = i == 0 ? "Email Address" : "Phone Number";
                    field.Add(new XElement("Name", caption), new XElement("FieldDisplayName", caption));
                    labelControl.Attributes("FieldID").Remove();
                    labelControl.SetElementValue("Name", caption + " Label");
                }
                fields.Add(field);
                controls.Add(labelControl);
                controls.Add(FieldControlDefinition("input-" + key, types[i], "field-" + key));
                if (i % 2 == 0)
                {
                    currentCells = new XElement("Cells");
                    rows.Add(new XElement("Row", new XAttribute("ID", "row-" + key), currentCells));
                }
                currentCells.Add(new XElement("Cell",
                    new XElement("Control", new XAttribute("ID", "label-" + key)),
                    new XElement("Control", new XAttribute("ID", "input-" + key))));
            }
            var xml = new XDocument(new XElement("View", new XAttribute("ID", "view-id"),
                new XElement("Name", view.Name), fields, controls,
                new XElement("Canvas", new XElement("Sections", new XElement("Section", new XAttribute("Type", "Body"),
                    new XElement("Control", new XAttribute("ID", "body"), new XAttribute("LayoutType", "Grid"),
                        new XElement("Columns",
                            new XElement("Column", new XAttribute("ID", "column-1"), new XAttribute("Size", "50%")),
                            new XElement("Column", new XAttribute("ID", "column-2"), new XAttribute("Size", "50%"))), rows)))),
                new XElement("States", new XElement("State", new XElement("Events",
                    new XElement("Event", new XElement("Handlers", new XElement("Handler",
                        new XElement("Actions", new XElement("Action",
                            new XAttribute("ID", "create-action"), new XAttribute("Type", "Execute"),
                            new XElement("Properties",
                                new XElement("Property", new XElement("Name", "Method"),
                                    new XElement("Value", "Create"))))))))))))).ToString(SaveOptions.DisableFormatting);

            var transformed = ViewPresentationDefinition.Apply(xml, view, false, false);
            ViewPresentationDefinition.Verify(transformed, view, false, false);
            Assert(transformed.Contains("What happened?") && !transformed.Contains("What happened?:"),"question punctuation");
            Assert(transformed.Contains("Best way to reach you"),"section subtitle rendered");
            var fixture=XDocument.Parse(transformed);
            var capture=fixture.Descendants("View").Single();
            if(capture.Attribute("ID")==null)capture.SetAttributeValue("ID","capture-id");
            if(capture.Element("Name")==null)capture.AddFirst(new XElement("Name","Capture"));
            if(capture.Element("Events")==null)capture.Add(new XElement("Events"));
            view.Guidance.Add(new GuidanceDefinition {Name="Warning",Property="EmailAddress",Value="example",Text="Check address"});
            var conditional=new ConditionalFieldDefinition {Property="EmailAddress",Value="other",Target="Narrative",WhenHidden="retain",RequiredWhenVisible=true};
            view.ConditionalFields.Add(conditional);
            RuntimeState.ValidateFields(view);
            Assert(view.RequiredProperties.Contains("Narrative"),"mandatory visible field");
            view.ConditionalFields.Add(conditional);
            AssertThrows(delegate {RuntimeState.ValidateFields(view);},"conflicting conditional");
            view.ConditionalFields.RemoveAt(1);
            conditional.Property="Narrative";
            AssertThrows(delegate {RuntimeState.ValidateFields(view);},"Cyclic");
            conditional.Property="EmailAddress";
            var expanded=RuntimeState.View(fixture.ToString(),view,true);
            RuntimeState.VerifyView(expanded,view,true);
            AssertThrows(delegate { RuntimeState.VerifyView(expanded.Replace("Type=\"Else\"",""),view,true); },"guidance branches");
            AssertThrows(delegate {RuntimeState.VerifyView(expanded.Replace(">other<",">never<"),view,true);},"guidance branches");
            view.ConditionalFields.Clear();
            view.RequiredProperties.Remove("Narrative");
            var section=view.Sections[0];
            section.VisibleWhen=new SectionCondition {Property="Narrative",Value="Yes",WhenHidden="retain",
                RequiredWhenVisible=new List<string>{"EmailAddress","PhoneNumber"}};
            RuntimeState.ValidateFields(view);
            var grouped=RuntimeState.View(fixture.ToString(),view,false);
            RuntimeState.VerifyView(grouped,view,false);
            Assert(grouped.Contains("Section Subtitle") && view.RequiredProperties.Contains("PhoneNumber"),"section condition");
            var changed=XDocument.Parse(grouped);
            var sectionId=(string)changed.Descendants("Control").Single(c=>(string)c.Element("Name")=="Contact Section Header").Attribute("ID");
            var parameters=changed.Descendants("Parameter").Where(p=>(string)p.Attribute("TargetPath")==sectionId).ToList();
            Assert(parameters.Count==4,"one section comparison per event");
            parameters[0].Element("SourceValue").Value="broken";
            AssertThrows(delegate {RuntimeState.VerifyView(changed.ToString(),view,false);},"guidance branches");
            section.VisibleWhen.RequiredWhenVisible.Add("Narrative");
            AssertThrows(delegate {RuntimeState.ValidateFields(view);},"Invalid conditional section");
            section.VisibleWhen=null;
            view.RequiredProperties.Remove("PhoneNumber");
            var calc=new CalculationDefinition {Name="Amount",Label="Amount",Operation="Multiply",Left="PhoneNumber",Right="EmailAddress"};
            view.CalculatedFields.Add(calc);
            RuntimeState.ValidateFields(view);
            AssertThrows(delegate {RuntimeState.View(fixture.ToString(),view,false);},"numeric calculation input");
            foreach(var field in fixture.Descendants("Field"))field.SetAttributeValue("DataType","Decimal");
            foreach(var operation in new[]{"Multiply","Add","Subtract"})
            {
                calc.Operation=operation;
                var calculated=RuntimeState.View(fixture.ToString(),view,false);
                RuntimeState.VerifyView(calculated,view,false);
                AssertThrows(delegate {RuntimeState.VerifyView(calculated.Replace("ExpressionID=", "Unbound="),view,false);},"calculated field");
            }
            calc.Operation="Script";
            AssertThrows(delegate {RuntimeState.ValidateFields(view);},"Invalid calculated field");
            view.CalculatedFields.Clear();
            Assert(expanded.Contains("OnChange") && expanded.Contains("ElseLogicalHandler") && expanded.Contains("Type=\"Else\""),"native conditional guidance");
            AssertThrows(delegate { RuntimeState.View(expanded,view,true); },"duplicate control");
            var document = XDocument.Parse(transformed);
            Assert((string)document.Descendants("Control").Single(x => (string)x.Attribute("ID") == "input-p0" && x.Attribute("Type") != null).Attribute("Type") == "TextBox",
                "email Memo input promoted to TextBox");
            Assert(document.Descendants("Control").Single(x => (string)x.Attribute("ID") == "body" && x.Attribute("Type") != null).Descendants("Property")
                .Any(x => (string)x.Element("Name") == "IsResponsive" && (string)x.Element("Value") == "true"), "body Table responsive");
            Assert(document.Descendants("Control").Single(x => (string)x.Attribute("ID") == "label-p0" && x.Attribute("Type") != null).Descendants("Property")
                .Any(x => (string)x.Element("Name") == "Text" && (string)x.Element("Value") == "Email address:"), "label-above custom label keeps colon suffix");
            var generatedRowNames = document.Descendants("Control").Where(x =>
                (string)x.Attribute("Type") == "Row" &&
                (((string)x.Element("Name")) ?? string.Empty).StartsWith("Label Above Row ", StringComparison.Ordinal))
                .Select(x => (string)x.Element("Name")).ToList();
            Assert(generatedRowNames.Count > 0 &&
                generatedRowNames.Count == generatedRowNames.Distinct(StringComparer.OrdinalIgnoreCase).Count(),
                "label-above generated Row control names are unique");
            Assert(document.Descendants("Cell").Any(cell =>
                cell.Descendants("Control").Any(x => (string)x.Attribute("ID") == "label-p0") &&
                cell.Descendants("Control").Any(x => (string)x.Attribute("ID") == "input-p0")), "email label and input share one label-above cell");
            var emailControl = document.Descendants("Control").Single(x =>
                (string)x.Attribute("ID") == "input-p0" && x.Attribute("Type") != null);
            Assert(emailControl.Descendants("Property").Any(x =>
                (string)x.Element("Name") == "MaxLength" && (string)x.Element("Value") == "120"),
                "email maximum length applied");
            Assert(emailControl.Descendants("Property").Any(x =>
                (string)x.Element("Name") == "ValidationPattern" &&
                (string)x.Element("Value") == "aaaaaaaa-aaaa-aaaa-aaaa-aaaaaaaaaaaa"),
                "email validation pattern applied");
            var validationGroup = document.Descendants("ValidationGroup").Single(x =>
                (string)x.Element("Name") == FieldValidationDefinitionXml.GroupName);
            Assert(validationGroup.Descendants("ValidationGroupControl").Any(x =>
                (string)x.Attribute("ControlID") == "input-p3" &&
                x.Element("Conditions") != null &&
                x.Descendants("Equals").Any(e => e.Elements("Item").All(i =>
                    (string)i.Attribute("DataType") == "Boolean"))),
                "must-be-true checkbox condition applied with native Boolean expression");
            var createAction = document.Descendants("Action").Single(x =>
                (string)x.Attribute("ID") == "create-action");
            var preceding = createAction.ElementsBeforeSelf("Action").Last();
            Assert((string)preceding.Attribute("Type") == "Validate" &&
                ReadActionProperty(preceding, "GroupID") == (string)validationGroup.Attribute("ID"),
                "field-validation group runs before Create");
            Assert(document.Descendants("Cell").Single(cell =>
                cell.Descendants("Control").Any(x => (string)x.Attribute("ID") == "input-p2")).Attribute("ColumnSpan").Value == "2",
                "narrative TextArea spans both label-above columns");
            var helpButton = document.Descendants("Control").Single(x =>
                (string)x.Attribute("Type") == "Button" &&
                (string)x.Element("Name") == "NDAAccepted More Info");
            Assert((string)helpButton.Descendants("Property").Single(x => (string)x.Element("Name") == "Text").Element("Value") == "Read the NDA",
                "NDA More info button created");
            Assert(document.Descendants("Event").Count(x =>
                (string)x.Attribute("SourceID") == (string)helpButton.Attribute("ID") &&
                (string)x.Element("Name") == "OnClick") == 1, "NDA help uses the Button OnClick event");
            Assert(document.Descendants("Action").Any(x => (string)x.Attribute("Type") == "ShowMessage"), "NDA help popup rule created");
            Assert(document.Descendants("Control").Count(x => (string)x.Attribute("Type") == "Label" &&
                (((string)x.Element("Name")) ?? string.Empty).EndsWith("Section Header", StringComparison.Ordinal)) == 2, "section headers created");
        }

        private static void TestGovernedLookupValidationComposition()
        {
            var view = NewView("Country Entry", "Country Entry", "capture", "CountryCode");
            view.Methods.Add("Create");
            view.LookupControls.Add(new LookupControlDefinition
            {
                Property = "CountryCode",
                Lookup = "Country"
            });
            view.LookupRequiredProperties.Add("CountryCode");
            view.RequiredProperties.Add("CountryCode");
            view.Validations.Add(new FieldValidationDefinition
            {
                Property = "CountryCode",
                Required = true,
                MinLength = 2,
                MaxLength = 2,
                Pattern = "[A-Z]{2}",
                Message = "Choose a valid country."
            });
            var document = new XDocument(new XElement("View", new XAttribute("ID", "country-view"),
                new XElement("Name", view.Name),
                new XElement("Fields", TestField("country-field", "CountryCode", "Text")),
                new XElement("Controls", FieldControlDefinition("country-control", "DropDown", "country-field")),
                new XElement("Events", TestMethodEvent("country-create-event",
                    TestViewAction("71000000-0000-0000-0000-000000000010",
                        Guid.Parse("71000000-0000-0000-0000-000000000001"),
                        view.Name, "Create", null, false)))));
            FieldValidationDefinitionXml.Apply(document, view);
            FieldValidationDefinitionXml.Verify(document, view);
            var control = document.Descendants("Control").Single(x =>
                (string)x.Attribute("ID") == "country-control");
            Assert(!control.Descendants("Property").Any(x =>
                new[] { "MaxLength", "ValidationPattern" }.Contains(
                    (string)x.Element("Name"), StringComparer.OrdinalIgnoreCase)),
                "governed lookup retains its declared text contract without TextBox-only properties");
            var group = document.Descendants("ValidationGroup").Single(x =>
                (string)x.Element("Name") == FieldValidationDefinitionXml.GroupName);
            Assert(group.Descendants("ValidationGroupControl").Any(x =>
                (string)x.Attribute("ControlID") == "country-control" &&
                (string)x.Attribute("IsRequired") == "True"),
                "governed lookup remains required in native validation");
            Assert(FieldValidationDefinitionXml.SatisfiesTextConstraint("AE", view.Validations[0]) &&
                !FieldValidationDefinitionXml.SatisfiesTextConstraint("ARE", view.Validations[0]) &&
                !FieldValidationDefinitionXml.SatisfiesTextConstraint("ae", view.Validations[0]),
                "governed lookup domain values satisfy declared length and pattern constraints");
        }

        private static void TestLabelAboveHiddenCellComposition()
        {
            var view = NewView("Contact Demo", "Contact", "capture", "TechnicalId", "DisplayName");
            view.HiddenProperties.Add("TechnicalId");
            view.PropertyLabels["DisplayName"] = "Display name";
            var xml = "<View><Fields><Field ID='technical-field'><FieldName>TechnicalId</FieldName></Field><Field ID='name-field'><FieldName>DisplayName</FieldName></Field></Fields><Controls>" +
                "<Control ID='technical-label' Type='Label'><Name>TechnicalId Label</Name><Properties><Property><Name>Text</Name><Value>Technical Id:</Value></Property></Properties></Control>" +
                "<Control ID='technical-input' Type='TextBox' FieldID='technical-field'><Name>TechnicalId Text Box</Name><Properties/></Control>" +
                "<Control ID='name-label' Type='Label'><Name>DisplayName Label</Name><Properties><Property><Name>Text</Name><Value>Display Name:</Value></Property></Properties></Control>" +
                "<Control ID='name-input' Type='TextBox' FieldID='name-field'><Name>DisplayName Text Box</Name><Properties/></Control></Controls>" +
                "<Canvas><Sections><Section Type='Body'><Control LayoutType='Grid'><Columns><Column ID='column-1'/><Column ID='column-2'/></Columns><Rows>" +
                "<Row><Cells><Cell><Control ID='technical-label'/><Control ID='technical-input'/></Cell><Cell><Control ID='name-label'/><Control ID='name-input'/></Cell></Cells></Row>" +
                "</Rows></Control></Section></Sections></Canvas></View>";
            var transformed = ViewPresentationDefinition.Apply(xml, view, false, false);
            ViewPresentationDefinition.Verify(transformed, view, false, false);
            var document = XDocument.Parse(transformed);
            Assert(!document.Descendants("Cell").Any(x => x.Descendants("Control").Any(c => (string)c.Attribute("ID") == "technical-input")),
                "hidden label-above property removes only its cell");
            Assert(document.Descendants("Cell").Any(x => x.Descendants("Control").Any(c => (string)c.Attribute("ID") == "name-input")),
                "adjacent visible label-above property is preserved");
            Assert(document.Descendants("Control").Single(x => (string)x.Attribute("ID") == "name-label" && x.Attribute("Type") != null)
                .Descendants("Property").Any(x => (string)x.Element("Name") == "Text" && (string)x.Element("Value") == "Display name:"),
                "label-above friendly label retains the colon suffix");
        }

        private static void TestEditableListHiddenPropertyComposition()
        {
            var view = NewView("Evidence", "Evidence", "capture-list", "First", "Middle", "Last");
            view.HiddenProperties.Add("Middle");
            var source = EditableListXml(false);
            var transformed = ViewPresentationDefinition.Apply(source, view, false, false);
            ViewPresentationDefinition.Verify(transformed, view, false, false);

            var document = XDocument.Parse(transformed);
            var body = document.Descendants("Section").Single(x => (string)x.Attribute("Type") == "Body").Element("Control");
            var rows = body.Element("Rows").Elements("Row").ToList();
            var columns = body.Element("Columns").Elements("Column").ToList();
            Assert(rows.Count == 4, "editable-list Header, Display, Footer, and Edit rows retained");
            Assert(rows.All(row => row.Element("Cells").Elements("Cell").Count() == 2), "editable-list template cells reduced from three to two");
            Assert(columns.Count == 2, "editable-list columns reduced from three to two");
            Assert(document.Descendants("Control").Count(control => (string)control.Attribute("Type") == "Column") == 2,
                "editable-list Column control definitions reduced from three to two");
            Assert(document.Descendants("Control").Count(control => (string)control.Attribute("Type") == "Cell") == 8,
                "editable-list Cell control definitions reduced from twelve to eight");
            Assert(columns.Sum(column => int.Parse(((string)column.Attribute("Size")).TrimEnd('%'))) == 100, "editable-list widths total 100 percent");
            Assert(!document.Descendants("Control").Single(control => (string)control.Attribute("Type") == "View")
                .Descendants("Property").Any(property => (string)property.Element("Name") == "ShowAddRow"),
                "editable-list Add new row link disabled by omitting ShowAddRow");

            foreach (var visible in new[] { "first", "last" })
            {
                Assert(rows.Where(row => Template(document, row) != "Footer").All(row =>
                    row.Descendants("Control").Any(control => ((string)control.Attribute("ID") ?? string.Empty).StartsWith(visible + "-", StringComparison.Ordinal))),
                    "visible editable-list property '" + visible + "' retains Header, Display, and Edit placement");
            }
            Assert(!body.Descendants("Control").Any(control => ((string)control.Attribute("ID") ?? string.Empty).StartsWith("middle-", StringComparison.Ordinal)),
                "hidden editable-list property has no visible placement");
            Assert(document.Descendants("Field").Any(field => (string)field.Element("FieldName") == "Middle"), "hidden editable-list field definition retained");
            Assert(document.Descendants("Control").Any(control => (string)control.Attribute("FieldID") == "field-middle" && control.Attribute("Type") != null),
                "hidden editable-list field-bound controls retained");
            Assert(document.Descendants("Parameter").Any(parameter => (string)parameter.Attribute("TargetID") == "Middle"),
                "hidden editable-list method input mapping retained");
            Assert(document.Descendants("Result").Any(result => (string)result.Attribute("SourceID") == "Middle"),
                "hidden editable-list method result mapping retained");

            var secondPass = ViewPresentationDefinition.Apply(transformed, view, false, false);
            ViewPresentationDefinition.Verify(secondPass, view, false, false);
            Assert(string.Equals(transformed, secondPass, StringComparison.Ordinal), "editable-list hidden-property transformation is idempotent");

            var allPropertiesView = NewView("All Evidence", "Evidence", "capture-list");
            allPropertiesView.Options.Add("all-properties");
            var allProperties = ViewPresentationDefinition.Apply(source, allPropertiesView, false, false);
            ViewPresentationDefinition.Verify(allProperties, allPropertiesView, false, false);
        }

        private static void TestMalformedEditableListRejected()
        {
            var view = NewView("Malformed Evidence", "Evidence", "capture-list", "First", "Middle", "Last");
            AssertThrows(delegate { ViewPresentationDefinition.Apply(EditableListXml(true), view, false, false); }, "exactly one Header");

            var addRowEnabled = EditableListXml(false);
            AssertThrows(delegate { ViewPresentationDefinition.Verify(addRowEnabled, view, false, false); }, "omitting the ShowAddRow property");
        }

        private static void TestEditableListFileValidationControl()
        {
            var view = NewView("Evidence", "Evidence", "capture-list", "First", "FileContent", "Last");
            view.Methods.Add("Create");
            view.RequiredProperties.Add("FileContent");
            view.Validations.Add(new FieldValidationDefinition
                { Property = "FileContent", Required = true });
            var document = XDocument.Parse(EditableListXml(false));
            document.Descendants("Field").Single(x =>
                (string)x.Element("FieldName") == "Middle").Element("FieldName").Value = "FileContent";
            document.Descendants("Control").Single(x =>
                (string)x.Attribute("ID") == "middle-display" &&
                x.Attribute("Type") != null).SetAttributeValue("Type", "FilePostBack");
            document.Descendants("Control").Single(x =>
                (string)x.Attribute("ID") == "middle-edit" &&
                x.Attribute("Type") != null).SetAttributeValue("Type", "FilePostBack");
            document.Root.Element("Events").ReplaceWith(new XElement("Events",
                TestMethodEvent("file-create-event",
                    TestViewAction("51000000-0000-0000-0000-000000000010",
                        Guid.Parse("51000000-0000-0000-0000-000000000001"),
                        "Evidence", "Create", "Added", false))));

            document.Root.Element("Events").Add(TestAcceptEvent("Added"));
            var selected = ViewPresentationDefinition.FindEditableFieldControl(document, view, "FileContent");
            Assert((string)selected.Attribute("ID") == "middle-edit",
                "editable-list File validation targets the Edit template instead of the display File control");
            FieldValidationDefinitionXml.Apply(document, view);
            FieldValidationDefinitionXml.Verify(document, view);
            var rowValidation = document.Descendants("Action").Single(a => (string)a.Attribute("Type") == "Validate");
            Assert(rowValidation.Attribute("ItemState") == null &&
                (string)rowValidation.ElementsAfterSelf().First().Attribute("Type") == "List",
                "editable list validates before accepting the live row");
            var group = document.Descendants("ValidationGroup").Single(x =>
                (string)x.Element("Name") == FieldValidationDefinitionXml.GroupName);
            Assert(group.Descendants("ValidationGroupControl").Any(x =>
                (string)x.Attribute("ControlID") == "middle-edit" &&
                (string)x.Attribute("IsRequired") == "True"),
                "required File validation group uses the editable-list Edit control");
        }

        private static XElement TestAcceptEvent(string state)
        {
            return XElement.Parse(
                "<Event><Name>ListItem" + state + "</Name><Actions><Action Type='List'><Properties>" +
                "<Property><Name>Method</Name><Value>AcceptItem</Value></Property>" +
                "</Properties></Action></Actions></Event>");
        }

        private static string EditableListXml(bool malformed)
        {
            var names = new[] { "First", "Middle", "Last" };
            var keys = new[] { "first", "middle", "last" };
            var sizes = new[] { "34%", "33%", "33%" };
            var view = new XElement("View",
                new XElement("Fields"),
                new XElement("Controls",
                    new XElement("Control", new XAttribute("ID", "view-control"), new XAttribute("Type", "View"),
                        new XElement("Name", "Evidence"),
                        new XElement("Properties",
                            new XElement("Property",
                                new XElement("Name", "ShowAddRow"),
                                new XElement("DisplayValue", "true"),
                                new XElement("Value", "true"))))),
                new XElement("Canvas",
                    new XElement("Sections",
                        new XElement("Section", new XAttribute("Type", "Body"),
                            new XElement("Control", new XAttribute("ID", "body"), new XAttribute("LayoutType", "Grid"),
                                new XElement("Columns"),
                                new XElement("Rows"))))),
                new XElement("Events",
                    new XElement("Event",
                        new XElement("Action",
                            new XElement("Parameters"),
                            new XElement("Results")))));
            var fields = view.Element("Fields");
            var controls = view.Element("Controls");
            var body = view.Descendants("Section").Single().Element("Control");
            var columns = body.Element("Columns");
            var rows = body.Element("Rows");
            var parameters = view.Descendants("Parameters").Single();
            var results = view.Descendants("Results").Single();

            controls.Add(ControlDefinition("body", "ListTable", null));
            for (var i = 0; i < names.Length; i++)
            {
                fields.Add(new XElement("Field", new XAttribute("ID", "field-" + keys[i]), new XElement("FieldName", names[i])));
                columns.Add(new XElement("Column", new XAttribute("ID", "column-" + keys[i]), new XAttribute("Size", sizes[i])));
                controls.Add(ControlDefinition("column-" + keys[i], "Column", sizes[i]));
                controls.Add(FieldControlDefinition(keys[i] + "-header", "Label", "field-" + keys[i]));
                controls.Add(FieldControlDefinition(keys[i] + "-display", "DataLabel", "field-" + keys[i]));
                controls.Add(FieldControlDefinition(keys[i] + "-edit", "TextBox", "field-" + keys[i]));
                parameters.Add(new XElement("Parameter", new XAttribute("SourceID", "field-" + keys[i]), new XAttribute("TargetID", names[i])));
                results.Add(new XElement("Result", new XAttribute("SourceID", names[i]), new XAttribute("TargetID", "field-" + keys[i])));
            }

            foreach (var template in new[] { "Header", "Display", "Footer", "Edit" })
            {
                var rowKey = template.ToLowerInvariant();
                controls.Add(ControlDefinition("row-" + rowKey, "Row", template));
                var cells = new XElement("Cells");
                for (var i = 0; i < names.Length; i++)
                {
                    var cellId = "cell-" + rowKey + "-" + keys[i];
                    controls.Add(ControlDefinition(cellId, "Cell", null));
                    var cell = new XElement("Cell", new XAttribute("ID", cellId));
                    if (template != "Footer")
                    {
                        var suffix = template == "Header" ? "header" : template == "Display" ? "display" : "edit";
                        cell.Add(new XElement("Control", new XAttribute("ID", keys[i] + "-" + suffix)));
                    }
                    cells.Add(cell);
                }
                if (!malformed || template == "Footer")
                    rows.Add(new XElement("Row", new XAttribute("ID", "row-" + rowKey), cells));
            }

            return new XDocument(view).ToString(SaveOptions.DisableFormatting);
        }

        private static void TestViewConsumerBinding()
        {
            var panel=XElement.Parse("<View><Sources><Source ContextType='Primary'><Fields><Field Type='ObjectProperty' DataType='File'><FieldName>Receipt</FieldName></Field></Fields></Source></Sources></View>");
            var data=new XElement("Parameter");
            RuntimeState.BindCommandInput(data,"Receipt",panel,"editor",true);
            Assert((string)data.Attribute("TargetType")=="ObjectProperty" && (string)data.Attribute("TargetInstanceID")=="editor","File input must target the editor property");
            var text=new XElement("Parameter");
            RuntimeState.BindCommandInput(text,"Subject",panel,"editor",false);
            Assert((string)text.Attribute("TargetType")=="MethodParameter" && text.Attribute("TargetInstanceID")==null,"Ordinary inputs are method parameters");
            AssertThrows(()=>RuntimeState.BindCommandInput(new XElement("Parameter"),"Receipt",panel,"editor",false),"File property");
            AssertThrows(()=>RuntimeState.BindCommandInput(new XElement("Parameter"),"Missing",panel,"editor",true),"File property");
            var old=Guid.NewGuid().ToString();var current=Guid.NewGuid().ToString();
            var nested=Guid.NewGuid().ToString();var rebuilt=Guid.NewGuid().ToString();
            var xml="<View><Control ID='"+old+"' Type='GenericChart'><Name>Chart</Name></Control>"+
                "<Event ID='"+Guid.NewGuid()+"' SourceID='"+old+"'><Name>Load</Name><Handlers>"+
                "<Handler ID='"+Guid.NewGuid()+"' DefinitionID='"+nested+"'/></Handlers></Event></View>";
            var live=XDocument.Parse(xml);
            var next=xml.Replace(old,current).Replace(nested,rebuilt);
            var refs=new[]{old,nested};
            var restored=SmartFormsManager.PreserveViewContract(live,next,refs);
            Assert(restored==xml,"View repair preserves nested IDs, source references and handler references");
            bool rejected=false;
            try {SmartFormsManager.PreserveViewContract(live,next.Replace("GenericChart","TextBox"),refs);}
            catch(CliException){rejected=true;}
            Assert(rejected,"View repair must reject changing a used control type");
            var first=Guid.NewGuid().ToString();var second=Guid.NewGuid().ToString();
            var same="<View><Controls><Control ID='"+old+"' Type='GenericChart'><Name>Chart</Name></Control></Controls><Sources>"+
                "<Source ID='"+Guid.NewGuid()+"' ContextType='Primary' SourceName='Report'><Name>Report</Name><Fields>"+
                "<Field ID='"+first+"'><Name>Amount</Name><FieldName>Amount</FieldName></Field></Fields></Source>"+
                "<Source ID='"+Guid.NewGuid()+"' ContextType='Association' SourceName='Report' ContextID='"+old+"'><Name>Report</Name><Fields>"+
                "<Field ID='"+second+"'><Name>Amount</Name><FieldName>Amount</FieldName></Field></Fields></Source></Sources></View>";
            var fresh=same.Replace(old,current).Replace(first,Guid.NewGuid().ToString()).Replace(second,Guid.NewGuid().ToString());
            Assert(SmartFormsManager.PreserveViewContract(XDocument.Parse(same),fresh,new[]{first,second,old})==same,
                "A chart association and its primary source have distinct persistent field identities");
        }

        private static void TestViewIdentityRebase()
        {
            var generatedId = Guid.Parse("aaaaaaaa-aaaa-aaaa-aaaa-aaaaaaaaaaaa");
            var expectedId = Guid.Parse("bbbbbbbb-bbbb-bbbb-bbbb-bbbbbbbbbbbb");
            var source = new SourceCode.Forms.Authoring.View("Evidence1", "Evidence1") { Guid = generatedId };
            var root = new SourceCode.Forms.Authoring.Control { Type = "View", Guid = generatedId, Name = "Evidence1", DisplayName = "Evidence1" };
            root.Properties.Add("ControlName", "Evidence1", "Evidence1", "Evidence1");
            source.Controls.Add(root);
            var rule = new SourceCode.Forms.Authoring.Eventing.Event
            {
                Name = "Init",
                SourceType = SourceCode.Forms.Authoring.Eventing.EventSourceType.View,
                SourceGuid = generatedId, SourceName = "Evidence1", SourceDisplayName = "Evidence1"
            };
            rule.Properties.Add("ViewID", generatedId.ToString(), generatedId.ToString(), generatedId.ToString());
            rule.Properties.Add("Caption", "Evidence1");
            var handler = new SourceCode.Forms.Authoring.Eventing.Handler();
            handler.Actions.Add(new SourceCode.Forms.Authoring.Eventing.Action
            {
                ActionType = SourceCode.Forms.Authoring.Eventing.ActionType.Transfer,
                ViewGuid = generatedId
            });
            var actionView = handler.Actions.Cast<SourceCode.Forms.Authoring.Eventing.Action>().Single().Properties
                .Cast<SourceCode.Forms.Authoring.Property>().Single(x => x.Name == "ViewID");
            actionView.NameValue = "Evidence1";
            actionView.DisplayValue = "Evidence1";
            rule.Handlers.Add(handler);
            source.Events.Add(rule);

            var original = source.ToXml();
            var rebased = SmartFormsManager.RebaseViewIdentity(source, expectedId, "Evidence");
            var document = XDocument.Parse(rebased);
            var view = document.Descendants("View").Single();
            Assert((string)view.Attribute("ID") == expectedId.ToString(), "View repair root identity rebased");
            Assert((string)view.Element("Name") == "Evidence" && (string)view.Element("DisplayName") == "Evidence",
                "View repair exact name/display name restored");
            Assert(document.Descendants("Control").Single().Attribute("ID").Value == expectedId.ToString(),
                "View repair root control self-reference rebased");
            var viewIdProperties = document.Descendants("Property").Where(x => (string)x.Element("Name") == "ViewID").ToList();
            Assert((string)document.Descendants("Event").Single().Attribute("SourceID") == expectedId.ToString() &&
                viewIdProperties.Count == 2 && viewIdProperties.All(x => (string)x.Element("Value") == expectedId.ToString()) &&
                viewIdProperties.SelectMany(x => x.Elements().Where(y => y.Name.LocalName != "Name" && y.Name.LocalName != "Value"))
                    .All(x => x.Value == expectedId.ToString() || x.Value == "Evidence"),
                "View repair rebases the rule source, event property values, and action target");
            var renamed = document.Descendants("Event").Single();
            Assert((string)renamed.Attribute("SourceName") == "Evidence" && (string)renamed.Attribute("SourceDisplayName") == "Evidence" &&
                (string)document.Descendants("Control").Single().Element("Name") == "Evidence" &&
                (string)document.Descendants("Property").Single(x => (string)x.Element("Name")=="ControlName").Element("Value") == "Evidence" &&
                (string)document.Descendants("Property").Single(x => (string)x.Element("Name")=="Caption").Element("Value") == "Evidence1",
                "View repair removes the generated suffix on self-references only");
            Assert(rebased.IndexOf(generatedId.ToString(), StringComparison.OrdinalIgnoreCase) < 0,
                "View repair old generated identity fully removed");

            var composite = new SourceCode.Forms.Authoring.View(original);
            composite.Events.Cast<SourceCode.Forms.Authoring.Eventing.Event>().Single()
                .Properties.Add("Composite", generatedId + "-suffix");
            AssertThrows(delegate
            {
                SmartFormsManager.RebaseViewIdentity(composite, expectedId, "Evidence");
            }, "unsupported self-reference");
        }

        private static XElement ControlDefinition(string id, string type, string value)
        {
            var properties = new XElement("Properties");
            if (value != null)
                properties.Add(new XElement("Property", new XElement("Name", type == "Row" ? "Template" : "Size"), new XElement("Value", value)));
            return new XElement("Control", new XAttribute("ID", id), new XAttribute("Type", type), new XElement("Name", id), properties);
        }

        private static XElement FieldControlDefinition(string id, string type, string fieldId)
        {
            return new XElement("Control", new XAttribute("ID", id), new XAttribute("Type", type), new XAttribute("FieldID", fieldId),
                new XElement("Name", id), new XElement("Properties"));
        }

        private static string Template(XDocument document, XElement row)
        {
            var id = (string)row.Attribute("ID");
            var definition = document.Descendants("Control").First(control =>
                control.Attribute("Type") != null && (string)control.Attribute("ID") == id);
            var property = definition.Descendants("Property").First(item => (string)item.Element("Name") == "Template");
            return (string)property.Element("Value");
        }

        private static string WorkflowStateXml(string id, string workflowActionType)
        {
            return "<State ID='" + id + "'><Name>" + id + "</Name><Events><Event><Handlers>" +
                "<Handler ID='read-" + id + "'><Actions><Action ID='read-action-" + id + "' Type='Execute' InstanceID='master'><Properties><Property><Name>Method</Name><Value>Read</Value></Property></Properties></Action></Actions></Handler>" +
                "<Handler ID='lookup-lines-" + id + "'><Actions><Action ID='lookup-lines-action-" + id + "' DefinitionID='70000000-0000-0000-0000-000000000001' Type='Execute' InstanceID='lines' IsReference='True' IsInherited='True'><Properties><Property><Name>Method</Name><Value>List</Value></Property><Property><Name>ControlID</Name><Value>line-type-lookup</Value></Property><Property><Name>ObjectID</Name><Value>71000000-0000-0000-0000-000000000001</Value></Property></Properties></Action></Actions></Handler>" +
                "<Handler ID='list-lines-" + id + "'><Actions><Action ID='list-lines-action-" + id + "' Type='Execute' InstanceID='lines'><Properties><Property><Name>Method</Name><Value>List</Value></Property></Properties></Action></Actions></Handler>" +
                "<Handler ID='list-attachments-" + id + "'><Actions><Action ID='list-attachments-action-" + id + "' Type='Execute' InstanceID='attachments'><Properties><Property><Name>Method</Name><Value>List</Value></Property></Properties></Action></Actions></Handler>" +
                "<Handler ID='workflow-" + id + "'><Actions><Action ID='workflow-action-" + id + "' Type='" + workflowActionType + "'><Properties><Property><Name>Marker</Name><Value>preserve</Value></Property></Properties></Action></Actions></Handler>" +
                "</Handlers></Event></Events></State>";
        }

        private static string ReadMethod(XElement action)
        {
            var property = action.Descendants("Property").FirstOrDefault(x => (string)x.Element("Name") == "Method");
            return property == null ? null : (string)property.Element("Value");
        }

        private static ViewDefinition NewView(string name, string smartObject, string type, params string[] properties)
        {
            var view = new ViewDefinition { Name = name, SmartObject = smartObject, Type = type };
            view.LayoutColumns = 2;
            if (string.Equals(type, "capture", StringComparison.OrdinalIgnoreCase))
                view.Options.Add("colon-labels");
            view.Properties.AddRange(properties);
            return view;
        }

        private static string ViewXml()
        {
            return "<View ID='22222222-2222-2222-2222-222222222222'><Name>Claim Lines</Name><DisplayName>Claim Lines</DisplayName><Fields>" +
                "<Field ID='category'><FieldName>CategoryCode</FieldName></Field>" +
                "<Field ID='status'><FieldName>Status</FieldName></Field>" +
                "</Fields><Controls>" +
                "<Control ID='categoryControl' Type='TextBox' FieldID='category'><Name>CategoryCode</Name><Properties /></Control>" +
                "<Control ID='statusControl' Type='TextBox' FieldID='status'><Name>Status</Name><Properties /></Control>" +
                "</Controls><Layout><Control ID='categoryControl' /><Control ID='statusControl' /></Layout>" +
                "<Events><Event Type='User' SourceType='View' SourceID='22222222-2222-2222-2222-222222222222'><Name>Init</Name><Handlers><Handler><Actions>" +
                "<Action Type='Execute'><Properties><Property><Name>Location</Name><Value>View</Value></Property><Property><Name>Method</Name><Value>List</Value></Property>" +
                "<Property><Name>ViewID</Name><Value>22222222-2222-2222-2222-222222222222</Value></Property><Property><Name>ControlID</Name><Value>categoryControl</Value></Property>" +
                "<Property><Name>ObjectID</Name><Value>99999999-9999-9999-9999-999999999999</Value></Property></Properties><Results><Result SourceID='99999999-9999-9999-9999-999999999999' SourceType='Result' TargetID='categoryControl' TargetType='Control' /></Results></Action>" +
                "<Action ID='unfiltered-detail-list' Type='Execute'><Properties><Property><Name>Location</Name><Value>View</Value></Property><Property><Name>Method</Name><Value>List</Value></Property>" +
                "<Property><Name>ViewID</Name><Value>22222222-2222-2222-2222-222222222222</Value></Property><Property><Name>ObjectID</Name><Value>88888888-8888-8888-8888-888888888888</Value></Property></Properties></Action>" +
                "</Actions></Handler></Handlers></Event><Event><Handlers><Handler><Actions><Action Type='Execute'><Properties><Property><Name>Method</Name><Value>Create</Value></Property></Properties>" +
                "<Parameters><Parameter SourceID='statusControl' SourceType='Control' TargetID='Status' TargetType='ObjectProperty' /></Parameters>" +
                "</Action></Actions></Handler></Handlers></Event></Events></View>";
        }

        private static void TestFormPreFillRules()
        {
            var datedTarget = new ResolvedPreFillTarget { ValueKind = "date", Value = "2026-11-13" };
            Assert(datedTarget.MatchesValue("2026-11-12") && !datedTarget.MatchesValue("invalid"), "deployed Pre-fill dates remain valid after UTC midnight");
            var guidTarget = new ResolvedPreFillTarget { ValueKind = "guid", Value = Guid.NewGuid().ToString() };
            Assert(guidTarget.MatchesValue(Guid.NewGuid().ToString()) && !guidTarget.MatchesValue("invalid"), "deployed generated GUIDs are validated without regenerating their identity");
            var viewGuid = Guid.Parse("61000000-0000-0000-0000-000000000001");
            var form = new FormDefinition { Name = "Pre-fill Probe" };
            Assert(form.PreFill.EffectiveEnabled, "Pre-fill defaults to enabled");
            form.Views.Add("Probe View");
            form.PreFill.Enabled = true;
            var resolved = new ResolvedFormPreFill();
            resolved.Targets.Add(new ResolvedPreFillTarget
            {
                ViewGuid = viewGuid, ViewName = "Probe View", Property = "EmailAddress",
                ControlId = "email-control", ControlName = "Email Text Box", Value = "prefill@example.com"
            });
            resolved.Targets.Add(new ResolvedPreFillTarget
            {
                ViewGuid = viewGuid, ViewName = "Probe View", Property = "Accepted",
                ControlId = "accepted-control", ControlName = "Accepted Check Box", Value = "true"
            });
            resolved.ManualProperties.Add("Probe View.FileContent");
            var xml = "<Forms><Form ID='form-id'><Name>Pre-fill Probe</Name><Controls>" +
                "<Control ID='visible-panel' Type='Panel'><Name>Entry</Name><Properties/></Control>" +
                "<Control ID='review-panel' Type='Panel'><Name>Review</Name><Properties/></Control>" +
                "<Control ID='probe-instance' Type='AreaItem'><Name>Probe View</Name><Properties/></Control>" +
                "</Controls><Panels>" +
                "<Panel ID='visible-panel'><Name>Entry</Name><Areas><Area ID='view-area'><Items>" +
                "<Item ID='probe-instance' ViewID='" + viewGuid + "' ViewName='Probe View'/></Items></Area></Areas></Panel>" +
                "<Panel ID='review-panel'><Name>Review</Name><Areas/></Panel>" +
                "</Panels><States><State><Events/></State></States></Form></Forms>";
            var transformed = FormPreFillRules.Apply(xml, form, resolved);
            FormPreFillRules.Verify(transformed, form, resolved);
            var destination=new FormDefinition { Name="TST.My expenses" };
            form.NavigateToForm=destination.Name;
            var pages=new[]{form,destination};
            const string runtimeRoot="https://example.invalid/Runtime/";
            var linked=FormPreFillRules.Navigation(transformed,form,pages,runtimeRoot,false);
            FormPreFillRules.Navigation(linked,form,pages,runtimeRoot,true);
            bool rejectedNavigation=false;
            try{FormPreFillRules.Navigation(linked.Replace("TST.My%20expenses","TST.Unexpected"),form,pages,runtimeRoot,true);}
            catch(CliException){rejectedNavigation=true;}
            if(!rejectedNavigation)throw new CliException("Navigation target tamper accepted.");
            form.NavigateToForm=null;
            var integratedPreFill = XDocument.Parse(transformed);
            var integratedStates = integratedPreFill.Descendants().Single(x => x.Name.LocalName == "States");
            var workflowStartState = new XElement(integratedStates.Elements().First());
            workflowStartState.SetAttributeValue("ID", "workflow-start");
            workflowStartState.SetAttributeValue("IsDefault", "True");
            workflowStartState.AddFirst(new XElement(workflowStartState.Name.Namespace + "Name", "Workflow Start"));
            integratedStates.Elements().First().SetAttributeValue("IsBase", "True");
            integratedStates.AddFirst(workflowStartState);
            integratedStates.Add(new XElement(integratedStates.Name.Namespace + "State", new XAttribute("ID", "workflow-task")));
            var multi = integratedPreFill.ToString(SaveOptions.DisableFormatting);
            FormPreFillRules.Verify(multi, form, resolved);
            Assert(FormPreFillRules.Reconcile(multi,form,resolved)==multi,"Pre-fill is idempotent");
            form.PreFill.Enabled = false;
            var removed = FormPreFillRules.Reconcile(multi,form,resolved);
            Assert(!removed.Contains("btnPreFill") && removed.Contains("workflow-task"),"Remove helper without removing workflow states");
            form.PreFill.Enabled = true;
            var taskDoc = XDocument.Parse(removed);
            taskDoc.Descendants("State").Single(x => (string)x.Attribute("ID") == "workflow-task").Add(
                XElement.Parse("<Events><Event><Name>Init</Name><Handlers><Handler><Actions><Action Type='ExecuteWorkflow'><Properties><Property><Name>Method</Name><Value>LoadProcess</Value></Property></Properties></Action></Actions></Handler></Handlers></Event></Events>"));
            var added = FormPreFillRules.Reconcile(taskDoc.ToString(),form,resolved);
            FormPreFillRules.Verify(added,form,resolved);
            var taskButton = XDocument.Parse(added).Descendants("Control").Single(x => (string)x.Element("Name") == "btnPreFill");
            var helperId = (string)taskButton.Attribute("ID");
            Assert(added.Contains("TargetPath=\"" + helperId + "\""),"Task hides newly added Pre-fill control");
            form.PreFill.Enabled = false;
            Assert(!FormPreFillRules.Reconcile(added,form,resolved).Contains(helperId),"No stale task button references");
            form.PreFill.Enabled = true;
            var document = XDocument.Parse(transformed);
            var button = document.Descendants("Control").Single(x =>
                (string)x.Element("Name") == FormPreFillRules.ButtonName &&
                x.Attribute("Type") != null);
            Assert((string)button.Descendants("Property").Single(x =>
                (string)x.Element("Name") == "Text").Element("Value") == "Pre-fill",
                "Pre-fill button has the required user-facing text");
            Assert(ReadButtonCellAlignment(document, (string)button.Attribute("ID")) ==
                FormActionAlignment.Left,
                "Pre-fill uses native left-aligned Table-cell styling");
            Assert(document.Descendants("Panel").Single(x => (string)x.Attribute("ID") == "review-panel")
                .Element("Areas").Elements("Area").Last().Descendants("Control")
                .Any(x => (string)x.Attribute("ID") == (string)button.Attribute("ID")),
                "Pre-fill button is last on the last visible panel");

            var guidedForm = new FormDefinition
            {
                Name = "Guided Pre-fill Probe",
                GuidedJourney = new GuidedJourneyDefinition()
            };
            guidedForm.Views.Add("Probe View");
            guidedForm.PreFill.Enabled = true;
            var guided = FormPreFillRules.Apply(xml, guidedForm, resolved);
            FormPreFillRules.Verify(guided, guidedForm, resolved);
            var guidedDocument = XDocument.Parse(guided);
            var guidedButton = guidedDocument.Descendants("Control").Single(x =>
                (string)x.Element("Name") == FormPreFillRules.ButtonName &&
                x.Attribute("Type") != null);
            Assert(guidedDocument.Descendants("Panel").Single(x =>
                    (string)x.Attribute("ID") == "visible-panel")
                .Element("Areas").Elements("Area").Last().Descendants("Control")
                .Any(x => (string)x.Attribute("ID") == (string)guidedButton.Attribute("ID")),
                "Pre-fill button is last on the first guided-journey panel");
            var transfer = document.Descendants("Action").Single(x => (string)x.Attribute("Type") == "Transfer");
            Assert(transfer.Descendants("Parameter").Count() == 2 &&
                transfer.Descendants("Parameter").All(x =>
                    (string)x.Attribute("TargetInstanceID") == "probe-instance"),
                "Pre-fill uses one Form transfer with exact View instances");
            Assert(document.Descendants("Action").Single(x =>
                (string)x.Attribute("Type") == "ShowMessage").Value.Contains("test-only"),
                "Pre-fill finishes with a test-only warning");

            string value;
            Assert(ResolvedFormPreFill.TryBuildValue(TestInputControl("TextBox", "Text"), "EmailAddress",
                new FieldValidationDefinition
                {
                    Property = "EmailAddress", Format = "email", MinLength = 20, MaxLength = 40
                }, out value) && value.Length >= 20 && value.Length <= 40 && value.Contains("@"),
                "Pre-fill creates a bounded email value");
            Assert(ResolvedFormPreFill.TryBuildValue(TestInputControl("TextArea", "Memo"), "Narrative",
                new FieldValidationDefinition
                {
                    Property = "Narrative", MinLength = 100, MaxLength = 120
                }, out value) && value.Length >= 100 && value.Length <= 120,
                "Pre-fill creates minimum-length narrative text");
            Assert(ResolvedFormPreFill.TryBuildValue(TestInputControl("TextBox", "Text"), "ResidenceCountryCode",
                new FieldValidationDefinition
                {
                    Property = "ResidenceCountryCode", MaxLength = 2
                }, out value) && value == "AE",
                "Pre-fill uses a deliberate bounded country code without truncation");
            Assert(ResolvedFormPreFill.TryBuildValue(TestInputControl("TextBox", "Text"), "ShortReference",
                new FieldValidationDefinition
                {
                    Property = "ShortReference", MaxLength = 2
                }, out value) && value == "XX",
                "Pre-fill synthesizes a bounded short value instead of clipping its label");
            Assert(!ResolvedFormPreFill.TryBuildValue(TestInputControl("TextBox", "Text"), "EmailAddress",
                new FieldValidationDefinition
                {
                    Property = "EmailAddress", Format = "email", MaxLength = 5
                }, out value),
                "Pre-fill leaves an impossible bounded format for manual input");
            Assert(ResolvedFormPreFill.TryBuildValue(TestInputControl("TextBox", "Number"), "Amount",
                new FieldValidationDefinition
                {
                    Property = "Amount", Minimum = 0, ExclusiveMinimum = true, Maximum = 10
                }, out value) && decimal.Parse(value) > 0 && decimal.Parse(value) < 10,
                "Pre-fill creates an in-range numeric value");
            Assert(!ResolvedFormPreFill.TryBuildValue(TestInputControl("TextBox", "Text"), "Code",
                new FieldValidationDefinition { Property = "Code", Pattern = "[A-Z]{3}" }, out value),
                "Pre-fill leaves custom patterns without examples for manual input");
            Assert(ResolvedFormPreFill.TryBuildValue(TestInputControl("TextBox", "Text"), "Code",
                new FieldValidationDefinition { Property = "Code", Pattern = "[A-Z]{3}", Example = "ABC" },
                out value) && value == "ABC", "Pre-fill uses a valid custom-pattern example");
            Assert(!ResolvedFormPreFill.TryBuildValue(TestInputControl("FilePostBack", "File"),
                "FileContent", null, out value), "Pre-fill leaves File upload manual");
            Assert(SmartFormsManifest.IsCountryReferenceProperty("ResidenceCountryCode") &&
                SmartFormsManifest.IsCountryReferenceProperty("CountryId") &&
                !SmartFormsManifest.IsCountryReferenceProperty("CountryName"),
                "editable country reference properties are recognized as governed lookups");
            var countryView = new ViewDefinition { Name = "Country Probe", Type = "capture" };
            countryView.Properties.Add("ResidenceCountryCode");
            Assert(SmartFormsManifest.FindUngovernedCountryReferences(countryView)
                .SequenceEqual(new[] { "ResidenceCountryCode" }),
                "free-text country references are rejected");
            countryView.LookupControls.Add(new LookupControlDefinition
                { Property = "ResidenceCountryCode", Lookup = "Country" });
            countryView.LookupRequiredProperties.Add("ResidenceCountryCode");
            Assert(SmartFormsManifest.FindUngovernedCountryReferences(countryView).Count == 0,
                "bound required country lookups satisfy the governed contract");

            var disabled = new FormDefinition { Name = "Pre-fill Probe" };
            disabled.Views.Add("Probe View");
            disabled.PreFill.Enabled = false;
            disabled.PreFill.DisabledReason = "Removed for production go-live.";
            FormPreFillRules.Verify(xml, disabled, new ResolvedFormPreFill());
            AssertThrows(delegate
            {
                FormPreFillRules.Verify(transformed, disabled, resolved);
            }, "retains the test-only Pre-fill helper");
        }

        private static string ReadButtonCellAlignment(XDocument document, string buttonId)
        {
            var reference = document.Descendants("Control").Single(x =>
                (string)x.Attribute("ID") == buttonId &&
                x.Ancestors("Cell").Any());
            var cellId = (string)reference.Ancestors("Cell").First().Attribute("ID");
            return document.Descendants("Control").Single(x =>
                    (string)x.Attribute("Type") == "Cell" &&
                    (string)x.Attribute("ID") == cellId)
                .Descendants("Align").Select(x => x.Value).SingleOrDefault();
        }

        private static void RemoveButtonCellAlignment(XDocument document, string buttonId)
        {
            var reference = document.Descendants("Control").Single(x =>
                (string)x.Attribute("ID") == buttonId &&
                x.Ancestors("Cell").Any());
            var cellId = (string)reference.Ancestors("Cell").First().Attribute("ID");
            var cell = document.Descendants("Control").Single(x =>
                (string)x.Attribute("Type") == "Cell" &&
                (string)x.Attribute("ID") == cellId);
            var styles = cell.Element("Styles");
            if (styles != null) styles.Remove();
        }

        private static XElement TestInputControl(string type, string dataType)
        {
            return new XElement("Control", new XAttribute("ID", Guid.NewGuid()),
                new XAttribute("Type", type), new XElement("Name", "Test Control"),
                new XElement("Properties", new XElement("Property",
                    new XElement("Name", "DataType"), new XElement("Value", dataType))));
        }

        private static void TestManifestErrors()
        {
            var failure = new Exception("original");
            Func<string, string> explain = json => ManifestErrors.Explain(json, typeof(SmartFormsManifest), failure);
            var cell = "{\"application\":{\"views\":[{\"name\":\"A\"},{\"commandPanel\":{\"rows\":[{\"cells\":[{\"visibleWhen\":{\"source\":\"x\"}}]}]}}]}}";
            var message = explain(cell);
            Assert(message.StartsWith("application.views[1].commandPanel.rows[0].cells[0].visibleWhen expects text, but contains an object.", StringComparison.Ordinal) &&
                message.Contains("\"visibleWhen\": \"text\"") && message.Contains("Boolean hidden variable"), "a wrong type names its path, expected type and purpose");
            Assert(explain("{\"application\":{\"views\":{\"name\":\"A\"}}}").StartsWith("application.views expects a list of objects, but contains an object.", StringComparison.Ordinal), "an object in place of a list is explained");
            Assert(explain("{\"application\":{\"checkIn\":\"maybe\"}}").StartsWith("application.checkIn expects true or false", StringComparison.Ordinal), "a wrong Boolean is explained");
            Assert(explain("{\"application\":{\"checkIn\":true},") == "original", "malformed JSON keeps the original position message");
            Assert(explain("{\"application\":{\"checkIn\":true,\"rootCategoryPath\":\"A\"}}") == "original", "a valid document has no invented field error");
        }

        private static void AssertThrows(Action action, string messagePart)
        {
            try { action(); }
            catch (CliException ex)
            {
                if (ex.Message.IndexOf(messagePart, StringComparison.OrdinalIgnoreCase) >= 0) return;
                throw new CliException("Self-test expected error containing '" + messagePart + "' but received: " + ex.Message);
            }
            throw new CliException("Self-test expected an error containing '" + messagePart + "'.");
        }

        private static void Assert(bool condition, string name)
        {
            if (!condition) throw new CliException("Self-test failed: " + name + ".");
        }
    }
}
