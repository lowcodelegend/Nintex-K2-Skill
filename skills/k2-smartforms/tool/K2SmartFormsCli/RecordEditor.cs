using System;
using System.Collections.Generic;
using System.Linq;
using System.Xml.Linq;

namespace K2SmartFormsCli
{
    internal static partial class RuntimeState
    {
        internal static XElement Literal(string value)
        {
            return new XElement("Parameter",A("SourceType","Value"),A("SourceID","Sources"),
                new XElement("SourceValue",new XAttribute(XNamespace.Xml+"space","preserve"),value));
        }
        internal static XElement BindClick(XElement root,string id,string name,IEnumerable<XElement> actions)
        {
            var e=Rule("Event",A("Type","User"),A("SourceType","Control"),A("SourceID",id),
                A("SourceName",name),A("SourceDisplayName",name),new XElement("Name","OnClick"),
                new XElement("Properties",P("ViewID",(string)root.Attribute("ID")),P("Location","View"),P("RuleFriendlyName","When "+name+" is clicked")),
                new XElement("Handlers",Rule("Handler",new XElement("Properties",P("HandlerName","IfLogicalHandler"),P("Location","view")),new XElement("Actions",actions))));
            root.Element("Events").Add(ControlRuleDefinition.BuildSystemEvent(XNamespace.None,id,"OnClick"),e);
            return e;
        }
        static void SetControl(XElement control,string key,string value)
        {
            var props=control.Element("Properties");
            var p=props.Elements("Property").SingleOrDefault(x=>(string)x.Element("Name")==key);
            if(p==null)props.Add(P(key,value));else p.ReplaceWith(P(key,value));
        }
        static XElement NativeCondition(string key,string control,string type,string name)
        {
            return Rule("Condition",new XElement("Properties",P("Location","View"),P("Name","AdvancedCondition")),
                new XElement("Expressions",new XElement(type,new XElement("Item",A("SourceType","Control"),
                A("SourceID",control),A("SourceName",name),A("SourceDisplayName",name),A("DataType",key)))));
        }
        internal static string RecordEditor(string xml, ViewDefinition spec,bool verify)
        {
            if(string.IsNullOrEmpty(spec.RecordEditorKey))return xml;
            var doc=XDocument.Parse(xml);
            var v=doc.Descendants("View").Single();
            var controls=v.Element("Controls").Elements("Control").ToList();
            Func<string,XElement> control=name=>controls.Single(x=>(string)x.Element("Name")==name);
            var key=ViewPresentationDefinition.FindEditableFieldControl(doc,spec,spec.RecordEditorKey);
            var keyId=(string)key.Attribute("ID");
            var events=v.Element("Events").Elements("Event").Where(e=>(string)e.Attribute("Type")=="User");
            var create=control("Create Button");
            var save=control("Save Button");
            var load=control("Load Button");
            var remove=control("Delete Button");
            var rid=remove.Attribute("ID").Value;
            var sid=save.Attribute("ID").Value;
            var cid=create.Attribute("ID").Value;
            Func<string,bool,XElement> show=(id,visible)=>PropertyAction(v,id,"IsVisible",Literal(visible?"true":"false"));
            if(verify)
            {
                var askId=(string)control("Ask to remove").Attribute("ID");
                var cancelId=(string)control("Keep record").Attribute("ID");
                var clearId=(string)control("New record").Attribute("ID");
                Func<string,XElement> click=id=>events.Single(e=>(string)e.Attribute("SourceID")==id && (string)e.Element("Name")=="OnClick");
                Func<XElement,string,string,bool> sets=(e,id,value)=>e.Descendants("Parameter").Any(p=>(string)p.Attribute("TargetPath")==id &&
                    (string)p.Attribute("TargetID")=="IsVisible" && (string)p.Element("SourceValue")==value);
                if(click(askId).Descendants("Action").Any(a=>(string)a.Attribute("Type")=="Execute") ||
                    !sets(click(askId),rid,"true") || !sets(click(cancelId),rid,"false") ||
                    !sets(click(clearId),rid,"false") || !click(clearId).Descendants("Parameter").Any(p=>(string)p.Attribute("TargetID")==keyId) ||
                    !remove.Descendants("Property").Any(p=>(string)p.Element("Name")=="IsVisible" && (string)p.Element("Value")=="false") ||
                    !click(rid).Descendants("Property").Any(p=>(string)p.Element("Name")=="Method" && (string)p.Element("Value")=="Delete") ||
                    !events.Any(e=>(string)e.Attribute("SourceID")==keyId && e.Descendants("IsNotBlank").Any() && sets(e,cid,"false") && sets(e,sid,"true")))
                    throw new CliException("Missing record editor mode or confirmation on "+spec.Name);
                return xml;
            }
            SetControl(load,"IsVisible","false");
            SetControl(save,"IsVisible","false");
            SetControl(create,"ButtonStyle","mainaction");
            SetControl(save,"ButtonStyle","mainaction");
            SetControl(remove,"IsVisible","false");
            SetControl(remove,"Text","Confirm delete");
            SetControl(remove,"ButtonStyle","destructiveaction");
            var ask=Add(v,"Button","Ask to remove",P("Text","Delete"),P("IsVisible","false"),P("ButtonStyle","destructiveaction"));
            var cancel=Add(v,"Button","Keep record",P("Text","Cancel"),P("IsVisible","false"),P("ButtonStyle","quietaction"));
            var clear=Add(v,"Button","New record",P("Text","New record"),P("IsVisible","false"),P("ButtonStyle","quietaction"));
            // Co-locate mutually exclusive controls. Preserve all generated field and method bindings.
            Func<string,XElement> reference=id=>v.Descendants("Cell").Elements("Control").Single(n=>(string)n.Attribute("ID")==id);
            var loadRef=reference(load.Attribute("ID").Value);
            var saveRef=reference(sid);
            var removeRef=reference(rid);
            var bottomRow=removeRef.Ancestors("Row").First();
            saveRef.Remove();removeRef.Remove();loadRef.Remove();
            reference(cid).AddAfterSelf(saveRef,removeRef);
            var cell=reference(cid).Parent.Parent.Elements("Cell").Last();
            cell.Add(new XElement("Control",A("ID",clear)),new XElement("Control",A("ID",ask)),new XElement("Control",A("ID",cancel)),loadRef);
            if(!bottomRow.Descendants("Control").Any())bottomRow.Remove();
            Func<bool,bool,XElement[]> mode=(selected,confirm)=>new[]{show(cid,!selected),show(sid,selected && !confirm),
                show(ask,selected && !confirm),show(clear,selected && !confirm),show(rid,confirm),show(cancel,confirm)};
            BindClick(v,ask,"Ask to remove",mode(true,true));
            BindClick(v,cancel,"Keep record",mode(true,false));
            var reset=Rule("Action",A("Type","Transfer"),A("ExecutionType","Synchronous"),new XElement("Properties",P("Location","View"),P("ViewID",(string)v.Attribute("ID"))),
                new XElement("Parameters",spec.Properties.Select(field=>{
                    var c=ViewPresentationDefinition.FindEditableFieldControl(doc,spec,field);
                    var p=Literal("");
                    p.Add(A("TargetType","Control"),A("TargetID",(string)c.Attribute("ID")),A("TargetName",(string)c.Element("Name")));
                    return p;
                })));
            BindClick(v,clear,"New record",new[]{reset}.Concat(mode(false,false)));
            var change=Rule("Event",A("Type","User"),A("SourceType","Control"),A("SourceID",keyId),
                A("SourceName",(string)key.Element("Name")),A("SourceDisplayName",(string)key.Element("Name")),new XElement("Name","OnChange"),
                new XElement("Properties",P("ViewID",(string)v.Attribute("ID")),P("Location","View"),P("RuleFriendlyName","When the selected record changes")),
                new XElement("Handlers",new[]{true,false}.Select(selected=>Rule("Handler",
                 new XElement("Properties",P("HandlerName","IfLogicalHandler"),P("Location","view")),
                 new XElement("Conditions",NativeCondition("Text",keyId,selected?"IsNotBlank":"IsBlank",(string)key.Element("Name"))),
                 new XElement("Actions",mode(selected,false))))));
            v.Element("Events").Add(change);
            return doc.ToString(SaveOptions.DisableFormatting);
        }
    }
}
