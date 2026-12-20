using System;
using System.Linq;
using System.Xml.Linq;
using System.Collections.Generic;

namespace K2SmartFormsCli
{
    internal static partial class RuntimeState
    {
        internal static string Workspace(string xml, ViewDefinition spec, string runtime, bool verify)
        {
            if (spec.RoleMenu == null) return xml;
            var d=XDocument.Parse(xml);
            var v=d.Descendants("View").Single();
            var viewId=(string)v.Attribute("ID");
            var grid=v.Descendants("Section").Single(s=>(string)s.Attribute("Type")=="Body").Element("Control");
            var events=v.Element("Events");
            if(verify){
                Func<string,string> controlIdFor=name=>(string)v.Element("Controls").Elements("Control").Single(c=>(string)c.Element("Name")==name).Attribute("ID");
                var expected=new Dictionary<string,string>{{"Notice","AccessNotice"},{"Revision","NoteRevision"},{"NoteText","WorkspaceNote"}};
                foreach(var role in spec.RoleMenu.Keys)expected.Add("Can"+role,"can"+role);
                foreach(var pair in spec.RoleMenu){
                    var target=runtime.TrimEnd('/')+"/Form/"+Uri.EscapeDataString(pair.Value)+"/";
                    var click=events.Elements("Event").Single(e=>(string)e.Attribute("SourceName")=="btn"+pair.Key && (string)e.Attribute("Type")=="User");
                    if(!click.Descendants("Source").Any(x=>x.Value==target))throw new CliException("Role menu route changed.");
                }
                foreach(var name in new[]{"Init","btnSaveNote","btnRefreshAccess"}){
                    var ev=events.Elements("Event").Single(e=>(string)e.Attribute("Type")=="User" && (name=="Init"?(string)e.Element("Name")==name:(string)e.Attribute("SourceName")==name));
                    var call=ev.Descendants("Action").Single(a=>(string)a.Attribute("Type")=="Execute");
                    if(!call.Descendants("Property").Any(p=>(string)p.Element("Name")=="Method" && (string)p.Element("Value")=="List"))
                        throw new CliException("Workspace method changed.");
                    foreach(var output in expected){
                        var result=call.Descendants("Result").Single(r=>(string)r.Attribute("SourceID")==output.Key);
                        if((string)result.Attribute("TargetID")!=controlIdFor(output.Value))throw new CliException("Workspace output changed: "+output.Key);
                    }
                    var checks=spec.RoleMenu.Keys.ToDictionary(key=>"btn"+key,key=>"can"+key);
                    checks.Add("btnSaveNote","canRequester");checks.Add("WorkspaceNote","canRequester");
                    foreach(var check in checks){
                        var mapping=ev.Descendants("Parameter").Single(p=>(string)p.Attribute("TargetPath")==controlIdFor(check.Key));
                        if((string)mapping.Attribute("SourceID")!=controlIdFor(check.Value) ||
                           (string)mapping.Attribute("TargetID")!=(check.Key=="WorkspaceNote"?"IsEnabled":"IsVisible"))
                            throw new CliException("Workspace access binding changed on "+check.Key);
                    }
                    if(name=="btnSaveNote"){
                        foreach(var arg in new Dictionary<string,string>{{"ExpectedRevision","NoteRevision"},{"NewNote","WorkspaceNote"}})
                            if(!call.Descendants("Parameter").Any(p=>(string)p.Attribute("TargetID")==arg.Key && (string)p.Attribute("SourceID")==controlIdFor(arg.Value)))
                                throw new CliException("Workspace save input changed.");
                    }
                    if(call.Descendants("Result").Count()!=spec.RoleMenu.Count+3 ||
                        call.Descendants("Parameter").Count()!=(name=="btnSaveNote"?3:0))
                        throw new CliException("Workspace method mappings changed.");
                }
                return xml;
            }
            grid.Element("Rows").RemoveNodes();
            var init=Init(v);
            init.RemoveNodes();
            Func<string,string,string,string,string> control=(kind,name,text,property)=>{
                var id=Add(v,kind,name,P("Text",text),P(property,"false"));
                Row(v,grid,name,new XElement("Control",A("ID",id)));
                return id;
            };
            Action<string,XElement> clickRule=(name,actions)=>{
                var controlId=(string)v.Element("Controls").Elements("Control").Single(c=>(string)c.Element("Name")==name).Attribute("ID");
                events.Add(ControlRuleDefinition.BuildSystemEvent(XNamespace.None,controlId,"OnClick"),
                    Rule("Event",A("Type","User"),A("SourceID",controlId),A("SourceType","Control"),A("SourceName",name),A("SourceDisplayName",name),
                    new XElement("Name","OnClick"),new XElement("Properties",P("RuleFriendlyName","When "+name+" is clicked"),P("Location","View")),
                    new XElement("Handlers",Rule("Handler",new XElement("Properties",P("HandlerName","IfLogicalHandler"),P("Location","View")),actions))));
            };
            var outputs=new Dictionary<string,string>();
            var flags=new Dictionary<string,string>();
            foreach(var pair in spec.RoleMenu){
                var name="btn"+pair.Key;
                var target=runtime.TrimEnd('/')+"/Form/"+Uri.EscapeDataString(pair.Value)+"/";
                var caption=pair.Value.Substring(pair.Value.IndexOf('.')+1);
                var id=control("Button",name,"Open "+caption,"IsVisible");
                var flag=control("DataLabel","can"+pair.Key,"","IsVisible");
                outputs["Can"+pair.Key]=flag;
                flags[id]=flag;
                var navigate=Rule("Action",A("Type","Navigate"),A("ExecutionType","Synchronous"),
                    new XElement("Properties",P("Url","baseURL"),P("Target","_self"),P("Location","View")),
                    new XElement("Parameters",new XElement("Parameter",A("SourceID","Sources"),A("SourceType","Value"),A("TargetID","BaseURL"),
                        A("TargetName","BaseURL"),A("TargetType","Value"),new XElement("SourceValue",new XAttribute(XNamespace.Xml+"space","preserve"),new XElement("Source",A("SourceType","Value"),target)))));
                clickRule(name,new XElement("Actions",navigate));
            }
            outputs["Notice"]=control("DataLabel","AccessNotice","Loading permissions","IsReadOnly");
            var note=control("TextBox","WorkspaceNote","","IsEnabled");
            outputs["NoteText"]=note;
            outputs["Revision"]=control("DataLabel","NoteRevision","","IsVisible");
            var save=control("Button","btnSaveNote","Save personal note","IsVisible");
            flags[save]=outputs["CanRequester"];
            control("Button","btnRefreshAccess","Refresh access","IsReadOnly");
            Func<string,string,XElement> input=(source,key)=>new XElement("Parameter",A("SourceType","Control"),A("SourceID",source),
                A("TargetType","MethodParameter"),A("TargetID",key),A("TargetName",key),A("TargetDisplayName",key));
            Action<XElement,bool> bind=(actions,write)=>{
                var args=new XElement("Parameters");
                if(write){
                    args.Add(input(note,"NewNote"),input(outputs["Revision"],"ExpectedRevision"),
                        new XElement("Parameter",A("SourceID","Sources"),A("SourceType","Value"),A("TargetType","MethodParameter"),
                            A("TargetID","DoSave"),A("TargetName","DoSave"),new XElement("SourceValue","1")));
                }
                actions.Add(Rule("Action",A("Type","Execute"),A("ExecutionType","Synchronous"),
                    new XElement("Properties",P("Location","View"),P("Method","List"),P("ViewID",viewId)),
                    write?args:null,new XElement("Results",outputs.Select(o=>new XElement("Result",A("SourceID",o.Key),A("SourceName",o.Key),
                        A("SourceDisplayName",o.Key),A("SourceType","ObjectProperty"),A("TargetID",o.Value),A("TargetType","Control"))))));
                foreach(var f in flags)actions.Add(PropertyAction(v,f.Key,"IsVisible",new XElement("Parameter",A("SourceType","Control"),A("SourceID",f.Value))));
                actions.Add(PropertyAction(v,note,"IsEnabled",new XElement("Parameter",A("SourceType","Control"),A("SourceID",outputs["CanRequester"]))));
            };
            bind(init,false);
            foreach(var name in new[]{"btnSaveNote","btnRefreshAccess"}){
                var actions=new XElement("Actions");bind(actions,name=="btnSaveNote");clickRule(name,actions);
            }
            return d.ToString(SaveOptions.DisableFormatting);
        }
    }
}