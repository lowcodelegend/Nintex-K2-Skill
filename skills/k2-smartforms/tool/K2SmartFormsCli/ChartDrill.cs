using System;
using System.Linq;
using System.Collections.Generic;
using System.Xml.Linq;
using System.Text.RegularExpressions;

namespace K2SmartFormsCli
{
    internal static partial class FormPreFillRules
    {
        // A chart with no connection used to escape all connection checks.
        // Walk the charts themselves, by View and control, not by caption or ordinal.
        internal static void CheckChartCoverage(FormDefinition form, IEnumerable<ViewDefinition> views, bool authoring)
        {
            var embedded = views.Where(v => form.Views.Contains(v.Name)).ToArray();
            if (!embedded.Any(v => v.Type == "list")) return;
            var links = (form.Connections ?? new List<ViewConnection>()).Where(r => r.Event == "ChartClick").ToList();
            foreach (var view in embedded)
            foreach (var chart in view.Charts)
            {
                var linked = links.Any(r => r.Source == view.Name && r.Chart == chart.Name);
                var reason = chart.InformationOnlyReason;
                var key = form.Name + " / " + view.Name + " / " + chart.Name + " (" + chart.CategoryProperty + ")";
                if (!string.IsNullOrWhiteSpace(reason))
                {
                    if (linked) throw new CliException("Remove informationOnlyReason from the interactive chart " + key);
                    continue;
                }
                if (linked) continue;
                string message = "Missing chart decision on " + key +
                    ". Bind ChartClick and an equivalent keyboard filter, or document informationOnlyReason on this chart.";
                if (authoring) throw new CliException(message);
                // Leave inventory, verification and rollback usable for older publications.
                Console.WriteLine("CHART REVIEW: " + message);
            }
        }

        // A keyboard alternative must issue the same list read. Never count unrelated
        // commands, identity parameters, a hidden field or a reset alone as that alternative.
        private static bool HasPanelFilter(FormDefinition form,ViewDefinition target,string field,
            IDictionary<string,ViewDefinition> embedded,bool parameter)
        {
            var flow=form.CommandFlow;
            if(flow==null || !flow.SmartBox || flow.Rules==null ||
               Regex.IsMatch(field,"^(Caller|Access|Mask|Owner|Actor|User|Role)",RegexOptions.IgnoreCase))return false;
            if(parameter ? target.DefaultListMethod!="List" || !target.FormDrivenList || target.FormListParameter!=field :
                           target.DefaultListMethod!="GetList")return false;
            var controls=embedded.Values.Where(v=>v.CommandPanel!=null && v.CommandPanel.Method=="Load")
                .SelectMany(RuntimeState.PanelControls).ToList();
            Func<string,bool> button=n=>controls.Any(c=>c.Name==n && c.Kind=="Button");
            var filters=flow.Rules.Where(r=>r!=null && button(r.Source) && !r.Start && !r.Confirm &&
                r.Navigate==null && r.Verb==null && r.Steps!=null && r.Steps.Count==0 &&
                r.Refresh!=null && r.Refresh.ContainsKey(target.Name)).ToList();
            var prefix=field+"=";
            // The opening read may use a Query-specific literal for all permitted rows.
            // Never assume the word "All" has meaning or count Reset itself as Apply.
            var init=flow.Rules.FirstOrDefault(r=>r!=null && r.Source=="Init");
            string opening=null;
            if(parameter && init!=null && init.Refresh!=null) init.Refresh.TryGetValue(target.Name,out opening);
            Func<string,bool> reset=value=>parameter ?
                value==prefix+"#" || (value==opening && value!=null &&
                    value.StartsWith(prefix+"#",StringComparison.Ordinal) &&
                    !String.IsNullOrWhiteSpace(value.Substring(prefix.Length+1))) :
                String.IsNullOrEmpty(value);
            if(!filters.Any(r=>reset(r.Refresh[target.Name])))return false;
            foreach(var rule in filters)
            {
                var value=rule.Refresh[target.Name];
                if(value==null || reset(value) || !value.StartsWith(prefix,StringComparison.Ordinal))continue;
                var input=value.Substring(prefix.Length);
                if(input.StartsWith("#",StringComparison.Ordinal) && !String.IsNullOrWhiteSpace(input.Substring(1)))return true;
                if(controls.Any(c=>c.Kind=="DropDown" && c.Name==input && !c.ReadOnly &&
                    c.Choices!=null && c.Choices.Count>=2))return true;
            }
            return false;
        }

        // A summary list also supports dynamic groups where fixed choices would go stale.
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
                if (call.Fields != null)
                    throw new CliException(source.Name+" to "+target.Name+" sets both fields and filterParameter. "+
                        "For a parameterized List keep only filterParameter on ChartClick. For a property filter keep only fields. "+
                        "For a summary List use commandFlow refresh "+key+"=@"+category+" instead of a ListClick parameter.");
                if (!Regex.IsMatch(key, @"\A[A-Za-z][A-Za-z0-9_]{0,100}\z") ||
                    Regex.IsMatch(key, "^(Caller|Access|Mask|Owner|Actor|User|Role)", RegexOptions.IgnoreCase) ||
                    form.CommandFlow == null || form.CommandFlow.Rules==null ||
                    (!form.CommandFlow.Rules.Any(r => r != null && summaries.Contains(r.Source) &&
                       r.Refresh != null && r.Refresh.ContainsKey(target.Name) && r.Refresh[target.Name] == key + "=@" + category) &&
                     !HasPanelFilter(form,target,key,embedded,true)))
                    throw new CliException(source.Name+" to "+target.Name+": match the non-identity filter parameter to a summary List or SmartBox Apply button. "+
                        "Use a separate reset button with "+key+"=# or the same literal as Init.refresh when the Query returns all permitted rows for that value.");
            }
            else if (call.Fields == null || call.Fields.Count != 1 || !call.Fields.ContainsKey(category) ||
                     call.Fields[category] != category || (!form.Connections.Any(c => c != null && c.Event == "ListClick" && summaries.Contains(c.Source) &&
                       c.Actions != null && c.Actions.Any(a => a != null && a.View == target.Name && a.Method == call.Method &&
                       a.Fields != null && a.Fields.Count == 1 && a.Fields.ContainsKey(category) && a.Fields[category] == category)) &&
                     !HasPanelFilter(form,target,category,embedded,false)))
                throw new CliException("Keep a ListClick route for the same chart category and list, or bind a SmartBox filter button and reset.");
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

        // Capture the category alongside the completed read. This state only
        // drives presentation, never the scope or identity of a service call.
        internal static XElement SearchResetParameters(XDocument target, string instance, ViewCall call,
            ViewConnection rule, string origin, string source)
        {
            var args = new XElement("Parameters");
            Action<string,XElement> transfer = (name,param) => {
                var control=target.Descendants("Controls").Elements("Control").SingleOrDefault(c => (string)c.Element("Name")==name);
                if(control==null)throw new CliException("Missing filter control "+name);
                param.Add(new XAttribute("TargetInstanceID",instance),new XAttribute("TargetID",control.Attribute("ID").Value),
                    new XAttribute("TargetType","Control"));
                args.Add(param);
            };
            transfer(call.ClearSearch,RuntimeState.Literal(""));
            if(call.TrackSelection)
            {
                var category=new XElement("Parameter",new XAttribute("SourceType","ControlProperty"),
                    new XAttribute("SourceInstanceID",source),new XAttribute("SourceID","CategoryValue"),
                    new XAttribute("SourceName","CategoryValue"),new XAttribute("SourceDisplayName","Category"),
                    new XAttribute("SourcePath",origin),new XAttribute("SourcePathName",rule.Chart));
                transfer("dlbFilterSource",RuntimeState.Literal(rule.Source+"/"+rule.Chart));
                transfer("dlbFilterValue",category);
            }
            return args;
        }

        private static int ClearSearchInput(XElement actions,XDocument target,string instance,ViewCall call,
            ViewConnection rule,string origin,string source,bool verify,int last)
        {
            var parameters=SearchResetParameters(target,instance,call,rule,origin,source);
            if (!verify)
            {
                actions.Add(new XElement("Action",new XAttribute("ID",NewId()),new XAttribute("DefinitionID",NewId()),
                    new XAttribute("Type","Transfer"),new XAttribute("ExecutionType","Synchronous"),
                    new XElement("Properties",Property("","Location","State",null,null)),parameters));
                return last;
            }
            var ordered=actions.Elements("Action").ToList();
            var index=ordered.FindIndex(a => (string)a.Attribute("Type") == "Transfer" &&
                (string)a.Attribute("ExecutionType") == "Synchronous" &&
                a.Descendants("Parameter").Count() == parameters.Elements().Count() &&
                parameters.Elements().All(p => a.Descendants("Parameter").Any(x =>
                    p.Attributes().All(attr=>(string)x.Attribute(attr.Name)==attr.Value) &&
                    ((string)x.Element("SourceValue")??"")==((string)p.Element("SourceValue")??""))));
            if (index <= last) throw new CliException("Search reset missing or out of order on "+call.ClearSearch);
            return index;
        }
    }
}
