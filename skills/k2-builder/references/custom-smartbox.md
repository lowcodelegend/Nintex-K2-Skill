# Build a custom SmartBox application

Use this route for a new application with native storage, a workflow and custom Forms.

## Write files early

Settle the design choices first. Then write two files before reading further guides:

- `PROGRESS.md`: code, decisions, files written, what is deployed and the next step. Update it after each step below. Trust it over memory after a long session or a context summary.
- `data.json`: a draft data manifest. Validate it and correct it as you learn more.

Read each specialist guide when its step starts. Work only from this project's files. Another application's folder is not evidence.

## Start from the approval example

`scripts/copy-example.ps1 -Name smartbox-approval -Destination NEW_DIRECTORY` copies a complete equipment request application. Its Forms, queries, workflow, seed rows and Start right validate together. Change the code, names and fields. The example assumes integrated sign-in, so first set the `k2` block in every manifest from `k2env.ps1 show --name ENV --output json` (host, port, integrated, securityLabel, userName, passwordEnvironmentVariable). Keep these rules:

- The workflow loads the record and continues only from `Draft`. A repeat or late start ends without a task.
- A Query counts priced lines before the first task. An empty request returns to Drafts with a note.
- The limit is a row in the policy object, compared in a Query. A total equal to the limit goes to Finance.
- Submit is available without saving a draft. Drafts and submitted requests are separate lists, so a submitted request opens read-only.
- Approvers see the header, every line and the attached file.
- Status text is written only by the workflow, apart from `Draft` on Create. After Submit, do not refresh the drafts list: K2 updates the status a moment later, so the submitted request would still show as a draft.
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
