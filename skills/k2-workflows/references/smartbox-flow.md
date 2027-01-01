# SmartBox workflow steps

The steps you write in `workflow.json` become the K2 diagram. `k2app.ps1` adds the connection, task address and folders and keeps the full manifest in `.k2app`. Without it set `workflow.kind` to `smartbox-flow` and put the steps under `workflow.smartBoxFlow`. Fields: `k2schema.ps1 k2wf BoxStep`.

```json
{"name": "LAB.Route job", "steps": [
  {"id": "read", "call": "LAB_Job.Load", "inputs": {"JobId": "LaunchRef"}, "outputs": {"Priority": "Urgency"}, "next": "check"},
  {"id": "check", "when": "Urgency", "equals": "High", "yes": "allocate", "no": "end"},
  {"id": "allocate", "task": {"name": "LAB.Dispatch", "form": "LAB.Dispatch", "assignees": ["$role:LAB.Dispatchers"], "instructions": "Check availability."},
   "routes": {"Approve": "log", "Decline": "end"}, "due": {"hours": 4, "clock": "elapsed", "next": "log"}},
  {"id": "log", "call": "LAB_Audit.Create", "inputs": {"JobId": "LaunchRef", "Owner": "Origin", "State": "#Accepted"}, "next": "end"}
]}
```

## Calls and values

- `LaunchRef` is the record key, `Origin` the account that started it, `ProcessId` the instance. Everything else comes from `outputs`. Read a variable only after every path to that step has set it.
- A query used here returns exactly one row. Return words such as `Yes` and `No` for decisions. A YesNo field loads as `True` or `False`.
- Save needs the key and every `required` property. Optional ones that you leave out keep their value.
- `when` compares with one literal text, without `#`. Put larger tests in a [query](../../k2-smartbox-smartobjects/references/project-queries.md).

## Loops

Go through child rows with a query for the smallest key above the last one, and stop when it returns `0`. Keep the key rising and add no rows inside the loop. When one record can use up what the next one needs, count again for each.

## Tasks

- One role or `$originator` per task, and a route for each action. The task's page needs a button with the same `decision`.
- `due` is optional. `elapsed` runs all the time, `working` only in K2's working hours. When it runs out K2 closes the task and goes to `next`. Decide there: remind with a new task, hand over to another role, or record an outcome only when the business wants that.
- Reminders before a deadline, due times read from a record and outgoing mail are not supported.

## Names and diagram

Step ids use letters, digits and underscores. `start`, `end` and `Expired` are reserved. A `label` may contain spaces, dots, hyphens and parentheses. `lane` (a whole number) moves a branch sideways.

## Test

- `k2app.ps1 start KEY` runs it on a stored record. Use one record per outcome, one at a time. Several starts within seconds can leave a record in its first status.
- The deployment account cannot decide a role's task (error 24411). Read the stored status and leave the decision to the person it belongs to.
- Check that each decision gets its value from a call, and that something wrote that value before.
- A published workflow does not prove a deadline. Test one with a short duration.
