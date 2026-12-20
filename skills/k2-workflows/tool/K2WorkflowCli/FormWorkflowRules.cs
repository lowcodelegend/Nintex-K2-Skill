using System;
using System.Linq;
using System.Xml.Linq;
using SourceCode.Forms.Management;

namespace K2WorkflowCli
{
    // Add workflow rules to the existing authoring definition using the same authenticated
    // FormsManager for checkout, update, and check-in. No implicit web-session identity.
    internal static class FormWorkflowRules
    {
        private static string Id() { return Guid.NewGuid().ToString(); }
        private static XAttribute A(string key, object value) { return new XAttribute(key, value); }
        private static XElement P(string key, string value)
        {
            return new XElement("Property", new XElement("Name", key), new XElement("Value", value));
        }
        private static XElement Rule(string type, params object[] content)
        {
            return new XElement(type, A("ID", Id()), A("DefinitionID", Id()), content);
        }
        private static XElement ActionNode(string method, string process)
        {
            var isStart = method == "StartProcess";
            return Rule("Action", A("Type", "ExecuteWorkflow"), A("ExecutionType", "Synchronous"),
                new XElement("Properties", P("Method", method), P("Location", "State"),
                    P(isStart ? "ProcessName" : "ActivityFullName", process)));
        }
        private static XElement Extend(XElement parent)
        {
            var copy = new XElement(parent);
            foreach (var node in copy.DescendantsAndSelf().Where(n => n.Attribute("DefinitionID") != null))
            {
                node.SetAttributeValue("ID", Id());
                node.SetAttributeValue("IsReference", "True");
                node.SetAttributeValue("IsInherited", "True");
            }
            copy.SetAttributeValue("IsExtended", "True");
            return copy;
        }
        private static XElement State(XElement parent, string name, bool makeDefault)
        {
            return new XElement("State", A("ID", Id()), A("ParentID", (string)parent.Attribute("ID")),
                makeDefault ? A("IsDefault", "True") : null, new XElement("Name", name), new XElement("Events"));
        }
        private static XElement Parameters(string source, string sourceType, string target, string targetType)
        {
            return new XElement("Parameter", A("SourceID",source), A("SourceType",sourceType),
                A("TargetID",target), A("TargetType",targetType));
        }

        private static XElement MessagePart(string name,string text)
        {
            var part=Parameters("Sources","Value",name,"MessageProperty");
            part.Add(A("TargetName",name),new XElement("SourceValue",new XAttribute(XNamespace.Xml+"space","preserve"),
                new XElement("Source",A("SourceType","Value"),text)));
            return part;
        }

        private static XElement SetButton(XElement form, XElement click, string property, string value)
        {
            var control = (string)click.Attribute("SourceID");
            var instance = (string)click.Attribute("InstanceID");
            var view = instance == null ? null : (string)form.Descendants("Item").Single(i => (string)i.Attribute("ID")==instance).Attribute("ViewID");
            var parameter = Parameters("Sources","Value",property,"ControlProperty");
            parameter.Add(A("TargetPath",control),A("TargetPathType","Control"),
                instance == null ? null : A("TargetInstanceID",instance),
                new XElement("SourceValue",new XAttribute(XNamespace.Xml+"space","preserve"),value));
            return Rule("Action",A("Type","Transfer"),A("ExecutionType","Synchronous"),
                instance == null ? null : A("InstanceID",instance),
                new XElement("Properties",P("Location","State"),P("DesignTemplate","SetControlProperties"),
                    P("ControlID",control),view == null ? P("FormID",(string)form.Attribute("ID")) : P("ViewID",view)),
                new XElement("Parameters",parameter));
        }

        internal static string Bind(FormsManager manager, WorkflowSettings workflow, string xml)
        {
            var doc = XDocument.Parse(xml, LoadOptions.PreserveWhitespace);
            var form = doc.Descendants("Form").Single();
            var settings = workflow.SmartForms;
            var states = form.Element("States");
            var parent = states.Elements("State").Single(x => (string)x.Attribute("IsBase") == "True");
            if (states.Elements("State").Any(x => (string)x.Element("Name") == settings.StartState ||
                (!settings.StartOnly && TaskStates(workflow).ContainsKey((string)x.Element("Name") ?? ""))))
            {
                SmartFormsIntegrationManager.VerifyWorkflowReferenceBindings(xml, workflow);
                return xml;
            }
            if (settings.MakeStartStateDefault && states.Elements("State").Any(x =>
                x != parent && (string)x.Attribute("IsDefault") == "True"))
                throw new CliException("Another Form state is already default. Review it before integrating.");
            var smo = workflow.RequestStatusUpdate == null ? settings.PrimarySmartObject : workflow.RequestStatusUpdate.SmartObject;
            var events = parent.Element("Events").Elements("Event").Where(e => (string)e.Attribute("Type") == "User").ToList();
            var matches = events.Where(e => (string)e.Element("Name") == "OnClick" &&
                new[] { (string)e.Attribute("SourceName"), (string)e.Attribute("SourceDisplayName") }
                    .Any(v => v != null && v.IndexOf(settings.StartRuleContains,StringComparison.OrdinalIgnoreCase) >= 0)).ToList();
            if (matches.Count != 1) throw new CliException("Expected one Start button matching " + settings.StartRuleContains + ", found " + matches.Count);
            var selected = matches[0];
            var items = form.Descendants("Item").Where(i => i.Attribute("ViewID") != null).Select(i => new {
                Instance = (string)i.Attribute("ID"),
                View = XDocument.Parse(manager.GetViewDefinition(new Guid((string)i.Attribute("ViewID"))))
            }).SelectMany(v => v.View.Descendants("Source").Where(x => (string)x.Attribute("ContextType") == "Primary"
                && (string)x.Attribute("SourceName") == smo).Select(x => new {v.Instance, v.View, Source = (string)x.Attribute("ID"),
                    Create = v.View.Descendants("Action").Any(a => a.Descendants("Property").Any(p => (string)p.Element("Name") == "Method" && (string)p.Element("Value") == "Create"))})).ToList();
            var preferred = items.Where(i => i.Instance == (string)selected.Attribute("InstanceID")).ToList();
            if (preferred.Count == 0) preferred = items.Where(i => i.Create).ToList();
            if (preferred.Count == 0) preferred = items;
            if (preferred.Count != 1) throw new CliException("Cannot resolve one primary View source for " + smo);
            var binding = preferred.Single();
            if (selected.Descendants("Action").Any(x => (string)x.Attribute("Type") == "ExecuteWorkflow"))
                throw new CliException("The selected button is already integrated.");
            var start = State(parent, settings.StartState, settings.MakeStartStateDefault);
            if (settings.MakeStartStateDefault) parent.SetAttributeValue("IsDefault",null);
            var submit = Extend(selected);
            var handlers = submit.Element("Handlers").Elements("Handler").ToList();
            if (handlers.Count != 1 || handlers[0].Element("Conditions") != null)
                throw new CliException("Select a dedicated unconditional submission button.");
            var h = handlers.Single();
            h.SetAttributeValue("IsExtended","True");
            var action = ActionNode("StartProcess",workflow.ProcessFullName);
            var input = Parameters(binding.Source,"ViewSource",smo,"ProcessItemReference");
            input.SetAttributeValue("SourceInstanceID",binding.Instance);
            var folio = Parameters("Sources","Value","Folio","WorkflowProcessProperty");
            folio.Add(new XElement("SourceValue",new XAttribute(XNamespace.Xml + "space","preserve"),workflow.Name));
            action.Add(new XElement("Parameters",input,folio));
            var actions=h.Element("Actions");
            if(settings.LockAfterSave)
            {
                // Run after successful validation and persistence. A failed Start leaves a saved record.
                actions.Add(SetButton(form,selected,"IsEnabled","false"));
                foreach(var fill in events.Where(e=>(string)e.Attribute("SourceName")=="btnPreFill"))
                    actions.Add(SetButton(form,fill,"IsEnabled","false"));
            }
            actions.Add(action);
            if(!string.IsNullOrWhiteSpace(settings.StartSuccessMessageBody) || !string.IsNullOrWhiteSpace(settings.StartSuccessMessageTitle))
                actions.Add(Rule("Action",A("Type","ShowMessage"),A("ExecutionType","Synchronous"),
                    new XElement("Properties",P("Location","State"),P("MessageLocation","Popup")),
                    new XElement("Parameters",MessagePart("Size","small"),MessagePart("Type","info"),
                        MessagePart("Title",settings.StartSuccessMessageTitle??"Submitted"),
                        MessagePart("Body",settings.StartSuccessMessageBody??"Submitted successfully."))));
            start.Element("Events").Add(submit);
            if (!string.IsNullOrWhiteSpace(settings.StartButtonText))
            {
                var show = Extend(events.Single(e => (string)e.Attribute("SourceType")=="Form" && (string)e.Element("Name")=="Init"));
                show.Element("Handlers").Add(Rule("Handler",new XElement("Properties",P("Location","State")),
                    new XElement("Actions",SetButton(form,selected,"Text",settings.StartButtonText))));
                start.Element("Events").Add(show);
            }
            states.Add(start);
            if (!settings.StartOnly)
            {
                var args = form.Element("Parameters");
                if (args == null) { args = new XElement("Parameters"); states.AddBeforeSelf(args); }
                if (!args.Elements("Parameter").Any(x => (string)x.Element("Name")=="SerialNo"))
                    args.Add(new XElement("Parameter",A("ID",Id()),A("DataType","Text"),new XElement("Name","SerialNo")));
                foreach (var entry in TaskStates(workflow))
                {
                    var task = State(parent,entry.Key,false);
                    var activity = workflow.ProcessFullName + @"\" + entry.Value;
                    var init = Extend(events.Single(e => (string)e.Attribute("SourceType")=="Form" && (string)e.Element("Name")=="Init"));
                    var load = ActionNode("LoadProcess",activity);
                    load.Element("Properties").Add(P("WorkflowAllocate","True"),P("WFMessage","Worklist item submitted successfully."),
                        P("WorkflowStripLocation",settings.WorkflowStripLocation ?? "bottom"));
                    var serial = Parameters("SerialNo","FormParameter","SerialNumber","WorkflowProcessProperty");
                    load.Add(new XElement("Parameters",serial), new XElement("Results",new XElement("Result",A("SourceID",smo),
                        A("SourceType","ProcessItemReference"),A("TargetInstanceID",binding.Instance),A("TargetID",binding.Source),A("TargetType","ViewSource"))));
                    var read = TaskHandler(activity,load);
                    // Submission and demo actions are inherited from the base state.
                    foreach (var click in events.Where(e => e == selected || (string)e.Attribute("SourceName") == "btnPreFill"))
                        read.Element("Actions").Add(SetButton(form,click,"IsVisible","false"));
                    if (workflow.ReviewCycle != null)
                    {
                        // Task submission records a decision, never an implicit request edit.
                        var fields=binding.View.Descendants("Control").Where(c =>
                            c.Attribute("FieldID") != null && c.Attribute("ID") != null &&
                            c.Ancestors("Controls").Any()).Select(c => (string)c.Attribute("ID")).Distinct().ToArray();
                        if (fields.Length == 0) throw new CliException("No bound request controls to disable in review states.");
                        foreach (var id in fields)
                        {
                            var target=new XElement("Event",A("SourceID",id),A("InstanceID",binding.Instance));
                            read.Element("Actions").Add(SetButton(form,target,"IsEnabled","false"));
                        }
                    }
                    init.Element("Handlers").AddFirst(read);
                    var complete = ActionNode("ActionProcess",activity);
                    complete.Add(new XElement("Parameters",new XElement(serial),Parameters("CurrentWorkflowActionName","SystemVariable","ActionName","WorkflowProcessProperty")));
                    task.Element("Events").Add(init,Rule("Event",A("Type","User"),A("SourceID",(string)form.Attribute("ID")),
                        A("SourceType","Form"),A("SourceName",settings.Form),A("SourceDisplayName",settings.Form),
                        new XElement("Name","WorkflowSubmit"),new XElement("Handlers",TaskHandler(activity,complete))));
                    states.Add(task);
                }
            }
            var result = doc.ToString(SaveOptions.DisableFormatting);
            SmartFormsIntegrationManager.VerifyWorkflowReferenceBindings(result,workflow);
            return result;
        }

        internal static System.Collections.Generic.Dictionary<string,string> TaskStates(WorkflowSettings workflow)
        {
            var tasks = new System.Collections.Generic.Dictionary<string,string>(StringComparer.OrdinalIgnoreCase);
            tasks.Add(workflow.SmartForms.TaskState,"Task");
            if (workflow.ReviewCycle != null)
            {
                tasks.Add(workflow.ReviewCycle.FinalState,"Task 2");
                tasks.Add(workflow.ReviewCycle.CorrectionState,"Task 3");
            }
            return tasks;
        }

        private static XElement TaskHandler(string activity, XElement action)
        {
            var serial = new XElement("Source",A("SourceType","FormParameter"),A("SourceID","SerialNo"),A("SourceName","SerialNo"),A("SourceDisplayName","SerialNo"));
            var condition = Rule("Condition",new XElement("Properties",P("Location","Form"),P("Name","IsCurrentActivityContextCondition"),
                P("SerialNumber",serial.ToString(SaveOptions.DisableFormatting))),new XElement("Expressions",new XElement("Equals",
                    new XElement("Item",A("SourceType","SystemVariable"),A("SourceID","CurrentWorkflowActivityName"),A("DataType","Text")),
                    new XElement("Item",A("SourceType","WorkflowActivity"),A("SourceID",activity),A("SourceName",activity),A("SourceDisplayName",activity.Substring(activity.LastIndexOf('\\')+1)),A("DataType","Text")))));
            return Rule("Handler",new XElement("Properties",P("Location","State")),new XElement("Conditions",condition),new XElement("Actions",action));
        }
    }
}
