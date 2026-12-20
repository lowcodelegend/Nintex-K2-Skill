using System;
using System.Linq;
using System.Collections.Generic;
using System.Xml.Linq;

namespace K2SmartFormsCli
{
    internal static partial class RuntimeState
    {
        internal static bool HasConditions(ViewDefinition v)
        {
            return v.ConditionalFields.Count!=0 || v.Sections.Any(s=>s!=null && s.VisibleWhen!=null);
        }

        static IEnumerable<ConditionalFieldDefinition> ConditionalTargets(ViewDefinition v)
        {
            foreach(var f in v.ConditionalFields)yield return f;
            foreach(var section in v.Sections.Where(s=>s!=null && s.VisibleWhen!=null))
            {
                var rule=section.VisibleWhen;
                var required=rule.RequiredWhenVisible??new List<string>();
                if(section.Properties==null || section.Properties.Count==0 ||
                   required.Distinct(StringComparer.OrdinalIgnoreCase).Count()!=required.Count ||
                   required.Any(p=>!section.Properties.Contains(p)) ||
                   v.Help.Any(h=>h!=null && section.Properties.Contains(h.Property,StringComparer.OrdinalIgnoreCase)))
                    throw new CliException("Invalid conditional section "+section.Title+". Use unique required fields within the section and keep standalone help outside.");
                foreach(var target in section.Properties)
                    yield return new ConditionalFieldDefinition {Property=rule.Property,Value=rule.Value,
                        Target=target,WhenHidden=rule.WhenHidden,RequiredWhenVisible=required.Contains(target)};
            }
        }

        internal static void GuardLookup(XElement change,XElement parent,XElement child,XElement list)
        {
            var owner=change.Ancestors("View").Single();
            var cid=(string)child.Attribute("ID");
            var pid=(string)parent.Attribute("ID");
            var name=(string)parent.Element("Name");
            Func<string,XElement> enabled=value=>PropertyAction(owner,cid,"IsEnabled",
                new XElement("Parameter",A("SourceType","Value"),A("SourceID","Sources"),
                    new XElement("SourceValue",new XAttribute(XNamespace.Xml+"space","preserve"),value)));
            var clear=list.ElementsBeforeSelf("Action").Last();
            clear.AddBeforeSelf(enabled("false"));
            list.Remove();
            var condition=Rule("Condition",new XElement("Properties",P("Location","View"),P("Name","AdvancedCondition")),
                new XElement("Expressions",new XElement("IsNotBlank",new XElement("Item",A("SourceType","Control"),
                   A("SourceID",pid),A("SourceName",name),A("SourceDisplayName",name),A("DataType","Text")))));
            change.Element("Handlers").Add(Rule("Handler",new XElement("Properties",P("HandlerName","IfLogicalHandler"),P("Location","view")),
                new XElement("Conditions",condition),new XElement("Actions",list,enabled("true"))));
        }

        internal static XElement VerifyLookupGuard(XElement change,string parent,string child,XElement filtered)
        {
            Func<XElement,string,bool> enabled=(action,value)=>action!=null &&
                action.Descendants("Parameter").Any(p=>(string)p.Attribute("TargetPath")==child &&
                (string)p.Attribute("TargetID")=="IsEnabled" && (string)p.Element("SourceValue")==value);
            var handler=filtered.Ancestors("Handler").First();
            var clear=handler.ElementsBeforeSelf("Handler").Where(h=>!h.Descendants("Condition").Any())
                .Descendants("Action").SingleOrDefault(a=>a.Descendants("Parameter").Any(p=>
                    (string)p.Attribute("TargetID")==child && (string)p.Attribute("TargetType")=="Control"));
            if(clear==null || !enabled(clear.ElementsBeforeSelf("Action").LastOrDefault(),"false") ||
                !enabled(filtered.ElementsAfterSelf("Action").FirstOrDefault(),"true") ||
                !handler.Descendants("IsNotBlank").Elements("Item").Any(i=>(string)i.Attribute("SourceID")==parent))
                throw new CliException("Missing nested lookup guard in "+(string)change.Attribute("SourceName"));
            return clear;
        }

        static void CascadeMessages(XDocument doc,ViewDefinition view,bool verify)
        {
            foreach(var binding in view.LookupControls.Where(b=>b.Cascade!=null && b.Cascade.ReloadOnChange))
            {
                var parent=view.LookupControls.Single(b=>string.Equals(b.Property,binding.Cascade.ParentProperty,StringComparison.OrdinalIgnoreCase));
                if(parent.Cascade==null && binding.Cascade.PendingText==null)continue;
                var owner=doc.Descendants("View").Single();
                var child=ViewPresentationDefinition.FindEditableFieldControl(doc,view,binding.Property);
                var cid=(string)child.Attribute("ID");
                var action=owner.Element("Events").Descendants("Action").Single(a=>(string)a.Attribute("Type")=="Execute" &&
                    a.Elements("Properties").Elements("Property").Any(p=>(string)p.Element("Name")=="ControlID" && (string)p.Element("Value")==cid));
                var name=binding.Property+" Lookup Status";
                var text=binding.Cascade.PendingText??"Waiting for choices. If this persists, select the parent again.";
                if(verify)
                {
                    var label=owner.Element("Controls").Elements("Control").Single(c=>(string)c.Element("Name")==name);
                    var id=(string)label.Attribute("ID");
                    Func<XElement,string,bool> has=(a,value)=>a!=null && a.Descendants("Parameter").Any(p=>
                        (string)p.Attribute("TargetID")=="IsVisible" && (string)p.Attribute("TargetPath")==id && (string)p.Element("SourceValue")==value);
                    if(!has(action.ElementsBeforeSelf("Action").LastOrDefault(),"true") ||
                        !has(action.ElementsAfterSelf("Action").Skip(1).FirstOrDefault(),"false") ||
                        !label.Descendants("Property").Any(p=>(string)p.Element("Name")=="Text" && (string)p.Element("Value")==text))
                        throw new CliException("Missing nested lookup status for "+binding.Property);
                    continue;
                }
                var grid=owner.Descendants("Section").Single(s=>(string)s.Attribute("Type")=="Body").Element("Control");
                var target=Add(owner,"DataLabel",name,P("Text",text),P("LiteralVal","false"),
                    P("IsVisible","false"),P("DataType","Text"),P("WrapText","true"));
                Row(owner,grid,name,new XElement("Control",A("ID",target)));
                var row=grid.Element("Rows").Elements().Last();
                row.Remove();
                ViewPresentationDefinition.FindPropertyRow(doc,view,binding.Property).AddAfterSelf(row);
                Func<string,XElement> show=value=>PropertyAction(owner,target,"IsVisible",
                    new XElement("Parameter",A("SourceType","Value"),A("SourceID","Sources"),
                        new XElement("SourceValue",new XAttribute(XNamespace.Xml+"space","preserve"),value)));
                var clear=VerifyLookupGuard(action.Ancestors("Event").First(),
                    (string)action.Ancestors("Event").First().Attribute("SourceID"),cid,action);
                clear.AddAfterSelf(show("false"));
                action.AddBeforeSelf(show("true"));
                action.ElementsAfterSelf("Action").First().AddAfterSelf(show("false"));
            }
        }

        static readonly string[] Arithmetic={"Multiply","Add","Subtract"};
        static void ValidateCalculations(ViewDefinition v)
        {
            if(v.CalculatedFields==null)v.CalculatedFields=new List<CalculationDefinition>();
            var names=new HashSet<string>(v.Properties,StringComparer.OrdinalIgnoreCase);
            foreach(var f in v.CalculatedFields)
            {
                if(f==null || v.Type!="capture" || v.ProjectTitle!=null || string.IsNullOrWhiteSpace(f.Label) ||
                   string.IsNullOrWhiteSpace(f.Name) || f.Label.TrimEnd(' ',':').Length==0 || !names.Add(f.Name) || !Arithmetic.Contains(f.Operation) ||
                   new[]{f.Left,f.Right}.Any(p=>!v.Properties.Contains(p) || v.HiddenProperties.Contains(p,StringComparer.OrdinalIgnoreCase) || v.ReadOnlyProperties.Contains(p,StringComparer.OrdinalIgnoreCase) ||
                   v.LookupControls.Any(l=>l!=null && string.Equals(l.Property,p,StringComparison.OrdinalIgnoreCase)) ||
                   ConditionalTargets(v).Any(t=>t!=null && string.Equals(t.Target,p,StringComparison.OrdinalIgnoreCase))))
                    throw new CliException("Invalid calculated field in "+v.Name+". Use a unique display name, label, supported operation and two always-visible numeric inputs.");
            }
        }

        static XElement Operand(XDocument doc,ViewDefinition v,string property)
        {
            var source=ViewPresentationDefinition.FindEditableFieldControl(doc,v,property);
            var field=doc.Descendants("Field").Single(f=>(string)f.Attribute("ID")== (string)source.Attribute("FieldID"));
            var type=(string)field.Attribute("DataType");
            if(!new[]{"Number","Decimal","Currency"}.Contains(type,StringComparer.OrdinalIgnoreCase))
                throw new CliException("Expected numeric calculation input "+property+" in "+v.Name+", got "+type);
            var name=(string)source.Element("Name");
            return new XElement("Item",A("SourceType","Control"),A("SourceID",(string)source.Attribute("ID")),
                A("SourceName",name),A("SourceDisplayName",name),A("DataType","Number"));
        }

        static void Calculations(XDocument doc,ViewDefinition v,bool verify)
        {
            if(v.CalculatedFields.Count==0)return;
            var owner=doc.Descendants("View").Single();
            var controls=owner.Element("Controls");
            var grid=owner.Descendants("Section").Single(s=>(string)s.Attribute("Type")=="Body").Element("Control");
            var expressions=owner.Element("Expressions");
            foreach(var f in v.CalculatedFields)
            {
                var items=new[]{Operand(doc,v,f.Left),Operand(doc,v,f.Right)};
                var name=f.Name+" Formula";
                var op=f.Operation=="Add"?"Plus":f.Operation=="Subtract"?"Minus":f.Operation;
                if(verify)
                {
                    var caption=controls.Elements("Control").SingleOrDefault(c=>(string)c.Element("Name")==f.Name+" Caption");
                    var output=controls.Elements("Control").SingleOrDefault(c=>(string)c.Element("Name")==f.Name);
                    var expr=owner.Elements("Expressions").Elements("Expression").SingleOrDefault(e=>(string)e.Element("Name")==name);
                    if(output==null || expr==null || caption==null ||
                        !caption.Descendants("Property").Any(p=>(string)p.Element("Name")=="Text" && ((string)p.Element("Value")??"").TrimEnd()==f.Label.TrimEnd(' ',':')+":") ||
                        expr.Elements(op).Count()!=1 || expr.Element(op).Elements().Count()!=2 ||
                        expr.Elements().Any(e=>e.Name!=op && e.Name!="Display" && e.Name!="Name") || (string)output.Attribute("Type")!="DataLabel" ||
                        output.Attribute("FieldID")!=null || output.Attribute("ExpressionID")==null ||
                        (string)output.Attribute("ExpressionID")!=(string)expr.Attribute("ID") ||
                        !output.Descendants("Property").Any(p=>(string)p.Element("Name")=="ControlExpression" && (string)p.Element("Value")== (string)expr.Attribute("ID")) ||
                        !grid.Descendants("Control").Any(c=>(string)c.Attribute("ID")== (string)output.Attribute("ID")) ||
                        !expr.Elements(op).Elements("Item").Where(i=>(string)i.Attribute("SourceType")=="Control")
                            .Select(i=>(string)i.Attribute("SourceID")).SequenceEqual(items.Select(i=>(string)i.Attribute("SourceID"))))
                        throw new CliException("Missing or changed calculated field "+f.Name);
                    continue;
                }
                if(expressions==null){expressions=new XElement("Expressions");owner.Add(expressions);}
                var id=Id();
                var symbol=f.Operation=="Multiply"?" * ":f.Operation=="Add"?" + ":" - ";
                expressions.Add(new XElement("Expression",A("ID",id),new XElement("Name",name),
                    new XElement(op,items),new XElement("Display",f.Left+symbol+f.Right)));
                var label=Add(owner,"Label",f.Name+" Caption",P("Text",f.Label.TrimEnd(' ',':')+":\u00a0"),P("WrapText","true"));
                ViewPresentationDefinition.SetBold(controls.Elements().Single(c=>(string)c.Attribute("ID")==label));
                var property=P("ControlExpression",id);
                property.Element("DisplayValue").Value=name;
                property.Element("NameValue").Value=name;
                var outputId=Add(owner,"DataLabel",f.Name,P("DataType","Decimal"),P("LiteralVal","false"),property);
                var control=controls.Elements().Single(c=>(string)c.Attribute("ID")==outputId);
                control.SetAttributeValue("ExpressionID",id);
                control.SetAttributeValue("SourceTemplateId",id);
                var actionIds=new HashSet<string>(controls.Elements("Control")
                    .Where(c=>(string)c.Attribute("Type")=="Button" && !((string)c.Element("Name")??"").EndsWith(" More Info"))
                    .Select(c=>(string)c.Attribute("ID")));
                var buttonRow=grid.Element("Rows").Elements("Row").FirstOrDefault(r=>
                    r.Descendants("Control").Any(c=>actionIds.Contains((string)c.Attribute("ID"))));
                Row(owner,grid,f.Name,new XElement("Control",A("ID",label)));
                var row=grid.Element("Rows").Elements().Last();
                row.Element("Cells").Element("Cell").Add(new XElement("Control",A("ID",outputId)));
                if(buttonRow!=null){row.Remove();buttonRow.AddBeforeSelf(row);}
            }
        }
    }
}
