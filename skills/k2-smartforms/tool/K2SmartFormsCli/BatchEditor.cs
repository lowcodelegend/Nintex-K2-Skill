using System;
using System.Linq;
using System.Xml.Linq;
using System.Collections.Generic;

namespace K2SmartFormsCli
{
    internal static partial class RuntimeState
    {

        internal static string Batch(string xml,ViewDefinition spec,bool verify)
        {
            if(!spec.BatchEditor)return xml;
            var d=XDocument.Parse(xml);
            var v=d.Descendants("View").Single();
            var viewId=(string)v.Attribute("ID");
            var events=v.Element("Events");
            if(verify){
                Func<string,string> id=name=>(string)v.Element("Controls").Elements("Control").Single(c=>(string)c.Element("Name")==name).Attribute("ID");
                foreach(var name in new[]{"Init","btnBatchSave","btnBatchRefresh"}){
                    var ev=events.Elements("Event").Single(e=>(string)e.Attribute("Type")=="User" &&
                        (name=="Init"?(string)e.Element("Name")==name:(string)e.Attribute("SourceID")==id(name)));
                    var a=ev.Descendants("Action").Single(x=>(string)x.Attribute("Type")=="Execute");
                    var r=a.Descendants("Result").Single();
                    var p=a.Descendants("Parameter").SingleOrDefault();
                    if(!a.Descendants("Property").Any(x=>(string)x.Element("Name")=="Method" && (string)x.Element("Value")=="List") ||
                        (string)r.Attribute("SourceID")!="DraftState" || (string)r.Attribute("TargetID")!=id("BatchState") ||
                        (name=="btnBatchSave" ? p==null || (string)p.Attribute("TargetID")!="Command" || (string)p.Attribute("SourceID")!=id("BatchCommand") : p!=null))
                        throw new CliException("Batch editor mapping changed.");
                }
                return xml;
            }
            var grid=v.Descendants("Section").Single(s=>(string)s.Attribute("Type")=="Body").Element("Control");
            grid.Element("Rows").RemoveNodes();
            var init=Init(v); init.RemoveNodes();
            Func<string,string,string,string> control=(kind,name,text)=>{
                var key=Add(v,kind,name,P("Text",text),P("IsReadOnly",name=="BatchState"?"true":"false"));
                Row(v,grid,name,new XElement("Control",A("ID",key)));
                return key;
            };
            Action<string,XElement> clickRule=(name,actions)=>{
                var controlId=(string)v.Element("Controls").Elements("Control").Single(c=>(string)c.Element("Name")==name).Attribute("ID");
                events.Add(ControlRuleDefinition.BuildSystemEvent(XNamespace.None,controlId,"OnClick"),
                    Rule("Event",A("Type","User"),A("SourceID",controlId),A("SourceType","Control"),A("SourceName",name),A("SourceDisplayName",name),
                    new XElement("Name","OnClick"),new XElement("Properties",P("RuleFriendlyName","When "+name+" is clicked"),P("Location","View")),
                    new XElement("Handlers",Rule("Handler",new XElement("Properties",P("HandlerName","IfLogicalHandler"),P("Location","View")),actions))));
            };

            var state=control("TextArea","BatchState","");
            var command=control("TextArea","BatchCommand","");
            Func<bool,XElement> call=write=>Rule("Action",A("Type","Execute"),A("ExecutionType","Synchronous"),
                new XElement("Properties",P("Location","View"),P("Method","List"),P("ViewID",viewId)),
                write?new XElement("Parameters",new XElement("Parameter",A("SourceType","Control"),A("SourceID",command),
                    A("TargetType","MethodParameter"),A("TargetID","Command"),A("TargetName","Command"),A("TargetDisplayName","Command"))):null,
                new XElement("Results",new XElement("Result",A("SourceID","DraftState"),A("SourceName","DraftState"),
                    A("SourceDisplayName","DraftState"),A("SourceType","ObjectProperty"),A("TargetID",state),A("TargetType","Control"))));
            init.Add(call(false));
            control("Button","btnBatchSave","Save batch");
            control("Button","btnBatchRefresh","Refresh drafts");
            clickRule("btnBatchSave",new XElement("Actions",call(true)));
            clickRule("btnBatchRefresh",new XElement("Actions",call(false)));
            return d.ToString(SaveOptions.DisableFormatting);
        }
    }
}
