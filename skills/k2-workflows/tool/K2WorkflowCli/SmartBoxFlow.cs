using System;
using System.Collections.Generic;
using System.Linq;
using System.Text.RegularExpressions;
using Newtonsoft.Json;
using Newtonsoft.Json.Linq;

namespace K2WorkflowCli
{
    // Portable flow topology. The only public workflow input is LaunchRef.
    internal sealed class SmartBoxFlowSettings
    {
        internal const string CodePattern=@"[A-Z]{3,4}";
        internal const string SymbolPattern=@"[A-Za-z][A-Za-z0-9_]{0,47}";
        [JsonProperty("code"),ManifestField(Required=true,Min=3,Max=4,PatternBody=CodePattern)] public string Code { get; set; }
        [JsonProperty("start"),ManifestField(Required=true,PatternBody=SymbolPattern)] public string Start { get; set; }
        [JsonProperty("steps"),ManifestField(Required=true,Min=1,Max=120)] public List<BoxStep> Steps { get; set; }
        public static bool Symbol(string name)
        {
            return Regex.IsMatch(name??"", @"\A"+SymbolPattern+@"\z");
        }
    }

    internal sealed class BoxStep
    {
        internal const string LabelPattern=@"[A-Za-z0-9][A-Za-z0-9 ._()-]{0,78}";
        internal const string CallSuffix=@"_[A-Za-z][A-Za-z0-9_]{0,60}\.(Create|Load|Save|List)";
        internal const string InputPattern=SmartBoxFlowSettings.SymbolPattern+@"|#[^;\x00-\x1F]{0,200}";
        [JsonProperty("id"),ManifestField(Required=true,Max=48,PatternBody=SmartBoxFlowSettings.SymbolPattern,Help="Distinct ID. Reserve start and end.")] public string Id { get; set; }
        [JsonProperty("label"),ManifestField(Min=1,Max=79,PatternBody=LabelPattern,Help="Optional call or decision title. K2 tasks use task.name.")] public string Label { get; set; }
        [JsonProperty("lane"),ManifestField(Min=-10,Max=10)] public int Lane { get; set; }
        [JsonProperty("call"),ManifestField(PatternBody=SmartBoxFlowSettings.CodePattern+CallSuffix,Help="CODE_Object.Method (Load, Create, Save or single-row List) with inputs and next. Choose one of call, task or when.")] public string Call { get; set; }
        [JsonProperty("inputs"),ManifestField(Min=1,Max=80,ValuePatternBody=InputPattern,Help="Property to variable or #literal. Use # only for fixed values. Load user input into a variable.")] public Dictionary<string,string> Inputs { get; set; }
        [JsonProperty("outputs"),ManifestField(Max=80,ValuePatternBody=SmartBoxFlowSettings.SymbolPattern,Help="Property to variable. Assign before use on every incoming route, including zero loop iterations.")] public Dictionary<string,string> Outputs { get; set; }
        [JsonProperty("next")] public string Next { get; set; }
        [JsonProperty("when"),ManifestField(Help="Variable. Pair with equals, yes and no.")] public string When { get; set; }
        [JsonProperty("equals"),ManifestField(Max=150,Help="A literal without the # prefix.")] public string Test { get; set; }
        [JsonProperty("yes")] public string Yes { get; set; }
        [JsonProperty("no")] public string No { get; set; }
        [JsonProperty("task")] public UserTaskSettings Task { get; set; }
        [JsonProperty("routes"),ManifestField(Min=1,Max=8,Help="One step ID per task action.")] public Dictionary<string,string> Routes { get; set; }
        [JsonProperty("due"),ManifestField(Help="Optional task deadline. K2 closes the task and continues at next. Omit for no deadline.")] public TaskDueSettings Due { get; set; }

        [JsonIgnore] public string Title {get {return Task==null ? Label??Id : Task.Name;}}
        public IEnumerable<string> Targets()
        {
            if(Task!=null)return Task.Actions.Select(a=>Routes[a]).Concat(Due==null?new string[0]:new[]{Due.Next});
            if(When!=null)return new[]{Yes,No};
            return new[]{Next};
        }
    }

    internal sealed class TaskDueSettings
    {
        internal const string OutcomeName="Expired";
        [JsonProperty("days"),ManifestField(Min=0,Max=365)] public int Days { get; set; }
        [JsonProperty("hours"),ManifestField(Min=0,Max=23)] public int Hours { get; set; }
        [JsonProperty("minutes"),ManifestField(Min=0,Max=59)] public int Minutes { get; set; }
        [JsonProperty("clock"),ManifestField(Required=true,Options="elapsed|working",Help="elapsed runs continuously. working counts only the default K2 working hours.")] public string Clock { get; set; }
        [JsonProperty("next"),ManifestField(Required=true,Help="Step ID to run when time runs out.")] public string Next { get; set; }
    }

    internal sealed partial class WorkflowManifest
    {
        private void ValidateBoxFlow()
        {
            RejectStageExtras();
            if(Workflow.StageRouter!=null || Workflow.StageTask!=null || Workflow.UserTask!=null || Workflow.ReviewCycle!=null)
                throw new CliException("Use only smartBoxFlow settings for smartbox-flow.");
            ValidateBoxFlow(Workflow,Application.RootLeafName);
        }

        private static bool IsState(string property)
        {
            return Regex.IsMatch(property??"",@"(Status|State|Phase|Stage)\z",RegexOptions.IgnoreCase);
        }

        // A Form can start this flow twice. Without a test of the stored status, a finished
        // record goes back to its first task. Return the write that is reached unguarded.
        internal static BoxStep FindUnguardedStart(WorkflowSettings workflow)
        {
            var s=workflow.SmartBoxFlow;
            if(s==null || s.Steps==null)return null;
            var byId=s.Steps.ToDictionary(p=>p.Id);
            var known=new HashSet<string>(s.Steps.Where(p=>p.Call!=null && p.Outputs!=null).SelectMany(p=>p.Outputs
                .Where(o=>IsState(o.Key) || p.Call.EndsWith(".List",StringComparison.Ordinal)).Select(o=>o.Value)));
            var seen=new HashSet<string>();
            var queue=new Queue<string>(new[]{s.Start});
            while(queue.Count>0)
            {
                var id=queue.Dequeue();
                if(id==null || !byId.ContainsKey(id) || !seen.Add(id))continue;
                var p=byId[id];
                if(p.Task!=null || (p.When!=null && known.Contains(p.When)))continue;
                if(p.Call!=null && p.Call.EndsWith(".Save",StringComparison.Ordinal) && p.Inputs.Keys.Any(IsState))return p;
                foreach(var next in p.Targets())queue.Enqueue(next);
            }
            return null;
        }

        internal static void ReportUnguardedStart(WorkflowSettings workflow)
        {
            var step=FindUnguardedStart(workflow);
            if(step==null)return;
            Console.WriteLine("WARNING: "+step.Id+" saves a status before anything tests the stored one. A second submission restarts a finished record. "+
                "Load the status first, or read it through a Query that also counts the lines, and end the flow unless it is ready.");
        }

        internal static string FindLocalTaskLink(WorkflowSettings workflow)
        {
            var tasks=new List<UserTaskSettings>{workflow.UserTask};
            if(workflow.SmartBoxFlow!=null && workflow.SmartBoxFlow.Steps!=null)tasks.AddRange(workflow.SmartBoxFlow.Steps.Select(p=>p.Task));
            Uri url;
            return tasks.Where(t=>t!=null && Uri.TryCreate(t.FormUrl,UriKind.Absolute,out url) && url.IsLoopback).Select(t=>t.Name).FirstOrDefault();
        }
        // A Start state that is not the Form's default is a separate version of the page. Its button starts the workflow, the ordinary page's button does not.
        internal static string FindHiddenStart(WorkflowSettings workflow)
        {
            var s=workflow.SmartForms;
            if(s==null || s.MakeStartStateDefault || string.IsNullOrWhiteSpace(s.StartState))return null;
            return "People who open "+s.Form+" from a menu or an ordinary link cannot start "+workflow.Name+". Only the state '"+s.StartState+"' starts it, and it opens only with _state="+Uri.EscapeDataString(s.StartState)+" in the address. Set makeStartStateDefault to true when people use this Form to send the request. Otherwise put that address where they start.";
        }
        internal static void ReportHiddenStart(WorkflowSettings workflow)
        {
            var text=FindHiddenStart(workflow);
            if(text!=null)Console.WriteLine("WARNING: "+text);
        }

        internal static void ReportLocalTaskLinks(WorkflowSettings workflow)
        {
            var name=FindLocalTaskLink(workflow);
            if(name!=null)Console.WriteLine("NOTE: "+name+" opens at localhost. That is fine when people use K2 on this server. For other computers use the Runtime address of the environment profile.");
        }

        internal static void ValidateBoxFlow(WorkflowSettings workflow,string root)
        {
            var s=workflow.SmartBoxFlow;
            if(s==null || !Regex.IsMatch(s.Code??"",@"\A"+SmartBoxFlowSettings.CodePattern+@"\z") ||
                !root.StartsWith(s.Code+".",StringComparison.Ordinal) ||
                !(workflow.Name??"").StartsWith(s.Code+".",StringComparison.Ordinal) ||
                s.Steps==null || s.Steps.Count<1 || s.Steps.Count>120)
                throw new CliException("Use smartBoxFlow.code, the same scoped root and name, and 1 to 120 steps.");
            var names=new HashSet<string>(StringComparer.OrdinalIgnoreCase){"start","end"};
            var titles=new HashSet<string>(StringComparer.OrdinalIgnoreCase){"Start","End"};
            var builtins=new HashSet<string>(StringComparer.OrdinalIgnoreCase){"Origin","LaunchRef","ProcessId"};
            var written=new HashSet<string>();
            string host=null;
            foreach(var p in s.Steps)
            {
                if(p==null || !SmartBoxFlowSettings.Symbol(p.Id) || !names.Add(p.Id))
                    throw new CliException("Use distinct step IDs. Start and end are reserved.");
                var error="Check step "+p.Id+". ";
                const string safeTitle=@"\A"+BoxStep.LabelPattern+@"\z";
                if(p.Lane < -10 || p.Lane>10)throw new CliException(error+"Use a lane between -10 and 10.");
                if(p.Label!=null && !Regex.IsMatch(p.Label,safeTitle))
                    throw new CliException(error+"Omit the optional label or use 1 to 79 characters. Start with a letter or digit. Only ASCII letters, digits, spaces, dots, underscores, parentheses and hyphens are allowed.");
                if(!Regex.IsMatch(p.Title??"",safeTitle) || !titles.Add(p.Title))
                    throw new CliException(error+"Use a unique, short "+(p.Task==null?"label or id.":"task.name. This is the K2 activity title."));
                if(new[]{p.Call!=null,p.Task!=null,p.When!=null}.Count(v=>v)!=1 ||
                    (p.Call==null && (p.Inputs!=null || p.Outputs!=null || p.Next!=null)) ||
                    (p.When==null && (p.Test!=null || p.Yes!=null || p.No!=null)) ||
                    (p.Task==null && (p.Routes!=null || p.Due!=null)))
                    throw new CliException(error+"Choose one of call, when or task and its corresponding next step(s).");
                if(p.Call!=null)
                {
                    if(!Regex.IsMatch(p.Call,@"\A"+s.Code+BoxStep.CallSuffix+@"\z"))
                        throw new CliException(error+"Use "+s.Code+"_Object.Method for call. Choose Create, Load, Save or List.");
                    if(p.Inputs==null || p.Inputs.Count==0 || p.Inputs.Count>80)
                        throw new CliException(error+"Set inputs to a map of 1 to 80 properties.");
                    foreach(var entry in p.Inputs)
                    {
                        if(!SmartBoxFlowSettings.Symbol(entry.Key))
                            throw new CliException(error+"Use property names for inputs keys. Start with a letter, then letters, digits or underscores, up to 48 characters.");
                        if(!Regex.IsMatch(entry.Value??"", @"\A(?:"+BoxStep.InputPattern+@")\z"))
                            throw new CliException(error+"inputs."+entry.Key+" needs a variable or #literal. Load dynamic text into a variable. Use # only for fixed values up to 200 characters without semicolons or control characters.");
                    }
                    if(p.Outputs!=null)
                    {
                        if(p.Outputs.Count>80 || p.Outputs.Any(e=>!SmartBoxFlowSettings.Symbol(e.Key) ||
                            !SmartBoxFlowSettings.Symbol(e.Value) || builtins.Contains(e.Value)) ||
                            p.Outputs.Values.Distinct(StringComparer.OrdinalIgnoreCase).Count()!=p.Outputs.Count)
                            throw new CliException(error+"Map named outputs to distinct workflow variables. Keep built-in fields read-only.");
                        written.UnionWith(p.Outputs.Values);
                    }
                }
                if(p.When!=null && (!SmartBoxFlowSettings.Symbol(p.When) || p.Test==null || p.Test.Length>150 ||
                    p.Test.Any(char.IsControl) || p.Yes==p.No || p.When=="ProcessId" || p.When=="Origin"))
                    throw new CliException(error+"Compare a result variable to a short literal with distinct yes and no paths.");
                if(p.Task!=null)
                {
                    var t=p.Task;
                    ValidateStageUserTask(t,"WorkId",false,true);
                    var url=new Uri(t.FormUrl);
                    if(host==null)host=url.Authority;
                    if(t.Assignees.Count!=1 || (t.Assignees[0]!="$originator" &&
                       !Regex.IsMatch(t.Assignees[0]??"", @"\A\$role:"+s.Code+@"\.[A-Za-z0-9_ -]{1,50}\z")))
                        throw new CliException(error+"Set task.assignees to one $role:"+s.Code+".Role or $originator.");
                    if(t.RequestIdParameter!="WorkId")throw new CliException(error+"Set task.requestIdParameter to WorkId.");
                    if(!t.Name.StartsWith(s.Code+".",StringComparison.Ordinal))
                        throw new CliException(error+"Prefix task.name with "+s.Code+". and match the task Form's activity.");
                    if(url.Scheme!="https" || url.Authority!=host ||
                       url.Query.Length+url.Fragment.Length+url.UserInfo.Length!=0 ||
                       !Uri.UnescapeDataString(url.AbsolutePath).StartsWith("/Runtime/Form/"+s.Code+".",StringComparison.Ordinal))
                        throw new CliException(error+"Set task.formUrl to a scoped HTTPS Runtime Form on the same host as the other tasks.");
                    if(t.Notification==null || t.Notification.Enabled)
                        throw new CliException(error+"Set task.notification.enabled to false.");
                    if(t.Actions.Count>8 || p.Routes==null || p.Routes.Count!=t.Actions.Count || t.Actions.Any(a=>!p.Routes.ContainsKey(a)))
                        throw new CliException(error+"Set routes on the step, with exactly one destination per task action (maximum 8).");
                    if(p.Due!=null)
                    {
                        var due=p.Due;
                        if(due.Days<0 || due.Days>365 || due.Hours<0 || due.Hours>23 || due.Minutes<0 || due.Minutes>59 ||
                            due.Days+due.Hours+due.Minutes==0)
                            throw new CliException(error+"Set due to at least one minute, using days 0-365, hours 0-23 and minutes 0-59.");
                        if(due.Clock!="elapsed" && due.Clock!="working")
                            throw new CliException(error+"Choose due.clock elapsed or working.");
                        if(String.IsNullOrEmpty(due.Next))
                            throw new CliException(error+"Set due.next to the step that handles a missed deadline.");
                        if(t.Actions.Contains(TaskDueSettings.OutcomeName,StringComparer.OrdinalIgnoreCase))
                            throw new CliException(error+"Expired is reserved for the deadline. Rename that action.");
                    }
                }
            }
            if(written.Count!=written.Distinct(StringComparer.OrdinalIgnoreCase).Count() || written.Count>250)
                throw new CliException("Use at most 250 distinct result variables with consistent case.");
            if(!s.Steps.Any(n=>n.Id==s.Start))throw new CliException("Set smartBoxFlow.start to the first step ID.");
            var byId=s.Steps.ToDictionary(n=>n.Id);
            var parents=s.Steps.ToDictionary(n=>n.Id,n=>new List<BoxStep>());
            foreach(var p in s.Steps)foreach(var id in p.Targets())
            {
                if(id=="end")continue;
                if(id==null || !byId.ContainsKey(id) || id==p.Id)
                    throw new CliException("Unknown or self-referencing destination on "+p.Id+": "+id);
                parents[id].Add(p);
            }
            var reach=new HashSet<string>{s.Start};
            var exits=new HashSet<string>{"end"};
            for(int i=0;i<s.Steps.Count;i++)foreach(var p in s.Steps)
            {
                if(reach.Contains(p.Id))reach.UnionWith(p.Targets());
                if(p.Targets().Any(exits.Contains))exits.Add(p.Id);
            }
            foreach(var p in s.Steps)if(!reach.Contains(p.Id) || !exits.Contains(p.Id))
                throw new CliException("Connect "+p.Id+" to the entry and a path to end.");
            // Even on a correction loop a variable must be assigned on every incoming path.
            var available=s.Steps.ToDictionary(n=>n.Id,n=>new HashSet<string>(written));
            available[s.Start].Clear();
            bool changed;
            do
            {
                changed=false;
                foreach(var p in s.Steps)foreach(var prev in parents[p.Id])
                {
                    var values=new HashSet<string>(available[prev.Id]);
                    if(prev.Outputs!=null)values.UnionWith(prev.Outputs.Values);
                    var before=available[p.Id].Count;
                    available[p.Id].IntersectWith(values);
                    if(available[p.Id].Count!=before)changed=true;
                }
            }while(changed);
            var unassigned=new List<string>();
            var reported=new HashSet<string>();
            foreach(var p in s.Steps)
            {
                var here=available[p.Id];
                here.UnionWith(builtins);
                var reads=new List<string>();
                if(p.Inputs!=null)reads.AddRange(p.Inputs.Values);
                if(p.When!=null)reads.Add(p.When);
                foreach(var name in reads)if(!name.StartsWith("#") && !here.Contains(name) && reported.Add(name))
                {
                    unassigned.Add("Step "+p.Id+" reads "+name+" before it is available on every incoming path. "+
                        MissingAssignmentPath(s.Start,byId,p.Id,name));
                    if(unassigned.Count==8)break;
                }
                if(unassigned.Count==8)break;
            }
            if(unassigned.Count>0)throw new CliException(String.Join(Environment.NewLine+"- ",unassigned));
        }

        // Show a shortest counterexample, even when the graph has a correction loop.
        private static string MissingAssignmentPath(string start,Dictionary<string,BoxStep> steps,string target,string variable)
        {
            var pending=new Queue<string>();
            var before=new Dictionary<string,string>{{start,null}};
            pending.Enqueue(start);
            while(pending.Count!=0)
            {
                var key=pending.Dequeue();
                if(key==target)
                {
                    var route=new List<string>();
                    for(var at=key;at!=null;at=before[at])route.Add(at);
                    route.Reverse();
                    var full=String.Join(" -> ",route);
                    if(full.Length>550)full=start+" -> ... -> "+String.Join(" -> ",route.Skip(route.Count-8));
                    return "No assignment on "+full+".";
                }
                var prev=steps[key];
                if(prev.Outputs!=null && prev.Outputs.ContainsValue(variable))continue;
                foreach(var next in prev.Targets())if(next!="end" && !before.ContainsKey(next))
                {
                    before.Add(next,key);
                    pending.Enqueue(next);
                }
            }
            return "Check outputs and variable spelling.";
        }
    }

    internal static partial class WorkflowJsonBuilder
    {
        private sealed partial class BoxGraph
        {
            static string Pairs(Dictionary<string,string> map)
            {
                return map==null ? "" : String.Join(";",map.Select(e=>e.Key+"="+e.Value));
            }
            public string BuildFlow()
            {
                var s=settings.SmartBoxFlow;
                var map=new Dictionary<string,JObject>();
                var tests=new Dictionary<string,List<JObject>>();
                var start=graph.Add("Start",0,y=56,null,true,false);
                foreach(var p in s.Steps)if(p.Outputs!=null)foreach(var field in p.Outputs.Values)Field(field);
                int slot=0;
                foreach(var p in s.Steps)
                {
                    var x=p.Lane*336;
                    if(p.Call!=null)
                    {
                        var parts=p.Call.Split('.');
                        map[p.Id]=Call(p.Title,parts[0].Substring(s.Code.Length+1),parts[1],Pairs(p.Inputs),Pairs(p.Outputs),x);
                    }
                    else if(p.When!=null)map[p.Id]=graph.Decision(p.Title,x,y+=168,Field(p.When),p.Test);
                    else
                    {
                        var t=Task(p.Task,++slot,x);
                        if(p.Due!=null)ApplyDue(t,p.Due);
                        map[p.Id]=t;
                        var cases=tests[p.Id]=new List<JObject>();
                        // With a deadline every action gets a test. Only the expired outcome falls through.
                        for(int i=0;i<ChoiceCount(p);i++)
                        {
                            var test=Chosen(t,i+1,x);
                            test["title"]=p.Id+" choice "+(i+1);
                            cases.Add(test);
                        }
                    }
                }
                map["end"]=graph.Add("End",0,y+=168,null,false,true);
                graph.Connect(start,map[s.Start]);
                foreach(var p in s.Steps)
                {
                    var from=map[p.Id];
                    if(p.Call!=null)graph.Connect(from,map[p.Next]);
                    else if(p.When!=null)
                    {
                        graph.Connect(from,map[p.Yes],1);
                        graph.Connect(from,map[p.No],2);
                    }
                    else
                    {
                        int count=0;
                        foreach(var test in tests[p.Id])
                        {
                            graph.Connect(from,test,count==0?0:2);
                            graph.Connect(test,map[p.Routes[p.Task.Actions[count++]]],1);
                            from=test;
                        }
                        graph.Connect(from,map[p.Due==null?p.Routes[p.Task.Actions[count]]:p.Due.Next],count==0?0:2);
                    }
                }
                return graph.Build(references);
            }
        }

        private static int ChoiceCount(BoxStep step) { return step.Task.Actions.Count-(step.Due==null?1:0); }

        // Matches the native task Deadline panel: expire the activity into its own outcome.
        private static void ApplyDue(JObject activity,TaskDueSettings due)
        {
            var path=NodeReference((int)activity["internalId"]);
            var configuration=(JObject)activity["configuration"];
            var outcomes=(JArray)configuration["outcomes"];
            var id=outcomes.Count+1;
            outcomes.Add(Obj("title",TaskDueSettings.OutcomeName,"originalTitle",TaskDueSettings.OutcomeName,
                "eventConfigurationReference",path+".children[{\"internalId\":1}].configuration","isExpiredOutcome",true,
                "internalId",id,"componentId",30020));
            var deadline=(JObject)configuration["deadline"];
            deadline.Remove("noDeadline");
            deadline["timeChecked"]=true;
            deadline["expireOnDeadline"]=true;
            deadline["actionType"]=3;
            // The publisher rejects unused escalation blocks. Durations are text, as the native panel stores them:
            // K2 publishes a number field here but reads it as zero, so the task expires at once.
            foreach(var unused in new[]{"deadlineEmailAction","deadlineSmoAction","repetition"})deadline.Remove(unused);
            if(due.Days>0)deadline["expressDays"]=LiteralExpression(due.Days.ToString());
            if(due.Hours>0)deadline["expressHours"]=LiteralExpression(due.Hours.ToString());
            if(due.Minutes>0)deadline["expressMinutes"]=LiteralExpression(due.Minutes.ToString());
            if(due.Clock=="working")
            {
                deadline["withinWorkingHoursOnly"]=true;
                deadline["isDefaultWorkingHours"]=true;
            }
            deadline["outcomeReference"]=path+".configuration.outcomes[{\"internalId\":"+id+"}]";
        }

        private static void CheckDue(JToken activity,BoxStep step)
        {
            var live=activity["configuration"]["deadline"];
            if(step.Due==null)
            {
                if(live.Value<bool?>("noDeadline")!=true)throw new CliException("Unexpected deadline at "+step.Id);
                return;
            }
            Func<string,int> amount=key=>{var field=live[key]==null?null:live[key].SelectToken("smartFields[0].text");int n;return field!=null && Int32.TryParse((string)field,out n)?n:0;};
            var expired=activity["configuration"]["outcomes"].SingleOrDefault(o=>o.Value<bool?>("isExpiredOutcome")==true);
            if(live.Value<bool?>("noDeadline")==true || live.Value<bool?>("expireOnDeadline")!=true || expired==null ||
                (int)expired["internalId"]!=step.Task.Actions.Count+1 ||
                (string)live["outcomeReference"]!=NodeReference((int)activity["internalId"])+".configuration.outcomes[{\"internalId\":"+(int)expired["internalId"]+"}]" ||
                amount("expressDays")!=step.Due.Days || amount("expressHours")!=step.Due.Hours || amount("expressMinutes")!=step.Due.Minutes ||
                (live.Value<bool?>("withinWorkingHoursOnly")==true)!=(step.Due.Clock=="working"))
                throw new CliException("Missing or changed deadline at "+step.Id);
        }

        public static string BuildBoxFlow(WorkflowSettings workflow,Func<string,string,SmartObjectMethodDescriptor> lookup)
        {
            return new BoxGraph(workflow,lookup).BuildFlow();
        }

        public static void CheckBoxFlow(JObject root,WorkflowSettings workflow)
        {
            var s=workflow.SmartBoxFlow;
            var nodes=(JArray)root["nodes"];
            var links=(JArray)root["links"];
            var fields=(JArray)root["configuration"]["dataFields"];
            if((string)root["systemName"]!=workflow.Name || nodes.Count!=2+s.Steps.Count+
                s.Steps.Where(p=>p.Task!=null).Sum(p=>ChoiceCount(p)) ||
                fields.Count(x=>x.Value<bool?>("hidden")!=true)!=1 || (string)fields.First["title"]!="LaunchRef" ||
                root["externalReferenceDefinitions"].GroupBy(r=>(string)r["systemName"]).Any(g=>g.Count()!=1))
                throw new CliException("Unexpected SmartBox flow nodes, public inputs or duplicated SmartObject resource.");
            var ids=new Dictionary<string,JToken>{{"end",nodes.Single(n=>(string)n["title"]=="End")}};
            foreach(var p in s.Steps)ids.Add(p.Id,nodes.Single(n=>(string)n["title"]==p.Title));
            var remaining=links.ToList();
            Action<JToken,JToken,int> edge=(a,b,branch)=>{
                int id=(int)a["internalId"];
                var expected=branch==0?null:NodeReference(id)+".configuration.outcomes[{\"internalId\":"+branch+"}]";
                var link=remaining.FirstOrDefault(l=>(int)l["fromInternalId"]==id &&
                    (int)l["toInternalId"]==(int)b["internalId"] &&
                    (string)l["configuration"]["associatedOutcomeReference"]==expected);
                if(link==null)throw new CliException("Missing or changed edge from "+(string)a["title"]+" to "+(string)b["title"]);
                remaining.Remove(link);
            };
            edge(nodes.Single(n=>(string)n["title"]=="Start"),ids[s.Start],0);
            int slot=0;
            foreach(var p in s.Steps)
            {
                var a=ids[p.Id];
                if(p.Call!=null)
                {
                    var settings=a["children"].Single()["configuration"]["controlValues"];
                    var parts=p.Call.Split('.');
                    var reference=root["externalReferenceDefinitions"].SingleOrDefault(x=>(string)x["systemName"]==parts[0]);
                    if(reference==null || !reference["methods"].Any(m=>(string)m["systemName"]==parts[1]) ||
                       settings["pmInputs"]["values"].Count()!=p.Inputs.Count ||
                       (p.Outputs!=null && p.Outputs.Count!=settings["pmOutputs"]["values"].Count()))
                        throw new CliException("Unexpected SmartObject method or parameter count at "+p.Id);
                    edge(a,ids[p.Next],0);
                }
                else if(p.When!=null)
                {
                    var field=fields.Single(f=>(string)f["title"]==p.When);
                    var expected=BinaryDataDecisionActivity((int)a["internalId"],0,(int)field["internalId"],p.Test,null,null,null,"Match","Otherwise");
                    if(!JToken.DeepEquals(expected["configuration"]["outcomeRule"],a["configuration"]["outcomeRule"]))
                        throw new CliException("Changed decision at "+p.Id);
                    edge(a,ids[p.Yes],1);
                    edge(a,ids[p.No],2);
                }
                else
                {
                    var task=p.Task;
                    int id=(int)a["internalId"];
                    var live=a["children"].Single()["configuration"];
                    var expected=UserTaskEvent(task,"LaunchRef",id,null,null,0,null,0)["configuration"];
                    if((string)a["systemName"]!="Task "+(++slot) || (bool)live["sendNotification"] ||
                       !live["actions"].Select(v=>(string)v["actionTitle"]).SequenceEqual(task.Actions) ||
                       !JToken.DeepEquals(live["destinationSets"],expected["destinationSets"]) ||
                       !JToken.DeepEquals(live["formConfiguration"],expected["formConfiguration"]))
                        throw new CliException("Unexpected task destination or action at "+p.Id);
                    CheckDue(a,p);
                    int i=0;
                    for(;i<ChoiceCount(p);i++)
                    {
                        var test=nodes.Single(n=>(string)n["title"]==p.Id+" choice "+(i+1));
                        string reference=NodeReference(id)+".configuration.outcomes[{\"internalId\":"+(i+1)+"}]";
                        if((string)test["configuration"]["outcomeRule"]["statements"][0]["IfExpressions"][0]["expressions"][0]["outcomeReference"]!=reference)
                            throw new CliException("Unexpected task choice at "+p.Id);
                        edge(a,test,i==0?0:2);
                        edge(test,ids[p.Routes[task.Actions[i]]],1);
                        a=test;
                    }
                    edge(a,ids[p.Due==null?p.Routes[task.Actions[i]]:p.Due.Next],i==0?0:2);
                }
            }
            if(remaining.Count!=0)throw new CliException("Unexpected SmartBox flow connections.");
        }
    }
}
