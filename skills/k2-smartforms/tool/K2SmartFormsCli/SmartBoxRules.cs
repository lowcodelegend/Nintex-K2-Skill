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
            if(rule.Start)
            {
                // A staged submit creates the parent in this rule, so its key cannot be required up front.
                var ticket=flow.Outputs["LaunchTicket"];
                var made=rule.Steps.Any(s=>s!=null && s.Method=="Create" && s.Outputs!=null && s.Outputs.ContainsValue(ticket));
                if(!button || !made && !rule.Required.Contains(ticket))
                    problems.Add("Start needs a button and the key of the saved record (LaunchTicket). For a record that exists, such as one chosen in a list, add \""+ticket+"\" to required. For a new one return the key to it from a Create step in this rule.");
            }
            if(rule.Confirm && (!flow.Task||!button||!CommandRule.Decisions.Split('|').Contains(rule.Decision)))
                problems.Add("Omit confirm on ordinary actions. Only a workflow task button can use confirm with a decision from "+CommandRule.Decisions+".");
            if(!rule.Confirm && rule.Decision!=null) problems.Add("Use decision only with confirm.");
            if(rule.Navigate!=null && rule.Steps.Count>0) problems.Add("Keep navigation separate from steps.");
            for(int index=0;index<rule.Steps.Count;index++)
            {
                var step=rule.Steps[index];
                string at="steps["+index+"] ";
                if(step==null){problems.Add(at+"Supply a SmartBox step.");continue;}
                if(step.Transfers==null || step.Transfers.Any(t=>!targets.Contains(t.Key)||!valid(t.Value)))
                    problems.Add(at+"Transfers must map existing controls to a control, #literal or selected @property.");
                // A link can carry the key of the record to open. Only Init reads the address, before anyone changes the page.
                var reads=rule.Source=="Init" && (step.Method=="Load"||step.Method=="LoadLines");
                Func<string,bool> usable=value=>valid(value) || reads && value!=null && System.Text.RegularExpressions.Regex.IsMatch(value,@"\A\?[A-Za-z][A-Za-z0-9]{0,30}\z");
                if(step.Lines){CheckLinesStep(form,views,step,at,button&&rule.Required.Count>0,usable,problems);continue;}
                var view=panels.SingleOrDefault(v=>v.Name==step.View);
                if(view==null || view.CommandPanel.Method!="Load")
                    {problems.Add(at+"Choose a hosted panel View with method Load.");continue;}
                if(!SmartBoxStep.Methods.Split('|').Contains(step.Method)) problems.Add(at+"Use "+SmartBoxStep.Methods+".");
                if(step.Inputs==null || step.Inputs.Count==0) problems.Add(at+"Supply a nonempty inputs map.");
                else foreach(var pair in step.Inputs){
                    if(!view.Properties.Contains(pair.Key)) problems.Add(at+"Unlisted input property "+view.Name+"."+pair.Key+".");
                    else if(!usable(pair.Value)) problems.Add(at+"Map "+pair.Key+" to a control, #literal or selected @property. A Load in Init can also read the page address with ?name.");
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

        static void CheckLinesStep(FormDefinition form,IEnumerable<ViewDefinition> views,SmartBoxStep step,string at,
            bool guarded,Func<string,bool> valid,List<string> problems)
        {
            var view=views.SingleOrDefault(v=>v.Name==step.View);
            if(view==null || !form.Views.Concat(form.Tabs.SelectMany(t=>t.Views)).Contains(step.View) ||
               view.Type!="capture-list" || !view.Options.Contains("editable") || view.DefaultListMethod!="GetList" ||
               new[]{"Create","Save","Delete"}.Except(view.Methods).Any())
            {
                problems.Add(at+step.Method+" needs a hosted editable capture-list with methods Create, Save and Delete and defaultListMethod GetList.");
                return;
            }
            if(form.MasterDetail!=null && form.MasterDetail.Details.Any(d=>d.View==step.View))
                problems.Add(at+"Save these lines with masterDetail or commandFlow, not both.");
            var key=step.Inputs==null || step.Inputs.Count!=1 ? null : step.Inputs.Single().Key;
            if(key==null || !view.Properties.Contains(key) || !valid(step.Inputs[key]))
                problems.Add(at+"Map only the parent key property of "+view.Name+" to a control or #literal.");
            else if(step.Method=="SaveLines" && (step.Inputs[key].StartsWith("#") || step.Inputs[key].StartsWith("@")))
                problems.Add(at+"SaveLines needs the control holding the saved parent key.");
            if(step.Outputs==null || step.Outputs.Count!=0)problems.Add(at+"Omit outputs. Use LoadLines to read saved rows.");
            if(step.Method=="SaveLines" && !guarded)
                problems.Add(at+"Writes require a button with required controls and guidance.");
        }

        // Editable lists that a SmartBox flow saves use the same View-owned Save and Load rules as masterDetail.
        internal static IEnumerable<MasterDetailChildDefinition> StagedLines(FormDefinition form)
        {
            var flow=form.CommandFlow;
            if(flow==null || !flow.SmartBox || flow.Rules==null)return new MasterDetailChildDefinition[0];
            return flow.Rules.Where(r=>r!=null && r.Steps!=null).SelectMany(r=>r.Steps)
                .Where(s=>s!=null && s.Lines && s.Inputs!=null && s.Inputs.Count==1)
                .GroupBy(s=>s.View+"|"+s.Inputs.Single().Key).Select(g=>new MasterDetailChildDefinition{
                    View=g.First().View,ForeignKeyProperty=g.First().Inputs.Single().Key,
                    CreateMethod="Create",UpdateMethod="Save",DeleteMethod="Delete",ListMethod="GetList"}).ToList();
        }

        static IEnumerable<XElement> LinesActions(SmartBoxStep step,PanelReference list,XElement form,Func<string,XElement> input)
        {
            var key=step.Inputs.Single();
            var rule=MasterDetailRules.LineEvent(list.Owner,list.Name,key.Key,step.Method=="SaveLines");
            var value=input(key.Value);
            value.Add(A("TargetID",key.Key),A("TargetName",key.Key),A("TargetDisplayName",key.Key),
                A("TargetType","ViewParameter"),A("TargetInstanceID",list.Instance));
            yield return CommandAction("Transfer",null,new XElement("Properties",P("Location","Form"),
                P("FormID",(string)form.Attribute("ID"))),new XElement("Parameters",value));
            yield return MasterDetailRules.BuildViewEventAction(XNamespace.None,rule,list.Instance);
        }

        internal static void TestStagedLines()
        {
            const string guid="20000000-0000-0000-0000-000000000099";
            Func<string,string,string,string> call=(method,state,id)=>"<Action ID='"+id+"' DefinitionID='"+id+"' Type='Execute' ExecutionType='Synchronous'"+
                (state==null?"":" ItemState='"+state+"'")+"><Properties><Property><Name>Method</Name><Value>"+method+"</Value></Property></Properties>"+
                "<Parameters><Parameter SourceType='ViewField' SourceID='f' TargetID='ClaimId' TargetType='ObjectProperty'/></Parameters></Action>";
            var form=new FormDefinition{Name="T.Home"};
            form.Views.AddRange(new[]{"T.Edit","T.Lines"});
            var save=new SmartBoxStep{View="T.Lines",Method="SaveLines"};save.Inputs["ClaimId"]="dlbKey";
            var load=new SmartBoxStep{View="T.Lines",Method="LoadLines"};load.Inputs["ClaimId"]="#0";
            var create=new SmartBoxStep{View="T.Edit",Method="Create"};create.Inputs["Title"]="txtTitle";create.Outputs["ClaimId"]="dlbKey";
            create.Transfers["dlbSaved"]="#true";
            var submit=new CommandRule{Source="btnSubmit",Start=true,Guidance="Enter a title."};
            submit.Required.Add("txtTitle");submit.Steps.AddRange(new[]{create,save});
            var init=new CommandRule{Source="Init"};init.Steps.Add(load);
            form.CommandFlow=new CommandFlow{SmartBox=true,View="T.Edit"};
            form.CommandFlow.Outputs["LaunchTicket"]="dlbKey";
            form.CommandFlow.Rules.AddRange(new[]{init,submit});
            var panel=new ViewDefinition{Name="T.Edit",CommandPanel=new CommandPanel{Method="Load"},Properties=new List<string>{"ClaimId","Title"}};
            var lines=new ViewDefinition{Name="T.Lines",Type="capture-list",Properties=new List<string>{"LineId","ClaimId"},
                Methods=new List<string>{"Create","Save","Delete"},DefaultListMethod="GetList",Options=new List<string>{"editable","toolbar"}};
            var views=new List<ViewDefinition>{panel,lines};
            var targets=new HashSet<string>{"txtTitle","dlbKey","dlbSaved"};
            Func<string,bool> known=v=>v.StartsWith("#")||targets.Contains(v);
            Action<CommandRule> check=r=>CheckSmartBoxRule(form,views,r,new List<ViewDefinition>{panel},targets,new List<string>{"btnSubmit"},known);
            check(init);check(submit);
            Action<string,Action,Action> rejected=(text,change,restore)=>{
                change();
                try{check(submit);}
                catch(CliException e){restore();if(e.Message.Contains(text))return;throw;}
                throw new Exception("Accepted staged lines without: "+text);
            };
            rejected("saved parent key",()=>save.Inputs["ClaimId"]="#0",()=>save.Inputs["ClaimId"]="dlbKey");
            rejected("editable capture-list",()=>lines.Methods.Remove("Delete"),()=>lines.Methods.Add("Delete"));
            rejected("add \"dlbKey\" to required",()=>create.Outputs.Clear(),()=>create.Outputs["ClaimId"]="dlbKey");
            rejected("Transfers",()=>create.Transfers["dlbSaved"]="missing",()=>create.Transfers["dlbSaved"]="#true");
            var details=MasterDetailRules.DeclaredDetails(form).ToList();
            if(details.Count!=1 || details[0].UpdateMethod!="Save" || details[0].ListMethod!="GetList")throw new Exception("Staged line contract.");
            var xml="<View ID='"+guid+"'><Name>T.Lines</Name><Fields><Field ID='f' DataType='Number'><Name>ClaimId</Name><FieldName>ClaimId</FieldName></Field></Fields><Events>"+
                "<Event ID='e1' DefinitionID='41000000-0000-0000-0000-000000000011'><Handlers><Handler><Actions>"+
                call("Create","Added","41000000-0000-0000-0000-000000000012")+call("Save","Changed","41000000-0000-0000-0000-000000000013")+
                call("Delete","Removed","41000000-0000-0000-0000-000000000014")+"</Actions></Handler></Handlers></Event>"+
                "<Event ID='e2' DefinitionID='41000000-0000-0000-0000-000000000015'><Handlers><Handler><Actions>"+
                call("GetList",null,"41000000-0000-0000-0000-000000000016")+"</Actions></Handler></Handlers></Event></Events></View>";
            var configured=MasterDetailRules.ConfigureViewRuleSeams(xml,"T.Lines",null,details,null);
            MasterDetailRules.VerifyDetailViewLoads(configured,"T.Lines",details);
            var list=new PanelReference{Name="T.Lines",Id=guid,View=guid,Instance="i",Owner=XDocument.Parse(configured).Root};
            Func<string,XElement> input=v=>v.StartsWith("#")?Literal(v.Substring(1)):new XElement("Parameter",A("SourceType","Control"),A("SourceID",v),A("SourceInstanceID","p"));
            var actions=LinesActions(save,list,new XElement("Form",A("ID","form")),input).ToList();
            var target=actions[0].Descendants("Parameter").Single();
            if((string)target.Attribute("TargetType")!="ViewParameter"||(string)target.Attribute("TargetInstanceID")!="i"||
               CommandAttr(actions[1],"EventID")!="41000000-0000-0000-0000-000000000011"||CommandAttr(actions[1],"Method")!=null)
                throw new Exception("Staged lines must pass the parent key, then call the View's Save rule.");
            var reads=LinesActions(load,list,new XElement("Form",A("ID","form")),input).ToList();
            if(CommandAttr(reads[1],"EventID")==CommandAttr(actions[1],"EventID"))throw new Exception("Load and Save share a rule.");
            // K2 publishes inherited copies of View rules on the Form. Keep the filtered one, drop any other load.
            Func<string,string> copy=attrs=>"<Event Type='User' IsInherited='True' "+attrs+"><Handlers><Handler><Actions><Action Type='Execute' InstanceID='i'>"+
                "<Properties><Property><Name>Method</Name><Value>GetList</Value></Property></Properties></Action></Actions></Handler></Handlers></Event>";
            var kept=copy("SourceType='Rule' SourceDisplayName='K2Skills.MasterDetail.Load.ClaimId'");
            var published=XElement.Parse("<Form><Events>"+kept+"</Events></Form>");
            MasterDetailRules.DropGeneratedLists(published,"i","GetList",false,"T.Home");
            MasterDetailRules.DropGeneratedLists(published,"i","GetList",true,"T.Home");
            if(published.Descendants("Action").Count()!=1)throw new Exception("Removed the filtered line load.");
            foreach(var other in new[]{"SourceType='View' SourceDisplayName='T.Lines'","SourceType='Rule' SourceDisplayName='Refresh'"})
            {
                var stale=XElement.Parse("<Form><Events>"+kept+copy(other)+"</Events></Form>");
                var caught=false;
                try{MasterDetailRules.DropGeneratedLists(stale,"i","GetList",true,"T.Home");}catch(CliException){caught=true;}
                MasterDetailRules.DropGeneratedLists(stale,"i","GetList",false,"T.Home");
                if(!caught||stale.Descendants("Action").Count()!=1)throw new Exception("Missed an unfiltered line load.");
            }
            var plan=actions.Concat(reads).ToList();
            VerifySequence(new XElement("Actions",plan.Select(a=>new XElement(a))),plan,false,"lines");
            var wrong=plan.Select(a=>new XElement(a)).ToList();
            wrong[1].Descendants("Property").Single(p=>(string)p.Element("Name")=="EventID").Element("Value").Value=CommandAttr(reads[1],"EventID");
            try{VerifySequence(new XElement("Actions",wrong),plan,false,"lines");}
            catch(CliException){return;}
            throw new Exception("Verification missed a wrong line rule.");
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
            var opened=new CommandRule{Source="Init"};
            opened.Steps.Add(new SmartBoxStep{View=panels[0].Name,Method="Load",Inputs=new Dictionary<string,string>{{panels[0].Properties[0],"?Key"}}});
            Action open=()=>CheckSmartBoxRule(form,panels,opened,panels,targets,new List<string>{"btnSave"},targets.Contains);
            open();
            opened.Source="btnSave";
            var late=false;
            try{open();}catch(CliException e){late=e.Message.Contains("?name");}
            if(!late)throw new CliException("Only Init reads the page address.");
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
