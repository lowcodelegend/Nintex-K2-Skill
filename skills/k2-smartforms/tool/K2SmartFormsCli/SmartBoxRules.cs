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
            var where=form.Name+" commandFlow.rules["+rule.Source+"] ";
            var problems=new List<string>();
            bool button=buttons.Contains(rule.Source);
            if(rule.Verb!=null||rule.Inputs.Count>0 || flow.DeferredLists.Count>0)
                problems.Add("Use steps for SmartBox. Remove verb, rule inputs and deferredLists.");
            if(rule.Required.Any(n=>!targets.Contains(n)) || rule.Required.Distinct().Count()!=rule.Required.Count)
                problems.Add("Use distinct, existing control names in required.");
            if(rule.Required.Count>0 && (!button||String.IsNullOrWhiteSpace(rule.Guidance)))
                problems.Add("Set required on a button and include guidance.");
            if(rule.Start && (!rule.Required.Contains(flow.Outputs["LaunchTicket"])||!button))
                problems.Add("Start needs a button with the LaunchTicket output control in required.");
            if(rule.Confirm && (!flow.Task||!button||!CommandRule.Decisions.Split('|').Contains(rule.Decision)))
                problems.Add("Omit confirm on ordinary actions. Only a workflow task button can use confirm with a decision from "+CommandRule.Decisions+".");
            if(!rule.Confirm && rule.Decision!=null) problems.Add("Use decision only with confirm.");
            if(rule.Navigate!=null && rule.Steps.Count>0) problems.Add("Keep navigation separate from steps.");
            for(int index=0;index<rule.Steps.Count;index++)
            {
                var step=rule.Steps[index];
                string at="steps["+index+"] ";
                if(step==null){problems.Add(at+"Supply a SmartBox step.");continue;}
                var view=panels.SingleOrDefault(v=>v.Name==step.View);
                if(view==null || view.CommandPanel.Method!="Load")
                    {problems.Add(at+"Choose a hosted panel View with method Load.");continue;}
                if(!SmartBoxStep.Methods.Split('|').Contains(step.Method)) problems.Add(at+"Use "+SmartBoxStep.Methods+".");
                if(step.Inputs==null || step.Inputs.Count==0) problems.Add(at+"Supply a nonempty inputs map.");
                else foreach(var pair in step.Inputs){
                    if(!view.Properties.Contains(pair.Key)) problems.Add(at+"Unlisted input property "+view.Name+"."+pair.Key+".");
                    else if(!valid(pair.Value)) problems.Add(at+"Map "+pair.Key+" to a control, #literal or selected @property.");
                }
                if(step.Outputs==null) problems.Add(at+"Omit unused outputs or supply a map.");
                else foreach(var pair in step.Outputs){
                    if(!view.Properties.Contains(pair.Key)) problems.Add(at+"Unlisted output property "+view.Name+"."+pair.Key+".");
                    else if(!targets.Contains(pair.Value)) problems.Add(at+"Map output "+pair.Key+" to an existing control.");
                }
                if(step.Method!="Load" && (!button||rule.Required.Count==0))
                    problems.Add(at+"Writes require a button with required controls and guidance.");
            }
            if(problems.Count>0) throw new CliException(where+String.Join(" ",problems.Take(8)));
            foreach(var pair in rule.Refresh)
            {
                var v=views.Single(x=>x.Name==pair.Key);
                if(!String.IsNullOrEmpty(pair.Value) && !pair.Value.StartsWith("chart:") &&
                    !(v.DefaultListMethod=="GetList" && v.Properties.Contains(pair.Value.Split('=')[0]) ||
                      v.DefaultListMethod=="List" && v.FormDrivenList && v.FormListParameter==pair.Value.Split('=')[0]))
                    throw new CliException("Use a declared SmartBox property when filtering "+v.Name);
            }
        }

        static void TestSmartBoxDiagnostics()
        {
            var form=new FormDefinition{Name="T.Home",CommandFlow=new CommandFlow{SmartBox=true,View="T.Edit"}};
            var view=new ViewDefinition{Name="T.Edit",CommandPanel=new CommandPanel{Method="Load"},
                Properties=new List<string>{"ID","Title"}};
            var panels=new List<ViewDefinition>{view};
            var targets=new HashSet<string>{"txtTitle","dlbID"};
            var step=new SmartBoxStep{View=view.Name,Method="Create"};
            step.Inputs["Title"]="txtTitle";
            step.Outputs["ID"]="dlbID";
            var rule=new CommandRule{Source="btnSave",Guidance="Enter a title."};
            rule.Required.Add("txtTitle");
            rule.Steps.Add(step);
            Action validate=()=>CheckSmartBoxRule(form,panels,rule,panels,targets,new List<string>{"btnSave"},targets.Contains);
            validate();
            rule.Guidance=null;
            step.Inputs["WrongField"]="secret-placeholder";
            step.Outputs["ID"]="missing";
            try {validate();}
            catch(CliException e){
                if(e.Message.Contains("T.Home commandFlow.rules[btnSave]") && e.Message.Contains("guidance") &&
                   e.Message.Contains("steps[0]") && e.Message.Contains("T.Edit.WrongField") &&
                   e.Message.Contains("output ID") && !e.Message.Contains("secret-placeholder"))return;
                throw;
            }
            throw new Exception("Validation accepted a bad SmartBox step.");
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
