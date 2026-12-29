using System;
using System.Linq;
using System.Collections.Generic;
using System.Xml.Linq;
using SourceCode.Forms.Management;

namespace K2SmartFormsCli
{
    internal static partial class RuntimeState
    {
        // The browser supplies this value. Use it to pick a personal row, never to authorize.
        const string CurrentUser="$user";
        internal static void CheckCommands(FormDefinition f,IEnumerable<ViewDefinition> views,IEnumerable<FormDefinition> forms)
        {
            var flow=f.CommandFlow;
            if(flow==null)
            {
                if(views.Any(v=>v.FormDrivenList&&(f.Views.Contains(v.Name)||f.Tabs.Any(t=>t.Views.Contains(v.Name)))))
                    throw new CliException("A Form-driven list requires a command flow on "+f.Name);
                return;
            }
            var names=f.Views.Concat(f.Tabs.SelectMany(t=>t.Views)).Distinct().ToList();
            var panels=views.Where(v=>names.Contains(v.Name)&&v.CommandPanel!=null&&v.CommandPanel.Method==(flow.SmartBox?"Load":"Execute")).ToList();
            if(!panels.Any(v=>v.Name==flow.View))
                throw new CliException(f.Name+" commandFlow.view must be a hosted panel with method "+(flow.SmartBox?"Load":"Execute")+".");
            if(flow.Rules==null || flow.Rules.Any(r=>r==null) || flow.Rules.Count(x=>x.Source=="Init")!=1 ||
                flow.Rules.GroupBy(x=>x.Source).Any(g=>g.Count()!=1))
                throw new CliException(f.Name+" commandFlow.rules needs exactly one Init and one rule per unique source.");
            if(!flow.SmartBox&&panels.Select(v=>v.SmartObject).Distinct().Count()!=1||
               flow.Outputs==null || (!flow.SmartBox&&flow.Outputs.Count==0) ||
               flow.Outputs.Keys.Any(x=>x=="Caller"||x.StartsWith("Mask")||x.StartsWith("Access")))
                throw new CliException("Check command panels, data boundaries, outputs and unique triggers on "+f.Name);
            panels.AddRange(views.Where(v=>names.Contains(v.Name) && v.CommandPanel!=null && v.CommandPanel.Method=="Toolbar"));
            var buttons=panels.SelectMany(v=>PanelControls(v)).Where(c=>c.Kind=="Button").Select(c=>c.Name).ToList();
            var pickers=panels.SelectMany(v=>PanelControls(v)).Where(c=>c.Kind=="DropDown").Select(c=>c.Name).ToList();
            var missing=buttons.Where(n=>!flow.Rules.Any(r=>r.Source==n)).ToList();
            if(missing.Count>0)
                throw new CliException(f.Name+" commandFlow.rules missing button sources "+String.Join(", ",missing.Take(12))+".");
            var widgets=panels.SelectMany(PanelControls).ToArray();
            var controls=widgets.Select(c=>c.Name).Concat(panels.SelectMany(v=>v.HiddenVariables.Select(h=>h.Name))).ToList();
            var targets=new HashSet<string>(controls,StringComparer.Ordinal);
            if(targets.Count!=controls.Count)
                throw new CliException(f.Name+" repeats panel control or variable "+controls.GroupBy(n=>n).First(g=>g.Count()>1).Key+". Use unique names across panels.");
            if(flow.Task && !targets.Contains("dlbWorkflowWork"))
                throw new CliException(f.Name+" needs a dlbWorkflowWork variable on a task panel.");
            if(flow.Rules.Any(r=>r.Start))
            {
                if(!flow.Outputs.ContainsKey("LaunchTicket"))
                    throw new CliException(f.Name+" commandFlow.outputs must map LaunchTicket to a hosted panel control before Start.");
                // Only the Execute branch runs Open(KeyIn) after a successful Start.
                if(!flow.SmartBox && !flow.Outputs.ContainsKey("RecordKey"))
                    throw new CliException(f.Name+" commandFlow.outputs must map RecordKey to reload the command record after Start.");
            }
            var missingLoads=MissingInitialLoads(f,views,names);
            if(f.HiddenVariables!=null && f.HiddenVariables.Count!=0)
            {
                var referenced=new HashSet<string>(flow.Outputs.Values);
                foreach(var command in flow.Rules)
                {
                    if(command.Transfers!=null){
                        referenced.UnionWith(command.Transfers.Keys);
                        referenced.UnionWith(command.Transfers.Values);
                    }
                    if(command.Required!=null)referenced.UnionWith(command.Required);
                    if(command.Steps==null)continue;
                    foreach(var step in command.Steps.Where(s=>s!=null))
                    {
                        if(step.Inputs!=null)referenced.UnionWith(step.Inputs.Values);
                        if(step.Outputs!=null)referenced.UnionWith(step.Outputs.Values);
                        if(step.Transfers!=null){
                            referenced.UnionWith(step.Transfers.Keys);
                            referenced.UnionWith(step.Transfers.Values);
                        }
                    }
                }
                var misplaced=f.HiddenVariables.Where(h=>referenced.Contains(h.Name) && !targets.Contains(h.Name))
                    .Select(h=>h.Name).Take(12).ToList();
                if(misplaced.Count>0)
                    throw new CliException(f.Name+" commandFlow cannot bind Form-only variables. Move "+String.Join(", ",misplaced)+
                        " to hiddenVariables on a hosted panel View such as "+flow.View+". Keep the same names in rules."+
                        (missingLoads==null?"":" "+missingLoads));
            }
            if(missingLoads!=null)throw new CliException(missingLoads);
            if(flow.Rules.Any(r=>r.Transfers==null || r.Inputs==null || r.Refresh==null))
                throw new CliException(f.Name+" needs maps for transfers, inputs and refresh. Omit unused maps.");
            if(!flow.Outputs.Values.All(targets.Contains) ||
               widgets.Any(c=>(c.VisibleWhen!=null&&!targets.Contains(c.VisibleWhen))||(c.EnabledWhen!=null&&!targets.Contains(c.EnabledWhen))))
                throw new CliException(f.Name+" must bind outputs, visibleWhen and enabledWhen to existing controls or variables.");
            CheckDeferred(f,views,panels);
            var texts=panels.SelectMany(v=>v.HiddenVariables).Where(h=>h.DataType=="Text").Select(h=>h.Name).ToList();
            // A lookup starts empty, so its rule runs whenever it holds a choice. Writing to itself would start it again.
            var stored=panels.SelectMany(v=>PanelControls(v)).Where(c=>c.Lookup!=null).Select(c=>c.Name).ToList();
            foreach(var rule in flow.Rules.Where(r=>stored.Contains(r.Source)))
                if(rule.Current!=null || flow.Outputs.ContainsValue(rule.Source) && rule.Verb!=null || rule.Transfers!=null && rule.Transfers.ContainsKey(rule.Source) ||
                   rule.Steps!=null && rule.Steps.Any(s=>s!=null && (s.Outputs!=null && s.Outputs.ContainsValue(rule.Source) || s.Transfers!=null && s.Transfers.ContainsKey(rule.Source))))
                    throw new CliException(f.Name+" commandFlow.rules["+rule.Source+"] runs whenever a record is chosen or loaded. Omit current, and do not write to "+rule.Source+" in its own rule.");
            foreach(var rule in flow.Rules.Where(r=>!stored.Contains(r.Source) && (r.Current!=null || pickers.Contains(r.Source))))
                if(!pickers.Contains(rule.Source) || !texts.Contains(rule.Current??"") || flow.Outputs.ContainsValue(rule.Current))
                    throw new CliException(f.Name+" commandFlow.rules["+rule.Source+"] "+(pickers.Contains(rule.Source)?
                        "needs current, a Text hidden variable that no output fills directly. Without it the rule repeats each time a rule fills the DropDown.":"accepts current only for a DropDown."));
            foreach(var rule in flow.Rules)
            {
                var list=views.FirstOrDefault(v=>v.Name==rule.Source && names.Contains(v.Name) && v.Type=="list");
                Func<string,bool> valid=value=>!string.IsNullOrEmpty(value) && (targets.Contains(value) || value.StartsWith("#") || value==CurrentUser ||
                    (list!=null && value.StartsWith("@") && list.Properties.Contains(value.Substring(1))));
                if(rule.HideTabs==null || rule.RevealTabs==null || rule.HideTabs.Intersect(rule.RevealTabs).Any() ||
                    rule.HideTabs.Concat(rule.RevealTabs).Any(n=>!f.Tabs.Any(t=>t.Name==n)) || rule.HideTabs.Contains(rule.ShowTab))
                    throw new CliException("Check tab visibility on "+rule.Source);
                if(rule.Inputs==null || rule.Transfers==null || rule.Refresh==null ||
                   rule.Transfers.Keys.Any(k=>!targets.Contains(k)) ||
                   rule.Transfers.Values.Any(v=>!valid(v)) || rule.Query!=null && rule.Query.Values.Any(v=>!valid(v)) ||
                   rule.Inputs.Values.Any(v=>!valid(v) && !(v!=null && System.Text.RegularExpressions.Regex.IsMatch(v,@"\A\?[A-Za-z][A-Za-z0-9]{0,30}\z"))) ||
                   (rule.ShowTab!=null && !f.Tabs.Any(t=>t.Name==rule.ShowTab)))
                    throw new CliException("Unbound control, selection or tab on "+f.Name+"/"+rule.Source);
                foreach(var refresh in rule.Refresh)
                {
                    var view=views.FirstOrDefault(v=>v.Name==refresh.Key && names.Contains(v.Name));
                    var value=refresh.Value??"";
                    var parts=value.Split(new[]{'='},2);
                    var location=f.Name+"/"+rule.Source+" refresh["+refresh.Key+"]: ";
                    if(view==null)
                        throw new CliException(location+"Use the exact name of an embedded View.");
                    if(!String.IsNullOrEmpty(view.FormListParameter) &&
                        (!flow.SmartBox || parts.Length!=2 || parts[0]!=view.FormListParameter))
                        throw new CliException(location+"Bind the target's List parameter "+view.FormListParameter+" as "+view.FormListParameter+"=<control or #literal>.");
                    if(value.StartsWith("chart:",StringComparison.Ordinal))
                    {
                        if(!view.Charts.Any(c=>c.Name==value.Substring(6)))
                            throw new CliException(location+"Name a declared chart on the target View.");
                    }
                    else if(view.Type!="list")
                        throw new CliException(location+"Use a List View for parameter or row refresh. A capture View needs a supported Load step. Use chart:<name> for a chart View.");
                    else if(value.Length>0 && (parts.Length!=2 || !valid(parts[1])))
                        throw new CliException(location+"Cannot bind '"+value+"'. Use parameter=hostedControl, parameter=#literal, or parameter=@selectedColumn on a list selection.");
                }
                CheckSmartBoxRule(f,views,rule,panels,targets,buttons,valid);
                if(!string.IsNullOrEmpty(rule.Verb) && !System.Text.RegularExpressions.Regex.IsMatch(rule.Verb,@"\A[A-Za-z]{2,24}\z"))
                    throw new CliException("Use a fixed command verb on "+f.Name);
                // The page is replaced, so nothing else on it may be left to show or refresh.
                if(rule.Query==null || rule.Query.Count!=0 && rule.Navigate==null ||
                   rule.Query.Any(q=>!System.Text.RegularExpressions.Regex.IsMatch(q.Key,@"\A[A-Za-z][A-Za-z0-9]{0,30}\z") || string.IsNullOrWhiteSpace(q.Value)))
                    throw new CliException("Check the link values on "+f.Name+"/"+rule.Source);
                var rows=views.Any(v=>names.Contains(v.Name)&&v.Name==rule.Source&&v.Type=="list");
                if(rule.Navigate!=null && (!(buttons.Contains(rule.Source) || pickers.Contains(rule.Source) || rows) ||
                   rule.ShowTab!=null || rule.Refresh.Count!=0 ||
                   !rule.Navigate.StartsWith(f.Name.Split('.')[0]+".",StringComparison.Ordinal) ||
                   !forms.Any(g=>g.Name==rule.Navigate)))throw new CliException("Link only to a declared local Form.");
                if(rule.HideTabs==null || rule.RevealTabs==null || rule.HideTabs.Intersect(rule.RevealTabs).Any() ||
                    rule.HideTabs.Concat(rule.RevealTabs).Any(n=>!f.Tabs.Any(t=>t.Name==n)) || rule.HideTabs.Contains(rule.ShowTab))
                    throw new CliException("Check tab visibility on "+rule.Source);
                if(rule.Inputs==null || rule.Transfers==null||rule.Refresh==null ||
                   rule.Inputs.Keys.Any(k=>k=="Verb"||k=="Caller"||k.StartsWith("Access")||k.StartsWith("Mask")) ||
                   (!flow.SmartBox && rule.Source=="Init" && rule.Verb!=(flow.Task?"OpenWork":"New")) ||
                   (rule.Start && (flow.Task || !flow.SmartBox&&!new[]{"Submit","SendCase","AddWork","Resume"}.Contains(rule.Verb))) ||
                   (rule.Confirm && (!flow.Task||!new[]{"Approve","Reject","Return","Complete",null}.Contains(rule.Verb))) ||
                   ((rule.Start || flow.Task)&&string.IsNullOrWhiteSpace(flow.Process)) ||
                   (flow.Task && string.IsNullOrWhiteSpace(flow.Activity)) ||
                   !(buttons.Contains(rule.Source) || pickers.Contains(rule.Source) || rule.Source=="Init" ||
                      views.Any(v=>names.Contains(v.Name)&&v.Name==rule.Source&&v.Type=="list")))
                    throw new CliException("Unexpected command, workflow or trigger on "+f.Name+"/"+rule.Source);
                CheckPanelAction(rule,f.Name);
            }
        }

        static void CheckPanelAction(CommandRule rule,string form)
        {
            // Init attaches to the Form's existing initialization. A link-only panel may
            // have no extra initial actions. Every user trigger needs an actual action.
            if(rule.Source!="Init" && String.IsNullOrWhiteSpace(rule.Verb) && rule.Steps.Count==0 &&
               !rule.Confirm && !rule.Start && rule.Transfers.Count==0 && rule.Refresh.Count==0 &&
               rule.HideTabs.Count==0 && rule.RevealTabs.Count==0 && String.IsNullOrWhiteSpace(rule.ShowTab) &&
               rule.Navigate==null)
                throw new CliException("Empty panel rule on "+form+"/"+rule.Source+". Supply an action for every button or list selection.");
        }

        internal static void TestPanelActionValidation()
        {
            TestSmartBoxDiagnostics();
            TestStagedLines();
            CheckPanelAction(new CommandRule{Source="Init"},"T.Home");
            CheckPanelAction(new CommandRule{Source="btnNext",Navigate="T.Next"},"T.Home");
            CheckPanelAction(new CommandRule{Source="btnOpen",ShowTab="Entry"},"T.Home");
            CheckPanelAction(new CommandRule{Source="btnSend",Start=true},"T.Home");
            CheckPanelAction(new CommandRule{Source="btnReview",Confirm=true},"T.Home");
            foreach(var trigger in new[]{"btnNext","T.Items"})
            {
                try {CheckPanelAction(new CommandRule{Source=trigger},"T.Home");}
                catch(CliException e) {if(e.Message.Contains("T.Home/"+trigger))continue;throw;}
                throw new Exception("Validation accepted an empty panel rule for "+trigger);
            }
        }

        internal static void TestPanelSources()
        {
            var bar=new ViewDefinition{Name="T.Bar",Type="capture",SmartObject="T_Command",Responsive=true,CommandPanel=new CommandPanel{Method="Execute"}};
            bar.CommandPanel.Rows.Add(new PanelRow{Cells=new List<PanelControl>{
                new PanelControl{Name="ddlRole",Kind="DropDown",Label="View as",Choices=new List<string>{"One","Two"}},
                new PanelControl{Name="txtNote",Kind="TextBox",Label="Note"},new PanelControl{Name="btnHome",Kind="Button",Label="Home"}}});
            bar.HiddenVariables.Add(new HiddenVariableDefinition{Name="dlbRole",DataType="Text"});
            var form=new FormDefinition{Name="T.Home",Views=new List<string>{"T.Bar"},CommandFlow=new CommandFlow{View="T.Bar"}};
            form.CommandFlow.Outputs["RoleName"]="ddlRole";
            var change=new CommandRule{Source="ddlRole",Verb="SwitchRole",Navigate="T.Home",Current="dlbRole"};
            change.Inputs["TextIn"]="ddlRole";
            form.CommandFlow.Rules.Add(new CommandRule{Source="Init",Verb="New"});
            form.CommandFlow.Rules.Add(change);
            form.CommandFlow.Rules.Add(new CommandRule{Source="btnHome",Navigate="T.Home"});
            Action check=()=>CheckCommands(form,new[]{bar},new[]{form});
            check();
            foreach(var bad in new Action[]{()=>change.Source="txtNote",()=>change.Current=null,()=>change.Current="txtNote",()=>form.CommandFlow.Rules[2].Current="dlbRole",()=>change.Navigate="X.Home",()=>change.Refresh["T.Bar"]=""})
            {
                bad();
                var refused=false;
                try{check();}catch(CliException){refused=true;}
                if(!refused)throw new Exception("Validation accepted a bad DropDown rule.");
                change.Source="ddlRole";change.Current="dlbRole";form.CommandFlow.Rules[2].Current=null;change.Navigate="T.Home";change.Refresh.Clear();
            }
            // A link carries values only with somewhere to go, and a page can read them when it opens.
            var go=form.CommandFlow.Rules[2];
            go.Query["Record"]="#1";form.CommandFlow.Rules[0].Inputs["KeyIn"]="?Record";check();
            foreach(var bad in new Action[]{()=>go.Query["bad name"]="#1",()=>go.Query["Record"]="txtMissing",()=>go.Navigate=null,()=>form.CommandFlow.Rules[0].Inputs["KeyIn"]="?bad name"})
            {
                bad();
                var refused=false;
                try{check();}catch(CliException){refused=true;}
                if(!refused)throw new Exception("Validation accepted a bad link value.");
                go.Query.Clear();go.Query["Record"]="#1";go.Navigate="T.Home";form.CommandFlow.Rules[0].Inputs["KeyIn"]="?Record";
            }
            var picker=new PanelReference{Id=Id(),Instance=Id(),Name="ddlRole"};
            var known=new PanelReference{Id=Id(),Instance=Id(),Name="dlbRole"};
            var handler=new XElement("Handler",new XElement("Actions"));
            ChangedOnly(handler.Element("Actions"),picker,known,false,"ddlRole");
            ChangedOnly(handler.Element("Actions"),picker,known,true,"ddlRole");
            handler.Element("Conditions").Remove();
            var missed=false;
            try{ChangedOnly(handler.Element("Actions"),picker,known,true,"ddlRole");}catch(CliException){missed=true;}
            if(!missed)throw new Exception("Verification missed an unguarded DropDown rule.");
            ChangedOnly(handler.Element("Actions"),picker,null,false,"ddlRole");
            ChangedOnly(handler.Element("Actions"),picker,null,true,"ddlRole");
            if(handler.Descendants("IsNotBlank").Count()!=1 || handler.Descendants("NotEquals").Any())throw new Exception("A lookup rule runs whenever it holds a choice.");
            // A drop-down of stored records needs no current value, but must not fill itself.
            var stored=bar.CommandPanel.Rows[0].Cells[0];
            stored.Choices=null;stored.Lookup="Roles";form.CommandFlow.Outputs.Clear();form.CommandFlow.Outputs["NoteText"]="txtNote";change.Current=null;
            check();
            foreach(var bad in new Action[]{()=>change.Current="dlbRole",()=>change.Transfers["ddlRole"]="#1"})
            {
                bad();
                var refused=false;
                try{check();}catch(CliException){refused=true;}
                if(!refused)throw new Exception("Validation accepted a lookup rule that repeats itself.");
                change.Current=null;change.Transfers.Clear();
            }
        }

        // Advanced SmartObjects can map an underlying string parameter to a File property.
        // Designer resolves this against the receiving View. A method parameter with the
        // same name can appear to work at Runtime but leaves the authored rule in error.
        internal static void BindCommandInput(XElement arg,string name,XElement owner,string instance,bool upload)
        {
            var fields=owner.Elements("Sources").Elements("Source")
                .Where(x=>(string)x.Attribute("ContextType")=="Primary")
                .Elements("Fields").Elements("Field")
                .Where(x=>(string)x.Attribute("Type")=="ObjectProperty" &&
                    (string)x.Attribute("DataType")=="File" && (string)x.Element("FieldName")==name).ToList();
            if(fields.Count>1 || upload!=(fields.Count==1))
                throw new CliException("Check File control and File property for command input "+name+".");
            arg.Add(A("TargetID",name),A("TargetName",name),A("TargetType",upload?"ObjectProperty":"MethodParameter"));
            if(upload)arg.Add(A("TargetInstanceID",instance));
        }

        sealed class PanelReference
        {
            public string Id, Instance, View, Name;
            public XElement Owner;
        }
        static XElement CommandAction(string type,string instance,params object[] values)
        {
            return Rule("Action",A("Type",type),A("ExecutionType","Synchronous"),
                instance==null?null:A("InstanceID",instance),values);
        }
        static XElement CommandProperty(PanelReference to,PanelReference from,string setting)
        {
            var p=new XElement("Parameter",A("SourceType","Control"),A("SourceID",from.Id),A("SourceInstanceID",from.Instance),
                A("TargetInstanceID",to.Instance),A("TargetPathType","Control"),A("TargetPath",to.Id),
                A("TargetType","ControlProperty"),A("TargetID",setting),A("TargetName",setting));
            return CommandAction("Transfer",to.Instance,
                new XElement("Properties",P("Location","View"),P("DesignTemplate","SetControlProperties"),P("ControlID",to.Id),P("ViewID",to.View)),
                new XElement("Parameters",p));
        }
        static IEnumerable<XElement> ChangedPanelFlags(IEnumerable<PanelControl> controls,
            IDictionary<string,PanelReference> fields,IEnumerable<string> changes)
        {
            var changed=new HashSet<string>(changes,StringComparer.OrdinalIgnoreCase);
            foreach(var widget in controls)
            {
                if(widget.EnabledWhen!=null && changed.Contains(widget.EnabledWhen))
                    yield return CommandProperty(fields[widget.Name],fields[widget.EnabledWhen],"IsEnabled");
                if(widget.VisibleWhen!=null && changed.Contains(widget.VisibleWhen))
                {
                    var source=fields[widget.VisibleWhen];
                    yield return CommandProperty(fields[widget.Name],source,"IsVisible");
                    if(fields.ContainsKey(widget.Name+" caption"))
                        yield return CommandProperty(fields[widget.Name+" caption"],source,"IsVisible");
                }
            }
        }

        internal static void TestChangedPanelFlags()
        {
            var widgets=new []{new PanelControl{Name="btnGo",EnabledWhen="canGo"},
                new PanelControl{Name="txtNote",VisibleWhen="canEdit",EnabledWhen="canGo"}};
            var fields=new[]{"btnGo","canGo","canEdit","txtNote","txtNote caption"}.ToDictionary(
                n=>n,n=>new PanelReference{Name=n,Id=Id(),Instance=Id(),View=Id()});
            var enabled=ChangedPanelFlags(widgets,fields,new[]{"canGo"}).Select(x=>x.Descendants("Parameter").Single()).ToList();
            var shown=ChangedPanelFlags(widgets,fields,new[]{"canEdit"}).Select(x=>x.Descendants("Parameter").Single()).ToList();
            if(enabled.Count!=2 || shown.Count!=2 || enabled.Any(p=>(string)p.Attribute("SourceID")!=fields["canGo"].Id ||
               (string)p.Attribute("TargetID")!="IsEnabled") || shown.Any(p=>(string)p.Attribute("TargetID")!="IsVisible") ||
               !shown.Any(p=>(string)p.Attribute("TargetPath")==fields["txtNote caption"].Id) ||
               ChangedPanelFlags(widgets,fields,new[]{"other"}).Any())
                throw new Exception("Changed flags must update only the affected enabled, visible and caption properties.");
        }

        static XElement CommandWorkflow(CommandFlow flow,string method,PanelReference field,PanelReference title=null,string decision=null)
        {
            bool start=method=="StartProcess",load=method=="LoadProcess";
            var props=new XElement("Properties",P("Method",method),P("Location","State"),
                P(start?"ProcessName":"ActivityFullName",start?flow.Process:flow.Process+"\\"+flow.Activity));
            var args=new XElement("Parameters");
            var action=CommandAction("ExecuteWorkflow",null,props,args);
            if(start)
            {
                args.Add(new XElement("Parameter",A("SourceType","Control"),A("SourceID",field.Id),A("SourceInstanceID",field.Instance),
                    A("TargetID","LaunchRef"),A("TargetType","WorkflowProcessDataField")));
                var folio=title==null?Literal(flow.Process.Split('\\').Last()):new XElement("Parameter",A("SourceType","Control"),
                    A("SourceID",title.Id),A("SourceInstanceID",title.Instance));
                folio.Add(A("TargetID","Folio"),A("TargetType","WorkflowProcessProperty"));args.Add(folio);
            }
            else
            {
                args.Add(new XElement("Parameter",A("SourceType","FormParameter"),A("SourceID","SN"),
                    A("TargetID","SerialNumber"),A("TargetType","WorkflowProcessProperty")));
                if(load)
                {
                    props.Add(P("WorkflowAllocate","True"),P("WorkflowStripLocation","none"),P("WFMessage","Work item submitted."));
                    action.Add(new XElement("Results",new XElement("Result",A("SourceType","WorkflowProcessDataField"),
                        A("SourceID",flow.SmartBox?"LaunchRef":"WorkId"),A("TargetInstanceID",field.Instance),A("TargetID",field.Id),A("TargetType","Control"))));
                }
                else
                {
                    var op=Literal(decision??"Confirm");
                    op.Add(A("TargetID","ActionName"),A("TargetType","WorkflowProcessProperty"));args.Add(op);
                }
            }
            return action;
        }
        static XElement OpenForm(string runtime,string form,IEnumerable<XElement> values=null)
        {
            var path=new Uri(runtime.TrimEnd('/')+"/Form/"+Uri.EscapeDataString(form)+"/").AbsoluteUri;
            if(new Uri(path).Scheme!=Uri.UriSchemeHttps || !string.IsNullOrEmpty(new Uri(path).UserInfo))throw new CliException("Expected the trusted HTTPS Runtime.");
            var url=new XElement("Parameter",A("SourceID","Sources"),A("SourceType","Value"),A("TargetID","BaseURL"),
                A("TargetName","BaseURL"),A("TargetType","Value"),new XElement("SourceValue",new XAttribute(XNamespace.Xml+"space","preserve"),
                new XElement("Source",A("SourceType","Value"),path)));
            return CommandAction("Navigate",null,new XElement("Properties",P("Url","baseURL"),P("Target","_self"),P("Location","State")),
                new XElement("Parameters",url,values));
        }
        static string CommandAttr(XElement el,string key)
        {
            return el.Elements("Properties").Elements("Property").Where(p=>(string)p.Element("Name")==key).Select(p=>(string)p.Element("Value")).FirstOrDefault();
        }
        static void VerifySequence(XElement actions,List<XElement> expected,bool init,string label)
        {
            var live=actions.Elements("Action").ToList();
            var index=-1;
            foreach(var item in expected)
            {
                var match=live.Skip(index+1).FirstOrDefault(act=>
                    (string)act.Attribute("Type")== (string)item.Attribute("Type") &&
                    (string)act.Attribute("InstanceID")== (string)item.Attribute("InstanceID") &&
                    (string)act.Attribute("ExecutionType")=="Synchronous" &&
                    new[]{"Method","EventID","ViewID","ControlID","ActivityFullName","ProcessName","PanelID","Target","Url","WorkflowStripLocation","WorkflowAllocate"}.All(k=>CommandAttr(act,k)==CommandAttr(item,k)));
                if(match==null)throw new CliException("Missing ordered action on "+label+" / "+item.Attribute("Type")+" "+CommandAttr(item,"Method"));
                index=live.IndexOf(match);
                foreach(var part in new[]{"Parameter","Result"})
                {
                    var sources=item.Descendants(part).ToArray();
                    var targets=match.Descendants(part).ToArray();
                    if(sources.Length!=targets.Length || sources.Any(p=>!targets.Any(t=>p.Attributes().All(a=>(string)t.Attribute(a.Name)==a.Value) &&
                        ((string)t.Element("SourceValue")??"")== ((string)p.Element("SourceValue")??""))))
                        throw new CliException("Unexpected "+part+" mapping on "+label+" / "+CommandAttr(item,"Method"));
                }
            }
            if(!init && live.Count!=expected.Count)throw new CliException("Unexpected additional action on "+label);
        }
        static void ChangedOnly(XElement actions,PanelReference picker,PanelReference known,bool verify,string label)
        {
            Func<PanelReference,XElement> item=c=>new XElement("Item",A("SourceType","Control"),A("SourceID",c.Id),A("SourceInstanceID",c.Instance),
                A("SourceName",c.Name),A("SourceDisplayName",c.Name),A("DataType","Text"));
            var test=known==null?new XElement("IsNotBlank",item(picker)):new XElement("And",new XElement("IsNotBlank",item(known)),new XElement("NotEquals",item(picker),item(known)));
            if(!verify)
            {
                actions.AddBeforeSelf(new XElement("Conditions",Rule("Condition",new XElement("Properties",P("Location","Form"),
                    P("Name","AdvancedCondition")),new XElement("Expressions",test))));
                return;
            }
            Func<XElement,IEnumerable<string>> shape=x=>x.Descendants("Item").Select(i=>i.Parent.Name.LocalName+" "+(string)i.Attribute("SourceID")+" "+(string)i.Attribute("SourceInstanceID"));
            var live=actions.Parent.Element("Conditions");
            if(live==null || !shape(live).SequenceEqual(shape(test)))throw new CliException("Missing check for a real change on "+label+".");
        }
        internal static string Commands(string xml,FormDefinition spec,IEnumerable<ViewDefinition> all,FormsManager manager,string runtime,bool verify)
        {
            var flow=spec.CommandFlow;
            if(flow==null)return xml;
            var doc=XDocument.Parse(xml);
            var form=doc.Descendants("Form").Single();
            var state=FormPreFillRules.BaseState(form);
            var events=state.Element("Events");
            var items=form.Descendants("Item").Where(i=>i.Attribute("ViewID")!=null).ToArray();
            var references=new Dictionary<string,PanelReference>();
            var fields=new Dictionary<string,PanelReference>();
            var flags=new List<XElement>();
            var panels=new List<PanelControl>();
            foreach(var view in all.Where(v=>spec.Views.Contains(v.Name)||spec.Tabs.Any(t=>t.Views.Contains(v.Name))))
            {
                var info=manager.GetView(view.Name);
                var owner=XDocument.Parse(manager.GetViewDefinition(info.Guid)).Descendants("View").Single();
                var id=info.Guid.ToString();
                var instance=(string)items.Single(i=>string.Equals((string)i.Attribute("ViewID"),id,StringComparison.OrdinalIgnoreCase)).Attribute("ID");
                references.Add(view.Name,new PanelReference{Id=id,View=id,Name=view.Name,Instance=instance,Owner=owner});
                if(view.CommandPanel==null || view.CommandPanel.Method=="List")continue;
                var controls=PanelControls(view).ToArray();
                panels.AddRange(controls);
                var names=controls.Select(c=>c.Name).Concat(controls.Where(c=>c.Kind!="Button"&&c.Kind!="Label")
                    .Select(c=>c.Name+" caption")).Concat(view.HiddenVariables.Select(h=>h.Name));
                foreach(var n in names)
                {
                    var control=owner.Element("Controls").Elements("Control").SingleOrDefault(c=>(string)c.Element("Name")==n);
                    if(control==null || fields.ContainsKey(n))throw new CliException("Missing or ambiguous panel control "+n);
                    fields.Add(n,new PanelReference{Id=(string)control.Attribute("ID"),View=id,Name=n,Instance=instance,Owner=owner});
                }
            }
            Func<string,PanelReference> field=n=>{
                PanelReference target;
                if(!fields.TryGetValue(n,out target))throw new CliException("Unbound panel control on "+spec.Name+": "+n);
                return target;
            };
            foreach(var p in panels)
            {
                if(p.EnabledWhen!=null)flags.Add(CommandProperty(field(p.Name),field(p.EnabledWhen),"IsEnabled"));
                if(p.VisibleWhen!=null)
                {
                    flags.Add(CommandProperty(field(p.Name),field(p.VisibleWhen),"IsVisible"));
                    if(fields.ContainsKey(p.Name+" caption"))flags.Add(CommandProperty(field(p.Name+" caption"),field(p.VisibleWhen),"IsVisible"));
                }
            }
            if(flow.Task)
            {
                if(!verify){Parameter(form,"SN","Text",null);Parameter(form,"WorkId","Text",null);}
                else if(!new[]{"SN","WorkId"}.All(n=>form.Elements("Parameters").Elements("Parameter").Any(p=>(string)p.Element("Name")==n)))
                    throw new CliException("Missing task parameters.");
            }
            foreach(var lines in StagedLines(spec))
                MasterDetailRules.DropGeneratedLists(form,references[lines.View].Instance,lines.ListMethod,verify,spec.Name+" / "+lines.View);
            FocusReads(form,events,spec,references,field,verify);
            foreach(var entry in flow.Rules)
            {
                var init=entry.Source=="Init";
                var list=references.ContainsKey(entry.Source);
                var source=init?null:list?references[entry.Source]:field(entry.Source);
                XElement actions;
                if(init)
                {
                    actions=Init(form);
                }
                else
                {
                    var type=list?"View":"Control";
                    var trigger=list?"ListClick":panels.Any(c=>c.Name==entry.Source && c.Kind=="DropDown")?"OnChange":"OnClick";
                    var ev=events.Elements("Event").SingleOrDefault(e=>(string)e.Attribute("Type")=="User" &&
                        (string)e.Attribute("SourceType")==type && (string)e.Attribute("InstanceID")==source.Instance &&
                        (string)e.Attribute("SourceID")==source.Id && (string)e.Element("Name")==trigger);
                    if(ev==null && !verify)
                    {
                        ev=Rule("Event",A("Type","User"),A("SourceID",source.Id),A("SourceType",type),A("InstanceID",source.Instance),
                            A("SourceName",source.Name),A("SourceDisplayName",source.Name),new XElement("Name",trigger),
                            new XElement("Properties",P("ViewID",source.View),P("Location",spec.Name),
                              P("RuleFriendlyName","When "+source.Name+(trigger=="OnChange"?" is changed":" is selected"))),
                            new XElement("Handlers",Rule("Handler",new XElement("Properties",
                                P("HandlerName","IfLogicalHandler"),P("Location","form")),new XElement("Actions"))));
                        events.Add(ev);
                    }
                    if(ev==null)throw new CliException("Missing command event on "+entry.Source);
                    var handlers=ev.Element("Handlers").Elements("Handler").ToList();
                    if(handlers.Count!=(verify&&(entry.Start||entry.Required.Count>0)?2:1))throw new CliException("Unexpected command handlers on "+entry.Source);
                    actions=handlers[0].Element("Actions");
                    if(!verify && actions.HasElements)throw new CliException("Command would replace a live event on "+entry.Source);
                }
                if(entry.Current!=null || panels.Any(c=>c.Name==entry.Source && c.Lookup!=null))
                    ChangedOnly(actions,source,entry.Current==null?null:field(entry.Current),verify,entry.Source);
                var plan=new List<XElement>();
                var addressed=new HashSet<string>(StringComparer.Ordinal);
                Func<string,XElement> input=value=>{
                    if(value.StartsWith("#"))return Literal(value.Substring(1));
                    if(value.StartsWith("?"))
                    {
                        var key=value.Substring(1);
                        // Several Init steps can read the same link value. K2 needs it declared once.
                        if(!verify){if(addressed.Add(key))Parameter(form,key,"Text",null);}
                        else if(!form.Elements("Parameters").Elements("Parameter").Any(p=>(string)p.Element("Name")==key))
                            throw new CliException("Missing page parameter "+key);
                        return new XElement("Parameter",A("SourceType","FormParameter"),A("SourceID",key),A("SourceName",key),A("SourceDisplayName",key));
                    }
                    if(value==CurrentUser)return new XElement("Parameter",A("SourceType","SystemVariable"),A("SourceID","CurrentUserFQN"),A("SourceName","CurrentUserFQN"),A("SourceDisplayName","FQN"));
                    if(value.StartsWith("@"))
                    {
                        if(!list)throw new CliException("Field selection requires a List event.");
                        var n=value.Substring(1);
                        // K2 can give a SmartBox field a caption such as "Claim Id". Bind by system name.
                        var f=source.Owner.Descendants("Field").SingleOrDefault(c=>
                            (string)(c.Element("FieldName")??c.Element("Name"))==n);
                        if(f==null)throw new CliException("Missing selection "+n+" in "+source.Name);
                        return new XElement("Parameter",A("SourceInstanceID",source.Instance),A("SourceID",(string)f.Attribute("ID")),A("SourceName",(string)f.Element("Name")??n),A("SourceType","ViewField"));
                    }
                    var item=field(value);
                    return new XElement("Parameter",A("SourceType","Control"),A("SourceID",item.Id),A("SourceInstanceID",item.Instance));
                };
                Func<PanelReference,string,XElement> execute=(item,method)=>CommandAction("Execute",item.Instance,
                    new XElement("Properties",P("Location","View"),P("ViewID",item.View),P("Method",method)));
                Action<XElement,string> parameter=(args,k)=>{
                    args.Add(A("TargetID",k),A("TargetName",k),A("TargetType","MethodParameter"));
                };
                Func<Dictionary<string,string>,XElement> transfer=sets=>{
                    var transfers=new XElement("Parameters");
                    foreach(var set in sets)
                    {
                        var target=field(set.Key);
                        var p=input(set.Value);
                        p.Add(A("TargetType","Control"),A("TargetID",target.Id),A("TargetInstanceID",target.Instance));
                        transfers.Add(p);
                    }
                    return CommandAction("Transfer",null,new XElement("Properties",P("Location","State")),transfers);
                };
                if(init && flow.Task)plan.Add(CommandWorkflow(flow,"LoadProcess",field("dlbWorkflowWork")));
                if(flow.SmartBox)
                    foreach(var step in entry.Steps)
                    {
                        if(step.Lines)plan.AddRange(LinesActions(step,references[step.View],form,input));
                        else plan.Add(SmartBoxAction(step,references[step.View],field,input));
                        if(step.Transfers.Count==0)continue;
                        plan.Add(transfer(step.Transfers));
                        plan.AddRange(ChangedPanelFlags(panels,fields,step.Transfers.Keys));
                    }
                if(!string.IsNullOrEmpty(entry.Verb))
                {
                    var editor=references[flow.View];
                    var command=execute(editor,"Execute");
                    var verb=Literal(entry.Verb);parameter(verb,"Verb");
                    var args=new XElement("Parameters",verb);
                    foreach(var pair in entry.Inputs)
                    {
                        var arg=input(pair.Value);
                        var upload=panels.Any(c=>c.Name==pair.Value && c.Kind=="FilePostBack" && !c.ReadOnly);
                        BindCommandInput(arg,pair.Key,editor.Owner,editor.Instance,upload);
                        args.Add(arg);
                    }
                    var results=new XElement("Results");
                    foreach(var pair in flow.Outputs)
                    {
                        var target=field(pair.Value);
                        // Fill the known value first, so the change event that follows finds nothing to do.
                        foreach(var known in flow.Rules.Where(r=>r.Current!=null && r.Source==pair.Value).Select(r=>field(r.Current)))
                            results.Add(new XElement("Result",A("SourceType","ObjectProperty"),A("SourceID",pair.Key),A("SourceName",pair.Key),
                                A("TargetInstanceID",known.Instance),A("TargetType","Control"),A("TargetID",known.Id)));
                        results.Add(new XElement("Result",A("SourceType","ObjectProperty"),A("SourceID",pair.Key),A("SourceName",pair.Key),
                            A("TargetInstanceID",target.Instance),A("TargetType","Control"),A("TargetID",target.Id)));
                    }
                    command.Add(args,results);plan.Add(command);
                    if(new[]{"New","Open","OpenWork","Save","Submit","SendCase","Resume","Cancel","Reopen","AddWork","Return","Approve","Reject","Complete","Fetch"}.Contains(entry.Verb))
                        foreach(var flag in flags)
                        {
                            var change=new XElement(flag);
                            change.SetAttributeValue("ID",Id());change.SetAttributeValue("DefinitionID",Id());plan.Add(change);
                        }
                }
                if(entry.Start)
                {
                    var ticket=field(flow.Outputs["LaunchTicket"]);
                    plan.Add(CommandWorkflow(flow,"StartProcess",ticket,flow.Outputs.ContainsKey("FolioText")?field(flow.Outputs["FolioText"]):null));
                    if(!flow.SmartBox)
                    {
                    // Re-read only the active record after Start returns. On an uncertain result the
                    // Reload command can offer Resume if no resolver claimed the launch.
                    var open=execute(references[flow.View],"Execute");
                    var read=Literal("Open");parameter(read,"Verb");
                    var selector=input(flow.Outputs["RecordKey"]);parameter(selector,"KeyIn");
                    open.Add(new XElement("Parameters",read,selector),new XElement(plan[0].Element("Results")));
                    plan.Add(open);
                    foreach(var flag in flags)
                    {
                        var change=new XElement(flag);
                        change.SetAttributeValue("ID",Id());change.SetAttributeValue("DefinitionID",Id());plan.Add(change);
                    }
                    }
                }
                if(entry.Confirm)
                {
                    plan.Add(CommandWorkflow(flow,"ActionProcess",null,null,entry.Decision));
                    if(fields.ContainsKey("btnConfirm") && flow.Outputs.ContainsKey("CanReview"))
                        plan.Add(CommandProperty(field("btnConfirm"),field(flow.Outputs["CanReview"]),"IsVisible"));
                }
                if(entry.Transfers.Count!=0)plan.Add(transfer(entry.Transfers));
                // SmartBox outputs and literal transfers can each change the same flag.
                // Apply the final value once, before lists refresh or navigation changes tab.
                var changed=entry.Transfers.Keys.AsEnumerable();
                if(flow.SmartBox)changed=changed.Concat(entry.Steps.SelectMany(step=>step.Outputs.Values));
                plan.AddRange(ChangedPanelFlags(panels,fields,changed));
                foreach(var item in entry.Refresh)
                {
                    var r=references[item.Key];
                    string flagName;
                    if(flow.DeferredLists.TryGetValue(r.Name,out flagName) && !InSameTab(spec,r,source,references))
                    {
                        plan.Add(LoadMarker(field(flagName),false));
                        continue;
                    }
                    var listMethod=flow.SmartBox?all.Single(v=>v.Name==r.Name).DefaultListMethod:"List";
                    var action=execute(r,listMethod);
                    if(item.Value!=null && item.Value.StartsWith("chart:"))
                    {
                        var name=item.Value.Substring(6);
                        var fill=r.Owner.Descendants("Event").Single(e=>(string)e.Element("Name")=="Initializing" &&
                            (string)e.Attribute("SourceName")==name).Descendants("Action").Single(a=>CommandAttr(a,"Method")=="List");
                        action.Element("Properties").ReplaceWith(new XElement(fill.Element("Properties")));
                        var result=new XElement(fill.Element("Results"));
                        foreach(var output in result.Elements("Result"))output.SetAttributeValue("TargetInstanceID",r.Instance);
                        action.Add(result);
                    }
                    else if(!string.IsNullOrEmpty(item.Value))
                    {
                        var parts=item.Value.Split(new[]{'='},2);
                        if(parts.Length!=2 || parts[0].StartsWith("Access") || parts[0]=="Caller"||parts[0].StartsWith("Mask"))
                            throw new CliException("Invalid list parameter for "+r.Name);
                        var p=input(parts[1]);
                        if(flow.SmartBox&&listMethod=="GetList")SmartBoxArgument(p,parts[0],r.Instance);
                        else parameter(p,parts[0]);
                        action.Add(new XElement("Parameters",p));
                    }
                    plan.Add(action);
                }
                foreach(var name in entry.HideTabs.Concat(entry.RevealTabs)){
                    var tab=form.Element("Panels").Elements("Panel").Single(p=>(string)p.Element("Name")==name);
                    var action=FormLayoutDefinition.BuildTabFocusAction(XNamespace.None,(string)tab.Attribute("ID"),name);
                    action.SetAttributeValue("Type","Transfer");
                    action.Add(new XElement("Parameters",new XElement("Parameter",A("SourceType","Value"),A("TargetID","display"),
                        A("TargetName",name),A("TargetDisplayName",name),A("TargetType","PanelProperty"),
                        new XElement("SourceValue",new XAttribute(XNamespace.Xml+"space","preserve"),entry.HideTabs.Contains(name)?"Hide":"Show"))));
                    plan.Add(action);
                }
                if(!string.IsNullOrWhiteSpace(entry.ShowTab))
                {
                    var panel=form.Element("Panels").Elements("Panel").Single(p=>(string)p.Element("Name")==entry.ShowTab);
                    plan.Add(FormLayoutDefinition.BuildTabFocusAction(XNamespace.None,(string)panel.Attribute("ID"),entry.ShowTab));
                }
                if(entry.Navigate!=null){
                    var values=entry.Query.Select(q=>{var p=input(q.Value);p.Add(A("TargetID",q.Key),A("TargetName",q.Key),A("TargetType","Value"));return p;}).ToList();
                    plan.Add(OpenForm(runtime,entry.Navigate,values));
                }
                if(plan.Count==0)
                {
                    if(init && flow.SmartBox && !flow.Task)continue;
                    throw new CliException("Empty panel rule on "+spec.Name+"/"+entry.Source);
                }
                if(entry.Required.Count!=0)
                    SmartBoxGuard(entry,field,actions,verify);
                if(entry.Start && !flow.SmartBox)
                {
                    int at=plan.FindIndex(a=>CommandAttr(a,"Method")=="StartProcess");
                    var guarded=plan.Skip(at).ToList();
                    plan.RemoveRange(at,plan.Count-at);
                    var trigger=field(flow.Outputs["LaunchTicket"]);
                    var handlers=actions.Parent.Parent;
                    if(!verify)
                    {
                        var condition=Rule("Condition",new XElement("Properties",P("Location","Form"),P("Name","AdvancedCondition")),
                            new XElement("Expressions",new XElement("IsNotBlank",new XElement("Item",A("SourceType","Control"),
                            A("SourceID",trigger.Id),A("SourceInstanceID",trigger.Instance),A("SourceName",trigger.Name),
                            A("SourceDisplayName",trigger.Name),A("DataType","Text")))));
                        handlers.Add(Rule("Handler",new XElement("Properties",P("HandlerName","IfLogicalHandler"),P("Location","form")),
                            new XElement("Conditions",condition),new XElement("Actions",guarded)));
                    }
                    else
                    {
                        var handler=handlers.Elements("Handler").Last();
                        var guardItems=handler.Descendants("IsNotBlank").Elements("Item").ToList();
                        if(guardItems.Count!=1 || (string)guardItems[0].Attribute("SourceID")!=trigger.Id ||
                           (string)guardItems[0].Attribute("SourceInstanceID")!=trigger.Instance)
                            throw new CliException("Missing launch ticket guard on "+entry.Source);
                        VerifySequence(handler.Element("Actions"),guarded,false,spec.Name+" / start");
                    }
                }
                if(!verify)actions.Add(plan);
                else VerifySequence(actions,plan,init,spec.Name+" / "+entry.Source);
            }
            return doc.ToString(SaveOptions.DisableFormatting);
        }
    }
}
