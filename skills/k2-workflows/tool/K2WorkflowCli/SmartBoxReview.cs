using System;
using System.Linq;
using System.Collections.Generic;
using System.Text.RegularExpressions;
using Newtonsoft.Json;
using Newtonsoft.Json.Linq;

namespace K2WorkflowCli
{
    internal sealed class SmartBoxReviewSettings
    {
        [JsonProperty("code")] public string Code {get;set;}
        [JsonProperty("categories")] public List<string> Categories {get;set;}
        [JsonProperty("ceiling")] public string Ceiling {get;set;}
        [JsonProperty("manager")] public UserTaskSettings Manager {get;set;}
        [JsonProperty("finance")] public UserTaskSettings Finance {get;set;}
        [JsonProperty("correction")] public UserTaskSettings Correction {get;set;}
    }

    internal sealed partial class WorkflowManifest
    {
        private void ValidateSmartBoxReview()
        {
            RejectStageExtras();
            var s=Workflow.SmartBoxReview;
            if(s==null || Workflow.StageRouter!=null || Workflow.StageTask!=null || Workflow.UserTask!=null ||
               !Regex.IsMatch(s.Code??"",@"\A[A-Z]{3,4}\z") || !Application.RootLeafName.StartsWith(s.Code+".",StringComparison.Ordinal) ||
               Workflow.Name!=s.Code+".Review expenses" || !Regex.IsMatch(s.Ceiling??"",@"\A[1-9][0-9]{0,6}(\.[0-9]{1,2})?\z") ||
               s.Categories==null || s.Categories.Count<2 || s.Categories.Count>10 ||
               s.Categories.Any(c=>!Regex.IsMatch(c??"",@"\A[A-Za-z][A-Za-z0-9 &()/-]{1,59}\z")) ||
               s.Categories.Distinct(StringComparer.OrdinalIgnoreCase).Count()!=s.Categories.Count)
                throw new CliException("Check the fresh SmartBox review namespace, task configuration and category rules.");
            string host=null;
            foreach(var task in new[]{s.Manager,s.Finance,s.Correction})
            {
                ValidateStageUserTask(task,"WorkId",false,true);
                var correction=task==s.Correction;
                var page=correction?"Correction":task==s.Manager?"Manager":"Finance";
                var dest=correction?"$originator":"$role:"+s.Code+(task==s.Manager?".Managers":".Finance");
                var url=new Uri(task.FormUrl);
                if(host==null)host=url.Authority;
                if(url.Scheme!="https" || url.Authority!=host || url.Query.Length+url.Fragment.Length+url.UserInfo.Length!=0 ||
                   url.AbsolutePath!="/Runtime/Form/"+s.Code+"."+page+"/" || task.Name!=s.Code+"."+page ||
                   task.RequestIdParameter!="WorkId" || !task.Assignees.SequenceEqual(new[]{dest}) ||
                   !task.Actions.SequenceEqual(correction?new[]{"Respond","Withdraw"}:new[]{"Approve","Query","Decline"}))
                    throw new CliException("Use the exact scoped URLs, fixed actions, app roles and originator for this review.");
            }
        }
    }

    internal static partial class WorkflowJsonBuilder
    {
        // All data decisions use service results inside K2. The start form supplies one reference.
        private static JObject ActionDecision(StageGraph graph,JObject task,int outcome,int x,int y)
        {
            var path=NodeReference((int)task["internalId"]);
            var action=path+".configuration.outcomes[{\"internalId\":"+outcome+"}]";
            var step=graph.Decision("Action is "+(string)task["configuration"]["outcomes"][outcome-1]["title"],x,y,1,"");
            var expression=Obj("outcomeReference",action,"activityReference",path,"directive","k2-task-expression","internalId",1,"componentId",80009);
            step["configuration"]["outcomeRule"]["statements"][0]["IfExpressions"][0]["expressions"][0]=expression;
            step["configuration"]["outcomesEventReference"]=path+".children[{\"internalId\":1}]";
            return step;
        }

        private sealed partial class BoxGraph
        {
            readonly WorkflowSettings settings;
            readonly Func<string,string,SmartObjectMethodDescriptor> lookup;
            readonly Dictionary<string,SmartObjectMethodDescriptor> methods=new Dictionary<string,SmartObjectMethodDescriptor>();
            readonly Dictionary<string,int> resources=new Dictionary<string,int>();
            readonly Dictionary<string,int> variables=new Dictionary<string,int>();
            readonly JArray references=Arr(SmartObjectServiceFunctions(1));
            readonly JArray fields=new JArray();
            readonly StageGraph graph;
            int y;
            public BoxGraph(WorkflowSettings workflow,Func<string,string,SmartObjectMethodDescriptor> loader)
            {
                settings=workflow;
                lookup=loader;
                Field("LaunchRef");
                graph=new StageGraph(settings.Name,fields);
            }

            int Field(string name)
            {
                int n;
                if(variables.TryGetValue(name,out n))return n;
                n=fields.Count+1;
                variables[name]=n;
                // Never accept process input for computed totals, policy, origin, task recipients or decisions.
                fields.Add(DataField(name,n,n!=1,0));
                return n;
            }
            JObject Value(string source)
            {
                if(source.StartsWith("#"))return LiteralExpression(source.Substring(1));
                if(source=="ProcessId")return InstanceField("ProcessId","Workflow","ID");
                if(source=="Origin")return InstanceField("ProcessOriginatorFQN","Originator's","FQN");
                if(!variables.ContainsKey(source))throw new CliException("Unbound workflow result "+source);
                return DataFieldExpression(variables[source]);
            }

            JObject Call(string title,string target,string method,string inputs,string outputs="",int x=0)
            {
                string key=target+"."+method;
                if(!methods.ContainsKey(key))
                {
                    var obj=(settings.SmartBoxFlow==null?settings.SmartBoxReview.Code:settings.SmartBoxFlow.Code)+"_"+target;
                    var descriptor=lookup(obj,method);
                    if(descriptor.MethodSystemName!=method || descriptor.SystemName!=obj)
                        throw new CliException("Unexpected method on "+obj);
                    methods[key]=descriptor;
                    var resource=references.SingleOrDefault(r=>(string)r["systemName"]==obj);
                    if(resource==null)
                    {
                        resource=ExternalApprovalMatrix(descriptor,references.Count+1);
                        references.Add(resource);
                    }
                    else
                    {
                        var list=(JArray)resource["methods"];
                        var addition=ExternalApprovalMatrix(descriptor,1)["methods"].First;
                        addition["internalId"]=list.Count+1;
                        list.Add(addition);
                    }
                    resources[key]=(int)resource["internalId"];
                }
                var d=methods[key];
                int index=resources[key];
                var resourceMethods=references[index-1]["methods"];
                int methodId=(int)resourceMethods.Single(m=>(string)m["systemName"]==method)["internalId"];
                string address="root.externalReferenceDefinitions[{\"internalId\":"+index+"}].methods[{\"internalId\":"+methodId+"}]";
                var action=LifecycleResolverEvent(null,d,inputs.Split('=')[0],index,false,methodId);
                action["title"]=title;
                action["systemName"]="SmartObject "+graph.NextId;
                var values=(JObject)action["configuration"]["controlValues"];
                var args=new JObject();
                var result=new JObject();
                foreach(string entry in inputs.Split(';'))
                {
                    var pair=entry.Split(new[]{'='},2);
                    AddInput(args,d,pair[0],Value(pair[1]),address);
                }
                foreach(string entry in outputs.Split(new[]{';'},StringSplitOptions.RemoveEmptyEntries))
                {
                    var pair=entry.Split(new[]{'='},2);
                    var dest=pair.Last();
                    AddOutput(result,d,pair[0],DataFieldOutputExpression(Field(dest),dest),address);
                }
                values["pmInputs"]["values"]=args;
                values["pmOutputs"]["values"]=result;
                if(result.Count==0)
                {
                    AddControl(values,"radOutputs",Component(10008));
                    AddControl(values,"radNoOutputs",LiteralExpression("radNoOutputs"));
                    AddControl(values,"SmartObject",LiteralExpression("radNoOutputs"));
                }
                return graph.Add(title,x,y+=168,action,false,false);
            }

            JObject Task(UserTaskSettings task,int slot,int x)
            {
                var id=graph.NextId;
                var node=graph.Add(task.Name,x,y+=168,UserTaskEvent(task,"LaunchRef",id,null,null,0,null,0),false,false);
                node["systemName"]="Task "+slot;
                node["configuration"]=UserTaskActivityConfiguration(task,id,true);
                foreach(var o in node["configuration"]["outcomes"].Children<JObject>())o["originalTitle"]=o["title"].DeepClone();
                return node;
            }

            JObject Chosen(JObject task,int outcome,int x) { return ActionDecision(graph,task,outcome,x,y+=168); }

            JObject Status(string status,string stage,int x=0)
            {
                return Call("Mark "+stage,"Review","Save","ClaimId=LaunchRef;ProcessId=ProcessId;Stage=#"+stage+
                    ";Status=#"+status+";Total=Total;NeedsFinance=NeedsFinance;Purpose=Purpose;CostCentre=CostCentre;"+
                    "RoundId=RoundId;Claimant=Origin;Basis=Basis"+(stage=="Manager"||stage=="Finance"?";ReviewBy=ReviewDate":""),"",x);
            }
            void Chain(params JObject[] nodes)
            {
                for(int i=1;i<nodes.Length;i++)graph.Connect(nodes[i-1],nodes[i]);
            }

            public string Build()
            {
                var s=settings.SmartBoxReview;
                var start=graph.Add("Start",0,y=56,null,true,false);
                var ticket=Call("Read submission","Ticket","Load","ClaimId=LaunchRef","ClaimId=TicketId");
                var take=Call("Reserve claim","Review","Create","ClaimId=TicketId;ProcessId=ProcessId;Status=#Pending;Stage=#Checking;Claimant=Origin");
                Chain(start,ticket,take);
                var last=take;
                var criteria="Batch=RoundId";
                var projections="Total;NeedsFinance;Basis;Checks";
                var snapshot="ClaimId=LaunchRef;RoundId=RoundId;Total=Total;NeedsFinance=NeedsFinance;Basis=Basis;OverallFrom=#"+s.Ceiling;
                for(int number=1;number<=s.Categories.Count;number++)
                {
                    var policy=Call("Read "+s.Categories[number-1]+" limit","Policy","Load",
                        "Category=#"+s.Categories[number-1],"FinanceFrom=Limit"+number);
                    graph.Connect(last,policy);last=policy;
                    criteria+=";Limit"+number+"=Limit"+number;
                    projections+=";Sum"+number;
                    snapshot+=";Limit"+number+"=Limit"+number+";Sum"+number+"=Sum"+number;
                }
                // A correction starts another snapshot in the same process. Preserve
                // the rates loaded at first submission even if the policy admin edits them.
                var read=Call("Read trip","Claim","Load","ClaimId=LaunchRef","Purpose;CostCentre");
                var round=Call("Open review round","Round","Create","ClaimId=LaunchRef;ProcessId=ProcessId","RoundId");
                var first=Call("Find first item","Cursor","List","ClaimKey=LaunchRef;Previous=#0","NextId");
                var finished=graph.Decision("All items copied",0,y+=168,Field("NextId"),"0");
                var item=Call("Read expense","Line","Load","LineId=NextId","Category;Description;Amount;ExpenseDate;Receipt");
                var copy=Call("Freeze expense","Entry","Create","RoundId=RoundId;LineId=NextId;ClaimId=LaunchRef;ExpenseDate=ExpenseDate;Category=Category;Description=Description;Amount=Amount;Receipt=Receipt");
                var next=Call("Find next item","Cursor","List","ClaimKey=LaunchRef;Previous=NextId","NextId");
                Chain(last,read,round,first,finished);
                graph.Connect(finished,item,2);Chain(item,copy,next,finished);
                var evaluate=Call("Calculate route","Evaluate","List",criteria,projections,-336);
                var log=Call("Record applied limits","Route","Create",snapshot,"",-336);
                var valid=graph.Decision("All items valid",-336,y+=168,Field("Checks"),"Ready");
                graph.Connect(finished,evaluate,1);Chain(evaluate,log,valid);
                var dueManager=Call("Manager due date","ReviewClock","List","ClaimKey=LaunchRef","ManagerDue=ReviewDate",-672);
                var toManager=Status("Pending","Manager",-672);
                var manager=Task(s.Manager,1,-672);
                var approved=Chosen(manager,1,-672);
                var question=Chosen(manager,2,-672);
                graph.Connect(valid,dueManager,1);Chain(dueManager,toManager,manager,approved);graph.Connect(approved,question,2);
                var required=graph.Decision("Finance needed",-1008,y+=168,Field("NeedsFinance"),"true");
                graph.Connect(approved,required,1);
                var dueFinance=Call("Finance due date","ReviewClock","List","ClaimKey=LaunchRef","FinanceDue=ReviewDate",-1344);
                var toFinance=Status("Pending","Finance",-1344);
                var finance=Task(s.Finance,2,-1344);
                var authorised=Chosen(finance,1,-1344);
                var disputed=Chosen(finance,2,-1344);
                graph.Connect(required,dueFinance,1);Chain(dueFinance,toFinance,finance,authorised);graph.Connect(authorised,disputed,2);
                var toEdit=Status("Queried","Correction",224);
                var edit=Task(s.Correction,3,224);
                var answered=Chosen(edit,1,224);
                graph.Connect(valid,toEdit,2);graph.Connect(question,toEdit,1);graph.Connect(disputed,toEdit,1);
                Chain(toEdit,edit,answered);graph.Connect(answered,read,1);
                var paid=Status("Approved","Complete",-1680);
                var rejected=Status("Declined","Declined",-672);
                var withdrawn=Status("Withdrawn","Withdrawn",224);
                graph.Connect(required,paid,2);graph.Connect(authorised,paid,1);
                graph.Connect(question,rejected,2);graph.Connect(disputed,rejected,2);
                graph.Connect(answered,withdrawn,2);
                var end=graph.Add("End",-672,y+=168,null,false,true);
                graph.Connect(paid,end);graph.Connect(rejected,end);graph.Connect(withdrawn,end);
                return graph.Build(references);
            }
        }

        public static string BuildSmartBoxReview(WorkflowSettings workflow,Func<string,string,SmartObjectMethodDescriptor> lookup)
        {
            return new BoxGraph(workflow,lookup).Build();
        }

        public static void CheckSmartBoxGraph(JObject root,WorkflowSettings workflow)
        {
            var s=workflow.SmartBoxReview;
            var nodes=(JArray)root["nodes"];
            var links=(JArray)root["links"];
            var fields=(JArray)root["configuration"]["dataFields"];
            if(root["externalReferenceDefinitions"].GroupBy(r=>(string)r["systemName"]).Any(g=>g.Count()!=1))
                throw new CliException("A SmartObject must own one method collection in the K2 graph.");
            if(nodes.Count!=31+s.Categories.Count || fields.Count(x=>x.Value<bool?>("hidden")!=true)!=1 ||
               (string)fields.First["title"]!="LaunchRef" || (string)root["systemName"]!=workflow.Name)
                throw new CliException("Unexpected native review step or start data shape.");
            Func<string,JToken> find=title=>nodes.Single(n=>(string)n["title"]==title);
            Action<string,string,int> edge=(source,dest,branch)=>{
                var from=(int)find(source)["internalId"];
                var to=(int)find(dest)["internalId"];
                var link=links.SingleOrDefault(l=>(int)l["fromInternalId"]==from && (int)l["toInternalId"]==to);
                if(link==null || branch!=0 &&
                   (string)link["configuration"]["associatedOutcomeReference"]!=NodeReference(from)+".configuration.outcomes[{\"internalId\":"+branch+"}]")
                    throw new CliException("SmartBox review route changed at "+source);
            };
            edge("Find next item","All items copied",0);
            edge("All items copied","Calculate route",1);
            edge("All items copied","Read expense",2);
            edge("Finance needed","Finance due date",1);
            edge("Finance due date","Mark Finance",0);
            edge("Finance needed","Mark Complete",2);
            edge("Action is Respond","Read trip",1);
            edge("Open review round","Find first item",0);
            edge("Action is Respond","Mark Withdrawn",2);
            edge("All items valid","Manager due date",1);
            edge("Manager due date","Mark Manager",0);
            edge("All items valid","Mark Correction",2);
            var resolve=find("Calculate route")["children"].Single()["configuration"]["controlValues"];
            if(resolve["pmInputs"]["values"].Count()!=s.Categories.Count+1||
                resolve["pmOutputs"]["values"].Count()!=s.Categories.Count+4)
                throw new CliException("Incomplete policy inputs or route outputs.");
            var slot=0;
            foreach(var task in new[]{s.Manager,s.Finance,s.Correction})
            {
                var node=find(task.Name);
                var id=(int)node["internalId"];
                var live=node["children"].Single()["configuration"];
                var expected=UserTaskEvent(task,"LaunchRef",id,null,null,0,null,0)["configuration"];
                if((string)node["systemName"]!="Task "+(++slot) || (bool)live["sendNotification"] ||
                   !live["actions"].Select(a=>(string)a["actionTitle"]).SequenceEqual(task.Actions) ||
                   !JToken.DeepEquals(live["destinationSets"],expected["destinationSets"]) ||
                   !JToken.DeepEquals(live["formConfiguration"],expected["formConfiguration"]))
                    throw new CliException("Unexpected recipient, Form, notification or actions at "+task.Name);
            }
        }
    }
}
