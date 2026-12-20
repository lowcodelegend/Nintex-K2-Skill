using System;
using System.Linq;
using System.Collections.Generic;
using Newtonsoft.Json.Linq;

namespace K2WorkflowCli
{
    internal static partial class WorkflowJsonBuilder
    {
        static void AddReviewCycle(JObject root, WorkflowSettings workflow,SmartObjectDescriptor obj, SmartFormsIntegrationDescriptor form)
        {
            var cycle=workflow.ReviewCycle;
            var nodes=(JArray)root["nodes"];
            var links=(JArray)root["links"];
            var update=workflow.RequestStatusUpdate;
            Func<string,string,JObject> write=(value,name)=>SmartObjectEvent(name,CopyStatus(update,value,name),obj,1,true,2,2,true);
            nodes[4]["title"]="Request changes";
            nodes[4]["children"]=Arr(write(cycle.CorrectionStatus,"Request changes"));
            nodes[5]["title"]="Await final approval";
            nodes[5]["children"]=Arr(write(cycle.FinalStatus,"Await final approval"));
            for(int i=0;i<2;i++)
            {
                nodes[3]["configuration"]["outcomes"][i]["title"]=workflow.UserTask.Actions[i];
                links[3+i]["title"]=workflow.UserTask.Actions[i];
            }
            // Keep the normal Start, status update and first task IDs for SmartForms.
            for(var side=0;side<2;side++)
            {
                var final=side==0;
                var entry=final?6:5;
                var id=final?7:11;
                var x=final?-336:336;
                var task=final?cycle.FinalReview:cycle.Correction;
                var state=final?cycle.FinalState:cycle.CorrectionState;
                var next=links.Count+1;
                nodes[entry-1]["ui"]["x"]=x;
                nodes[entry-1]["ui"]["labelX"]=final?-140:140;
                links[final?3:4]["ui"]["path"]=SideLink(final?4:5,4,entry,final,"",x)["ui"]["path"];
                nodes[entry-1]["ui"]["bottomPorts"]=Ports("bottomPorts",LinkReference(next),false);
                var user=Activity(task.Name,id,700,"DefaultStep","userTaskStep",false,false,LinkReference(next),LinkReference(next+1),
                    UserTaskEvent(task,update.IdentifierDataField,id,obj,form,4,state,3),UserTaskActivityConfiguration(task,id,true));
                user["systemName"]=final?"Task 2":"Task 3";
                user["ui"]["x"]=x;
                var left=task.Actions[0];var right=task.Actions[1];
                var decision=DecisionActivity(id,id+1,896,next+2,next+3,left,right);
                decision["systemName"]=final?"Decision 2":"Decision 3";
                decision["ui"]["x"]=x;
                nodes.Add(user);nodes.Add(decision);
                foreach(var offset in new[]{0,1})
                {
                    var y=504+offset*196;
                    var link=Link(next+offset,offset==0?entry:id,y,id+offset,y+196);
                    link["ui"]["path"]=String.Join(",",new[]{x,y+28,x,y+48,x,y+98,x,y+98,x,y+148,x,y+168});
                    links.Add(link);
                }
                for(var i=0;i<2;i++)
                {
                    var back=!final && i==0;
                    var endId=back?2:nodes.Count+1;
                    var title=i==0?left:right;
                    var targetX=x+(i==0?-224:224);
                    var link=SideLink(next+2+i,id+1,endId,i==0,title,targetX);
                    link["configuration"]["associatedOutcomeReference"]=NodeReference(id+1)+".configuration.outcomes[{\"internalId\":"+(i+1)+"}]";
                    if(back)
                    {
                        nodes[1]["ui"]["rightPorts"]=Ports("rightPorts",LinkReference(next+2),true);
                        link["ui"]["path"]="308,896,196,896,196,1064,784,1064,784,168,28,168";
                    }
                    else
                    {
                        var value=i==0?update.ApprovedStatusValue:update.RejectedStatusValue;
                        var label="Record "+title;
                        var end=BranchActivity(label,endId,targetX,896,i==0?"rightPorts":"leftPorts",LinkReference(next+2+i),write(value,label),null);
                        nodes.Add(end);
                        int sign=i==0?-1:1;
                        link["ui"]["path"]=String.Join(",",new[]{x+sign*28,896,x+sign*48,896,x+sign*112,896,x+sign*112,896,targetX-sign*48,896,targetX-sign*28,896});
                    }
                    links.Add(link);
                }
            }
            root["trackedReferences"]=Arr();
            var refs=new Dictionary<string,List<string>>(StringComparer.Ordinal);
            StageGraph.CollectReferences(root,"root",refs);
            var tracked=(JArray)root["trackedReferences"];
            foreach(var pair in refs)tracked.Add(Tracked(tracked.Count+1,pair.Key,pair.Value.ToArray()));
        }

        internal static void VerifyReviewCycle(JObject root,WorkflowSettings workflow)
        {
            var cycle=workflow.ReviewCycle;
            var nodes=((JArray)root["nodes"]).OfType<JObject>().ToDictionary(n=>(int)n["internalId"]);
            var links=((JArray)root["links"]).OfType<JObject>().ToDictionary(n=>(int)n["internalId"]);
            int[] from={1,2,3,4,4,6,7,8,8,5,11,12,12};
            int[] to={2,3,4,6,5,7,8,9,10,11,12,2,13};
            if(nodes.Count!=13 || links.Count!=13)throw new CliException("Unexpected review cycle size.");
            for(int i=0;i<13;i++)
                if((int)links[i+1]["fromInternalId"]!=from[i] || (int)links[i+1]["toInternalId"]!=to[i])
                    throw new CliException("Review cycle transition mismatch.");
            var update=workflow.RequestStatusUpdate;
            var statuses=new Dictionary<int,string>{
                {2,update.StatusValue},{5,cycle.CorrectionStatus},{6,cycle.FinalStatus},
                {9,update.ApprovedStatusValue},{10,update.RejectedStatusValue},{13,update.RejectedStatusValue}
            };
            foreach(var entry in statuses)
            {
                var inputs=nodes[entry.Key]["children"][0]["configuration"]["controlValues"]["pmInputs"]["values"];
                if((string)inputs[update.StatusProperty]["value"]["smartFields"][0]["text"]!=entry.Value)
                    throw new CliException("Review cycle status mismatch at "+entry.Key);
            }
            foreach(var id in new[]{3,7,11})
            {
                var task=id==3?workflow.UserTask:id==7?cycle.FinalReview:cycle.Correction;
                var state=id==3?workflow.SmartForms.TaskState:id==7?cycle.FinalState:cycle.CorrectionState;
                var config=nodes[id]["children"][0]["configuration"];
                var dest=config["destinationSets"][0]["destinationItems"].Single();
                var target=task.Assignees.Single();
                var role=ReviewCycleSettings.IsRole(target);
                var field=dest["smartFields"][0];
                if((string)dest["type"]!=(role?"Role":"User") ||
                    (target=="$originator"?(string)field["fieldName"]!="ProcessOriginatorFQN":(string)field["text"]!=(role?target.Substring(6):target)) ||
                    !config["actions"].Select(a=>(string)a["actionTitle"]).SequenceEqual(task.Actions) ||
                    (string)config["formConfiguration"]["parameters"][1]["value"]["smartFields"][0]["text"]!=state)
                    throw new CliException("Review task destination, actions or state changed on "+task.Name);
                for(int i=0;i<2;i++){
                    var link=links[id+1+i];
                    var outcome=nodes[id+1]["configuration"]["outcomes"][i];
                    if((string)outcome["linkedOutcomeReference"]!=NodeReference(id)+".configuration.outcomes[{\"internalId\":"+(i+1)+"}]" ||
                       (string)outcome["title"]!=task.Actions[i] || (string)link["title"]!=task.Actions[i])
                        throw new CliException("Review cycle outcome mismatch.");
                    if((string)link["configuration"]["associatedOutcomeReference"]!=NodeReference(id+1)+".configuration.outcomes[{\"internalId\":"+(i+1)+"}]")
                        throw new CliException("Review cycle action reference mismatch.");
                }
            }
        }
    }
}
