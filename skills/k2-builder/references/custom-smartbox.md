# Build a custom SmartBox application

Use this route for a new application with native storage, a workflow and custom Forms.

## Design the data first

Do this before you open an example or an asset folder. Answer from the request and from what you know of this kind of work, in `PROGRESS.md`:

- Who uses it, and what does each person need to see to do their part or decide?
- What does the business have to record about each thing, and what would someone ask about it months later?
- What has many of something else? Which values come from a list that someone maintains?
- What happens over time: who did what, when and why?
- Which rules need a stored value to work, such as a limit, a count or a date?

Then write `data.json` from those answers and validate it. A short request leaves the fields to you. It does not ask for the fewest. Add a field only if a page, a rule or a report uses it. Name fields, statuses, pages and tabs in the words of this business. If the result has the same fields as an example, look at the answers again.

Keep code, decisions, deployed items and the next step in `PROGRESS.md`. Trust it over memory after a long session or a context summary. Read each specialist guide when its step starts. Work only from this project's files. Another application's folder is not evidence.

## Use the pieces for K2 mechanics

Each file in `assets/pieces` is a small manifest that validates by itself. It shows how K2 does one thing, with as few fields as possible. It is not a design: take the rule structure and put your own data, pages and wording in it.

| Need | Piece |
|---|---|
| Save and reopen a draft | `save-draft.json` |
| Enter several child rows with a file, saved with their parent | `lines-with-file.json` |
| Create a record and start its workflow | `start-workflow.json` |
| Approve or decline a task | `decide-task.json` |
| Load, guard against a repeat start, assign, record the outcome | `guarded-flow.json` |
| Data, queries that filter, count or compare with a stored limit, method access, Start right | `data.json`, `queries.json`, `k2-data-access.json`, `rights.json` |
| Marker beside `data.json` that the query script requires | `trial.json` |

Set the `k2` block in every manifest from `k2env.ps1 show --name ENV --output json` (host, port, integrated, securityLabel, userName, passwordEnvironmentVariable). Keep these rules:

- The workflow loads the record and continues only from its starting status. A repeat or late start ends without a task.
- Check on the server what the rules depend on, such as child rows, limits or remaining places. Hand an incomplete record back with a note.
- Keep a limit as a row, compared in a Query. Decide what an exact match does.
- Let people submit without saving first. A submitted record opens read-only.
- Whoever decides sees the record, every child row and attached files.
- Only the workflow writes status after the first save. It does so a moment after Submit, so do not refresh a list of drafts then.
- Task assignees are `$originator` or `$role:CODE.Role`. Use a role of the application, not a person.

## Deploy in this order

`k2build` does not deploy project queries, seed rows or Start rights. Run the specialist scripts through `k2env.ps1 invoke`, and verify each step before the next:

1. Reserve the code, then deploy the data with `k2smartbox.ps1`.
2. [Queries](../../k2-smartbox-smartobjects/references/project-queries.md) with `Invoke-K2SmartBoxQueries.ps1`.
3. Demo rows with `Invoke-K2SmartBoxSeed.ps1`.
4. The [Style Profile](../../k2-style-profiles/SKILL.md) and its hosted files, so Forms are created with it once. A custom profile styles every page, not only a header or sidebar.
5. Forms with `k2forms.ps1`.
   Create every role a task uses with `k2access.ps1 ensure-role` before the workflow.
6. The workflow with `k2wf.ps1 deploy --activate`. Then `verify`, which warns when nobody can start it.
7. The Start right with `k2access.ps1 deploy RIGHTS confirm`. Use `Everyone` for an open demo.
8. A [browser check](../../k2-smartforms/references/project-browser.md) of each route, a decline and an empty request.

Remove in reverse order.

## Seed rows

```json
{"code":"LAB","rows":[
  {"object":"LAB_Job","match":["Title"],"as":"desk","values":{"Title":"Desk","Status":"Approved"}},
  {"object":"LAB_Line","match":["JobId","Item"],"values":{"JobId":"$desk","Item":"Frame","Amount":"640.00"}}]}
```

`match` names the fields that identify a row. An existing match is kept, so the script can run again. `as` stores the row's key and `$desk` reuses it. Omit keys that K2 supplies.

```powershell
./scripts/Invoke-K2SmartBoxSeed.ps1 Plan data.json
./scripts/k2env.ps1 invoke --name ENV --command ABSOLUTE_PATH/Invoke-K2SmartBoxSeed.ps1 Apply data.json seed.json confirm
```

K2 lists return columns under their display names. Map them back through the method's `ReturnProperties`, as this script does, before comparing by property name.

## Let approvers reach their tasks

When Forms are restricted by role, each approver role needs the page with the task list and the task Form, plus every View on both. Put the task list on its own page if the start page is only for requesters. `Set-K2RolePolicy.ps1 Plan` warns about an approver who cannot open a task list. The person who tests access needs an ordinary K2 account. One with unrestricted rights can prove nothing.

## One account in a demo

[Method grants](smartbox-methods.md) need three different accounts, none of them the deployment account. With one account, skip method and screen grants and assign tasks to `$originator`. Say in the handoff that roles are shown but not enforced. Do not design around grants that cannot be applied.
