# One account, every demo role

Use only for a synthetic demo where one signed-in user should show every role. The switcher is off unless requested. Keep real accounts for departmental and production apps. This is simulated identity inside the application. K2 still sees one user.

Set applicationDesign purpose demo, access roles and roleSwitcher roles. Any storage except existing works. Add this to k2-data-access.json. Both settings must be present.

~~~json
"demoPersonas":{"operators":"Presenters"}
~~~

That is enough. The header offers each business role in the contract, in order. Operators is a declared K2 role used only for switching. It and Engine never appear.

Each role has its own stand-in identity, so the app sees a requester and a reviewer as different people. Self-approval rules, personal lists and history then behave as they would with separate users. A stand-in has only its own role and never the operator's.

| Option | Use | Default |
|---|---|---|
| labels | Shown names, e.g. `{"Reviewers":"Department manager"}` | Role name |
| second | Roles needing another person, e.g. `["Reviewers"]` adds "Reviewers 2" for a second opinion or an appeal | None |
| startAs | Shown role to open with | First role |
| includeSelf | Also offer the signed-in user, who may hold every role. It hides the role differences, so use it for setup | false |
| people | Named characters in place of roles, each with key, name, title and roles. One person may hold several | Omit |

Prefer roles. Add people only when the walkthrough depends on characters. Below, persona means whichever stand-in is selected.

| Records | Who applies the persona | What the demo shows |
|---|---|---|
| Protected SQL or service | The server, on every call | Rules hold on lists, direct links, files and writes |
| Native SmartBox | The screens, by filtering | Each role's lists, tasks and buttons. A direct link still opens for the operator |

A mixed app may use both. Validation prints which SmartBox objects are filtered and which show every row. That is a notice and never blocks the build. Choose SQL when the demo must prove a refusal live.

## Protected SQL or service

Run scripts/New-K2PersonaSql.ps1 -Access k2-data-access.json -OutFile personas.sql, review it and add it to the owned SQL. Personas start disabled. A deployer runs SetDemoPersonas with Enabled 1 and the real TaskOperator. Never publish that procedure as a SmartObject.

1. Bind Caller to ConnectedUserFQN and Operators to the native K2 role result, as in [role methods](../../k2-sql-smartobjects/references/native-role-methods.md). Call ResolveActor first in every read and write. Keep the raw procedures private.
2. Pass each native role result through EffectiveRoster. Use Actor and the effective rosters for every owner, role, participation, list, count, export and file check. One path that still uses Caller shows the wrong person's data.
3. Load the actor with the page and return it as Expected on every write. Another tab may have switched role.
4. Store both Actor and Caller in history. Show them as "Department manager (demo), signed in as User".
5. Assign business work to a persona, then use ResolveTaskUser for the K2 task destination. Store the persona with the task. On completion compare the stored persona with Actor and the K2 task owner with Caller.
6. Keep workflow service calls on their real identity. Do not apply personas to them.

## Native SmartBox

No SQL, script or extra object is needed.

1. Put the operator in every business role, since K2 checks the real user. Assign workflow tasks to the operator.
2. Add a Text field to each object that differs by role, such as AssignedTo, and store the shown role name. Use a second stand-in where two people share a role. Map it in the contract, for example `"filterBy":{"LAB_Job":"AssignedTo"}`. The SmartBox check confirms that the field exists.
3. Give each role its real scope. Usually staff see their own rows and a manager sees all. A drop-down can only match one value, so use one button per role in a Load panel, each with its own refresh. Show the current role in a read-only box.

~~~json
{"rows":[{"cells":[
  {"name":"txtRole","kind":"TextBox","label":"Viewing as","readOnly":true},
  {"name":"btnOfficer","kind":"Button","style":"normal","label":"Officer"},
  {"name":"btnManager","kind":"Button","style":"normal","label":"Department manager"}]}],
 "rules":[
  {"source":"Init","transfers":{"txtRole":"#Officer"},"refresh":{"LAB.Jobs list":"AssignedTo=#Officer"}},
  {"source":"btnOfficer","transfers":{"txtRole":"#Officer"},"refresh":{"LAB.Jobs list":"AssignedTo=#Officer"}},
  {"source":"btnManager","transfers":{"txtRole":"#Department manager"},"refresh":{"LAB.Jobs list":""}}]}
~~~

4. Clear any open record on Switch. Save the shown role name with each action, next to a [trusted editor](../../k2-smartbox-smartobjects/references/manifest.md#trusted-editor) field for the real user.
5. Filter counts and charts the same way. For a Query use its parameter. Leave unfiltered objects for data everyone may see.
6. Keep one Form with tabs where possible, because the choice is held on the Form. In a mixed app use the server's choice from ListPersonas instead of a second drop-down.

## Where the switch happens

Business rules keep asking "which roles does this user hold?". Only the answer changes, in two places.

| Role check | Native source | Switched source |
|---|---|---|
| Protected procedures | Native roster per role | EffectiveRoster, with Actor |
| Menus, buttons and tabs | [CODE_CurrentRoles](native-access.md) | The generated EffectiveRoles procedure, which returns the same Name list |

Bind EffectiveRoles through [nativeRoleMethods](../../k2-sql-smartobjects/references/native-role-methods.md), with AccessOperators and one Access input per role. Ordinary users, and everyone while the switch is disabled, get their native K2 roles. K2's own Execute rights on Forms, Views and SmartObjects always follow the real user and cannot be switched. Never change real role membership to simulate a switch.

Changing the role answer alone is not enough. Ownership and self-approval rules also need the Actor.

## Screens

For server personas put a native drop-down bound to ListPersonas in the shared header. On change call SelectPersona, then reload the landing page so no earlier rows, files or flags remain. Hide it when the list is empty. Label it "View as" and mark it as a demo control. Give an application administrator role its own Settings page. Grant the operator Execute on every Form that a persona needs.

Show an application task list filtered by persona. The native K2 Worklist shows tasks for all personas, so leave it out of the persona journey or say what it contains.

## Verify

Run scripts/test-personas.ps1, adding -SqlServer for session-local checks. In the app use the operator for full journeys, denied reads and actions, a stale tab and each separation rule. Use a second real user for native Form and SmartObject denial, real task ownership, reassignment and a run with personas disabled. Never report persona results as proof of K2 authorization or separate sign-in. For native SmartBox describe the result as filtered screens.

Finish open persona work before disabling. Afterwards its tasks cannot be resolved until personas are enabled again. Before reusing the app outside a demo, remove the contract block, header control, procedures and synthetic history.
