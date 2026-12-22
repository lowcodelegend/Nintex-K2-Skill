using System;
using System.Linq;
using System.Collections.Generic;
using System.Xml.Linq;

namespace K2SmartFormsCli
{
    internal static partial class RuntimeState
    {
        // Explicit ownership. Remove only a single generated List call, never arbitrary View rules.
        internal static string FormDrivenList(string xml,ViewDefinition view,bool verify)
        {
            if(!view.FormDrivenList)return xml;
            if(view.Type!="list" || !new[]{"List","GetList"}.Contains(view.DefaultListMethod) || view.ListSearch!=null ||
               view.ReuseExisting)throw new CliException("Form-driven lists need a generated read-only list: "+view.Name);
            var doc=XDocument.Parse(xml);
            var reads=doc.Descendants("Event").Where(e=>(string)e.Element("Name")=="Init")
                .Descendants("Action").Where(a=>(string)a.Attribute("Type")=="Execute" && CommandAttr(a,"Method")==view.DefaultListMethod).ToArray();
            if(verify)
            {
                if(reads.Length!=0)throw new CliException("Unexpected initialization read in "+view.Name);
                return xml;
            }
            if(reads.Length!=1 || reads[0].Descendants("Parameter").Any() || reads[0].Descendants("Condition").Any())
                throw new CliException("Expected one unfiltered generated list call on "+view.Name);
            reads[0].Remove();
            return doc.ToString(SaveOptions.DisableFormatting);
        }
        static string MissingInitialLoads(FormDefinition spec,IEnumerable<ViewDefinition> views,List<string> names)
        {
            var flow=spec.CommandFlow;
            var initial=flow.Rules.Single(r=>r.Source=="Init").Refresh;
            if(initial==null)return spec.Name+" Init.refresh must be a map. Omit it if unused.";
            var missing=views.Where(v=>v.FormDrivenList && names.Contains(v.Name) &&
                (flow.DeferredLists==null || !flow.DeferredLists.ContainsKey(v.Name)) && !initial.ContainsKey(v.Name)).Take(12).ToArray();
            if(missing.Length==0)return null;
            var labels=missing.Select(v=>v.Name+(String.IsNullOrEmpty(v.FormListParameter)?"":" ("+v.FormListParameter+")"));
            var example=missing.Select(v=>v.FormListParameter).FirstOrDefault(x=>!String.IsNullOrEmpty(x))??"ParentKey";
            return spec.Name+" Init.refresh needs a parent load for "+String.Join(", ",labels)+
                ". With no parent use a proven no-match, e.g. "+example+"=#0 only for positive keys.";
        }
        static void CheckDeferred(FormDefinition spec,IEnumerable<ViewDefinition> views,List<ViewDefinition> panels)
        {
            var flow=spec.CommandFlow;
            var deferred=flow.DeferredLists;
            if(deferred==null || deferred.Values.Distinct().Count()!=deferred.Count)
                throw new CliException("Use one unique loaded flag per deferred list.");
            var names=spec.Views.Concat(spec.Tabs.SelectMany(t=>t.Views)).Distinct().ToList();
            var owned=views.Where(v=>names.Contains(v.Name)&&v.FormDrivenList).ToList();
            var flags=panels.SelectMany(p=>p.HiddenVariables).Where(f=>f.DataType=="Text"&&string.IsNullOrEmpty(f.DefaultValue)).Select(f=>f.Name);
            foreach(var pair in deferred)
            {
                if(flow.Task || !owned.Any(v=>v.Name==pair.Key) || !flags.Contains(pair.Value) ||
                   !flow.Outputs.ContainsKey("RecordKey") || flow.Outputs.ContainsValue(pair.Value) ||
                   spec.Tabs.Skip(1).Count(t=>t.Views.Contains(pair.Key))!=1 ||
                   flow.Rules.Any(r=>r.Transfers.ContainsKey(pair.Value)||r.Inputs.ContainsValue(pair.Value)) ||
                   flow.Rules.Where(r=>r.Refresh.ContainsKey(pair.Key)).Any(r=>r.Refresh[pair.Key]!="Parent="+flow.Outputs["RecordKey"]) ||
                   !flow.Rules.Any(r=>r.Verb=="Open") ||
                   flow.Rules.Where(r=>r.Verb=="Open"||r.Verb=="New"&&r.Source!="Init").Any(r=>!r.Refresh.ContainsKey(pair.Key)))
                    throw new CliException("Check parent key, invalidation and the secondary tab for "+pair.Key);
            }
        }
        static XElement LoadMarker(PanelReference flag,bool loaded)
        {
            var mark=Literal(loaded?"current":"");
            mark.Add(A("TargetType","Control"),A("TargetID",flag.Id),A("TargetInstanceID",flag.Instance));
            return CommandAction("Transfer",null,new XElement("Properties",P("Location","State")),new XElement("Parameters",mark));
        }
        static bool InSameTab(FormDefinition spec,PanelReference owner,PanelReference from,
            IDictionary<string,PanelReference> references)
        {
            return from!=null && spec.Tabs.Any(tab=>tab.Views.Contains(owner.Name)&&tab.Views.Any(name=>references[name].Instance==from.Instance));
        }
        static void FocusReads(XElement form,XElement events,FormDefinition spec,Dictionary<string,PanelReference> refs,
            Func<string,PanelReference> field,bool verify)
        {
            var flow=spec.CommandFlow;
            foreach(var tab in spec.Tabs.Skip(1))
            {
                var names=tab.Views.Where(flow.DeferredLists.ContainsKey).ToArray();
                if(!names.Any())continue;
                var panel=form.Element("Panels").Elements("Panel").Single(p=>(string)p.Element("Name")==tab.Name);
                var id=(string)panel.Attribute("ID");
                var ev=events.Elements("Event").SingleOrDefault(e=>(string)e.Attribute("SourceID")==id&&
                    (string)e.Attribute("SourceType")=="Control"&&(string)e.Element("Name")=="OnFocus");
                if(verify?(ev==null || (string)ev.Attribute("Type")!="User" || ev.Element("Handlers").Elements("Handler").Count()!=names.Length):ev!=null)
                    throw new CliException("Unexpected focus handlers on "+spec.Name+" / "+tab.Name);
                if(!verify)
                {
                    ev=Rule("Event",A("Type","User"),A("SourceType","Control"),A("SourceID",id),A("SourceName",tab.Name),
                        A("SourceDisplayName",tab.Name),new XElement("Name","OnFocus"),new XElement("Properties",
                        P("Location",spec.Name),P("RuleFriendlyName","When "+tab.Name+" receives focus")),new XElement("Handlers"));
                    events.Add(ev);
                }
                foreach(var name in names)
                {
                    var flag=field(flow.DeferredLists[name]);
                    var parent=field(flow.Outputs["RecordKey"]);
                    var view=refs[name];
                    var read=CommandAction("Execute",view.Instance,new XElement("Properties",P("Location","View"),P("ViewID",view.View),P("Method","List")),
                        new XElement("Parameters",new XElement("Parameter",A("SourceType","Control"),A("SourceID",parent.Id),A("SourceInstanceID",parent.Instance),
                            A("TargetID","Parent"),A("TargetName","Parent"),A("TargetType","MethodParameter"))));
                    var plan=new List<XElement>{read,LoadMarker(flag,true)};
                    if(verify)
                    {
                        var handlers=ev.Element("Handlers").Elements("Handler").Where(h=>h.Descendants("IsBlank").Elements("Item").Any(i=>
                            (string)i.Attribute("SourceID")==flag.Id && (string)i.Attribute("SourceInstanceID")==flag.Instance)).ToArray();
                        if(handlers.Length!=1)throw new CliException("Missing unique first-use condition for "+name);
                        VerifySequence(handlers[0].Element("Actions"),plan,false,tab.Name+" first use");
                    }
                    else
                    {
                        var cond=Rule("Condition",new XElement("Properties",P("Location","Form"),P("Name","AdvancedCondition")),
                            new XElement("Expressions",new XElement("IsBlank",new XElement("Item",A("SourceType","Control"),A("SourceID",flag.Id),
                            A("SourceInstanceID",flag.Instance),A("SourceName",flag.Name),A("SourceDisplayName",flag.Name),A("DataType","Text")))));
                        ev.Element("Handlers").Add(Rule("Handler",new XElement("Properties",P("HandlerName","IfLogicalHandler"),P("Location","form")),
                            new XElement("Conditions",cond),new XElement("Actions",plan)));
                    }
                }
            }
        }
    }
}
