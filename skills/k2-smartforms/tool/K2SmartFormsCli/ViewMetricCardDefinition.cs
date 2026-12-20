using System;
using System.Linq;
using System.Xml.Linq;

namespace K2SmartFormsCli
{
    internal static class ViewMetricCardLayoutDefinition
    {
        public static string Apply(string xml, ViewDefinition view)
        {
            if (view.MetricCards == null || view.MetricCards.Count == 0) return xml;
            var document = XDocument.Parse(xml,LoadOptions.PreserveWhitespace);
            var root = document.Descendants("View").First(x=>x.Attribute("ID")!=null);
            var controls = root.Element("Controls");
            var grid = root.Descendants("Section").First(x=>(string)x.Attribute("Type")=="Body").Element("Control");
            var width = grid.Elements("Columns").Elements("Column").Count();
            var rows = grid.Element("Rows");
            rows.Elements("Row").Remove();

            var source = root.Elements("Sources").Elements("Source").SingleOrDefault(x=>(string)x.Attribute("ContextType")=="Primary");
            if (source==null || (string)source.Attribute("SourceName")!=view.SmartObject)
                throw new CliException("A metric View requires the declared primary source on "+view.Name+".");
            var method=view.DefaultListMethod;
            var targets=new XElement("Results");
            foreach (var card in view.MetricCards)
            {
                var key=card.Property;
                var field=source.Descendants("Field").SingleOrDefault(x=>(string)x.Element("FieldName")==key);
                if(field==null) throw new CliException("No source field for metric "+key+" on "+view.Name+".");
                var title=Control("Label","lbl"+key,card.Label,card.Explanation);
                var value=Control("DataLabel","dlb"+key,"",card.Label);
                // The designer's neutral treatment inherits the theme. Explicit tone is optional.
                var tone=(card.Tone??"").Trim().ToLowerInvariant();
                var color=tone=="info"?"#175ea8":tone=="critical"?"#b42318":tone=="warning"?"#a86100":tone=="positive"?"#28755b":null;
                if(color!=null)value.Add(new XElement("Styles",new XElement("Style",new XAttribute("IsDefault","True"),
                    new XElement("Font",new XElement("Color",color)))));
                controls.Add(title,value);
                // Pair every label with its value in reading order, including after a mobile reflow.
                var left=Math.Max(1,width/2);
                rows.Add(Row(title,left,width<2?null:value,Math.Max(1,width-left)));
                if(width<2)rows.Add(Row(value,1,null,0));
                targets.Add(new XElement("Result",new XAttribute("SourceID",key),new XAttribute("SourceName",key),
                    new XAttribute("SourceType","ObjectProperty"),new XAttribute("TargetID",Id(value)),
                    new XAttribute("TargetName","dlb"+key),new XAttribute("TargetDisplayName",card.Label),
                    new XAttribute("TargetType","Control")));
            }
            // Apply is called on freshly generated XML only. Replace the wizard's default List read.
            root.Descendants("Event").Where(x=>(string)x.Element("Name")=="Init").Descendants("Action")
                .Where(a=>(string)a.Attribute("Type")=="Execute" && Value(a,"Method")==method).Remove();
            var query=new XElement("Action",new XAttribute("ID",NewId()),new XAttribute("DefinitionID",NewId()),
                new XAttribute("Type","Execute"),new XAttribute("ExecutionType","Synchronous"),
                new XElement("Properties",P("Location","View"),P("ViewID",Id(root)),P("Method",method),
                    P("ObjectID",(string)source.Attribute("SourceID"),(string)source.Attribute("SourceName"))),targets);
            RuntimeState.Init(root).Add(query);
            return document.ToString(SaveOptions.DisableFormatting);
        }

        public static void Verify(string xml,ViewDefinition view)
        {
            if(view.MetricCards==null||view.MetricCards.Count==0)return;
            var root=XDocument.Parse(xml).Descendants("View").First(x=>x.Attribute("ID")!=null);
            var grid = root.Descendants("Section").First(x=>(string)x.Attribute("Type")=="Body").Element("Control");
            var source=root.Elements("Sources").Elements("Source").SingleOrDefault(x=>(string)x.Attribute("ContextType")=="Primary");
            var actions=root.Descendants("Event").Where(e=>(string)e.Attribute("Type")=="User" && (string)e.Attribute("SourceType")=="View"
                && (string)e.Attribute("SourceID")==Id(root) && (string)e.Element("Name")=="Init")
                .Descendants("Action").Where(a=>(string)a.Attribute("Type")=="Execute" && Value(a,"Method")==view.DefaultListMethod).ToList();
            if(source==null || (string)source.Attribute("SourceName")!=view.SmartObject || actions.Count!=1 ||
               Value(actions[0],"ObjectID")!=(string)source.Attribute("SourceID") ||
               actions[0].Descendants("Result").Count()!=view.MetricCards.Count)
                throw new CliException("Verify the metric read on "+view.Name+".");
            var ordered=grid.Elements("Rows").Elements("Row").Elements("Cells").Elements("Cell").Elements("Control").Select(Id).ToList();
            var index=0;
            foreach(var card in view.MetricCards)
            {
                var controls=root.Element("Controls").Elements("Control");
                var label=controls.SingleOrDefault(x=>(string)x.Attribute("Type")=="Label" && (string)x.Element("Name")=="lbl"+card.Property);
                var value=controls.SingleOrDefault(x=>(string)x.Attribute("Type")=="DataLabel" && (string)x.Element("Name")=="dlb"+card.Property);
                if(label==null || value==null || Value(label,"Text")!=card.Label || ordered.Count<index+2 ||
                   ordered[index++]!=Id(label) || ordered[index++]!=Id(value) ||
                   !actions[0].Descendants("Result").Any(r=>(string)r.Attribute("SourceType")=="ObjectProperty" &&
                    (string)r.Attribute("SourceID")==card.Property && (string)r.Attribute("TargetID")==Id(value) &&
                    (string)r.Attribute("TargetType")=="Control"))
                    throw new CliException("Verify metric label, order and source mapping for "+card.Property+" on "+view.Name+".");
            }
        }
        static XElement Row(XElement first,int span,XElement second,int right)
        {
            return new XElement("Row",new XAttribute("ID",NewId()),new XElement("Cells",Cell(first,span),second==null?null:Cell(second,right)));
        }
        static XElement Cell(XElement control,int span)
        {
            return new XElement("Cell",new XAttribute("ID",NewId()),new XAttribute("ColumnSpan",span),
                new XElement("Control",new XAttribute("ID",Id(control))));
        }
        static XElement Control(string type,string name,string text,string hint)
        {
            return new XElement("Control",new XAttribute("ID",NewId()),new XAttribute("Type",type),
                new XElement("Name",name),new XElement("DisplayName",name),
                new XElement("Properties",P("ControlName",name),P("Text",text),P("ToolTip",hint),P("IsVisible","true")));
        }
        static XElement P(string key,string value,string display=null)
        {
            return new XElement("Property",new XElement("Name",key),new XElement("DisplayValue",display??value??""),
                new XElement("NameValue",display??value??""),new XElement("Value",value??""));
        }
        static string Value(XElement e,string key)
        {
            return (string)e.Elements("Properties").Elements("Property").Where(p=>(string)p.Element("Name")==key).Elements("Value").FirstOrDefault();
        }
        static string Id(XElement e){return (string)e.Attribute("ID");}
        static string NewId(){return Guid.NewGuid().ToString();}
    }
}
