using System;
using System.Collections.Generic;
using System.Linq;
using System.Xml.Linq;
using SourceCode.SmartObjects.Client;

namespace K2SmartFormsCli
{
    public sealed class ListSearchDefinition
    {
        public ListSearchDefinition() { Presets=new List<ListSearchPreset>(); }
        public List<ListSearchPreset> Presets { get; set; }
        public bool AutoLoad { get; set; }
        public string ButtonText { get; set; }
        public List<ListSearchInput> Inputs { get; set; }
    }

    public sealed class ListSearchInput
    {
        public bool PresetOnly { get; set; }
        public string Target { get; set; }
        public string TargetType { get; set; }
        public string Label { get; set; }
        internal bool Required;
        internal string DataType;
        internal string ControlName { get { return "Search " + TargetType + " " + Target; } }
        internal string Mapping { get { return TargetType == "parameter" ? "MethodParameter" : "ObjectProperty"; } }
    }

    internal static partial class ListSearchRules
    {
        private const string Button = "List Search Button";
        private static readonly StringComparer Same = StringComparer.OrdinalIgnoreCase;
        private static CliException Error(ViewDefinition view, string text)
        {
            return new CliException("View '" + view.Name + "' (" + view.SmartObject + "." + view.DefaultListMethod + "): " + text);
        }

        internal static void ValidateManifest(ViewDefinition view)
        {
            var search = view.ListSearch;
            if (search == null) return;
            if (view.Type != "list" || view.Options.Contains("editable", Same) ||
                view.WebComponents.Count != 0 || view.Charts.Count != 0 || view.MetricCards.Count != 0 || view.LifecycleTrackers.Count != 0)
                throw Error(view, "listSearch requires an ordinary read-only list view.");
            // A chart can narrow a browse-only List. Offer a single native
            // reset without introducing a redundant textbox or a fake field.
            if (search.Inputs == null || (search.Inputs.Count == 0 &&
                (!search.AutoLoad || search.Presets == null || search.Presets.Count != 1)))
                throw Error(view, "Supply List inputs, or use autoLoad with a single reset preset and inputs: [].");
            var seen = new HashSet<string>(Same);
            foreach (var input in search.Inputs)
            {
                if (input == null || string.IsNullOrWhiteSpace(input.Target) || string.IsNullOrWhiteSpace(input.Label))
                    throw Error(view, "Each listSearch input needs target and label.");
                input.TargetType = (input.TargetType ?? "property").Trim().ToLowerInvariant();
                if (input.TargetType != "property" && input.TargetType != "parameter")
                    throw Error(view, "targetType must be property or parameter.");
                if (!seen.Add(input.ControlName)) throw Error(view, "Duplicate listSearch target " + input.Target);
            }
            ValidatePresets(view);
            if (!view.Options.Contains("toolbar", Same)) view.Options.Add("toolbar");
        }

        internal static void Resolve(ViewDefinition view, SmartObject smartObject)
        {
            if (view.Type != "list" && view.Type != "capture") return;
            var lists = smartObject.ListMethods.Cast<SmartListMethod>().ToList();
            if (view.Type == "capture")
            {
                var invalid = lists.FirstOrDefault(m => view.Methods.Contains(m.Name, Same));
                if (invalid != null) throw new CliException("View '" + view.Name + "': List method '" + invalid.Name +
                    "' cannot be an instance button on capture. Use a list view with defaultListMethod and listSearch for inputs.");
            }
            if (view.Type != "list") return;
            var method = lists.FirstOrDefault(m => Same.Equals(m.Name, view.DefaultListMethod));
            if (method == null) throw Error(view, "defaultListMethod must be a List method.");
            view.DefaultListMethod = method.Name;
            var properties = method.InputProperties.Cast<SmartProperty>().ToDictionary(p => p.Name, p => p.Type.ToString(), Same);
            var required = method.RequiredProperties.Cast<SmartProperty>().ToList();
            foreach (var p in required) properties[p.Name] = p.Type.ToString();
            var parameters = method.Parameters.Cast<SmartParameter>().ToList();
            Bind(view, properties, required.Select(p => p.Name),
                parameters.ToDictionary(p => p.Name, p => p.Type.ToString(), Same),
                parameters.Where(p => p.IsRequired).Select(p => p.Name));
        }

        internal static void Bind(ViewDefinition view, IDictionary<string,string> properties, IEnumerable<string> requiredProperties,
            IDictionary<string,string> parameters, IEnumerable<string> requiredParameters)
        {
            var missing = new HashSet<string>(requiredProperties.Select(p => "property " + p)
                .Concat(requiredParameters.Select(p => "parameter " + p)), Same);
            if (view.ListSearch != null)
                foreach (var input in view.ListSearch.Inputs)
                {
                    var available = input.TargetType == "parameter" ? parameters : properties;
                    var target = available.Keys.FirstOrDefault(k => Same.Equals(k, input.Target));
                    if (target == null) throw Error(view, "Unknown List input " + input.TargetType + " " + input.Target);
                    input.Target = target;
                    input.Required = missing.Remove(input.TargetType + " " + target);
                    switch (available[target].ToLowerInvariant())
                    {
                        case "text": case "memo": case "guid": input.DataType = "Text"; break;
                        case "number": case "autonumber": case "decimal": input.DataType = "Number"; break;
                        default: throw Error(view, "Unsupported search input type " + available[target] + " for " + target);
                    }
                }
            if(!String.IsNullOrEmpty(view.FormListParameter))
            {
                // The owning Form supplies this key. K2 reports the same required argument
                // as both a property and a parameter on a native Query method.
                var key=view.FormListParameter;
                if(!view.FormDrivenList || view.ListSearch!=null || view.ReuseExisting ||
                   view.DefaultListMethod!="List" || !parameters.ContainsKey(key))
                    throw Error(view,"Expected a Form-owned Query parameter: "+key);
                missing.Remove("parameter "+key);
                missing.Remove("property "+key);
            }
            ValidateRequired(view);
            if (missing.Count != 0) throw Error(view, "Missing required List inputs: " +
                string.Join(", ", missing.OrderBy(x => x, Same)) +
                (String.IsNullOrEmpty(view.FormListParameter) ? ". Map each in listSearch.inputs." :
                    ". formListParameter binds one input only. Use a single scoped key or a supported multi-input List search."));
        }

        private static string Id() { return Guid.NewGuid().ToString(); }
        private static XElement Property(string key, string value)
        {
            return new XElement("Property", new XElement("Name", key), new XElement("DisplayValue", value),
                new XElement("NameValue", value), new XElement("Value", value));
        }
        private static string Value(XElement element, string key)
        {
            return (string)element.Elements("Properties").Elements("Property")
                .Where(p => (string)p.Element("Name") == key).Elements("Value").FirstOrDefault();
        }
        private static string Add(XElement view, XElement cell, string name, string type, params XElement[] properties)
        {
            var id = Id();
            view.Element("Controls").Add(new XElement("Control", new XAttribute("ID", id), new XAttribute("Type", type),
                new XElement("Name", name), new XElement("DisplayName", name),
                new XElement("Properties", Property("ControlName", name), properties)));
            cell.Add(new XElement("Control", new XAttribute("ID", id)));
            return id;
        }

        private static XElement Toolbar(XElement view, ViewDefinition spec)
        {
            var cell = view.Element("Canvas").Descendants("Section")
                .Where(s => (string)s.Attribute("Type") == "ToolBar").Descendants("Cell").FirstOrDefault();
            if (cell == null) throw Error(spec, "No native toolbar for listSearch.");
            return cell;
        }

        private static IEnumerable<XElement> Calls(XElement view, ViewDefinition spec)
        {
            return view.Element("Events").Descendants("Action").Where(a => (string)a.Attribute("Type") == "Execute"
                && Same.Equals(Value(a, "Method"), spec.DefaultListMethod) && Value(a, "ControlID") == null);
        }

        public static string Apply(string xml, ViewDefinition spec)
        {
            xml=SetHeading(xml,spec,false);
            if (spec.ListSearch == null) return xml;
            var doc = XDocument.Parse(xml, LoadOptions.PreserveWhitespace);
            var view = doc.Descendants("View").Single();
            var cell = Toolbar(view, spec);
            var calls = Calls(view, spec).ToList();
            if (calls.Count != 1 || (string)calls[0].Ancestors("Event").First().Element("Name") != "Init")
                throw Error(spec, "Expected one native grid Init action.");
            var execute = calls[0];
            var init = execute.Ancestors("Event").First();
            var handler = execute.Ancestors("Handler").First();
            var results = execute.Element("Results");
            if (results == null) throw Error(spec, "Missing native grid result block for columns: " + string.Join(", ", spec.Properties));
            if (execute.Elements("Parameters").Any(p => p.HasElements))
                throw Error(spec, "Native List already has input mappings. Cannot safely replace them.");
            if(spec.ListSearch.AutoLoad)
            {
                execute=new XElement(execute);
                results=execute.Element("Results");
                execute.SetAttributeValue("ID",Id());
                execute.SetAttributeValue("DefinitionID",Id());
            }
            else
            {
                execute.Remove();
                if (!handler.Descendants("Action").Any()) handler.Remove();
                if (!init.Descendants("Handler").Any()) init.Remove();
            }
            execute.Elements("Parameters").Remove();
            var mappings = new XElement("Parameters");
            results.AddBeforeSelf(mappings);
            foreach (var input in spec.ListSearch.Inputs.Where(i=>!i.PresetOnly))
            {
                Add(view, cell, input.ControlName + " Label", "Label", Property("Text", input.Label));
                var id = Add(view, cell, input.ControlName, "TextBox", Property("DataType", input.DataType),
                    Property("Width","168px"),Property("WaterMarkText", input.Label), Property("AccessibilityText",input.Label), Property("IsRequired", input.Required ? "true" : "false"));
                mappings.Add(new XElement("Parameter", new XAttribute("SourceType", "Control"), new XAttribute("SourceID", id),
                    new XAttribute("SourceName", input.ControlName), new XAttribute("SourceDisplayName", input.ControlName),
                    new XAttribute("TargetType", input.Mapping), new XAttribute("TargetID", input.Target),
                    new XAttribute("TargetName", input.Target), new XAttribute("TargetDisplayName", input.Target),
                    input.Required ? new XAttribute("IsRequired", "True") : null));
            }
            if(mappings.HasElements)
            {
                var button=Add(view,cell,Button,"ToolBarButton",Property("Text",spec.ListSearch.ButtonText),Property("ImageClass","search"),Property("Tooltip",spec.ListSearch.ButtonText));
                RuntimeState.BindClick(view,button,Button,new[]{execute});
            }
            Presets(view,cell,spec,execute,false);
            return doc.ToString(SaveOptions.DisableFormatting);
        }

        private static XElement Placed(XElement view, XElement cell, ViewDefinition spec, string name, string type)
        {
            var controls = view.Element("Controls").Elements("Control").Where(c => (string)c.Element("Name") == name).ToList();
            if (controls.Count != 1 || (string)controls[0].Attribute("Type") != type ||
                cell.Elements("Control").Count(c => (string)c.Attribute("ID") == (string)controls[0].Attribute("ID")) != 1)
                throw Error(spec, "Missing or duplicate search control " + name);
            return controls[0];
        }

        public static void Verify(string xml, ViewDefinition spec)
        {
            SetHeading(xml,spec,true);
            if (spec.ListSearch == null) return;
            var view = XDocument.Parse(xml).Descendants("View").Single();
            var cell = Toolbar(view, spec);
            var search=spec.ListSearch;
            var calls = Calls(view, spec).ToList();
            var manual=search.Inputs.Count(i=>!i.PresetOnly);
            var initial=calls.Where(a=>new[]{"Init","ServerPreRender"}.Contains((string)a.Ancestors("Event").First().Element("Name")) &&
                (string)a.Ancestors("Event").First().Attribute("SourceType")=="View").ToArray();
            if(calls.Count!=search.Presets.Count+(manual>0?1:0)+(search.AutoLoad?1:0) ||
               initial.Length!=(search.AutoLoad?1:0) || initial.Any(a=>a.Descendants("Parameter").Any()))
                throw Error(spec,"Expected exactly one search Execute per button and " + (search.AutoLoad?"one initial List.":"no automatic List.")+" Found "+calls.Count+" calls and "+initial.Length+" initial.");
            if(search.AutoLoad)VerifyGridResults(view,initial[0],spec);
            Presets(view,cell,spec,calls.First(),true);
            if(manual==0)return;
            var button = Placed(view, cell, spec, Button, "ToolBarButton");
            var id = (string)button.Attribute("ID");
            ControlRuleDefinition.VerifySystemEvent(view, id, "OnClick", spec.Name);
            var execute=calls.SingleOrDefault(a=>(string)a.Ancestors("Event").First().Attribute("SourceID")==id);
            if(execute==null)throw Error(spec,"Missing search button mapping.");
            var click = execute.Ancestors("Event").First();
            if ((string)click.Attribute("Type") != "User" || (string)click.Element("Name") != "OnClick" ||
                (string)click.Attribute("SourceID") != id || Value(button, "Text") != spec.ListSearch.ButtonText ||
                Value(execute, "ViewID") != (string)view.Attribute("ID"))
                throw Error(spec, "Search must execute on the declared button in this view.");
            var mappings = execute.Elements("Parameters").Elements("Parameter").ToList();
            if (mappings.Count != manual) throw Error(spec, "Search input mapping count mismatch.");
            foreach (var input in spec.ListSearch.Inputs.Where(i=>!i.PresetOnly))
            {
                var control = Placed(view, cell, spec, input.ControlName, "TextBox");
                if (Value(control, "DataType") != input.DataType ||
                    !Same.Equals(Value(control, "IsRequired"), input.Required.ToString()) ||
                    mappings.Count(p => (string)p.Attribute("SourceType") == "Control" &&
                    (string)p.Attribute("SourceID") == (string)control.Attribute("ID") &&
                    (string)p.Attribute("TargetType") == input.Mapping && (string)p.Attribute("TargetID") == input.Target &&
                    (!input.Required || Same.Equals((string)p.Attribute("IsRequired"), "true"))) != 1)
                    throw Error(spec, "Invalid search mapping for " + input.Target);
            }
            VerifyGridResults(view, execute, spec);
        }

        // K2 can put a localized display label in Name. FieldName is the SmartObject identity.
        private static string FieldIdentity(XElement field)
        {
            var systemName = (string)field.Element("FieldName");
            return string.IsNullOrWhiteSpace(systemName) ? (string)field.Element("Name") : systemName;
        }

        private static void VerifyGridResults(XElement view, XElement execute, ViewDefinition spec)
        {
            var fields = view.Elements("Sources").Elements("Source")
                .Where(s => Same.Equals((string)s.Attribute("ContextType"), "Primary"))
                .Elements("Fields").Elements("Field").ToList();
            if (fields.Count == 0) throw Error(spec, "No primary View fields for grid result verification.");

            var results = execute.Elements("Results").Elements("Result").Where(r =>
                (string)r.Attribute("TargetType") == "ViewField" && (string)r.Attribute("SourceType") == "ObjectProperty").ToList();
            if (results.Count == 0)
                throw Error(spec, "No ObjectProperty to ViewField grid results for columns: " + string.Join(", ", spec.Properties));

            // JSSP can echo inputs as outputs. Only the requested columns must be present.
            foreach (var name in spec.Properties)
            {
                var matches = results.Where(r => Same.Equals((string)r.Attribute("SourceID"), name)).ToList();
                if (matches.Count != 1)
                    throw Error(spec, "Expected one grid result for property '" + name + "', found " + matches.Count +
                        ". Returned properties: " + string.Join(", ", results.Select(r => (string)r.Attribute("SourceID"))));
                var target = (string)matches[0].Attribute("TargetID");
                var mapped = fields.Where(f => !string.IsNullOrWhiteSpace(target) &&
                    Same.Equals((string)f.Attribute("ID"), target)).ToList();
                if (mapped.Count != 1)
                    throw Error(spec, "Invalid grid result for property '" + name + "': target '" + target +
                        "' resolves to " + mapped.Count + " primary fields.");
                if (!Same.Equals(FieldIdentity(mapped[0]), name))
                    throw Error(spec, "Invalid grid result for property '" + name + "': target '" + target +
                        "' maps to field '" + FieldIdentity(mapped[0]) + "'.");
            }
        }
    }
}
