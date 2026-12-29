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
        [ManifestField(Required=true,Options="Load|List|Execute|Toolbar",Help="For SmartBox use Load on a responsive capture View with methods=[] and no charts.")] public string Method { get; set; }
        [ManifestField(Required=true,Min=1)] public List<PanelRow> Rows { get; set; }
        public CommandPanel(){Rows=new List<PanelRow>();}
    }
    public sealed class PanelRow
    {
        [ManifestField(Required=true,Min=1,Max=3)] public List<PanelControl> Cells { get; set; }
        public PanelRow(){Cells=new List<PanelControl>();}
    }
    public sealed class PanelControl
    {
        internal const string Kinds="TextBox|TextArea|Button|Label|DataLabel|FilePostBack|DropDown";
        internal const string Styles="mainaction|destructiveaction|quietaction|normal";
        [ManifestField(Required=true,Min=2,Max=56)] public string Name { get; set; }
        [ManifestField(Required=true,Options=Kinds)] public string Kind { get; set; }
        [ManifestField(Required=true,Min=1)] public string Label { get; set; }
        [ManifestField(Max=50)] public string Hint { get; set; }
        [ManifestField(Max=255)] public string AccessibleName { get; set; }
        [ManifestField(Help="Comma-separated lowercase extensions. Pair with maxFileKiB on editable FilePostBack controls.")] public string AllowedTypes { get; set; }
        [ManifestField(Min=0,Max=1048576,Help="Use a positive limit with allowedTypes.")] public int MaxFileKiB { get; set; }
        [ManifestField(Options=Styles)] public string Style { get; set; }
        [ManifestField(Help="Name of a Boolean hidden variable, e.g. dlbReady. Set it to #true or #false in transfers.")] public string VisibleWhen { get; set; }
        [ManifestField(Help="Name of a Boolean hidden variable, e.g. dlbReady. Set it to #true or #false in transfers.")] public string EnabledWhen { get; set; }
        public bool ReadOnly { get; set; }
        [ManifestField(Min=0,Max=4000)] public int MaxLength { get; set; }
        [ManifestField(Min=2,Max=40,Help="DropDown only. A fixed set of distinct visible values up to 90 characters. Use lookup for stored records.")] public List<string> Choices { get; set; }
        [ManifestField(Help="DropDown only. Name of an entry in application.lookups. The person sees its displayProperty and the control holds its valueProperty. Starts empty. Use instead of choices.")] public string Lookup { get; set; }
        public PanelVisibility HideWhen { get; set; }
        internal bool StartsVisible,StartsEnabled;
    }
    public sealed class SmartBoxStep
    {
        internal const string Methods="Load|Create|Save|Delete|SaveLines|LoadLines";
        internal bool Lines { get { return Method=="SaveLines" || Method=="LoadLines"; } }
        [ManifestField(Required=true,Help="Hosted capture View with commandPanel.method=Load, including secondary write targets. SaveLines and LoadLines use an editable capture-list.")] public string View { get; set; }
        [ManifestField(Required=true,Options=Methods,Help="SaveLines writes every added, changed and removed row. LoadLines replaces the rows. Both take one input, the parent key property.")] public string Method { get; set; }
        [ManifestField(Required=true,Min=1,Help="Property to control, #literal, @selectedColumn or $user for the signed-in user. Persist any state the workflow tests.")] public Dictionary<string,string> Inputs { get; set; }
        [ManifestField(Help="View property to control or hidden variable.")] public Dictionary<string,string> Outputs { get; set; }
        [ManifestField(Help="Applied right after this step. After a parent Create, switch to its update buttons here so a retry cannot create a second parent.")] public Dictionary<string,string> Transfers { get; set; }
        public SmartBoxStep(){Inputs=new Dictionary<string,string>();Outputs=new Dictionary<string,string>();Transfers=new Dictionary<string,string>();}
    }
    public sealed class CommandFlow
    {
        public bool SmartBox { get; set; }
        [ManifestField(Required=true,Help="Hosted panel View. Use Load for SmartBox or Execute for a command service.")] public string View { get; set; }
        [ManifestField(Help="Workflow path for starts and task Forms.")] public string Process { get; set; }
        [ManifestField(Help="Activity name for task Forms.")] public string Activity { get; set; }
        [ManifestField(Help="Task Forms need process, activity and a Text hidden variable dlbWorkflowWork on a panel View.")] public bool Task { get; set; }
        [ManifestField(Help="Start maps LaunchTicket to a panel control for LaunchRef. SQL command Start also needs RecordKey for reload.")] public Dictionary<string,string> Outputs { get; set; }
        [ManifestField(Required=true,Min=1,Help="Exactly one Init rule and a rule for each button.")] public List<CommandRule> Rules { get; set; }
        public Dictionary<string,string> DeferredLists { get; set; }
        public CommandFlow(){DeferredLists=new Dictionary<string,string>();Outputs=new Dictionary<string,string>();Rules=new List<CommandRule>();}
    }
    public sealed class CommandRule
    {
        internal const string Decisions="Approve|Query|Decline|Respond|Withdraw";
        [ManifestField(Required=true,Help="Init, a button, a DropDown or a list View name. A DropDown with fixed choices also needs current.")] public string Source { get; set; }
        [ManifestField(Help="Sources with fixed choices only, not lookup. Text hidden variable holding the value already in force. K2 raises the change event when a rule fills the control too, so the rule runs only when the choice differs from this value. A command output bound to the DropDown fills it as well.")] public string Current { get; set; }
        public string Verb { get; set; }
        public Dictionary<string,string> Inputs { get; set; }
        public Dictionary<string,string> Transfers { get; set; }
        [ManifestField(Help="Map View name to parameter=control or property=#literal. In Init use a proven no-match for child lists with no parent.")] public Dictionary<string,string> Refresh { get; set; }
        public string ShowTab { get; set; }
        public List<string> RevealTabs { get; set; }
        public List<string> HideTabs { get; set; }
        [ManifestField(Help="Full Form name opened last, after any verb, start or confirm. Naming the same Form reloads it. Buttons and DropDowns only.")] public string Navigate { get; set; }
        [ManifestField(Help="Values the linked Form receives in its address. Map a name to @Field (List rules), a control or #literal. The target reads it with ?name in its inputs. Needs navigate.")] public Dictionary<string,string> Query { get; set; }
        public bool Start { get; set; }
        [ManifestField(Help="For SmartBox, set true only on a workflow task button with decision. Omit for ordinary edits and deletes.")] public bool Confirm { get; set; }
        [ManifestField(Help="SmartBox only. Use ordered steps instead of verb and inputs.")] public List<SmartBoxStep> Steps { get; set; }
        [ManifestField(Help="For a SmartBox write, name controls to validate on this button and supply guidance.")] public List<string> Required { get; set; }
        [ManifestField(Options=Decisions,Help="Use with confirm on a SmartBox task button.")] public string Decision { get; set; }
        public string Guidance { get; set; }
        public CommandRule(){
            Steps=new List<SmartBoxStep>();Required=new List<string>();
            HideTabs=new List<string>();RevealTabs=new List<string>();
            Inputs=new Dictionary<string,string>();Transfers=new Dictionary<string,string>();
            Refresh=new Dictionary<string,string>();Query=new Dictionary<string,string>();
        }
    }

    internal static partial class RuntimeState
    {
        internal static IEnumerable<PanelControl> PanelControls(ViewDefinition v)
        {
            return v.CommandPanel.Rows.SelectMany(r=>r.Cells);
        }

        internal static bool ValidFileLimit(string types,int size)
        {
            return size>=1 && size<=1048576 && Regex.IsMatch(types??"",@"\A[a-z0-9]{1,12}(,[a-z0-9]{1,12}){0,19}\z");
        }

        internal static void ValidatePanel(ViewDefinition v)
        {
            var panel=v.CommandPanel;
            if(panel==null)return;
            var toolbar=v.Type=="list" && panel.Method=="Toolbar";
            if(toolbar && (v.Options==null || !v.Options.Contains("toolbar") || panel.Rows==null || panel.Rows.Count!=1 ||
               panel.Rows[0]==null || panel.Rows[0].Cells==null || panel.Rows[0].Cells.Any(x=>x==null || x.Kind!="FilePostBack" || x.ReadOnly || x.AllowedTypes==null)))
                throw new CliException("The list toolbar requires a restricted upload.");
            var issues=new List<string>();
            if(!toolbar)
            {
                if(v.Type!="capture")issues.Add("Use type capture for a command panel or Toolbar for a list upload.");
                if(panel.Method!="Execute" && panel.Method!="List" && panel.Method!="Load")
                    issues.Add("Use commandPanel.method Load for SmartBox, Execute for a service or List for read-only labels.");
                if(!v.Responsive)issues.Add("Set responsive=true.");
                if(v.Methods.Count!=0)issues.Add("Set methods=[]. A command panel uses commandPanel.method. SmartBox writes belong in commandFlow.rules[].steps.");
                // ComposePanel removes the generated property controls. A default on one
                // of those controls can neither survive verification nor feed a method.
                if(v.DefaultValues!=null && v.DefaultValues.Count>0)
                    issues.Add("Remove defaultValues. A panel replaces property controls. Set initial values in Create step inputs using #literal or a control.");
            }
            // The generated property control is gone, so a lookup has nothing to attach to. This used to fail only during deployment.
            if(!toolbar && v.LookupControls!=null && v.LookupControls.Count>0)
                issues.Add("Remove lookupControls. In a panel use a DropDown with lookup, the name of an entry in application.lookups. For a long or detailed set show a list View on the same Form and use its name as a rule source, with '@Column' inputs or transfers.");
            if(v.QuoteSummary || v.RecordEditorKey!=null)issues.Add("Keep quote summaries and record editors separate from command panels.");
            if(v.Charts.Count>0)issues.Add("Use a separate View for charts. Keep chart actions on the Form and buttons on a panel.");
            if(panel.Rows==null || panel.Rows.Count==0)issues.Add("Specify commandPanel.rows.");
            else for(int i=0;i<panel.Rows.Count && issues.Count<8;i++)
            {
                var rowSpec=panel.Rows[i];
                if(rowSpec==null || rowSpec.Cells==null || rowSpec.Cells.Count<1 || rowSpec.Cells.Count>3)
                    issues.Add("Use one to three controls in commandPanel.rows["+i+"].cells.");
            }
            if(issues.Count!=0)throw new CliException(v.Name+" "+String.Join(" ",issues));
            var names=new HashSet<string>(StringComparer.OrdinalIgnoreCase);
            for(int row=0;row<panel.Rows.Count;row++)
            for(int col=0;col<panel.Rows[row].Cells.Count;col++)
            {
                var cell=panel.Rows[row].Cells[col];
                var at=v.Name+" commandPanel.rows["+row+"].cells["+col+"]";
                if(cell==null || !Regex.IsMatch(cell.Name??"",@"\A[A-Za-z][a-zA-Z0-9_]{1,55}\z") ||
                    !names.Add(cell.Name) || string.IsNullOrWhiteSpace(cell.Label))
                    throw new CliException(at+" needs a label and a unique 2-56 character control name beginning with a letter.");
                if(!PanelControl.Kinds.Split('|').Contains(cell.Kind))
                    throw new CliException(at+".kind must be one of "+PanelControl.Kinds+".");
                if(cell.Style!=null && (cell.Kind!="Button" || !PanelControl.Styles.Split('|').Contains(cell.Style)))
                    throw new CliException(at+".style applies only to Button. Use "+PanelControl.Styles+".");
                if((cell.AccessibleName!=null && (cell.AccessibleName.Length>255 || string.IsNullOrWhiteSpace(cell.AccessibleName))) ||
                   (cell.Hint!=null && cell.Hint.Length>50) || cell.MaxLength<0 || cell.MaxLength>4000)
                    throw new CliException(at+" accepts accessibleName of 1-255 characters, hint up to 50 and maxLength from 0 to 4000.");
                if((cell.AllowedTypes!=null || cell.MaxFileKiB!=0) && (cell.Kind!="FilePostBack" || cell.ReadOnly ||
                   !ValidFileLimit(cell.AllowedTypes,cell.MaxFileKiB)))
                    throw new CliException(at+" file restrictions require editable FilePostBack, allowedTypes as lowercase extensions separated by commas and positive maxFileKiB.");
            }
            if(panel.Method=="List" && (v.DefaultListMethod!="List" || v.WebComponents.Count!=0 ||
               PanelControls(v).Any(c=>c.Kind!="Label"||c.VisibleWhen!=null||c.EnabledWhen!=null)))
                throw new CliException("List-backed information panels may contain only static labels.");
            CheckPanelChoices(v);
        }
        // A button in the middle of three cells appears in the centre of the page, tied to nothing.
        internal static IEnumerable<string> PanelWarnings(ViewDefinition v)
        {
            if(v.CommandPanel==null || v.CommandPanel.Rows==null || PanelControls(v).Any(c=>c.Name=="dlbApplicationTitle"))yield break;
            foreach(var row in v.CommandPanel.Rows)
                if(row.Cells.Count==3 && row.Cells[1].Kind=="Button")
                    yield return v.Name+" shows '"+row.Cells[1].Label+"' in the middle of the page. Put two buttons in a row, one at each edge, or give it its own row.";
        }
        // Nobody knows the ID of another record. A box that asks for one should be a choice.
        internal static IEnumerable<string> TypedKeyWarnings(ApplicationOptions app)
        {
            var objects=app.Views.Where(v=>v.SmartObject!=null).ToLookup(v=>v.SmartObject.Substring(v.SmartObject.IndexOf('_')+1)+"Id",v=>v.SmartObject,StringComparer.OrdinalIgnoreCase);
            foreach(var form in app.Forms.Where(f=>f.CommandFlow!=null && f.CommandFlow.Rules!=null))
            {
                var hosted=app.Views.Where(v=>form.Views.Contains(v.Name) && v.CommandPanel!=null && v.CommandPanel.Rows!=null).ToList();
                var rules=form.CommandFlow.Rules;
                var chosen=new HashSet<string>(rules.Where(r=>r.Transfers!=null).SelectMany(r=>r.Transfers).Where(p=>p.Value!=null && p.Value.StartsWith("@")).Select(p=>p.Key));
                var said=new HashSet<string>();
                foreach(var step in rules.Where(r=>r.Steps!=null).SelectMany(r=>r.Steps).Where(s=>(s.Method=="Create" || s.Method=="Save") && s.Inputs!=null))
                foreach(var input in step.Inputs)
                {
                    var box=hosted.SelectMany(PanelControls).FirstOrDefault(c=>c.Name==input.Value && c.Kind=="TextBox" && !c.ReadOnly);
                    var target=app.Views.Where(v=>v.Name==step.View).Select(v=>v.SmartObject).FirstOrDefault();
                    if(box==null || chosen.Contains(box.Name) || !objects.Contains(input.Key) || objects[input.Key].First()==target || !said.Add(box.Name))continue;
                    yield return form.Name+" asks people to type '"+box.Label+"', the ID of a "+objects[input.Key].First()+" record. Let them choose: use kind DropDown with lookup, or put a list of those records on this page and fill the ID from the chosen row, e.g. a rule with the list as source and transfers {\"dlbKey\":\"@"+input.Key+"\"}.";
                }
            }
        }
        // People can't open a page that nothing links to. One such page is the start page. K2 tasks open task Forms.
        internal static IEnumerable<string> UnlinkedFormWarnings(ApplicationOptions app)
        {
            var linked=new HashSet<string>(StringComparer.OrdinalIgnoreCase);
            foreach(var form in app.Forms)
            {
                var targets=new List<string>{form.NavigateToForm};
                if(form.SubformEditor!=null)targets.Add(form.SubformEditor.Target);
                if(form.CommandFlow!=null && form.CommandFlow.Rules!=null)targets.AddRange(form.CommandFlow.Rules.Select(r=>r.Navigate));
                foreach(var view in app.Views.Where(v=>form.Views.Contains(v.Name,StringComparer.OrdinalIgnoreCase)))
                {
                    if(view.ProjectLinks!=null)targets.AddRange(view.ProjectLinks.Values);
                    if(view.RoleMenu!=null)targets.AddRange(view.RoleMenu.Values);
                }
                foreach(var target in targets)if(target!=null && !target.Equals(form.Name,StringComparison.OrdinalIgnoreCase))linked.Add(target);
            }
            var alone=app.Forms.Where(f=>(f.CommandFlow==null || !f.CommandFlow.Task) && !linked.Contains(f.Name)).Select(f=>f.Name).ToArray();
            if(alone.Length>1)
                yield return "Nothing in this manifest opens "+string.Join(", ",alone)+". One can be the start page. Give people a way to the others, e.g. a button rule with navigate, unless a menu, a workflow or another application opens them.";
        }
        // K2 loads the task as soon as a task Form opens. Without a task it shows an error.
        internal static IEnumerable<string> TaskListWarnings(ApplicationOptions app)
        {
            foreach(var form in app.Forms.Where(f=>f.CommandFlow!=null && f.CommandFlow.Task && f.Tabs!=null && f.Tabs.Any(t=>t.Worklist!=null)))
                yield return "Form '"+form.Name+"' is a task page and also holds a task list. Opened from a menu it has no task, so K2 shows \"Worklist item could not be loaded\" and the page stays blocked. Put the task list on another page.";
        }
        internal static void TestTaskLists()
        {
            var tasks=new FormDefinition{Name="T.Tasks",Tabs=new List<FormTabDefinition>{new FormTabDefinition{Name="Mine",Worklist=new WorklistDefinition()}}};
            var app=new ApplicationOptions{Forms=new List<FormDefinition>{tasks}};
            if(TaskListWarnings(app).Any())throw new CliException("A task list on an ordinary page is fine.");
            tasks.CommandFlow=new CommandFlow{Task=true};
            if(TaskListWarnings(app).Count()!=1)throw new CliException("A task list on a task page needs a warning.");
        }
        internal static void TestUnlinkedForms()
        {
            var home=new FormDefinition{Name="T.Home",Views=new List<string>()};
            var task=new FormDefinition{Name="T.Review",Views=new List<string>(),CommandFlow=new CommandFlow{Task=true}};
            var entry=new FormDefinition{Name="T.New",Views=new List<string>(),CommandFlow=new CommandFlow{Rules=new List<CommandRule>{new CommandRule{Source="btnAgain",Navigate="T.New"}}}};
            var app=new ApplicationOptions{Views=new List<ViewDefinition>(),Forms=new List<FormDefinition>{home,task}};
            if(UnlinkedFormWarnings(app).Any())throw new CliException("A start page and a task Form need no link.");
            app.Forms.Add(entry);
            if(!UnlinkedFormWarnings(app).Single().Contains("T.Home, T.New"))throw new CliException("A page that nothing opens needs a warning.");
            home.CommandFlow=new CommandFlow{Rules=new List<CommandRule>{new CommandRule{Source="btnNew",Navigate="T.New"}}};
            if(UnlinkedFormWarnings(app).Any())throw new CliException("A linked page is fine.");
        }
        internal static void TestLinkValues()
        {
            var read=new SmartBoxStep{View="T.Job",Method="Load",Inputs=new Dictionary<string,string>{{"JobId","JobId"}}};
            var home=new FormDefinition{Name="T.Home",CommandFlow=new CommandFlow{Rules=new List<CommandRule>{
                new CommandRule{Source="btnOpen",Navigate="T.Record",Query=new Dictionary<string,string>{{"JobId","dlbKey"}}}}}};
            var record=new FormDefinition{Name="T.Record",CommandFlow=new CommandFlow{Rules=new List<CommandRule>{
                new CommandRule{Source="Init",Steps=new List<SmartBoxStep>{read}}}}};
            var app=new ApplicationOptions{Forms=new List<FormDefinition>{home,record}};
            var refused=false;
            try{SmartFormsManifest.ValidateLinkValues(app);}catch(CliException e){refused=e.Message.Contains("\"?JobId\"");}
            if(!refused)throw new CliException("A value that the linked Form never reads must be refused.");
            read.Inputs["JobId"]="?JobId";SmartFormsManifest.ValidateLinkValues(app);
        }
        internal static void TestPanelFlags()
        {
            var flag=new HiddenVariableDefinition{Name="dlbNew",DataType="Boolean"};
            var save=new PanelControl{Kind="Button",Name="btnSave",Label="Save",VisibleWhen="dlbNew"};
            var panel=new ViewDefinition{Name="T.Job",HiddenVariables=new List<HiddenVariableDefinition>{flag},CommandPanel=new CommandPanel{Rows=new List<PanelRow>{new PanelRow{Cells=new List<PanelControl>{save}}}}};
            var press=new CommandRule{Source="btnSave"};press.Transfers["dlbNew"]="#false";
            var app=new ApplicationOptions{Views=new List<ViewDefinition>{panel},Forms=new List<FormDefinition>{new FormDefinition{Name="T.New",Views=new List<string>{"T.Job"},
                CommandFlow=new CommandFlow{Rules=new List<CommandRule>{new CommandRule{Source="Init"},press}}}}};
            Func<string> shown=()=>{var x=new XElement("View",new XElement("Controls"),new XElement("Events"));PanelElement(x,save);return (string)x.Descendants("Property").Single(p=>(string)p.Element("Name")=="IsVisible").Element("Value");};
            var refused=false;
            try{SmartFormsManifest.ApplyPanelFlags(app);}catch(CliException e){refused=e.Message.Contains("btnSave")&&e.Message.Contains("dlbNew");}
            if(!refused)throw new CliException("A button that no rule can show must be refused.");
            press.Transfers["dlbNew"]="#true";SmartFormsManifest.ApplyPanelFlags(app);
            if(shown()!="false")throw new CliException("A flag without a default starts hidden.");
            press.Transfers["dlbNew"]="#false";flag.DefaultValue="true";SmartFormsManifest.ApplyPanelFlags(app);
            if(shown()!="true")throw new CliException("A flag that is true by default must show its button at once.");
        }
        internal static void TestRequiredSources()
        {
            var ticket=new HiddenVariableDefinition{Name="dlbTicket",DataType="Text"};
            var why=new PanelControl{Kind="TextArea",Name="txtWhy",Label="Why"};
            var panel=new ViewDefinition{Name="T.Job",HiddenVariables=new List<HiddenVariableDefinition>{ticket},CommandPanel=new CommandPanel{Rows=new List<PanelRow>{new PanelRow{Cells=new List<PanelControl>{why}}}}};
            var read=new SmartBoxStep{View="T.Job",Method="Load"};
            var init=new CommandRule{Source="Init",Steps=new List<SmartBoxStep>{read}};
            var stop=new CommandRule{Source="btnStop",Start=true,Required=new List<string>{"txtWhy","dlbTicket"}};
            var flow=new CommandFlow{SmartBox=true,Process="T.Jobs WFs\\T.Stop",Outputs=new Dictionary<string,string>{{"LaunchTicket","dlbTicket"}},Rules=new List<CommandRule>{init,stop}};
            var app=new ApplicationOptions{RootCategoryPath="Apps\\T.Jobs",Views=new List<ViewDefinition>{panel},Forms=new List<FormDefinition>{new FormDefinition{Name="T.Stop",Views=new List<string>{"T.Job"},CommandFlow=flow}}};
            Func<Action,string> says=run=>{try{run();return "";}catch(CliException e){return e.Message;}};
            Action required=()=>SmartFormsManifest.ValidateRequiredSources(app),names=()=>SmartFormsManifest.ValidateProcessNames(app);
            var text=says(required);
            if(!text.Contains("dlbTicket")||!text.Contains("LaunchTicket is the key")||text.Contains("txtWhy"))throw new CliException("A button must not wait for a value nothing fills.");
            stop.Steps.Add(new SmartBoxStep{View="T.Job",Method="Save",Outputs=new Dictionary<string,string>{{"JobId","dlbTicket"}}});
            if(says(required)=="")throw new CliException("A rule cannot fill what it already requires.");
            read.Outputs["JobId"]="dlbTicket";
            if(says(required)!="")throw new CliException("A value that Init loads can be required.");
            if(says(names)!="")throw new CliException("A folder and name is a full workflow name.");
            flow.Process="Apps\\T.Jobs WFs\\T.Stop";
            if(!says(names).Contains("\"T.Jobs WFs\\\\T.Stop\""))throw new CliException("The solution category is not part of a workflow name.");
        }
        internal static void TestListClickRules()
        {
            var list=new ViewDefinition{Name="T.Jobs",Type="list",SmartObject="T_Job"};
            var editor=new ViewDefinition{Name="T.Job",Type="capture",SmartObject="T_Job"};
            var form=new FormDefinition{Name="T.Home",Views=new List<string>{"T.Jobs","T.Job"},Behaviors=new List<string>{"load-form-list-click"},
                CommandFlow=new CommandFlow{Rules=new List<CommandRule>{new CommandRule{Source="Init"}}}};
            var views=new[]{list,editor};
            SmartFormsManifest.ValidateListClickRules(form,views);
            form.CommandFlow.Rules.Add(new CommandRule{Source="T.Jobs"});
            var refused=false;
            try{SmartFormsManifest.ValidateListClickRules(form,views);}catch(CliException e){refused=e.Message.Contains("showTab");}
            if(!refused)throw new CliException("A list click handled twice must be refused.");
            editor.SmartObject="T_Other";SmartFormsManifest.ValidateListClickRules(form,views);
            editor.SmartObject="T_Job";form.Behaviors.Clear();SmartFormsManifest.ValidateListClickRules(form,views);
        }
        internal static void TestTypedKeys()
        {
            var box=new PanelControl{Kind="TextBox",Name="txtOwner",Label="Customer ID"};
            var order=new ViewDefinition{Name="T.Order",SmartObject="T_Order",CommandPanel=new CommandPanel{Rows=new List<PanelRow>{new PanelRow{Cells=new List<PanelControl>{box}}}}};
            var save=new CommandRule{Source="btnSave",Steps=new List<SmartBoxStep>{new SmartBoxStep{View="T.Order",Method="Create"}}};
            save.Steps[0].Inputs["CustomerId"]="txtOwner";save.Steps[0].Inputs["OrderId"]="txtOwner";save.Steps[0].Inputs["NationalId"]="txtOwner";
            var form=new FormDefinition{Name="T.New",Views=new List<string>{"T.Order"},CommandFlow=new CommandFlow{Rules=new List<CommandRule>{save}}};
            var app=new ApplicationOptions{Views=new List<ViewDefinition>{order},Forms=new List<FormDefinition>{form}};
            if(TypedKeyWarnings(app).Any())throw new CliException("Only IDs of other stored records count.");
            app.Views.Add(new ViewDefinition{Name="T.Customers",SmartObject="T_Customer"});
            if(TypedKeyWarnings(app).Count()!=1 || !TypedKeyWarnings(app).First().Contains("Customer ID"))throw new CliException("A typed ID of another record needs one warning.");
            var pick=new CommandRule{Source="T.Customers"};pick.Transfers["txtOwner"]="@CustomerId";form.CommandFlow.Rules.Add(pick);
            if(TypedKeyWarnings(app).Any())throw new CliException("A box filled from a chosen row is fine.");
        }
        static XElement PanelElement(XElement v,PanelControl c)
        {
            var props=new List<XElement>{P("IsVisible",c.VisibleWhen==null||c.StartsVisible?"true":"false")};
            if(c.EnabledWhen!=null&&!c.StartsEnabled)props.Add(P("IsEnabled","false"));
            if(c.Kind=="Label" || c.Kind=="Button")props.Add(P("Text",c.Label));
            if(c.Kind=="Button" && c.Style!=null && c.Style!="normal")props.Add(P("ButtonStyle",c.Style));
            // ViewLookupDefinition adds the source and the action that fills it.
            if(c.Kind=="DropDown" && c.Lookup==null)
            {
                props.Add(P("DataSourceType","Static"));
                var options=P("FixedListItems",ChoiceData(c));
                options.Element("DisplayValue").Value=string.Join("; ",c.Choices.ToArray());
                props.Add(options);
                props.Add(P("AllowEmptySelection","false"));
            }
            if(c.Kind!="Label" && c.Kind!="DataLabel")props.Add(P("AccessibilityText",c.AccessibleName??c.Label));
            if(c.AllowedTypes!=null)
            {
                props.Add(P("AllowedTypes",c.AllowedTypes));
                props.Add(P("MaxSize",c.MaxFileKiB+"KB"));
            }
            if(c.ReadOnly)props.Add(P("IsReadOnly","true"));
            if(c.Kind=="DataLabel"){props.Add(P("LiteralVal","false"));props.Add(P("DataType","Text"));}
            if(c.Kind=="TextBox" || c.Kind=="TextArea")
            {
                props.Add(P("DataType",c.Kind=="TextBox"?"Text":"Memo"));
                if(c.MaxLength>0) props.Add(P("MaxLength",c.MaxLength.ToString()));
                if(!string.IsNullOrWhiteSpace(c.Hint))props.Add(P("WaterMarkText",c.Hint));
            }
            if(c.Kind!="Button" && c.Kind!="Label")
            {
                props.Add(P("Width","100%"));
                props.Add(P("Tooltip",c.Label));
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
            if(panel.Method=="Toolbar"){
                body=v.Descendants("Section").Single(s=>(string)s.Attribute("Type")=="ToolBar").Descendants("Cell").First();
                if(!verify){
                    foreach(var upload in PanelControls(spec)){
                        var caption=Add(v,"Label",upload.Name+" caption",P("Text",upload.Label),P("IsVisible",upload.VisibleWhen==null||upload.StartsVisible?"true":"false"));
                        ViewPresentationDefinition.SetBold(v.Element("Controls").Elements("Control").Single(labelNode=>(string)labelNode.Attribute("ID")==caption));
                        body.Add(new XElement("Control",A("ID",caption)),PanelElement(v,upload));
                    }
                    return document.ToString(SaveOptions.DisableFormatting);
                }
            }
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
                       (cell.Kind=="DropDown" && cell.Lookup==null && (property("DataSourceType")!="Static"||property("FixedListItems")!=ChoiceData(cell))) ||
                       (cell.AccessibleName!=null && property("AccessibilityText")!=cell.AccessibleName) ||
                       (cell.AllowedTypes!=null && (property("AllowedTypes")!=cell.AllowedTypes || property("MaxSize")!=cell.MaxFileKiB+"KB")) ||
                       (cell.ReadOnly && property("IsReadOnly")!="true") ||
                       (cell.MaxLength>0 && property("MaxLength")!=cell.MaxLength.ToString()))
                        throw new CliException("Unexpected control configuration: "+cell.Name);
                }
                PanelChoices(v,spec,true);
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
                        var label=Add(v,"Label",cell.Name+" caption",P("Text",cell.Label),P("IsVisible",cell.VisibleWhen==null||cell.StartsVisible?"true":"false"));
                        host.Add(new XElement("Control",A("ID",label)));
                    }
                    host.Add(PanelElement(v,cell));
                    // A left-aligned button in the last column starts in the middle of the page.
                    if(cell.Kind=="Button" && row.Cells.Count>1 && cell==row.Cells.Last())
                    {
                        var hostId=(string)host.Attribute("ID");
                        controls.Elements("Control").Single(c=>(string)c.Attribute("ID")==hostId)
                            .Add(FormActionAlignment.CellControl("",hostId,cell.Name+" host",FormActionAlignment.Right).Element("Styles"));
                    }
                    cells.Add(host);
                }
                existing.Add(new XElement("Row",A("ID",Add(v,"Row",title+" cells")),cells));
            }
            foreach(var label in controls.Elements("Control").Where(c=>(string)c.Attribute("Type")=="Label"))
                ViewPresentationDefinition.SetBold(label);
            PanelChoices(v,spec,false);
            return document.ToString(SaveOptions.DisableFormatting);
        }
    }
}
