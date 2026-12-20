using System;
using System.Collections.Generic;
using System.Linq;
using System.Xml.Linq;

namespace K2SmartFormsCli
{
    public sealed class ListSearchPreset
    {
        public string Text { get; set; }
        public Dictionary<string,string> Values { get; set; }
    }

    internal static partial class ListSearchRules
    {
        private const string ToolbarLabel = "List section label";
        private static void ValidatePresets(ViewDefinition view)
        {
            var search = view.ListSearch;
            if (search.Presets == null) search.Presets = new List<ListSearchPreset>();
            var seen = new HashSet<string>(Same);
            var manual = search.Inputs.Any(i=>!i.PresetOnly);
            if (manual && !string.IsNullOrWhiteSpace(search.ButtonText)) seen.Add(search.ButtonText);
            else if (manual || search.Presets.Count == 0 || !string.IsNullOrEmpty(search.ButtonText))
                throw Error(view, "Use buttonText for manual search and presets for dedicated filter buttons.");
            foreach (var preset in search.Presets)
            {
                if (preset == null || string.IsNullOrWhiteSpace(preset.Text) || preset.Text != preset.Text.Trim() ||
                    preset.Text.Any(char.IsControl) || !seen.Add(preset.Text) || preset.Values == null)
                    throw Error(view,"Use distinct button text and a values map for each preset.");
                foreach (var pair in preset.Values)
                {
                    if (search.Inputs.Count(i=>Same.Equals(i.Target,pair.Key))!=1 || string.IsNullOrWhiteSpace(pair.Value) ||
                        pair.Value.Any(char.IsControl)) throw Error(view,"Preset needs one unambiguous List input per value.");
                }
            }
            foreach (var i in search.Inputs.Where(i=>i.PresetOnly))
                if (!search.Presets.Any(p=>p.Values.Keys.Contains(i.Target,Same)))
                    throw Error(view,"A preset-only input requires a mapped button.");
        }

        private static void ValidateRequired(ViewDefinition view)
        {
            if (view.ListSearch == null) return;
            var search = view.ListSearch;
            foreach (var i in search.Inputs.Where(i=>i.Required))
                if (search.AutoLoad || (i.PresetOnly && search.Inputs.Any(input=>!input.PresetOnly)) ||
                    search.Presets.Any(p=>!p.Values.Keys.Contains(i.Target,Same)))
                    throw Error(view,"Required List inputs must be provided on every path, including presets and initial load.");
        }

        private static string SetHeading(string xml, ViewDefinition spec, bool verify)
        {
            if (spec.ListSettings == null || spec.ListSettings.ToolbarLabel == null) return xml;
            var doc = XDocument.Parse(xml, LoadOptions.PreserveWhitespace);
            var view = doc.Descendants("View").Single();
            var cell = Toolbar(view,spec);
            if (verify)
            {
                var label = Placed(view,cell,spec,ToolbarLabel,"Label");
                if (Value(label,"Text")!=spec.ListSettings.ToolbarLabel) throw Error(spec,"Wrong list heading.");
                return xml;
            }
            Add(view,cell,ToolbarLabel,"Label",Property("Text",spec.ListSettings.ToolbarLabel));
            return doc.ToString(SaveOptions.DisableFormatting);
        }

        private static XElement WithValue(ListSearchInput input, string value)
        {
            var p=RuntimeState.Literal(value);
            p.Add(new XAttribute("TargetType",input.Mapping),new XAttribute("TargetID",input.Target),
                new XAttribute("TargetName",input.Target),new XAttribute("TargetDisplayName",input.Target));
            if(input.Required)p.Add(new XAttribute("IsRequired","True"));
            return p;
        }

        private static void Presets(XElement view, XElement cell, ViewDefinition spec, XElement source, bool verify)
        {
            var i=0;
            foreach(var preset in spec.ListSearch.Presets)
            {
                var name="List Filter "+(++i);
                var command=new XElement(source);
                command.SetAttributeValue("ID",Id());
                command.SetAttributeValue("DefinitionID",Id());
                command.SetAttributeValue("ExecutionType","Synchronous");
                command.Elements("Parameters").Remove();
                var mappings=new XElement("Parameters");
                var controls=new XElement("Parameters");
                foreach(var input in spec.ListSearch.Inputs)
                {
                    var literal=preset.Values.FirstOrDefault(p=>Same.Equals(input.Target,p.Key)).Value;
                    if(literal!=null)mappings.Add(WithValue(input,literal));
                    if(input.PresetOnly)continue;
                    var control=Placed(view,cell,spec,input.ControlName,"TextBox");
                    var value=RuntimeState.Literal(literal??"");
                    value.Add(new XAttribute("TargetType","Control"),new XAttribute("TargetID",control.Attribute("ID").Value),
                        new XAttribute("TargetName",input.ControlName),new XAttribute("TargetDisplayName",input.ControlName));
                    controls.Add(value);
                }
                if(mappings.HasElements)command.Element("Results").AddBeforeSelf(mappings);
                var steps=new List<XElement>();
                if(controls.HasElements)steps.Add(new XElement("Action",new XAttribute("ID",Id()),new XAttribute("DefinitionID",Id()),
                    new XAttribute("Type","Transfer"),new XAttribute("ExecutionType","Synchronous"),
                    new XElement("Properties",Property("Location","View"),Property("ViewID",view.Attribute("ID").Value)),controls));
                steps.Add(command);
                if(!verify)
                {
                    var id=Add(view,cell,name,"ToolBarButton",Property("Text",preset.Text),Property("ImageClass",preset.Values.Count==0?"refresh":"filter"),Property("Tooltip",preset.Text));
                    RuntimeState.BindClick(view,id,name,steps);
                    continue;
                }
                var button=Placed(view,cell,spec,name,"ToolBarButton");
                var key=button.Attribute("ID").Value;
                ControlRuleDefinition.VerifySystemEvent(view,key,"OnClick",spec.Name);
                var actions=view.Element("Events").Elements("Event").Where(e=>(string)e.Attribute("SourceID")==key &&
                    (string)e.Attribute("Type")=="User" && (string)e.Element("Name")=="OnClick").Descendants("Action").ToArray();
                if(actions.Length!=steps.Count || Value(button,"Text")!=preset.Text || Value(actions.Last(),"Method")!=spec.DefaultListMethod ||
                    Value(actions.Last(),"ViewID")!=view.Attribute("ID").Value) throw Error(spec,"Wrong preset target for "+name);
                for(var n=0;n<steps.Count;n++)
                {
                    var actual=actions[n].Elements("Parameters").Elements("Parameter").ToArray();
                    var expected=steps[n].Elements("Parameters").Elements("Parameter").ToArray();
                    if((string)steps[n].Attribute("Type")!=(string)actions[n].Attribute("Type") ||
                        (string)actions[n].Attribute("ExecutionType")!="Synchronous" || actual.Length!=expected.Length ||
                        expected.Any(p=>!actual.Any(a=> (string)p.Attribute("TargetID")== (string)a.Attribute("TargetID") &&
                            (string)p.Attribute("TargetType")== (string)a.Attribute("TargetType") &&
                            (string)a.Attribute("SourceType")=="Value" && (string)p.Element("SourceValue")==((string)a.Element("SourceValue")??""))))
                        throw Error(spec,"Preset action or literal mismatch for "+name);
                }
                VerifyGridResults(view,actions.Last(),spec);
            }
        }
    }
}
