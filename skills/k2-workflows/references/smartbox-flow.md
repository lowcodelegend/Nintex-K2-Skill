# Author a native SmartBox flow

Use `k2schema.ps1 k2wf BoxStep` for the step fields. Use `workflow.kind: "smartbox-flow"` for explicit calls, equality tests and tasks. The CLI renders the graph you write. It accepts one public text field `LaunchRef`. The workflow can obtain `Origin` (trusted originator FQN) and `ProcessId` from K2. Store protected state through the engine. Accept only an initial key from a Form. Load costs, rules and policy on the server.

```json
{
  "schemaVersion":1, "name":"LAB.Route job",
  "application":{"rootCategoryPath":"K2 Skills\\LAB.Jobs","workflowCategoryName":"LAB.Jobs WFs"},
  "dataAccessManifest":"k2-data-access.json",
  "workflow":{"name":"LAB.Route job","kind":"smartbox-flow","publish":true,"replaceExisting":false,
    "smartBoxFlow":{"code":"LAB","start":"read","steps":[
      {"id":"read","call":"LAB_Job.Load","inputs":{"JobId":"LaunchRef"},"outputs":{"Priority":"Urgency"},"next":"check"},
      {"id":"check","when":"Urgency","equals":"High","yes":"allocate","no":"end"},
      {"id":"allocate","lane":-1,"task":{"name":"LAB.Dispatch","assignees":["$role:LAB.Dispatchers"],
        "instructions":"Check availability.","formUrl":"https://k2.example.test/Runtime/Form/LAB.Dispatch/",
        "requestIdParameter":"WorkId","actions":["Approve","Decline"],"notification":{"enabled":false}},
        "routes":{"Approve":"log","Decline":"end"}},
      {"id":"log","call":"LAB_Audit.Create","inputs":{"JobId":"LaunchRef","Owner":"Origin","Instance":"ProcessId","State":"#Accepted"},"next":"end"}
    ]}}
}
```

- A step ID starts with a letter, up to 48 letters, digits or underscores. Use unique IDs. An optional `label` titles a call or decision. Start with an ASCII letter or digit. Only spaces, dots, hyphens, underscores and parentheses are allowed as punctuation. A task uses `task.name` in K2. Omit its step label unless you need a note in the CLI plan. Reserve `start` and `end`. Use `end` to finish. Set integer `lane` to separate branches in Designer. Array order determines vertical layout. The declared edges determine execution, including loops.
- Calls use the **full** system name and one of Load, Create, Save or a parameterized, single-row native Query List. Supply at least one input. SmartBox Save needs the key and **all required properties**, even for a status change. Load the existing row first and map unchanged required values forward. Optional properties left out of `inputs` keep their stored values, so do not map them forward. Create needs required inputs and any user-supplied key. Map property or Query parameter names to known workflow variables or `#literal`. Map result properties to variables. Variables can be reassigned. Read them only after assignment on every incoming path. Numeric and YesNo values travel through text workflow fields. Map a Query result to text tokens when matching a decision.
- Omit system-bound properties from inputs. SmartBox accepts Yes/No but returns Boolean values as True/False on Load. Choose explicit text tokens in decision Queries when you need stable branch strings. Test both outcomes and the no-match case.
- Each decision tests one variable against a literal string without a # prefix. For complex tests use [native Queries](../../k2-smartbox-smartobjects/references/project-queries.md). For child loops use a strictly increasing key and a fixed set of rows. Check for exhaustion immediately. When updating the current child, pass its AutoNumber key to Save. Keep that key unchanged and never append to the source inside the loop. Keep each submitted version under a distinct key when earlier snapshots must remain visible.
- A task requires a unique scoped activity name, one role or `$originator`, a scoped HTTPS Runtime Form and explicit routes for every action. The native command panel supports Approve, Query, Decline, Respond and Withdraw. Form activity, task name, process path and button decisions must agree. This flow uses [command rules](../../k2-smartforms/references/smartbox-panels.md), without automatic start-state integration.
- Add an optional `due` beside a task's `routes`, e.g. `"due":{"hours":4,"clock":"elapsed","next":"escalate"}`. Give days, hours or minutes, at least one minute in total. State the clock: `elapsed` runs continuously, `working` counts only the default K2 working hours. When time runs out K2 closes the task and continues at `next`. Omit `due` for no deadline.
- Choose what `next` does. To alert, record the event and assign a fresh task. To reassign, go to a task for another role. To decide automatically, go to a step that records that outcome, only when the business asks for it. Keep the original due time in the record. `Expired` is a reserved outcome name.
- An expired task cannot be completed from an old page. Test each action in time, one expiry with a short duration, and a late action. A successful publish does not prove the timing.
- Trace one valid start and one refused start from `LaunchRef` to the first task. For each decision, find both the call returning its value and the earlier write that sets it. Declaring a property or displaying a status leaves its stored value empty. Never trust a client flag to authorize a transition.
- To test on the server, run `k2wf.ps1 start FILE --data LaunchRef=KEY --confirm`. `--item` is for Forms starts only. K2 names each task by `task.name`. `worklist` and `action` act as the deployment account, so a role task shows nothing there and error 24411 means someone else must decide. Read the stored status, and leave decisions to an assignee. Start one instance at a time. Several starts within a few seconds can pass K2's instance threshold and leave a record in its first status.
- Run `k2wf.ps1 validate FILE` offline. Plan after checking the app root, render after SmartObjects are live. Validate the saved graph and run each branch. No implicit routing or outbound notifications are provided. Reminders before a deadline and due times read from a record are not supported. Compute and persist a visible due date separately.
