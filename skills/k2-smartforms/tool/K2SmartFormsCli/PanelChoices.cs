using System;
using System.Linq;
using System.Collections.Generic;
using System.Xml.Linq;
using System.Web.Script.Serialization;

namespace K2SmartFormsCli
{
    public sealed class PanelVisibility
    {
        public string Source { get; set; }
        public string Value { get; set; }
        public string WhenHidden { get; set; }
    }

    internal static partial class RuntimeState
    {
        static string ChoiceData(PanelControl p)
        {
            return new JavaScriptSerializer().Serialize(p.Choices.Select(x=>new{value=x,display=x,isDefault=false}).ToArray());
        }
        static void CheckPanelChoices(ViewDefinition view)
        {
            var controls=PanelControls(view).ToList();
            foreach(var item in controls)
            {
                var allowed=item.Choices;
                if(item.Lookup!=null)
                {
                    if(item.Kind!="DropDown" || allowed!=null || item.MaxLength!=0 || item.HideWhen!=null || string.IsNullOrWhiteSpace(item.Lookup))
                        throw new CliException("Use lookup only on a DropDown without choices, maxLength or hideWhen: "+item.Name);
                }
                else if(item.Kind=="DropDown")
                {
                    if(allowed==null||allowed.Count<2||allowed.Count>40||allowed.Any(x=>string.IsNullOrWhiteSpace(x)||
                        x.Length>90 || x.Trim()!=x || x.IndexOfAny(new[]{'<','>','\r','\n'})>=0) ||
                        allowed.Distinct(StringComparer.OrdinalIgnoreCase).Count()!=allowed.Count ||
                        item.MaxLength!=0 || item.HideWhen!=null)
                        throw new CliException("A DropDown needs choices (2-40 unique visible values) or lookup (an entry in application.lookups) on "+item.Name);
                }
                else if(allowed!=null)throw new CliException("Only DropDown controls accept choices.");
                var c=item.HideWhen;
                if(c==null)continue;
                var source=controls.FirstOrDefault(x=>x.Name==c.Source);
                if(source==null || source.Kind!="DropDown" || source.Choices==null || !source.Choices.Contains(c.Value) ||
                   item.VisibleWhen!=null || (item.Kind!="TextBox"&&item.Kind!="TextArea") || c.WhenHidden!="retain")
                    throw new CliException("Use a visible choice, text target and explicit retain for "+item.Name);
            }
        }

        static void PanelChoices(XElement view,ViewDefinition spec,bool verify)
        {
            var events=view.Element("Events");
            Func<string,string> key=name=>(string)view.Element("Controls").Elements("Control").Single(x=>(string)x.Element("Name")==name).Attribute("ID");
            var rules=PanelControls(spec).Where(p=>p.HideWhen!=null).ToList();
            if(!rules.Any())return;
            if(!verify)Init(view);
            var initial=events.Elements("Event").Single(e=>(string)e.Attribute("Type")=="User" &&
                (string)e.Attribute("SourceType")=="View" && (string)e.Element("Name")=="Init");
            foreach(var group in rules.GroupBy(r=>r.HideWhen.Source))
            {
                var source=key(group.Key);
                var change=events.Elements("Event").SingleOrDefault(e=>(string)e.Attribute("Type")=="User" &&
                    (string)e.Attribute("SourceID")==source&&(string)e.Element("Name")=="OnChange");
                if(!verify)
                {
                    if(change!=null)throw new CliException("Conflicting change handler on "+group.Key);
                    change=Rule("Event",A("Type","User"),A("SourceID",source),A("SourceType","Control"),
                        A("SourceName",group.Key),A("SourceDisplayName",group.Key),new XElement("Name","OnChange"),
                        new XElement("Properties",P("RuleFriendlyName","When "+group.Key+" changes"),P("Location",spec.Name)),new XElement("Handlers"));
                    events.Add(change);
                }
                if(change==null)throw new CliException("Missing dropdown change event in "+spec.Name);
                foreach(var ev in new[]{initial,change})
                foreach(var rule in group)
                {
                    var target=key(rule.Name);
                    var label=key(rule.Name+" caption");
                    var match=rule.HideWhen.Value;
                    var condition=Rule("Condition",new XElement("Properties",P("Location","View"),P("Name","AdvancedCondition")),
                        new XElement("Expressions",new XElement("Equals",
                            new XElement("Item",A("SourceType","Control"),A("SourceID",source),A("SourceName",group.Key),A("SourceDisplayName",group.Key),A("DataType","Text")),
                            new XElement("Item",A("SourceType","Value"),A("DataType","Text"),match))));
                    foreach(var show in new[]{false,true})
                    {
                        var actions=new[]{target,label}.Select(t=>PropertyAction(view,t,"IsVisible",Literal(show?"true":"false"))).ToList();
                        if(verify)
                        {
                            var handler=ev.Element("Handlers").Elements("Handler").SingleOrDefault(h=>
                                ((string)h.Attribute("Type")=="Else")==show && h.Descendants("Action").Any(a=>CommandAttr(a,"ControlID")==target));
                            if(handler==null || (!show&&!handler.Descendants("Equals").Any(c=>c.Elements("Item").Any(i=>(string)i.Attribute("SourceID")==source) &&
                                c.Elements("Item").Any(i=>(string)i.Attribute("SourceType")=="Value" && i.Value==match))))
                                throw new CliException("Missing native conditional branches for "+rule.Name);
                            VerifySequence(handler.Element("Actions"),actions,false,rule.Name);
                        }
                        else ev.Element("Handlers").Add(Rule("Handler",show?A("Type","Else"):null,new XElement("Properties",
                            P("HandlerName",show?"ElseLogicalHandler":"IfLogicalHandler"),P("Location","view")),
                            show?null:new XElement("Conditions",condition),new XElement("Actions",actions)));
                    }
                }
            }
        }
    }
}
