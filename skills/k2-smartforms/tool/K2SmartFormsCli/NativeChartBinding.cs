using System;
using System.Linq;
using System.Xml.Linq;

namespace K2SmartFormsCli
{
    internal static partial class ViewChartLayoutDefinition
    {
        internal static void ValidateColumns(ViewDefinition view,System.Collections.Generic.IDictionary<string,string> columns)
        {
            foreach(var visual in view.Charts)
            {
                string group,value;
                if(!columns.TryGetValue(visual.CategoryProperty,out group) ||
                   !columns.TryGetValue(visual.ValueProperty,out value) ||
                   !new[]{"Number","Decimal","Money"}.Contains(value,StringComparer.OrdinalIgnoreCase) ||
                   (visual.ControlType=="DynamicChart" && !String.Equals(group,"Text",StringComparison.OrdinalIgnoreCase)))
                    throw new CliException("Check category and numeric metric returns on "+view.Name+". DynamicChart uses a text category.");
            }
            foreach(var card in view.MetricCards)
            {
                if(!columns.ContainsKey(card.Property))
                    throw new CliException("Missing metric in List return on "+view.Name+": "+card.Property+".");
            }
        }

        // Runtime will populate a chart from the result alone. Designer also needs an
        // association keyed by the chart control or it resolves List on the control itself.
        private static void AddAssociation(XElement root, string id, string objectId)
        {
            var ns=root.Name.Namespace;
            var sources=root.Element(ns+"Sources");
            var primary=sources==null?null:sources.Elements(ns+"Source").SingleOrDefault(x=>
                (string)x.Attribute("ContextType")=="Primary");
            if(primary==null || !String.Equals((string)primary.Attribute("SourceID"),objectId,StringComparison.OrdinalIgnoreCase))
                throw new CliException("Chart requires its primary SmartObject source.");
            var copy=new XElement(primary);
            foreach(var node in copy.DescendantsAndSelf().Where(e=>e.Attribute("ID")!=null))
                node.SetAttributeValue("ID",NewId());
            copy.SetAttributeValue("ContextType","Association");
            copy.SetAttributeValue("ContextID",id);
            sources.Add(copy);
        }

        private static bool HasAssociation(XElement primary, string id, string objectId)
        {
            if(primary==null)return false;
            var ns=primary.Name.Namespace;
            var matches=primary.Parent.Elements(ns+"Source").Where(e=>
                (string)e.Attribute("ContextType")=="Association" &&
                String.Equals((string)e.Attribute("ContextID"),id,StringComparison.OrdinalIgnoreCase)).ToList();
            if(matches.Count!=1 || !String.Equals((string)matches[0].Attribute("SourceID"),objectId,StringComparison.OrdinalIgnoreCase))
                return false;
            var source=matches[0];
            var primaryFields=primary.Descendants(ns+"Field").Select(x=>Child(x,"FieldName"));
            var associationFields=source.Descendants(ns+"Field").Select(x=>Child(x,"FieldName"));
            if(!primaryFields.OrderBy(x=>x).SequenceEqual(associationFields.OrderBy(x=>x)))return false;
            var ids=primary.Parent.Elements(ns+"Source").SelectMany(s=>s.DescendantsAndSelf())
                .Attributes("ID").Select(a=>a.Value).ToList();
            return ids.Count==ids.Distinct(StringComparer.OrdinalIgnoreCase).Count();
        }

        // Populate DynamicChart from the View initialization rule.
        // The scope is a single text category and one numeric field. Aggregate in the source.
        private static XElement DynamicControl(XNamespace ns, string id, ViewChartDefinition chart, XElement source, string method)
        {
            return new XElement(ns+"Control", new XAttribute("ID", id), new XAttribute("Type", "DynamicChart"),
                new XElement(ns+"Name",chart.Name), new XElement(ns+"DisplayName",chart.Name),
                new XElement(ns+"Properties", P(ns,"ControlName",chart.Name),
                    P(ns,"Title",chart.Title), P(ns,"TitleVisible","true"),
                    P(ns,"TitleHorizontalAlignment","center"), P(ns,"TitleVerticalAlignment","top"),
                    P(ns,"WatermarkText",chart.EmptyState), P(ns,"DataSourceType","SmartObject"),
                    CopyProperty(ns,"AssociationSO",source), P(ns,"AssociationMethod",method),
                    P(ns,"DatasourceCategoryAxis",chart.CategoryProperty), P(ns,"CategoryAxisColumnType","text"),
                    P(ns,"DatasourceValueAxis",chart.ValueProperty),
                    P(ns,"ChartType",chart.Type), P(ns,"ChartStackType","none"),
                    P(ns,"TooltipVisible","true"), P(ns,"ValueLabelsVisible",chart.ShowLabels?"true":"false"),
                    chart.ValueDecimals.HasValue?P(ns,"ValueLabelFormat","{0:n"+chart.ValueDecimals.Value+"}"):null,
                    P(ns,"LegendVisible",chart.ShowLegend?"true":"false"),
                    P(ns,"CategoryAxisLabelVisible","true"), P(ns,"CategoryAxisType","category"),
                    P(ns,"ValueAxisLabelVisible","true"), P(ns,"ValueAxisType","numeric"),
                    P(ns,"Height",chart.Height+"px"), P(ns,"Width","100%"), P(ns,"Transitions","false")));
        }

        private static void AttachDynamic(XElement root, XElement initializing)
        {
            var ns=root.Name.Namespace;
            var action=initializing.Descendants(ns+"Action").Single();
            SetActionProperty(action.Element(ns+"Properties"),"Location","view");
            RuntimeState.Init(root).Add(action);
        }

        private static void VerifyBinding(XDocument document, ViewDefinition view, ViewChartDefinition chart, XElement control)
        {
            var id=(string)control.Attribute("ID");
            var dynamicChart=chart.ControlType=="DynamicChart";
            var error="Verify the "+chart.ControlType+" placement, properties and data rule on "+view.Name+"/"+chart.Name+".";
            var association=ActionPropertyOrNull(control,"AssociationSO");
            var root=control.Ancestors().First(x=>x.Name.LocalName=="View");
            var source=root.Descendants().FirstOrDefault(x=>x.Name.LocalName=="Source" && (string)x.Attribute("ContextType")=="Primary");
            if (String.IsNullOrEmpty(id) || String.IsNullOrEmpty(association) ||
                !HasAssociation(source,id,association) ||
                !String.Equals((string)source.Attribute("SourceID"),association,StringComparison.OrdinalIgnoreCase) ||
                root.Descendants().Count(x=>x.Name.LocalName=="Control" && (string)x.Attribute("ID")==id &&
                  x.Parent!=null && x.Parent.Name.LocalName=="Cell")!=1 ||
                ActionPropertyOrNull(control,"AssociationMethod")!=view.DefaultListMethod ||
                ActionPropertyOrNull(control,dynamicChart?"DatasourceCategoryAxis":"CategoryAxisProperty")!=chart.CategoryProperty ||
                ActionPropertyOrNull(control,dynamicChart?"DatasourceValueAxis":"ValueAxisProperty")!=chart.ValueProperty ||
                ActionPropertyOrNull(control,dynamicChart?"Title":"HeaderText")!=chart.Title ||
                // An empty Series property is an unresolved field to the Form analyzer.
                (dynamicChart && ActionPropertyElementOrNull(control,"DatasourceSeries")!=null) ||
                ActionPropertyOrNull(control,"ChartType")!=chart.Type ||
                (chart.ValueDecimals.HasValue && ActionPropertyOrNull(control,"ValueLabelFormat")!="{0:n"+chart.ValueDecimals.Value+"}") ||
                ActionPropertyOrNull(control,"Height")!=chart.Height+"px" ||
                !String.Equals(ActionPropertyOrNull(control,"ValueLabelsVisible"),chart.ShowLabels.ToString(),StringComparison.OrdinalIgnoreCase) ||
                !String.Equals(ActionPropertyOrNull(control,"LegendVisible"),chart.ShowLegend.ToString(),StringComparison.OrdinalIgnoreCase))
                throw new CliException(error);
            var hits=document.Descendants().Where(x=>x.Name.LocalName=="Event" &&
                (string)x.Attribute("Type")=="User" &&
                (string)x.Attribute("SourceType")== (dynamicChart?"View":"Control") &&
                (string)x.Attribute("SourceID")== (dynamicChart?(string)root.Attribute("ID"):id) &&
                Child(x,"Name")== (dynamicChart?"Init":"Initializing"))
                .SelectMany(ev=>ev.Descendants().Where(a=>a.Name.LocalName=="Action" &&
                    (string)a.Attribute("Type")=="Execute" && ActionPropertyOrNull(a,"ControlID")==id)).ToList();
            if (hits.Count!=1 || ActionPropertyOrNull(hits[0],"Method")!=view.DefaultListMethod ||
                ActionPropertyOrNull(hits[0],"ObjectID")!=association ||
                !hits[0].Descendants().Any(r=>r.Name.LocalName=="Result" && (string)r.Attribute("SourceType")=="Result" &&
                    (string)r.Attribute("SourceID")==association && (string)r.Attribute("TargetID")==id &&
                    (string)r.Attribute("TargetType")=="Control"))throw new CliException(error);
        }
    }
}
