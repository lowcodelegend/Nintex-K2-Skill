using System;
using System.Collections.Generic;
using System.Linq;
using System.Reflection;
using System.Xml.Linq;
using Newtonsoft.Json;
using Newtonsoft.Json.Linq;
using SourceCode.Forms.Management;
using SourceCode.Hosting.Client.BaseAPI;

namespace K2WorkflowCli
{
    internal sealed class SmartFormsIntegrationDescriptor
    {
        public string FormId { get; set; }
        public string SystemName { get; set; }
        public string DisplayName { get; set; }
        public JObject PrimaryItemReference { get; set; }
    }

    internal sealed class SmartFormsIntegrationManager
    {
        private readonly object _client;
        private readonly string _host;
        private readonly Type _dataType;
        private readonly K2Settings _k2;

        public SmartFormsIntegrationManager(object client, string host, K2Settings k2)
        {
            _client = client;
            _host = host;
            _k2 = k2;
            var path = System.IO.Path.Combine(RuntimeAssemblyResolver.WorkflowDesignerBin, "SourceCode.K2Designer.dll");
            RuntimeAssemblyResolver.AssertAssemblyReadable(path);
            var assembly = Assembly.LoadFrom(path);
            _dataType = assembly.GetType("SourceCode.K2Designer.Providers.Legacy.SmartFormsDataProvider", true);
        }

        public SmartFormsIntegrationDescriptor Load(WorkflowSettings workflow)
        {
            return LoadCore(workflow, true);
        }

        public SmartFormsIntegrationDescriptor LoadForCleanup(WorkflowSettings workflow)
        {
            if (workflow.SmartForms == null) return null;
            return WithFormsManager(delegate(FormsManager manager)
            {
                if (!manager.CheckFormExists(workflow.SmartForms.Form))
                {
                    Console.WriteLine("Integrated SmartForm is already absent: " + workflow.SmartForms.Form);
                    return null;
                }
                var info = manager.GetForm(workflow.SmartForms.Form);
                return new SmartFormsIntegrationDescriptor
                {
                    FormId = info.Guid.ToString(),
                    SystemName = info.Name,
                    DisplayName = info.Name
                };
            });
        }

        private SmartFormsIntegrationDescriptor LoadCore(WorkflowSettings workflow, bool requirePrimaryItemReference)
        {
            if (workflow.SmartForms == null) return null;
            var form = JObject.Parse(InvokeData("GetFormCategoryAndName", _host, workflow.SmartForms.Form));
            var id = Convert.ToString(form["id"]);
            if (string.IsNullOrWhiteSpace(id)) throw new CliException("SmartForm was not found: " + workflow.SmartForms.Form);
            JObject primary = null;
            if (requirePrimaryItemReference)
            {
                var content = GetContent(id, workflow.ProcessFullName, true);
                var expectedSmartObject = workflow.RequestStatusUpdate == null ? workflow.SmartForms.PrimarySmartObject : workflow.RequestStatusUpdate.SmartObject;
                primary = SelectPrimaryReference(content["itemReferences"] as JArray, expectedSmartObject);
                if (primary == null && Environment.GetEnvironmentVariable("K2WF_DEBUG") == "1")
                    Console.WriteLine("Primary reference diagnostics: " + new JArray((content["itemReferences"] as JArray ?? new JArray()).OfType<JObject>()
                        .Select(x => O("name", x["name"], "smartObjectName", x["smartObjectName"], "primary", x["primary"], "method", x["smartObjectMethodName"], "methodType", x["smartObjectMehtodType"], "primaryReference", x["primaryReference"]))).ToString(Formatting.None));
                if (primary == null)
                    throw new CliException("The SmartForm does not expose an unambiguous configured request SmartObject reference: " + expectedSmartObject);
            }
            return new SmartFormsIntegrationDescriptor
            {
                FormId = id,
                SystemName = Convert.ToString(form["systemName"]),
                DisplayName = Convert.ToString(form["displayName"]),
                PrimaryItemReference = primary == null ? null : (JObject)primary.DeepClone()
            };
        }

        internal static JObject SelectPrimaryReference(JArray references, string expectedSmartObject)
        {
            var matches = (references ?? new JArray()).OfType<JObject>().Where(x =>
                string.Equals(Convert.ToString(x["smartObjectName"]), expectedSmartObject, StringComparison.OrdinalIgnoreCase)).ToArray();
            var primaries = matches.Where(x => (bool?)x["primary"] == true).ToArray();
            if (primaries.Length > 1) throw new CliException("Ambiguous primary request reference: " + expectedSmartObject);
            var primary = primaries.SingleOrDefault();
            if (primary == null)
            {
                var creates = matches.Where(x => string.Equals(Convert.ToString(x["smartObjectMethodName"]), "Create", StringComparison.OrdinalIgnoreCase)
                    || string.Equals(Convert.ToString(x["smartObjectMehtodType"]), "create", StringComparison.OrdinalIgnoreCase)).ToArray();
                if (creates.Length > 1) throw new CliException("Ambiguous primary request Create reference: " + expectedSmartObject);
                primary = creates.SingleOrDefault();
                // Once integrated, GetFormContent commonly reports default Load
                // references and marks the first (possibly navigation) View primary.
                if (primary == null && matches.Length == 1) primary = matches[0];
                if (primary == null && matches.Length > 1) throw new CliException("Ambiguous request reference: " + expectedSmartObject);
            }
            if (primary == null) return null;
            var selected = (JObject)primary.DeepClone();
            selected.Remove("primaryReference");
            selected["primary"] = true;
            selected["startMode"] = "smartForms";
            return selected;
        }

        public void Verify(WorkflowSettings workflow, SmartFormsIntegrationDescriptor form)
        {
            if (form == null) return;
            var start = GetContent(form.FormId, workflow.ProcessFullName, true);
            if (string.IsNullOrWhiteSpace(Nested(start, "workflowAction", "id")))
                throw new CliException("SmartForm Start integration was not found for " + workflow.ProcessFullName + ".");
            JObject task = null;
            if (!workflow.SmartForms.StartOnly)
            {
                task = GetContent(form.FormId, workflow.ProcessFullName + "\\Task", false);
                if (string.IsNullOrWhiteSpace(Nested(task, "workflowAction", "id"))) throw new CliException("SmartForm task integration was not found for " + workflow.ProcessFullName + "\\Task.");
            }

            var states = JArray.Parse(InvokeData("GetFormStates", _host, form.FormId)).OfType<JObject>().ToList();
            var defaultStateIds = GetDefaultStateIds(form.FormId);
            var startState = states.FirstOrDefault(x => string.Equals(Convert.ToString(x["name"]), workflow.SmartForms.StartState, StringComparison.Ordinal));
            if (startState == null) throw new CliException("SmartForm Start state was not found: " + workflow.SmartForms.StartState + ".");
            var taskState = workflow.SmartForms.StartOnly ? null : states.FirstOrDefault(x => string.Equals(Convert.ToString(x["name"]), workflow.SmartForms.TaskState, StringComparison.Ordinal));
            if (!workflow.SmartForms.StartOnly && taskState == null) throw new CliException("SmartForm task state was not found: " + workflow.SmartForms.TaskState + ".");

            var startIsDefault = defaultStateIds.Contains(Convert.ToString(startState["id"]));
            var taskIsDefault = taskState != null && defaultStateIds.Contains(Convert.ToString(taskState["id"]));
            if (taskIsDefault) throw new CliException("SmartForm task state must not be default: " + workflow.SmartForms.TaskState + ".");
            if (startIsDefault != workflow.SmartForms.MakeStartStateDefault)
                throw new CliException("SmartForm Start state default mismatch for '" + workflow.SmartForms.StartState + "': manifest=" +
                    workflow.SmartForms.MakeStartStateDefault.ToString().ToLowerInvariant() + ", runtime=" + startIsDefault.ToString().ToLowerInvariant() + ".");
            if (workflow.SmartForms.MakeStartStateDefault && defaultStateIds.Count != 1)
                throw new CliException("SmartForm must have exactly one default state when the workflow Start state is default: " + workflow.SmartForms.Form + ".");

            AssertCheckedIn(form);
            WithFormsManager(delegate(FormsManager manager)
            {
                VerifyWorkflowReferenceBindings(manager.GetFormDefinition(new Guid(form.FormId)), workflow);
                return 0;
            });

            Console.WriteLine("Verified SmartForm states: Start default=" + startIsDefault.ToString().ToLowerInvariant() + (workflow.SmartForms.StartOnly ? ", start-only=true" : ", Task default=false"));
        }

        private bool CheckInOwnedForm(SmartFormsIntegrationDescriptor form, string operation)
        {
            if (form == null) return false;
            return WithFormsManager(delegate(FormsManager manager)
            {
                var info = manager.GetForm(new Guid(form.FormId));
                if (!info.IsCheckedOut)
                {
                    return false;
                }

                var owner = Convert.ToString(info.CheckedOutBy);
                if (!IsCurrentIdentity(owner))
                    throw new CliException("Integrated SmartForm is checked out by '" + owner + "' during workflow " + operation + ": " + form.DisplayName + ". The CLI will not publish another user's draft.");
                Console.WriteLine("SmartForm " + operation + " check-in: " + form.DisplayName + " (v" + info.Version + ", owner=" + owner + ")");
                manager.CheckInForm(info.Guid);
                var checkedIn = manager.GetForm(info.Guid);
                if (checkedIn.IsCheckedOut)
                    throw new CliException("Integrated SmartForm remains checked out after workflow " + operation + " check-in: " + form.DisplayName + " (owner=" + checkedIn.CheckedOutBy + ").");
                Console.WriteLine("SmartForm " + operation + " checked in: " + form.DisplayName + " (v" + checkedIn.Version + ")");
                return true;
            });
        }

        public void Integrate(WorkflowSettings workflow, SmartFormsIntegrationDescriptor form)
        {
            WithFormsManager(delegate(FormsManager manager)
            {
                var id = new Guid(form.FormId);
                var info = manager.GetForm(id);
                if (info.IsCheckedOut) throw new CliException("Check in the target Form first: " + info.CheckedOutBy);
                var original = manager.GetFormDefinition(id);
                var updated = FormWorkflowRules.Bind(manager, workflow, original);
                if (updated == original) return 0;
                var backup = System.IO.Path.Combine(System.IO.Directory.GetCurrentDirectory(), "form-" + id + "-v" + info.Version + ".xml");
                if (System.IO.File.Exists(backup) && Digest(System.IO.File.ReadAllText(backup)) != Digest(original))
                    throw new CliException("Conflicting Form backup: " + backup);
                System.IO.File.WriteAllText(backup, original);
                Console.WriteLine("Form backup: " + backup);
                manager.CheckOutForm(id);
                try
                {
                    if (Convert.ToInt32(manager.GetForm(id).Version) != Convert.ToInt32(info.Version) + 1) throw new CliException("Form version changed while preparing integration.");
                    manager.DeployForms(updated, info.CategoryPath, true);
                    var persisted = manager.GetFormDefinition(id);
                    VerifyWorkflowReferenceBindings(persisted, workflow);
                    System.IO.File.WriteAllText(backup + ".receipt", Digest(original) + ":" + Digest(persisted));
                }
                catch
                {
                    var current = manager.GetForm(id);
                    if (current.IsCheckedOut && IsCurrentIdentity(current.CheckedOutBy)) manager.UndoFormCheckOut(id);
                    throw;
                }
                return 0;
            });
        }

        public void CheckInAfterIntegration(SmartFormsIntegrationDescriptor form)
        {
            CheckInOwnedForm(form, "integration");
        }

        internal void AssertCheckedIn(SmartFormsIntegrationDescriptor form)
        {
            WithFormsManager(delegate(FormsManager manager)
            {
                var info = manager.GetForm(new Guid(form.FormId));
                if (info.IsCheckedOut)
                    throw new CliException("Integrated SmartForm is checked out by '" + info.CheckedOutBy + "': " + form.DisplayName + ". Workflow verification requires the form to be checked in.");
                Console.WriteLine("Verified integrated SmartForm check-in state: checked in (" + form.DisplayName + ", v" + info.Version + ")");
                return 0;
            });
        }

        private bool IsCurrentIdentity(string owner)
        {
            if (string.IsNullOrWhiteSpace(owner)) return true;
            return K2Connection.SameIdentity(
                owner,
                K2Connection.DescribeIdentity(_k2));
        }

        private T WithFormsManager<T>(Func<FormsManager, T> action)
        {
            var manager = new FormsManager();
            try
            {
                manager.CreateConnection();
                manager.Connection.Open(
                    K2Connection.BuildManagementConnectionString(_k2));
                K2Connection.AssertAuthenticated(
                    manager.Connection,
                    _k2,
                    "K2 SmartForms workflow integration");
                return action(manager);
            }
            finally
            {
                if (manager.Connection != null)
                {
                    manager.Connection.Close();
                    manager.DeleteConnection();
                }
                manager.Dispose();
            }
        }

        public void Remove(WorkflowSettings workflow, SmartFormsIntegrationDescriptor form)
        {
            if (form == null) return;
            WithFormsManager(delegate(FormsManager manager)
            {
                var id = new Guid(form.FormId);
                var info = manager.GetForm(id);
                if (info.IsCheckedOut) throw new CliException("Check in the target Form first.");
                var xml = manager.GetFormDefinition(id);
                if (!XDocument.Parse(xml).Descendants("Action").Any(a =>
                    ReadProperty(a,"ProcessName") == workflow.ProcessFullName ||
                    ReadProperty(a,"ActivityFullName") == workflow.ProcessFullName + "\\Task")) return 0;
                VerifyWorkflowReferenceBindings(xml,workflow);
                var version = Convert.ToInt32(info.Version);
                var path = "form-" + id + "-v" + (version - 1) + ".xml";
                if (!System.IO.File.Exists(path) || !System.IO.File.Exists(path + ".receipt"))
                    throw new CliException("Missing exact pre-integration backup. Remove states in Designer or clean up a manifest-owned Form.");
                var original = System.IO.File.ReadAllText(path);
                if (System.IO.File.ReadAllText(path + ".receipt") != Digest(original) + ":" + Digest(xml))
                    throw new CliException("Form changed after integration. Automatic restore refused.");
                manager.CheckOutForm(id);
                try
                {
                    if (Convert.ToInt32(manager.GetForm(id).Version) != version + 1) throw new CliException("Form version changed.");
                    manager.DeployForms(original,info.CategoryPath,true);
                    if (manager.GetForm(id).IsCheckedOut) manager.CheckInForm(id);
                }
                catch
                {
                    var current = manager.GetForm(id);
                    if (current.IsCheckedOut && IsCurrentIdentity(current.CheckedOutBy)) manager.UndoFormCheckOut(id);
                    throw;
                }
                return 0;
            });
            AssertCheckedIn(form);
        }

        private static string Digest(string xml)
        {
            // K2 regenerates inherited rule instance IDs on every read. Retain definition
            // identities, controls, references, user actions, ordering and all values.
            var doc = XDocument.Parse(xml, LoadOptions.PreserveWhitespace);
            foreach (var rule in doc.Descendants().Where(x => (string)x.Attribute("IsInherited") == "True" &&
                x.Attribute("DefinitionID") != null && new[] { "Event", "Handler", "Action", "Condition" }.Contains(x.Name.LocalName)))
                rule.SetAttributeValue("ID", null);
            xml = doc.ToString(SaveOptions.DisableFormatting);
            using (var hash = System.Security.Cryptography.SHA256.Create())
                return Convert.ToBase64String(hash.ComputeHash(System.Text.Encoding.UTF8.GetBytes(xml)));
        }

        private HashSet<string> GetDefaultStateIds(string formId)
        {
            return WithFormsManager(delegate(FormsManager manager)
            {
                var definition = XDocument.Parse(manager.GetFormDefinition(new Guid(formId)));
                return new HashSet<string>(definition.Descendants()
                    .Where(x => string.Equals(x.Name.LocalName, "State", StringComparison.OrdinalIgnoreCase) &&
                        string.Equals((string)x.Attribute("IsDefault"), "True", StringComparison.OrdinalIgnoreCase))
                    .Select(x => (string)x.Attribute("ID"))
                    .Where(x => !string.IsNullOrWhiteSpace(x)), StringComparer.OrdinalIgnoreCase);
            });
        }

        private JObject GetContent(string formId, string fqn, bool start)
        {
            return JObject.Parse(InvokeData("GetFormContent", _host, formId, fqn, start, string.Empty));
        }

        internal static void VerifyWorkflowReferenceBindings(string xml, WorkflowSettings workflow)
        {
            var expected = workflow.RequestStatusUpdate == null ? workflow.SmartForms.PrimarySmartObject : workflow.RequestStatusUpdate.SmartObject;
            if (string.IsNullOrWhiteSpace(expected)) throw new CliException("An integrated workflow must declare its request SmartObject.");
            var document = XDocument.Parse(xml);
            var actions = document.Descendants().Where(x => x.Name.LocalName == "Action").ToArray();
            var starts = actions.Where(x => ReadProperty(x, "Method") == "StartProcess" && ReadProperty(x, "ProcessName") == workflow.ProcessFullName).ToArray();
            if (starts.Length != 1 || !starts[0].Descendants().Any(x => x.Name.LocalName == "Parameter"
                && (string)x.Attribute("TargetType") == "ProcessItemReference" && (string)x.Attribute("TargetID") == expected))
                throw new CliException("Workflow StartProcess must bind exactly one start to the configured request reference: " + expected);
            VerifyStartPresentation(document, starts[0], workflow.SmartForms);
            if (workflow.SmartForms.StartOnly) return;
            foreach (var entry in FormWorkflowRules.TaskStates(workflow))
            {
                var scoped = actions.Where(a => a.Ancestors("State").Any(x => (string)x.Element("Name") == entry.Key));
                var loads = scoped.Where(x => ReadProperty(x, "Method") == "LoadProcess" && ReadProperty(x, "ActivityFullName") == workflow.ProcessFullName + "\\" + entry.Value).ToArray();
                if (loads.Length != 1 || !loads[0].Descendants().Any(x => x.Name.LocalName == "Result"
                    && (string)x.Attribute("SourceType") == "ProcessItemReference" && (string)x.Attribute("SourceID") == expected))
                    throw new CliException("Workflow task LoadProcess must bind to the configured request reference: " + expected);
                var submits = scoped.Where(x => ReadProperty(x, "Method") == "ActionProcess" &&
                    ReadProperty(x, "ActivityFullName") == workflow.ProcessFullName + "\\" + entry.Value).ToArray();
                if (submits.Length != 1 || !submits[0].Ancestors("Event").Any(e => (string)e.Element("Name") == "WorkflowSubmit") ||
                    !submits[0].Descendants("Parameter").Any(p => (string)p.Attribute("SourceID") == "CurrentWorkflowActionName" &&
                        (string)p.Attribute("TargetID") == "ActionName") ||
                    !new[] { loads[0], submits[0] }.All(a => a.Descendants("Parameter").Any(p =>
                        (string)p.Attribute("SourceID") == "SerialNo" && (string)p.Attribute("TargetID") == "SerialNumber")))
                    throw new CliException("Expected one task submit rule with serial and selected action bindings.");
            }
        }

        private static void VerifyStartPresentation(XDocument document, XElement start, SmartFormsSettings settings)
        {
            var messages = new[] { new { Key = "Title", Text = settings.StartSuccessMessageTitle },
                new { Key = "Body", Text = settings.StartSuccessMessageBody } };
            if (string.IsNullOrWhiteSpace(settings.StartButtonText) && messages.All(x => string.IsNullOrWhiteSpace(x.Text))) return;

            var rule = start.Ancestors().FirstOrDefault(x => x.Name.LocalName == "Event" && (string)x.Attribute("SourceType") == "Control");
            var controlId = rule == null ? null : (string)rule.Attribute("SourceID");
            var button = string.IsNullOrWhiteSpace(controlId) ? null : document.Descendants().SingleOrDefault(x =>
                x.Name.LocalName == "Control" && (string)x.Attribute("Type") == "Button" && (string)x.Attribute("ID") == controlId);
            var state = start.Ancestors("State").FirstOrDefault();
            var captionOverride = controlId != null && state != null && state.Descendants("Parameter").Any(p =>
                (string)p.Attribute("TargetID") == "Text" && (string)p.Attribute("TargetType") == "ControlProperty" &&
                (string)p.Attribute("TargetPath") == controlId && (string)p.Element("SourceValue") == settings.StartButtonText);
            if (!string.IsNullOrWhiteSpace(settings.StartButtonText) && !captionOverride && (button == null || ReadProperty(button, "Text") != settings.StartButtonText))
                throw new CliException("SmartForm submission Button text differs from smartForms.startButtonText.");

            var parameters = document.Descendants().Where(x => x.Name.LocalName == "Event" && (string)x.Attribute("SourceID") == controlId)
                .SelectMany(x => x.Descendants()).Where(x => x.Name.LocalName == "Action" && (string)x.Attribute("Type") == "ShowMessage")
                .SelectMany(x => x.Descendants()).Where(x => x.Name.LocalName == "Parameter" && (string)x.Attribute("TargetType") == "MessageProperty");
            foreach (var message in messages.Where(x => !string.IsNullOrWhiteSpace(x.Text)))
                if (!parameters.Where(x => (string)x.Attribute("TargetID") == message.Key).SelectMany(x => x.Descendants())
                    .Any(x => x.Name.LocalName == "Source" && (string)x.Attribute("SourceType") == "Value" && x.Value == message.Text))
                    throw new CliException("SmartForm submission feedback differs from smartForms.startSuccessMessage" + message.Key + ".");
        }

        private static string ReadProperty(XElement element, string name)
        {
            return element.Elements().Where(x => x.Name.LocalName == "Properties").Elements()
                .Where(x => x.Name.LocalName == "Property" && x.Elements().Any(n => n.Name.LocalName == "Name" && n.Value == name))
                .SelectMany(x => x.Elements()).Where(x => x.Name.LocalName == "Value").Select(x => x.Value).FirstOrDefault();
        }

        private string InvokeData(string name, params object[] args) { return Convert.ToString(InvokeProvider(_dataType, name, args)); }

        private object InvokeProvider(Type type, string name, object[] args)
        {
            var provider = Activator.CreateInstance(type, _client);
            try { return type.GetMethods().Single(x => x.Name == name && x.GetParameters().Length == args.Length).Invoke(provider, args); }
            catch (TargetInvocationException ex) { throw new CliException("SmartForms integration failed: " + ex.GetBaseException().Message); }
        }

        private static JObject O(params object[] pairs)
        {
            var value = new JObject();
            for (var i = 0; i < pairs.Length; i += 2)
                value.Add((string)pairs[i], pairs[i + 1] == null ? JValue.CreateNull() : JToken.FromObject(pairs[i + 1]));
            return value;
        }

        private static string Nested(JObject value, string objectName, string propertyName)
        {
            var nested = value[objectName] as JObject;
            return nested == null ? string.Empty : Convert.ToString(nested[propertyName]);
        }
    }
}
