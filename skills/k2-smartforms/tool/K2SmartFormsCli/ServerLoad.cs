using System;
using System.Linq;
using System.Xml.Linq;

namespace K2SmartFormsCli
{
    internal static partial class RuntimeState
    {
        static bool SimpleList(ApplicationOptions app,ViewDefinition v)
        {
            return v!=null && v.Type=="list" && v.DefaultListMethod=="List" && v.ListSearch==null &&
                app.Forms.Where(f=>f.Views.Concat(f.Tabs.SelectMany(t=>t.Views)).Contains(v.Name,StringComparer.OrdinalIgnoreCase))
                    .All(f=>!Gated(f) && f.Tabs.Count==0 && f.MasterDetail==null && f.Views.Count==1 && f.WorkflowStartButton==null && f.CompletionButton==null);
        }
        internal static void VerifyServerCalls(string xml,ApplicationOptions app)
        {
            if(app.Initialization=="client") return;
            var doc=XDocument.Parse(xml);
            var events=doc.Descendants("Event").Where(e=>(string)e.Element("Name")=="ServerPreRender" &&
                (string)e.Attribute("Type")=="User").ToArray();
            foreach(var item in doc.Descendants("Item").Where(i=>i.Attribute("ViewID")!=null &&
                app.Views.Any(v=>!v.ReuseExisting && v.Name==(string)i.Attribute("ViewName"))))
            {
                var instance=(string)item.Attribute("ID");
                foreach(var rule in events.Where(e=>(string)e.Attribute("SourceType")=="View" && (string)e.Attribute("InstanceID")==instance))
                {
                    var id=(string)rule.Attribute("DefinitionID");
                    var calls=events.Where(e=>(string)e.Attribute("SourceType")=="Form").SelectMany(e=>e.Descendants("Action"))
                        .Where(a=>(string)a.Attribute("Type")=="Execute" && (string)a.Attribute("InstanceID")==instance &&
                            a.Descendants("Property").Any(p=>(string)p.Element("Name")=="EventID" && (string)p.Element("Value")==id));
                    if(calls.Count()!=1) throw new CliException("Expected exactly one server call for "+(string)item.Attribute("ViewName"));
                }
            }
        }
        internal static string ServerLoad(string xml, ApplicationOptions app, ViewDefinition view, Func<Guid,string> read=null)
        {
            if(app.Initialization=="client") return xml;
            var doc=XDocument.Parse(xml);
            var kind=view==null?"Form":"View";
            var owner=doc.Descendants(kind).First();
            var events=owner.Descendants("Event");
            var init=events.Where(e=>(string)e.Attribute("SourceType")==kind && (string)e.Attribute("Type")=="User" && (string)e.Element("Name")=="Init");
            var actions=init.Elements("Handlers").Elements("Handler").Where(h=>!h.Descendants("Condition").Any() && h.Attribute("Type")==null)
                .Elements("Actions").Elements("Action").ToList();
            var move=actions.Where(a=>a.Descendants("Parameter").Any(p=>(string)p.Attribute("SourceID")==Flag &&
                (string)p.Attribute("TargetID")=="IsVisible" && (string)p.Attribute("SourceType")==kind+"Parameter")).ToList();
            if(SimpleList(app,view) && actions.Count==move.Count+1 && init.Count()==1 && init.Descendants("Handler").Count()==1)
            {
                var list=actions.Last();
                if((string)list.Attribute("Type")=="Execute" && !list.Descendants("Parameter").Any() &&
                    list.Descendants("Property").Any(p=>(string)p.Element("Name")=="Method" && (string)p.Element("Value")=="List"))
                    move.Add(list);
            }
            var embedded=new System.Collections.Generic.List<XElement>();
            if(view==null)
                foreach(var item in owner.Descendants("Item").Where(i=>i.Attribute("ViewID")!=null &&
                    app.Views.Any(v=>!v.ReuseExisting && v.Name==(string)i.Attribute("ViewName"))))
                {
                    var rule=XDocument.Parse(read((Guid)item.Attribute("ViewID"))).Descendants("Event")
                        .SingleOrDefault(e=>(string)e.Element("Name")=="ServerPreRender" && (string)e.Attribute("SourceType")=="View" && (string)e.Attribute("Type")=="User");
                    if(rule==null) continue;
                    rule.SetAttributeValue("InstanceID",(string)item.Attribute("ID"));
                    embedded.Add(rule);
                }
            if(move.Count+embedded.Count==0) return xml;
            XElement target;
            if(view==null)
                target=FormLayoutDefinition.EnsureFormLifecycleActions(owner,"ServerPreRender","FormServerPreRenderEvent","When the server loads the Form","When the server loads the Form");
            else
            {
                var id=(string)owner.Attribute("ID");
                target=new XElement("Actions");
                owner.Element("Events").Add(Rule("Event",A("Type","User"),A("SourceID",id),A("SourceType","View"),
                    A("SourceName",id),A("SourceDisplayName",view.Name),new XElement("Name","ServerPreRender"),
                    new XElement("Properties",P("ViewID",id),P("RuleFriendlyName","When the server loads the view"),P("Location",view.Name)),
                    new XElement("Handlers",Rule("Handler",new XElement("Properties",P("HandlerName","IfLogicalHandler"),P("Location","view")),target))));
            }
            foreach(var a in move)
            {
                a.Remove();
                if((string)a.Attribute("Type")=="Transfer")
                    foreach(var p in a.Descendants("Property").Where(p=>(string)p.Element("Name")=="DesignTemplate").ToList())
                    p.ReplaceWith(P("DesignTemplate","ServerSetControlProperties"));
                target.Add(a);
            }
            foreach(var e in embedded)
            {
                var instance=(string)e.Attribute("InstanceID");
                var id=(Guid)e.Attribute("DefinitionID");
                if(!target.Elements("Action").Any(a=>(string)a.Attribute("InstanceID")==instance && a.Descendants("Value").Any(x=>x.Value==id.ToString())))
                    target.Add(FormLayoutDefinition.BuildRuleCall(owner.Name.Namespace,instance,id,"When the server loads "+(string)e.Attribute("SourceDisplayName")+" View","ServerRuleExecute",null));
            }
            return doc.ToString(SaveOptions.DisableFormatting);
        }
    }
}
