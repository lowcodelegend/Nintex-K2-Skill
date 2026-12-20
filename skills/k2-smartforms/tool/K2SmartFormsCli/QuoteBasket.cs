using System;
using System.Linq;
using System.Collections.Generic;
using System.Xml.Linq;
using SourceCode.Forms.Management;

namespace K2SmartFormsCli
{
    public sealed class QuoteBasketDefinition
    {
        public string Editor { get; set; }
        public string Lines { get; set; }
        public string Summary { get; set; }
    }

    internal static partial class RuntimeState
    {
        internal static string QuotePanel(string xml, ViewDefinition spec)
        {
            if(!spec.QuoteSummary)return xml;
            var doc=XDocument.Parse(xml);
            var v=doc.Descendants("View").Single();
            var grid=v.Descendants("Section").Single(s=>(string)s.Attribute("Type")=="Body").Element("Control");
            grid.Element("Rows").RemoveNodes();
            foreach(var property in spec.Properties){
                if(property=="Total"){
                    var caption=Add(v,"Label","lblQuoteTotal",P("Text","Quote total"));
                    Row(v,grid,"Total caption",new XElement("Control",A("ID",caption)));
                }
                var visible=new[]{"Total","Stage","Notice"}.Contains(property);
                var id=Add(v,"DataLabel","out"+property,P("IsVisible",visible?"true":"false"));
                Row(v,grid,"Quote "+property,new XElement("Control",A("ID",id)));
            }
            return doc.ToString(SaveOptions.DisableFormatting);
        }
    }

    internal static partial class FormPreFillRules
    {
        internal static string Basket(string xml,FormDefinition f,IEnumerable<ViewDefinition> views,FormsManager manager,bool verify)
        {
            var b=f.QuoteBasket;
            if(b==null)return xml;
            var doc=XDocument.Parse(xml);
            var form=doc.Descendants("Form").Single();
            var input=views.Single(v=>v.Name==b.Editor);
            var summary=views.Single(v=>v.Name==b.Summary);
            var ed=manager.GetView(b.Editor);
            var sum=manager.GetView(b.Summary);
            var list=manager.GetView(b.Lines);
            Func<Guid,string> instance=g=>(string)form.Descendants("Item").Single(i=>string.Equals((string)i.Attribute("ViewID"),g.ToString(),StringComparison.OrdinalIgnoreCase)).Attribute("ID");
            var editorId=instance(ed.Guid);
            var summaryId=instance(sum.Guid);
            var listId=instance(list.Guid);
            var fields=XDocument.Parse(manager.GetViewDefinition(ed.Guid));
            var totals=XDocument.Parse(manager.GetViewDefinition(sum.Guid));
            Func<string,string> output=key=>(string)totals.Descendants("Control").Single(c=>(string)c.Element("Name")=="out"+key).Attribute("ID");
            Func<string,string> field=key=>(string)ViewPresentationDefinition.FindEditableFieldControl(fields,input,key).Attribute("ID");
            var operations=new Dictionary<string,string>{{"Set","Save line"},{"Remove","Remove line"},{"Read","Refresh quote"},{"Submit","Submit quote"}};
            var buttons=new Dictionary<string,string>();
            foreach(var op in operations){
                var name="btnQuote"+op.Key;
                if(verify){
                    buttons.Add(op.Key,(string)form.Element("Controls").Elements("Control").Single(c=>(string)c.Element("Name")==name).Attribute("ID"));
                }else{
                    var id=AddActionButton(form,f,name,op.Value,"Quote"+op.Key);
                    buttons.Add(op.Key,id);
                    if(op.Key=="Set" || op.Key=="Remove"){
                        var area=form.Descendants("Area").Single(a=>a.Descendants("Control").Any(c=>(string)c.Attribute("ID")==id));
                        var listArea=form.Descendants("Item").Single(i=>(string)i.Attribute("ID")==listId).Ancestors("Area").First();
                        area.Remove();listArea.AddBeforeSelf(area);
                    }
                }
            }
            foreach(var op in operations){
                var key=op.Key;
                var name="btnQuote"+key;
                var button=buttons[key];
                var inputs=new Dictionary<string,string>();
                if(key=="Set"){
                    inputs.Add("Family","FamilyCode");inputs.Add("Product","ItemCode");inputs.Add("Quantity","Units");
                    inputs.Add("Site","DeliverySite");inputs.Add("Instructions","DeliveryNote");
                }
                if(key=="Set"||key=="Remove")inputs.Add("Spec","VariantCode");
                if(key=="Submit")inputs.Add("Reason","Justification");
                var args=new XElement("Parameters",new XElement("Parameter",new XAttribute("SourceID","Sources"),new XAttribute("SourceType","Value"),
                    new XAttribute("TargetType","MethodParameter"),new XAttribute("TargetID","Operation"),new XAttribute("TargetName","Operation"),new XElement("SourceValue",key)));
                Action<string,string,string> bind=(target,source,scope)=>args.Add(new XElement("Parameter",
                    new XAttribute("SourceType","Control"),new XAttribute("SourceID",source),new XAttribute("SourceInstanceID",scope),
                    new XAttribute("TargetType","MethodParameter"),new XAttribute("TargetID",target),new XAttribute("TargetName",target)));
                foreach(var pair in inputs)bind(pair.Key,field(pair.Value),editorId);
                if(key!="Read"){
                    bind("Token",output("NextToken"),summaryId);
                    bind("Expected",output("Revision"),summaryId);
                }
                if(verify){
                    var calls=BaseState(form).Descendants("Event").Where(e=>(string)e.Attribute("SourceID")==button)
                        .SelectMany(e=>e.Descendants("Action")).Where(a=>(string)a.Attribute("Type")=="Execute").ToArray();
                    if(calls.Length!=2 || (string)calls[0].Attribute("InstanceID")!=summaryId || (string)calls[1].Attribute("InstanceID")!=listId ||
                        calls.Any(a=>ReadProperty(a,"Method")!="List" || (string)a.Attribute("ExecutionType")!="Synchronous"))
                        throw new CliException("Expected ordered command and line refresh on "+name);
                    if(calls[0].Descendants("Parameter").Count()!=args.Elements().Count())
                        throw new CliException("Unexpected command input on "+name);
                    var actionsContainer=calls[0].Parent;
                    Action<string,string,string> checkBinding=(target,prop,source)=>{
                        if(!actionsContainer.Descendants("Parameter").Any(p=>(string)p.Attribute("TargetPath")==target &&
                            (string)p.Attribute("TargetID")==prop && (string)p.Attribute("SourceID")==output(source) &&
                            (string)p.Attribute("SourceInstanceID")==summaryId))
                            throw new CliException("Missing summary-driven "+prop+" rule on "+name);
                    };
                    checkBinding(field("Justification"),"IsVisible","NeedReason");
                    checkBinding(field("Units"),"IsEnabled","Editable");
                    foreach(var item in buttons.Where(x=>x.Key!="Read"))checkBinding(item.Value,"IsEnabled","Editable");
                    if(key=="Read"){
                        var load=BaseState(form).Descendants("Event").Where(e=>(string)e.Element("Name")=="Init")
                            .SelectMany(e=>e.Descendants("Action")).Single(a=>(string)a.Attribute("Type")=="Execute" &&
                                (string)a.Attribute("InstanceID")==summaryId && ReadProperty(a,"Method")=="List");
                        if(load.Descendants("Parameter").Count()!=1 || load.Descendants("Parameter").Single().Value!="Read" ||
                            load.Descendants("Result").Count()!=summary.Properties.Count)
                            throw new CliException("Expected read-only quote initialization.");
                    }
                    foreach(var p in args.Elements()){
                        var actual=calls[0].Descendants("Parameter").Single(a=>(string)a.Attribute("TargetID")== (string)p.Attribute("TargetID"));
                        if(actual.Value!=p.Value || p.Attributes().Any(a=>(string)actual.Attribute(a.Name)!=a.Value))
                            throw new CliException("Quote command input drift on "+name);
                    }
                    foreach(var prop in summary.Properties)
                        if(!calls[0].Descendants("Result").Any(r=>(string)r.Attribute("SourceID")==prop && (string)r.Attribute("TargetID")==output(prop) && (string)r.Attribute("TargetInstanceID")==summaryId))
                            throw new CliException("Quote output mismatch on "+name);
                    continue;
                }
                Func<string,Guid,XElement> execute=(iid,g)=>new XElement("Action",new XAttribute("ID",NewId()),new XAttribute("DefinitionID",NewId()),
                    new XAttribute("Type","Execute"),new XAttribute("ExecutionType","Synchronous"),new XAttribute("InstanceID",iid),
                    new XElement("Properties",Property("","Location","View",null,null),Property("","ViewID",g.ToString(),null,null),Property("","Method","List",null,null)));
                var command=execute(summaryId,sum.Guid);
                command.Add(args,new XElement("Results",summary.Properties.Select(prop=>new XElement("Result",
                    new XAttribute("SourceID",prop),new XAttribute("SourceName",prop),new XAttribute("SourceType","ObjectProperty"),
                    new XAttribute("TargetInstanceID",summaryId),new XAttribute("TargetType","Control"),new XAttribute("TargetID",output(prop))))));
                AddRule(form,f,null,button,command,name,op.Value);
                var actions=command.Parent;
                Func<string,XElement> enabled=id=>new XElement("Action",new XAttribute("ID",NewId()),new XAttribute("DefinitionID",NewId()),
                    new XAttribute("Type","Transfer"),new XAttribute("ExecutionType","Synchronous"),
                    new XElement("Properties",Property("","Location","State",null,null),Property("","DesignTemplate","SetControlProperties",null,null),
                        Property("","ControlID",id,null,null),Property("","FormID",(string)form.Attribute("ID"),null,null)),
                    new XElement("Parameters",new XElement("Parameter",new XAttribute("SourceType","Control"),new XAttribute("SourceID",output("Editable")),
                        new XAttribute("SourceInstanceID",summaryId),new XAttribute("TargetPath",id),new XAttribute("TargetPathType","Control"),
                        new XAttribute("TargetType","ControlProperty"),new XAttribute("TargetID","IsEnabled"),new XAttribute("TargetName","IsEnabled"))));
                foreach(var item in buttons.Where(x=>x.Key!="Read"))actions.Add(enabled(item.Value));
                Action<string,string,string> setEditor=(target,source,prop)=>{
                    var change=enabled(target);
                    change.SetAttributeValue("InstanceID",editorId);
                    change.Descendants("Property").Single(x=>(string)x.Element("Name")=="FormID").ReplaceWith(Property("","ViewID",ed.Guid.ToString(),null,null));
                    var parameter=change.Descendants("Parameter").Single();
                    parameter.SetAttributeValue("TargetInstanceID",editorId);
                    parameter.SetAttributeValue("TargetID",prop);parameter.SetAttributeValue("TargetName",prop);
                    parameter.SetAttributeValue("SourceID",output(source));
                    actions.Add(change);
                };
                var reasonRow=ViewPresentationDefinition.FindPropertyRow(fields,input,"Justification");
                var reasonLabel=ViewPresentationDefinition.FindPropertyLabelControl(fields,input,"Justification",reasonRow);
                setEditor(field("Justification"),"NeedReason","IsVisible");
                setEditor((string)reasonLabel.Attribute("ID"),"NeedReason","IsVisible");
                foreach(var title in new[]{"Submission Section Header","Submission Section Subtitle"}){
                    var c=fields.Descendants("Control").Single(x=>(string)x.Element("Name")==title);
                    setEditor((string)c.Attribute("ID"),"NeedReason","IsVisible");
                }
                foreach(var property in new[]{"FamilyCode","Units","DeliverySite","DeliveryNote"})setEditor(field(property),"Editable","IsEnabled");
                if(key=="Read"){
                    var init=FormLayoutDefinition.EnsureFormLifecycleActions(form,"Init","Init","Initializing","When the Form is Initializing");
                    foreach(var a in actions.Elements()){
                        var copy=new XElement(a);
                        copy.SetAttributeValue("ID",NewId());copy.SetAttributeValue("DefinitionID",NewId());init.Add(copy);
                    }
                }
                actions.Add(execute(listId,list.Guid));
            }
            return doc.ToString(SaveOptions.DisableFormatting);
        }
    }
}