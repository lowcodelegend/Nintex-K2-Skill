using System;
using System.Linq;
using System.Collections.Generic;
using System.Text.RegularExpressions;
using System.Xml.Linq;
using SourceCode.Forms.Management;

namespace K2SmartFormsCli
{
    public sealed class CommandPanel
    {
        public string Method { get; set; }
        public List<PanelRow> Rows { get; set; }
        public CommandPanel(){Rows=new List<PanelRow>();}
    }
    public sealed class PanelRow
    {
        public List<PanelControl> Cells { get; set; }
        public PanelRow(){Cells=new List<PanelControl>();}
    }
    public sealed class PanelControl
    {
        public string Name { get; set; }
        public string Kind { get; set; }
        public string Label { get; set; }
        public string Hint { get; set; }
        public string Style { get; set; }
        public string VisibleWhen { get; set; }
        public string EnabledWhen { get; set; }
        public bool ReadOnly { get; set; }
        public int MaxLength { get; set; }
    }
    public sealed class CommandFlow
    {
        public string View { get; set; }
        public string Process { get; set; }
        public string Activity { get; set; }
        public bool Task { get; set; }
        public Dictionary<string,string> Outputs { get; set; }
        public List<CommandRule> Rules { get; set; }
        public CommandFlow(){Outputs=new Dictionary<string,string>();Rules=new List<CommandRule>();}
    }
    public sealed class CommandRule
    {
        public string Source { get; set; }
        public string Verb { get; set; }
        public Dictionary<string,string> Inputs { get; set; }
        public Dictionary<string,string> Transfers { get; set; }
        public Dictionary<string,string> Refresh { get; set; }
        public string ShowTab { get; set; }
        public string Navigate { get; set; }
        public bool Start { get; set; }
        public bool Confirm { get; set; }
        public CommandRule(){
            Inputs=new Dictionary<string,string>();Transfers=new Dictionary<string,string>();
            Refresh=new Dictionary<string,string>();
        }
    }

    internal static partial class RuntimeState
    {
        internal static IEnumerable<PanelControl> PanelControls(ViewDefinition v)
        {
            return v.CommandPanel.Rows.SelectMany(r=>r.Cells);
        }

        internal static void ValidatePanel(ViewDefinition v)
        {
            var panel=v.CommandPanel;
            if(panel==null)return;
            if(v.Type!="capture" || panel.Method!="Execute" || !v.Responsive || v.Methods.Count!=0 ||
               v.QuoteSummary || v.RecordEditorKey!=null || v.Charts.Count>0 || panel.Rows==null || panel.Rows.Count==0 ||
               panel.Rows.Any(r=>r==null || r.Cells==null || r.Cells.Count==0 || r.Cells.Count>3))
                throw new CliException("Use a responsive command capture View with one to three controls per row.");
            var names=new HashSet<string>(StringComparer.OrdinalIgnoreCase);
            foreach(var cell in PanelControls(v))
            {
                if(cell==null || !Regex.IsMatch(cell.Name??"",@"\A[A-Za-z][a-zA-Z0-9_]{1,55}\z") ||
                    !names.Add(cell.Name) || string.IsNullOrWhiteSpace(cell.Label) ||
                    !new[]{"TextBox","TextArea","Button","Label","DataLabel","FilePostBack"}.Contains(cell.Kind) ||
                    (cell.Style!=null && (cell.Kind!="Button" || !new[]{"mainaction","destructiveaction","quietaction","normal"}.Contains(cell.Style))) ||
                    cell.MaxLength<0 || cell.MaxLength>4000)
                    throw new CliException("Invalid command panel control on "+v.Name+".");
            }
        }
        static XElement PanelElement(XElement v,PanelControl c)
        {
            var props=new List<XElement>{P("IsVisible",c.VisibleWhen==null?"true":"false")};
            if(c.EnabledWhen!=null)props.Add(P("IsEnabled","false"));
            if(c.Kind=="Label" || c.Kind=="Button")props.Add(P("Text",c.Label));
            if(c.Kind=="Button" && c.Style!=null && c.Style!="normal")props.Add(P("ButtonStyle",c.Style));
            if(c.ReadOnly)props.Add(P("IsReadOnly","true"));
            if(c.Kind=="DataLabel"){props.Add(P("LiteralVal","false"));props.Add(P("DataType","Text"));}
            if(c.Kind=="TextBox" || c.Kind=="TextArea")
            {
                props.Add(P("DataType",c.Kind=="TextBox"?"Text":"Memo"));
                if(c.MaxLength>0) props.Add(P("MaxLength",c.MaxLength.ToString()));
                if(!string.IsNullOrWhiteSpace(c.Hint))props.Add(P("Watermark",c.Hint));
            }
            if(c.Kind!="Button" && c.Kind!="Label")
            {
                props.Add(P("Width","100%"));
                props.Add(P("ToolTip",c.Label));
            }
            var id=Add(v,c.Kind,c.Name,props);
            if(c.Kind=="Button")
            {
                v.Element("Events").Add(ControlRuleDefinition.BuildSystemEvent(XNamespace.None,id,"OnClick"));
            }
            return new XElement("Control",A("ID",id));
        }

        internal static string[] PanelColumns(CommandPanel panel)
        {
            var widths=panel.Rows.Select(r=>r.Cells.Count).Distinct().ToArray();
            var count=widths.Contains(2)&&widths.Contains(3)?6:widths.Max();
            return Enumerable.Range(0,count).Select(i=>(100/count+(i<100%count?1:0)).ToString()+"%").ToArray();
        }
        internal static string ComposePanel(string xml,ViewDefinition spec,bool verify)
        {
            var panel=spec.CommandPanel;
            if(panel==null)return xml;
            var document=XDocument.Parse(xml);
            var v=document.Descendants("View").Single();
            var body=v.Descendants("Section").Single(s=>(string)s.Attribute("Type")=="Body").Element("Control");
            var controls=v.Element("Controls");
            if(verify)
            {
                foreach(var cell in PanelControls(spec))
                {
                    var live=controls.Elements("Control").SingleOrDefault(c=>(string)c.Element("Name")==cell.Name && (string)c.Attribute("Type")==cell.Kind);
                    if(live==null || body.Descendants("Control").Count(c=>(string)c.Attribute("ID")== (string)live.Attribute("ID"))!=1)
                        throw new CliException("Missing panel control in canvas: "+cell.Name);
                    Func<string,string> property=k=>live.Descendants("Property").Where(c=>(string)c.Element("Name")==k).Select(c=>(string)c.Element("Value")).SingleOrDefault();
                    if(((cell.Kind=="Button" || cell.Kind=="Label") && property("Text")!=cell.Label) ||
                       (cell.Style!=null && cell.Style!="normal" && property("ButtonStyle")!=cell.Style)||
                       (cell.Kind=="DataLabel" && property("LiteralVal")!="false") ||
                       (cell.ReadOnly && property("IsReadOnly")!="true") ||
                       (cell.MaxLength>0 && property("MaxLength")!=cell.MaxLength.ToString()))
                        throw new CliException("Unexpected control configuration: "+cell.Name);
                }
                return xml;
            }
            if(v.Element("Events")==null)v.Add(new XElement("Events"));
            // Retain the generated primary source and the responsive canvas. Replace only the generated property rows.
            var existing=body.Element("Rows");
            var discarded=new HashSet<string>(existing.Descendants().Attributes("ID").Select(x=>x.Value));
            existing.RemoveNodes();
            v.Element("Events").Elements().Where(x=>discarded.Contains((string)x.Attribute("SourceID"))).Remove();
            controls.Elements().Where(x=>discarded.Contains((string)x.Attribute("ID"))).Remove();
            ViewPresentationDefinition.PruneMissingOptionalControlMappings(document,spec);
            // One responsive grid. Keep captions and controls in the same cell so a
            // narrow viewport preserves reading order and does not stack table padding.
            var sizes=PanelColumns(panel);
            var columns=sizes.Length;
            var old=body.Element("Columns").Elements().ToList();
            foreach(var removed in old.Skip(columns))
            {
                controls.Elements().Where(c=>(string)c.Attribute("ID")== (string)removed.Attribute("ID")).Remove();
                removed.Remove();
            }
            for(int j=0;j<columns;j++)
            {
                var column=j<old.Count?old[j]:new XElement("Column",A("ID",Id()));
                if(j>=old.Count)body.Element("Columns").Add(column);
                ViewPresentationDefinition.SetColumnSize(document,column,sizes[j],j);
            }
            var n=0;
            foreach(var row in panel.Rows)
            {
                var title="Panel "+(++n);
                var cells=new XElement("Cells");
                foreach(var cell in row.Cells)
                {
                    var host=new XElement("Cell",A("ID",Add(v,"Cell",cell.Name+" host")));
                    if(columns>row.Cells.Count)host.SetAttributeValue("ColumnSpan",columns/row.Cells.Count);
                    if(cell.Kind!="Label" && cell.Kind!="Button")
                    {
                        var label=Add(v,"Label",cell.Name+" caption",P("Text",cell.Label),P("IsVisible",cell.VisibleWhen==null?"true":"false"));
                        host.Add(new XElement("Control",A("ID",label)));
                    }
                    host.Add(PanelElement(v,cell));
                    cells.Add(host);
                }
                existing.Add(new XElement("Row",A("ID",Add(v,"Row",title+" cells")),cells));
            }
            foreach(var label in controls.Elements("Control").Where(c=>(string)c.Attribute("Type")=="Label"))
                ViewPresentationDefinition.SetBold(label);
            return document.ToString(SaveOptions.DisableFormatting);
        }
    }
}
