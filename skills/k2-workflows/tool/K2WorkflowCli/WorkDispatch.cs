using System;
using System.Linq;
using Newtonsoft.Json;
using Newtonsoft.Json.Linq;

namespace K2WorkflowCli
{
    internal sealed class DispatchSettings
    {
        [JsonProperty("smartObject")] public string SmartObject { get; set; }
        [JsonProperty("method")] public string Method { get; set; }
        [JsonProperty("due"),ManifestField(Help="Optional task deadline. The method also returns DueMinutes as text. On expiry K2 closes the task and calls the method with Signal Expired.")] public DispatchDueSettings Due { get; set; }
    }

    internal sealed class DispatchDueSettings
    {
        [JsonProperty("clock"),ManifestField(Required=true,Options="elapsed|working",Help="elapsed runs continuously. working counts only the default K2 working hours.")] public string Clock { get; set; }
    }

    internal sealed partial class WorkflowManifest
    {
        private void ValidateDispatch()
        {
            RejectStageExtras();
            var d=Workflow.Dispatch;
            var task=Workflow.UserTask;
            if (d==null || string.IsNullOrWhiteSpace(d.SmartObject) || d.Method!="Execute" ||
                Workflow.StageRouter!=null || Workflow.StageTask!=null || Workflow.ReviewCycle!=null)
                throw new CliException("Use a single dispatch SmartObject with Execute.");
            if(d.Due!=null && d.Due.Clock!="elapsed" && d.Due.Clock!="working")
                throw new CliException("Choose dispatch.due.clock elapsed or working.");
            if(task==null || task.Assignees==null || !task.Assignees.SequenceEqual(new[]{"$resolver"}) ||
               task.Actions==null || !task.Actions.SequenceEqual(new[]{"Confirm"}) || task.RequestIdParameter!="WorkId")
                throw new CliException("Dispatch requires $resolver, Confirm and the WorkId task parameter.");
            ValidateStageUserTask(task,"WorkId",true);
            var url=new Uri(task.FormUrl);
            if(url.Scheme!="https" || url.UserInfo.Length+url.Query.Length+url.Fragment.Length!=0)
                throw new CliException("Use a fixed HTTPS task URL without credentials, query or fragment.");
        }
    }

    internal static partial class WorkflowJsonBuilder
    {
        // Only the launch reference is supplied at Start. Derive originator, process, slot and recipient on the server.
        private static JObject InstanceField(string field,string parent,string title)
        {
            return Obj("smartFields",Arr(Obj("fieldName",field,"parentName",parent,"title",title,"internalId",1,"componentId",10009)),
                "componentId",10008);
        }

        private static JObject DispatchEvent(SmartObjectMethodDescriptor resolver,string signal,string title,bool timed)
        {
            var action=LifecycleResolverEvent(null,resolver,"LaunchRef",2,false);
            var values=(JObject)action["configuration"]["controlValues"];
            var inputs=(JObject)values["pmInputs"]["values"];
            var outputs=(JObject)values["pmOutputs"]["values"];
            var initial=signal=="Start";
            const string method="root.externalReferenceDefinitions[{\"internalId\":2}].methods[{\"internalId\":1}]";
            AddInput(inputs,resolver,"Signal",LiteralExpression(signal),method);
            AddInput(inputs,resolver,"InstanceNo",InstanceField("ProcessId","Workflow","ID"),method);
            AddInput(inputs,resolver,"Origin",InstanceField("ProcessOriginatorFQN","Originator's","FQN"),method);
            AddInput(inputs,resolver,"PriorWork",initial?LiteralExpression("0"):DataFieldExpression(2),method);
            AddOutput(outputs,resolver,"WorkId",DataFieldOutputExpression(2,"WorkId"),method);
            AddOutput(outputs,resolver,"Assignee",DataFieldOutputExpression(3,"Assignee"),method);
            AddOutput(outputs,resolver,"Finished",DataFieldOutputExpression(4,"Finished"),method);
            if(timed)AddOutput(outputs,resolver,"DueMinutes",DataFieldOutputExpression(5,"DueMinutes"),method);
            action["title"]=title;action["systemName"]=title;
            return action;
        }
        public static string BuildDispatch(WorkflowSettings workflow, SmartObjectMethodDescriptor resolver)
        {
            var expected=new[]{"LaunchRef","Signal","InstanceNo","Origin","PriorWork"};
            if(resolver.MethodSystemName!="Execute" || resolver.MethodType!="list" ||
                !resolver.Inputs.Select(p=>p.SystemName).OrderBy(x=>x).SequenceEqual(expected.OrderBy(x=>x)))
                throw new CliException("Dispatch requires exactly LaunchRef, Signal, InstanceNo, Origin and PriorWork.");
            var due=workflow.Dispatch.Due;
            var timed=due!=null;
            var fields=Arr(DataField("LaunchRef",1,false,0),DataField("WorkId",2,true,0),
                DataField("Assignee",3,true,0),DataField("Finished",4,true,0,0));
            // Text on purpose. K2 reads a number field as zero here and expires the task at once.
            if(timed)fields.Add(DataField("DueMinutes",5,true,0));
            var graph=new StageGraph(workflow.Name,fields);
            var start=graph.Add("Start",0,56,null,true,false);
            var open=graph.Add("Open first assignment",0,224,DispatchEvent(resolver,"Start","Open first assignment",timed),false,false);
            var decision=graph.Decision("Work finished",0,392,4,"true");
            var end=graph.Add("End",-336,392,null,false,true);
            var id=graph.NextId;
            var step=UserTaskEvent(workflow.UserTask,"WorkId",id,null,null,0,null,0,3);
            var config=step["configuration"];
            config["destinationSets"][0]["title"]="Assigned by authorized service";
            config["formConfiguration"]["parameters"][1]["value"]=DataFieldExpression(2);
            var task=graph.Add(workflow.UserTask.Name,0,560,step,false,false);
            task["configuration"]=UserTaskActivityConfiguration(workflow.UserTask,id,timed);
            var advance=graph.Add("Apply confirmed decision",0,728,DispatchEvent(resolver,"Confirm","Apply confirmed decision",timed),false,false);
            graph.Connect(start,open);graph.Connect(open,decision);
            graph.Connect(decision,end,1);graph.Connect(decision,task,2);
            if(timed)
            {
                foreach(var o in task["configuration"]["outcomes"].Children<JObject>())o["originalTitle"]=o["title"].DeepClone();
                ApplyDue(task,new TaskDueSettings{Clock=due.Clock});
                task["configuration"]["deadline"]["expressMinutes"]=DataFieldExpression(5);
                var confirmed=ActionDecision(graph,task,1,224,560);
                confirmed["title"]="Task confirmed";
                var missed=graph.Add("Record missed deadline",448,728,DispatchEvent(resolver,"Expired","Record missed deadline",true),false,false);
                graph.Connect(task,confirmed);graph.Connect(confirmed,advance,1);
                graph.Connect(confirmed,missed,2);graph.Connect(missed,decision);
            }
            else graph.Connect(task,advance);
            graph.Connect(advance,decision);
            return graph.Build(Arr(SmartObjectServiceFunctions(1),ExternalApprovalMatrix(resolver,2)));
        }

        public static void VerifyDispatch(JObject root, WorkflowSettings workflow)
        {
            var nodes=(JArray)root["nodes"];
            var links=(JArray)root["links"];
            var due=workflow.Dispatch.Due;
            var expected=due==null?new[]{"1:2","2:3","3:4","3:5","5:6","6:3"}:
                new[]{"1:2","2:3","3:4","3:5","5:7","7:6","7:8","6:3","8:3"};
            var edges=links.Select(x=>x["fromInternalId"]+":"+x["toInternalId"]).ToList();
            if(nodes.Count!=(due==null?6:8) || links.Count!=expected.Length || !expected.All(edges.Contains) ||
               (string)root["externalReferenceDefinitions"][1]["systemName"]!=workflow.Dispatch.SmartObject ||
               (string)root["externalReferenceDefinitions"][1]["methods"][0]["systemName"]!="Execute")
                throw new CliException("Dispatch resolver or graph drift.");
            foreach(int i in due==null?new[]{1,5}:new[]{1,5,7})
            {
                var action=nodes[i]["children"].Single();
                var values=action["configuration"]["controlValues"];
                var str=values["pmInputs"].ToString(Formatting.None);
                if((int)action["componentId"]!=30011 || !str.Contains("\"ProcessId\"") || !str.Contains("\"ProcessOriginatorFQN\"") ||
                   !str.Contains(i==1?"\"Start\"":i==5?"\"Confirm\"":"\"Expired\"") ||
                   ((JObject)values["pmInputs"]["values"]).Count!=5 || ((JObject)values["pmOutputs"]["values"]).Count!=(due==null?3:4))
                    throw new CliException("Missing trusted dispatch input or output.");
            }
            var limit=nodes[4]["configuration"]["deadline"];
            if(due==null)
            {
                if(limit!=null && limit.Value<bool?>("noDeadline")!=true)throw new CliException("Unexpected task deadline.");
            }
            else
            {
                var expired=nodes[4]["configuration"]["outcomes"].SingleOrDefault(o=>o.Value<bool?>("isExpiredOutcome")==true);
                var test=nodes[6]["configuration"]["outcomeRule"]["statements"][0]["IfExpressions"][0]["expressions"][0];
                var amount=limit["expressMinutes"]==null?null:limit["expressMinutes"]["smartFields"];
                if(limit.Value<bool?>("noDeadline")==true || limit.Value<bool?>("expireOnDeadline")!=true || expired==null || (int)expired["internalId"]!=2 ||
                   (string)limit["outcomeReference"]!=NodeReference(5)+".configuration.outcomes[{\"internalId\":2}]" ||
                   (string)test["outcomeReference"]!=NodeReference(5)+".configuration.outcomes[{\"internalId\":1}]" ||
                   !JToken.DeepEquals(amount,DataFieldExpression(5)["smartFields"]) ||
                   (int?)root["configuration"]["dataFields"][4]["type"]!=6 ||
                   (limit.Value<bool?>("withinWorkingHoursOnly")==true)!=(due.Clock=="working"))
                    throw new CliException("Missing or changed task deadline.");
            }
            var configuration=nodes[4]["children"].Single()["configuration"];
            if((bool)configuration["sendNotification"] || configuration["actions"].Count()!=1 ||
               (string)configuration["actions"][0]["actionTitle"]!="Confirm" ||
               !JToken.DeepEquals(configuration["destinationSets"][0]["destinationItems"][0]["smartFields"],DataFieldExpression(3)["smartFields"]) ||
               !JToken.DeepEquals(configuration["formConfiguration"]["parameters"][1]["value"]["smartFields"],DataFieldExpression(2)["smartFields"]))
                throw new CliException("Unexpected task action, notification, assignment or correlation.");
        }
    }
}
