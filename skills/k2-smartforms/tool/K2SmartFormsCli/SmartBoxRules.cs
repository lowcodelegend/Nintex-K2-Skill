using System;
using System.Collections.Generic;
using System.Linq;
using System.Xml.Linq;

namespace K2SmartFormsCli
{
    internal static partial class RuntimeState
    {
        // Native SmartBox CRUD takes property mappings. A SQL command's MethodParameter
        // binding can look similar in the XML but will silently lose SmartBox inputs.
        static void CheckSmartBoxRule(FormDefinition form,IEnumerable<ViewDefinition> views,CommandRule rule,
            List<ViewDefinition> panels,HashSet<string> targets,List<string> buttons,Func<string,bool> valid)
        {
            var flow=form.CommandFlow;
            if(rule.Steps==null||rule.Required==null)throw new CliException("Invalid command collections.");
            if(!flow.SmartBox)
            {
                if(rule.Steps.Count!=0||rule.Required.Count!=0||rule.Decision!=null||rule.Guidance!=null)
                    throw new CliException("SmartBox steps require a SmartBox flow.");
                return;
            }
            if(rule.Verb!=null||rule.Inputs.Count>0 || flow.DeferredLists.Count>0 ||
               rule.Required.Any(n=>!targets.Contains(n)) || rule.Required.Distinct().Count()!=rule.Required.Count ||
               (rule.Required.Count>0 && (!buttons.Contains(rule.Source)||String.IsNullOrWhiteSpace(rule.Guidance))) ||
               (rule.Start && (!rule.Required.Contains(flow.Outputs["LaunchTicket"])||!buttons.Contains(rule.Source))) ||
               (rule.Confirm && (!buttons.Contains(rule.Source)||!new[]{"Approve","Query","Decline","Respond","Withdraw"}.Contains(rule.Decision))) ||
               (!rule.Confirm && rule.Decision!=null) || (rule.Navigate!=null && rule.Steps.Count>0))
                throw new CliException("Check SmartBox workflow action, guidance and guard on "+rule.Source);
            foreach(var step in rule.Steps)
            {
                var view=panels.SingleOrDefault(v=>v.Name==step.View);
                if(view==null || view.CommandPanel.Method!="Load" ||
                    !new[]{"Create","Save","Load","Delete"}.Contains(step.Method) ||
                    step.Inputs==null || step.Inputs.Count==0 || step.Outputs==null ||
                    step.Inputs.Any(p=>!view.Properties.Contains(p.Key)||!valid(p.Value)) ||
                    step.Outputs.Any(p=>!view.Properties.Contains(p.Key)||!targets.Contains(p.Value)) ||
                    (step.Method!="Load" && (!buttons.Contains(rule.Source)||rule.Required.Count==0)))
                    throw new CliException("Only explicit named properties and guarded writes on a SmartBox panel are supported: "+rule.Source);
            }
            foreach(var pair in rule.Refresh)
            {
                var v=views.Single(x=>x.Name==pair.Key);
                if(!String.IsNullOrEmpty(pair.Value) && !pair.Value.StartsWith("chart:") &&
                    !(v.DefaultListMethod=="GetList" && v.Properties.Contains(pair.Value.Split('=')[0]) ||
                      v.DefaultListMethod=="List" && v.FormDrivenList && v.FormListParameter==pair.Value.Split('=')[0]))
                    throw new CliException("Use a declared SmartBox property when filtering "+v.Name);
            }
        }

        static void SmartBoxArgument(XElement p,string name,string instance)
        {
            p.Add(A("TargetType","ObjectProperty"),A("TargetInstanceID",instance),A("TargetID",name),
                  A("TargetName",name),A("TargetDisplayName",name));
        }

        static XElement SmartBoxAction(SmartBoxStep step,PanelReference owner,Func<string,PanelReference> field,Func<string,XElement> input)
        {
            var args=new XElement("Parameters");
            foreach(var pair in step.Inputs)
            {
                var value=input(pair.Value);
                SmartBoxArgument(value,pair.Key,owner.Instance);
                args.Add(value);
            }
            var results=new XElement("Results");
            foreach(var pair in step.Outputs)
            {
                var target=field(pair.Value);
                results.Add(new XElement("Result",A("SourceType","ObjectProperty"),A("SourceID",pair.Key),A("SourceName",pair.Key),
                    A("TargetInstanceID",target.Instance),A("TargetType","Control"),A("TargetID",target.Id)));
            }
            return CommandAction("Execute",owner.Instance,
                new XElement("Properties",P("Location","View"),P("ViewID",owner.View),P("Method",step.Method)),
                args,results.HasElements ? results : null);
        }

        static void SmartBoxGuard(CommandRule entry,Func<string,PanelReference> field,XElement actions,bool verify)
        {
            var handler=actions.Parent;
            var ids=entry.Required.Select(field).ToList();
            var test=ids.Select(c=>new XElement("IsNotBlank",new XElement("Item",A("SourceType","Control"),
                A("SourceID",c.Id),A("SourceInstanceID",c.Instance),A("SourceName",c.Name),A("SourceDisplayName",c.Name),
                A("DataType","Text")))).Aggregate((left,right)=>new XElement("And",left,right));
            Func<string,string,XElement> parameter=(key,value)=>new XElement("Parameter",A("SourceID","Sources"),A("SourceType","Value"),
                A("TargetID",key),A("TargetName",key),A("TargetType","MessageProperty"),
                new XElement("SourceValue",new XAttribute(XNamespace.Xml+"space","preserve"),new XElement("Source",A("SourceType","Value"),value)));
            var message=CommandAction("ShowMessage",null,new XElement("Properties",P("Location","Form"),P("MessageLocation","Popup")),
                new XElement("Parameters",parameter("Size","small"),parameter("Type","info"),
                    parameter("Title","Check the details"),parameter("Body",entry.Guidance)));
            if(!verify)
            {
                actions.AddBeforeSelf(new XElement("Conditions",Rule("Condition",new XElement("Properties",P("Location","Form"),
                    P("Name","AdvancedCondition")),new XElement("Expressions",test))));
                handler.AddAfterSelf(Rule("Handler",A("Type","Else"),new XElement("Properties",P("HandlerName","ElseLogicalHandler"),
                    P("Location","form")),new XElement("Actions",message)));
                return;
            }
            var all=handler.Descendants("IsNotBlank").Elements("Item").ToArray();
            var alternative=handler.Parent.Elements("Handler").Last();
            if((string)alternative.Attribute("Type")!="Else"||all.Length!=ids.Count||
               handler.Descendants("And").Count()!=ids.Count-1 ||
               !ids.All(c=>all.Any(i=>(string)i.Attribute("SourceID")==c.Id&&(string)i.Attribute("SourceInstanceID")==c.Instance)))
                throw new CliException("Missing required SmartBox control checks on "+entry.Source);
            VerifySequence(alternative.Element("Actions"),new List<XElement>{message},false,entry.Source+" guidance");
        }
    }
}
