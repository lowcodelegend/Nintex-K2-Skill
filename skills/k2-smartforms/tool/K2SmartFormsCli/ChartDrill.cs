using System;
using System.Linq;
using System.Collections.Generic;
using System.Xml.Linq;
using System.Text.RegularExpressions;

namespace K2SmartFormsCli
{
    internal static partial class FormPreFillRules
    {
        // Bind a chart to the same read path as the keyboard-accessible summary List.
        private static void CheckChartFilter(FormDefinition form, ViewConnection rule, ViewCall call,
            ViewDefinition source, ViewDefinition target, IDictionary<string,ViewDefinition> embedded)
        {
            var chart = source.Charts.SingleOrDefault(c => c.Name == rule.Chart);
            if (chart == null || chart.ControlType!="GenericChart" || string.IsNullOrEmpty(chart.CategoryProperty) ||
                target.Type != "list" || call.Chart != null || target.DefaultListMethod != call.Method ||
                !target.Properties.Contains(chart.CategoryProperty))
                throw new CliException("Choose a declared chart category and a read-only List with a matching field.");
            var category = chart.CategoryProperty;
            var summaries = new HashSet<string>(embedded.Values.Where(v => v.Type == "list" &&
                v.SmartObject == source.SmartObject && v.DefaultListMethod == source.DefaultListMethod &&
                v.Properties.Contains(category) && v.Properties.Contains(chart.ValueProperty)).Select(v => v.Name));
            if (call.FilterParameter != null)
            {
                var key = call.FilterParameter;
                if (call.Fields != null || !Regex.IsMatch(key, @"\A[A-Za-z][A-Za-z0-9_]{0,100}\z") ||
                    Regex.IsMatch(key, "^(Caller|Access|Mask|Owner|Actor|User|Role)", RegexOptions.IgnoreCase) ||
                    form.CommandFlow == null || !form.CommandFlow.Rules.Any(r => r != null && summaries.Contains(r.Source) &&
                       r.Refresh != null && r.Refresh.ContainsKey(target.Name) && r.Refresh[target.Name] == key + "=@" + category))
                    throw new CliException("Use the same non-identity filter parameter as the summary List rule.");
            }
            else if (call.Fields == null || call.Fields.Count != 1 || !call.Fields.ContainsKey(category) ||
                     call.Fields[category] != category || !form.Connections.Any(c => c != null && c.Event == "ListClick" && summaries.Contains(c.Source) &&
                       c.Actions != null && c.Actions.Any(a => a != null && a.View == target.Name && a.Method == call.Method &&
                       a.Fields != null && a.Fields.Count == 1 && a.Fields.ContainsKey(category) && a.Fields[category] == category)))
                throw new CliException("Keep a ListClick route for the same chart category and list.");
        }

        internal static XElement ChartParameter(string chart, string chartId, string source, string target, ViewCall call)
        {
            var input = call.FilterParameter ?? call.Fields.Single().Key;
            var param = new XElement("Parameter",new XAttribute("SourceType","ControlProperty"),
                new XAttribute("SourceInstanceID",source),new XAttribute("SourceID","CategoryValue"),
                new XAttribute("SourceName","CategoryValue"),new XAttribute("SourceDisplayName","Category"),
                new XAttribute("SourcePath",chartId),new XAttribute("SourcePathName",chart),
                new XAttribute("TargetID",input),new XAttribute("TargetName",input),new XAttribute("TargetDisplayName",input),
                new XAttribute("TargetType",call.FilterParameter == null ? "ObjectProperty" : "MethodParameter"));
            if (call.FilterParameter == null) param.Add(new XAttribute("TargetInstanceID", target));
            return param;
        }

        private static bool CanClearSearch(FormDefinition form, ViewConnection rule, ViewDefinition target, string control)
        {
            var reads = rule.Actions.Where(a => a != null && a.Method != null && a.Chart == null &&
                (a.FilterParameter != null || (a.Fields != null && a.Fields.Count > 0))).ToList();
            if (reads.Count != 1) return false;
            var view = reads[0].View;
            if (target.ListSearch != null && target.Name == view &&
                target.ListSearch.Inputs.Any(i => !i.PresetOnly && i.ControlName == control)) return true;
            return target.CommandPanel != null && target.CommandPanel.Rows.SelectMany(r => r.Cells)
                .Any(c => c.Name == control && c.Kind == "TextBox" && !c.ReadOnly && c.MaxLength > 0) &&
                form.CommandFlow != null && form.CommandFlow.Rules.Any(r => r != null && String.IsNullOrEmpty(r.Verb) &&
                  r.Refresh != null && r.Refresh.ContainsKey(view) && Regex.IsMatch(r.Refresh[view] ?? "",
                      @"\A[A-Za-z][A-Za-z0-9_]*=" + Regex.Escape(control) + @"\z"));
        }

        private static int ClearSearchInput(XElement actions,XDocument target,string instance,string control,bool verify,int last)
        {
            var box = target.Descendants("Controls").Elements("Control").SingleOrDefault(c => (string)c.Element("Name") == control);
            if (box == null) throw new CliException("Missing search box " + control);
            var key = (string)box.Attribute("ID");
            if (!verify)
            {
                var clear = RuntimeState.Literal("");
                clear.Add(new XAttribute("TargetInstanceID",instance),new XAttribute("TargetID",key),new XAttribute("TargetType","Control"));
                actions.Add(new XElement("Action",new XAttribute("ID",NewId()),new XAttribute("DefinitionID",NewId()),
                    new XAttribute("Type","Transfer"),new XAttribute("ExecutionType","Synchronous"),
                    new XElement("Properties",Property("","Location","State",null,null)),new XElement("Parameters",clear)));
                return last;
            }
            var ordered=actions.Elements("Action").ToList();
            var index=ordered.FindIndex(a => (string)a.Attribute("Type") == "Transfer" &&
                (string)a.Attribute("ExecutionType") == "Synchronous" && a.Descendants("Parameter").Count() == 1 &&
                a.Descendants("Parameter").Any(p => (string)p.Attribute("TargetInstanceID") == instance &&
                  (string)p.Attribute("TargetID") == key && (string)p.Attribute("TargetType") == "Control" &&
                  (string)p.Attribute("SourceType") == "Value" && string.IsNullOrEmpty((string)p.Element("SourceValue"))));
            if (index <= last) throw new CliException("Search reset missing or out of order on "+control);
            return index;
        }
    }
}
