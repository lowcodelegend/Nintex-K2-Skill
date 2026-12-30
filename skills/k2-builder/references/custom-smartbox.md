# Build a custom SmartBox application

Use this route for a new application with native storage, a workflow and custom Forms.

## Think the work through first

Do this now, before you open another guide, an example or an asset folder. Those explain K2, not this business. The request is short and leaves out what anyone doing the work would expect. Answer in `PROGRESS.md`, in this order:

1. **People.** Who does the work, who decides, who runs the app and who only looks something up? What brings each of them here?
2. **Their work.** Walk through it as each person, once when all goes well and once when plans change. What do they see first? What do they choose, and from what? How do they notice that something waits for them? How do they learn the outcome and find it again later?
3. **What keeps it running.** The app relies on lists, limits and settings that the main work does not create. Who adds, changes and retires them, without touching what past records show?
4. **Pages.** Derive them from 1 to 3, not from the objects, workflows or pieces. Keep together what one person does in one sitting. For each job write the clicks from that person's first page to the result and back, naming the tab, button or row. Keep upkeep apart from daily work and limit it to the people responsible. Show the same menu throughout, or a clear way back. A page may have no link on purpose, such as one opened from a task or a message. Say which and why. See [where a feature belongs](application-pages.md).
5. **Data.** What must be recorded about each thing, and what would someone ask about it months later? What has many of something else? Store them as their own records. Let the app total them. Who did what, when and why? Which rules need a stored limit, count or date?

Then read the plan back as each person. Can whoever decides do so from that page alone? Does every action in the request have a page and a button? It is not finished while someone has to know an address, remember a number or ask a colleague what to do next. Add only what this work would miss, and write down what you leave out and why.

Now write `data.json` from the plan and validate it. A short request leaves the fields to you. It does not ask for the fewest. Add a field only if a page, a rule or a report uses it. Name fields, statuses, pages and tabs in the words of this business. If the result has the same fields as an example, look at the answers again.

Keep code, decisions, deployed items and the next step in `PROGRESS.md`. Trust it over memory after a long session or a context summary. Read each specialist guide when its step starts. Work only from this project's files. Another application's folder is not evidence.

## Use the pieces for K2 mechanics

Each file in `assets/pieces` is a small manifest that validates by itself. It shows how K2 does one thing, with as few fields as possible. Take the rule structure, not the design or wording.

| Need | Piece |
|---|---|
| Save and reopen a draft | `save-draft.json` |
| Enter several child rows with a file, saved with their parent | `lines-with-file.json` |
| Create a record and start its workflow | `start-workflow.json` |
| Approve or decline a task | `decide-task.json` |
| Load, guard against a repeat start, assign, record the outcome | `guarded-flow.json` |
| Data, queries that filter, count or compare with a stored limit, method access, Start right | `data.json`, `queries.json`, `k2-data-access.json`, `rights.json` |
| Role for task assignees | `role.json` |
| Marker beside `data.json` that the query script requires | `trial.json` |

Set the `k2` block in every manifest from `k2env.ps1 show --name ENV --output json` (host, port, integrated, securityLabel, userName, passwordEnvironmentVariable). Keep these rules:

- The workflow loads the record and continues only from its starting status. A repeat or late start ends without a task.
- Check on the server what the rules depend on, such as child rows, limits or remaining places. Hand an incomplete record back with a note.
- Keep a limit as a row, compared in a Query. Decide what an exact match does. When the workflow checks the limit again later, leave the record itself out of the count. Test a request that uses exactly what is left.
- Let people submit without saving first. A submitted record opens read-only.
- Whoever decides sees the record, every child row and attached files.
- Only the workflow writes status after the first save. It does so a moment after Submit, so do not refresh a list of drafts then.
- Let people choose what the app already stores. Never ask for an ID or for details the record can supply. For a few fixed values use a DropDown. For a short set of stored records use a DropDown with `lookup`, otherwise a searchable list on the same page that fills the fields from the chosen row. Take the person from `$user` and count child rows.
- Task assignees are `$originator` or `$role:CODE.Role`. Use a role of the application, not a person.

## Deploy in this order

`k2build` does not deploy project queries, seed rows or Start rights. Run the specialist scripts through `k2env.ps1 invoke`, and verify each step before the next:

1. Reserve the code, then deploy the data with `k2smartbox.ps1`.
2. [Queries](../../k2-smartbox-smartobjects/references/project-queries.md) with `Invoke-K2SmartBoxQueries.ps1`.
3. Demo rows with `Invoke-K2SmartBoxSeed.ps1`.
4. The [Style Profile](../../k2-style-profiles/SKILL.md) and its hosted files, so Forms are created with it once. A custom profile styles every page, not only a header or sidebar.
5. Forms with `k2forms.ps1`. First read the pages in your plan again, and build those. When K2 forces a change, change the plan too.
   Create every role a task uses with `k2access.ps1 ensure-role` before the workflow.
6. The workflow with `k2wf.ps1 deploy --activate`. Then `verify`, which warns when nobody can start it.
7. The Start right with `k2access.ps1 deploy RIGHTS confirm`. Use `Everyone` for an open demo.
8. Start one workflow and read its record as the approver will see it, with `Test-K2ApprovalRecord.ps1 forms.json "CODE.Task form" KEY`. It is read-only and marks blanks, bare IDs and raw dates. It also notes related rows missing from the page. A passed deployment does not show these. Store or load names, not only keys. Give each task a title that identifies its record (`FolioText`).
9. A [browser check](../../k2-smartforms/references/project-browser.md) of each planned route, starting on the person's first page and using only its clicks. Add a decline and an empty request. Then read the request again, sentence by sentence, and find each thing it asks for on a page. Build what is missing. Defaults fill gaps in a request, they do not remove parts of it.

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

## Leave data rights open unless the request limits them

K2 runs workflow steps as its own account, which is usually not the deployment account. `k2env.ps1 detect-auth` shows it as `Workflow account`. New SmartBox objects are open, so workflows work without extra grants. Any grant closes an object to everyone who is not listed. Before the first grant, by script or by hand, list this account for every object and query source the workflow uses. Then start one workflow and read the stored result before you continue. The setting can be out of date, so that start is the proof.

## One account in a demo

[Method grants](smartbox-methods.md) need three different accounts, none of them the deployment account. With one account, skip method and screen grants and assign tasks to `$originator`. Say in the handoff that roles are shown but not enforced. Do not design around grants that cannot be applied.
