using System;
using System.Linq;
using System.Collections.Generic;
using System.Xml.Linq;
using SourceCode.Forms.Management;

namespace K2SmartFormsCli
{
    // Form-owned bindings between independently generated Views. Keep the public contract by name.
    public sealed class ViewConnection
    {
        public string Source { get; set; }
        public string Event { get; set; }
        public List<ViewCall> Actions { get; set; }
    }

    public sealed class ViewCall
    {
        public string View { get; set; }
        public string Method { get; set; }
        public string Chart { get; set; }
        public string Panel { get; set; }
        public Dictionary<string,string> Fields { get; set; }
    }

    internal static partial class FormPreFillRules
    {
        internal static void CheckConnections(FormDefinition form, IEnumerable<ViewDefinition> all)
        {
            if(form.Connections==null)return;
            var embedded=all.Where(v=>form.Views.Contains(v.Name)).ToDictionary(v=>v.Name);
            var seen=new HashSet<string>(StringComparer.OrdinalIgnoreCase);
            foreach(var rule in form.Connections)
            {
                if(rule==null || String.IsNullOrEmpty(rule.Source) || !embedded.ContainsKey(rule.Source) ||
                   rule.Actions==null || rule.Actions.Count==0 || !seen.Add(rule.Source+"/"+rule.Event))
                    throw new CliException("Connections require distinct events on embedded Views with actions.");
                var source=embedded[rule.Source];
                if(rule.Event=="ListClick"?source.Type!="list":
                    !new[]{"Create","Update","Delete","Save"}.Contains(rule.Event) || !source.Methods.Contains(rule.Event))
                    throw new CliException("Unexpected connection source event "+rule.Event);
                var panels=new HashSet<string>(StringComparer.OrdinalIgnoreCase);
                foreach(var call in rule.Actions)
                {
                    if(call==null || String.IsNullOrEmpty(call.View) || !embedded.ContainsKey(call.View) || (call.View==rule.Source && call.Panel==null))
                        throw new CliException("A connection must target another embedded View.");
                    var target=embedded[call.View];
                    if(call.Panel!=null)
                    {
                        if((call.Panel!="expand" && call.Panel!="collapse") || call.Method!=null || call.Fields!=null ||
                            call.Chart!=null || !panels.Add(call.View)) throw new CliException("Use a single expand or collapse panel action per target.");
                        if(call.Panel=="collapse" && ViewInstanceSettings.Properties(form,call.View)
                            .Any(p=>p.Key=="IsCollapsible" && p.Value=="false"))
                            throw new CliException("Keep a visible expand button for " + call.View);
                        continue;
                    }
                    if(String.IsNullOrEmpty(call.Method) || target.DefaultListMethod!=call.Method ||
                       (call.Chart==null?target.Type!="list":!target.Charts.Any(c=>c.Name==call.Chart)))
                        throw new CliException("Refresh only the declared List method or chart on "+call.View);
                    if(call.Fields!=null && (rule.Event!="ListClick" || call.Chart!=null ||
                       call.Fields.Any(p=>!source.Properties.Contains(p.Value) || !target.Properties.Contains(p.Key))))
                        throw new CliException("Select declared List fields for a drill-through.");
                }
            }
        }

        internal static string Connections(string xml, FormDefinition spec, FormsManager manager, bool verify)
        {
            if(spec.Connections==null || spec.Connections.Count==0)return xml;
            var doc=XDocument.Parse(xml);
            var form=doc.Descendants("Form").Single();
            var state=BaseState(form);
            var names=spec.Connections.SelectMany(r=>r.Actions.Select(a=>a.View).Concat(new[]{r.Source})).Distinct().ToArray();
            var ids=names.ToDictionary(n=>n,n=>manager.GetView(n).Guid);
            var inst=names.ToDictionary(n=>n,n=>(string)form.Descendants("Item").Single(i=>
                String.Equals((string)i.Attribute("ViewID"),ids[n].ToString(),StringComparison.OrdinalIgnoreCase)).Attribute("ID"));
            var views=new Dictionary<string,XDocument>();
            Func<string,XDocument> view=n=>{
                if(!views.ContainsKey(n))views.Add(n,XDocument.Parse(manager.GetViewDefinition(ids[n])));
                return views[n];
            };
            foreach(var rule in spec.Connections)
            {
                var source=rule.Source;
                var events=state.Element("Events");
                var evt=events.Elements("Event").SingleOrDefault(x=>(string)x.Attribute("InstanceID")==inst[source] &&
                    (string)x.Attribute("SourceType")=="View" && (string)x.Element("Name")==rule.Event && (string)x.Attribute("Type")=="User");
                if(evt==null && !verify)
                {
                    evt=new XElement("Event",new XAttribute("ID",NewId()),new XAttribute("DefinitionID",NewId()),new XAttribute("Type","User"),
                        new XAttribute("SourceType","View"),new XAttribute("SourceID",ids[source]),new XAttribute("InstanceID",inst[source]),
                        new XAttribute("SourceName",source),new XAttribute("SourceDisplayName",source),new XElement("Name",rule.Event),
                        new XElement("Properties",Property("","ViewID",ids[source].ToString(),source,source),Property("","Location",spec.Name,null,null),
                            Property("","RuleFriendlyName","When "+source+" raises "+rule.Event,null,null)),
                        new XElement("Handlers",new XElement("Handler",new XAttribute("ID",NewId()),new XAttribute("DefinitionID",NewId()),
                            new XElement("Properties",Property("","HandlerName","IfLogicalHandler",null,null),Property("","Location","form",null,null)),
                            new XElement("Actions"))));
                    events.Add(evt);
                }
                if(evt==null)throw new CliException("Missing connection on "+source+" "+rule.Event);
                var actions=evt.Element("Handlers").Elements("Handler").Single().Element("Actions");
                var last=-1;
                foreach(var call in rule.Actions)
                {
                    var name=call.View;
                    var method=call.Panel==null?call.Method:call.Panel=="expand"?"Expand":"Collapse";
                    var vid=ids[name].ToString();
                    var id=inst[name];
                    var props=new XElement("Properties",Property("","Location",call.Chart==null?"View":"Control",null,null),
                        Property("","ViewID",vid,name,name),Property("","Method",method,method,method));
                    var action=new XElement("Action",new XAttribute("ID",NewId()),new XAttribute("DefinitionID",NewId()),
                        new XAttribute("Type","Execute"),new XAttribute("ExecutionType","Synchronous"),new XAttribute("InstanceID",id),props);
                    if(call.Chart!=null)
                    {
                        var init=view(name).Descendants("Event").Single(e=>(string)e.Element("Name")=="Initializing" && (string)e.Attribute("SourceName")==call.Chart);
                        var populate=init.Descendants("Action").Single(a=>ReadProperty(a,"Method")==call.Method);
                        foreach(var prop in new[]{"ObjectID","ControlID"})
                            props.Add(new XElement(populate.Element("Properties").Elements("Property").Single(p=>(string)p.Element("Name")==prop)));
                        var results=new XElement(populate.Element("Results"));
                        foreach(var result in results.Elements("Result"))result.SetAttributeValue("TargetInstanceID",id);
                        action.Add(results);
                    }
                    if(call.Fields!=null && call.Fields.Count>0)
                    {
                        var parameters=new XElement("Parameters");
                        foreach(var pair in call.Fields)
                        {
                            var field=view(source).Descendants("Field").Single(x=>(string)x.Element("Name")==pair.Value);
                            parameters.Add(new XElement("Parameter",new XAttribute("SourceInstanceID",inst[source]),
                                new XAttribute("SourceID",field.Attribute("ID").Value),new XAttribute("SourceName",pair.Value),
                                new XAttribute("SourceType","ViewField"),new XAttribute("TargetInstanceID",id),
                                new XAttribute("TargetID",pair.Key),new XAttribute("TargetName",pair.Key),new XAttribute("TargetType","ObjectProperty")));
                        }
                        action.Add(parameters);
                    }
                    if(!verify){actions.Add(action);continue;}
                    var ordered=actions.Elements("Action").ToList();
                    var bound=ordered.SingleOrDefault(a=>(string)a.Attribute("InstanceID")==id && ReadProperty(a,"Method")==method &&
                        ReadProperty(a,"ControlID")==ReadProperty(action,"ControlID"));
                    if(bound==null || ordered.IndexOf(bound)<=last || (string)bound.Attribute("ExecutionType")!="Synchronous" ||
                       (string)bound.Attribute("Type")!="Execute" || ReadProperty(bound,"ViewID")!=vid ||
                       ReadProperty(bound,"ObjectID")!=ReadProperty(action,"ObjectID"))
                        throw new CliException("Connection target or order mismatch on "+name);
                    last=ordered.IndexOf(bound);
                    if(call.Panel!=null && ordered.Skip(last+1).Any(a=>(string)a.Attribute("Type")=="Execute" &&
                        new[]{"Load","Read"}.Contains(ReadProperty(a,"Method"))))
                        throw new CliException("Load the selection before changing the panel state.");
                    foreach(var kind in new[]{"Parameter","Result"})
                    {
                        var actual=bound.Descendants(kind).ToArray();
                        var expected=action.Descendants(kind).ToArray();
                        if(actual.Length!=expected.Length || expected.Any(p=>!actual.Any(x=>p.Attributes().All(a=>(string)x.Attribute(a.Name)==a.Value))))
                            throw new CliException("Connection mapping drift on "+name);
                    }
                }
            }
            return doc.ToString(SaveOptions.DisableFormatting);
        }
    }
}
