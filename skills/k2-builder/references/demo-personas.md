# One account, every demo role

Use only for a synthetic demo where one signed-in user should show every role. The switcher is off unless requested. Keep real accounts for departmental and production apps. This is simulated identity inside the application. K2 still sees one user.

Set applicationDesign purpose demo, access roles and roleSwitcher roles. Any storage except existing works. Add this to k2-data-access.json. Both settings must be present.

~~~json
"demoPersonas":{"operators":"Presenters"}
~~~

That is enough. The header offers each business role in the contract, in order. Operators is a declared K2 role used only for switching. It and Engine never appear.

## Choose the roles first

The switcher shows how the app changes with fewer or more rights. Offer roles, never individuals.

- Aim for three to five, from least to most access. Typically requester, worker, decision maker, administrator.
- Merge jobs that would see the same pages. Merge the K2 roles too, and filter each page to its own record type.
- Keep two roles when one person must not do both, such as a decision and its appeal.
- Give each role different pages, figures or actions, and work waiting in the sample data. If switching changes nothing visible, merge the role.
- Everyone else in the story, such as a witness or other requesters, is sample data.
- Never add a numbered second person to show ownership or separation. Prove those rules in SQL tests, with extra stand-ins only in the test database.

Each role has its own stand-in identity, so self-approval rules, personal lists and history behave as they would with separate users. A stand-in has only its own role and never the operator's.

| Option | Use | Default |
|---|---|---|
| labels | Shown names, e.g. `{"Reviewers":"Department manager"}` | Role name |
| second | Only when the user asks to act as two people in one role. `["Reviewers"]` adds "Reviewers 2". Validation warns | None |
| startAs | Shown role to open with | First role |
| includeSelf | Also offer the signed-in user, who may hold every role. It hides the role differences, so use it for setup | false |
| people | Named characters in place of roles, each with key, name, title and roles. One person may hold several | Omit |

Prefer roles. Below, persona means whichever stand-in is selected.

| Records | Who applies the persona | What the demo shows |
|---|---|---|
| Protected SQL or service | The server, on every call | Rules hold on lists, direct links, files and writes |
| Native SmartBox | The screens, by filtering | Each role's pages, lists and tasks. The Form refuses a wrong role, but SmartObject methods still accept the operator |

A mixed app may use both. Validation prints which SmartBox objects are filtered and which show every row. That is a notice and never blocks the build. Choose SQL when the demo must prove a refusal live.

## Protected SQL or service

Run scripts/New-K2PersonaSql.ps1 -Access k2-data-access.json -OutFile personas.sql, review it and add it to the owned SQL. Personas start disabled. A deployer runs SetDemoPersonas with Enabled 1 and the real TaskOperator. Never publish that procedure as a SmartObject.

1. Bind Caller to ConnectedUserFQN and Operators to the native K2 role result, as in [role methods](../../k2-sql-smartobjects/references/native-role-methods.md). Call ResolveActor first in every read and write. Keep the raw procedures private.
2. Pass each native role result through EffectiveRoster. Use Actor and the effective rosters for every owner, role, participation, list, count, export and file check. One path that still uses Caller shows the wrong person's data.
3. Load the actor with the page and return it as Expected on every write. Another tab may have switched role.
4. Store both Actor and Caller in history. Show only the Actor on screen, exactly as a real user would appear. Keep Caller for audit reads.
5. Assign business work to a persona, then use ResolveTaskUser for the K2 task destination. Store the persona with the task. On completion compare the stored persona with Actor and the K2 task owner with Caller.
6. Keep workflow service calls on their real identity. Do not apply personas to them.

## Native SmartBox

No SQL or script is needed. Add one small object to remember the selected role between pages.

1. Put the operator in every business role, since K2 checks the real user. Assign workflow tasks to the operator.
2. Add a Text field to each object that differs by role, such as AssignedTo, and store the shown role name. Map it in the contract, for example `"filterBy":{"LAB_Job":"AssignedTo"}`. The SmartBox check confirms that the field exists.
3. Add CODE_DemoRole with a required Text key `Operator` (256) and a required Text `Name` (100). Set `roleAccess` to it as in the [Form role check](../../k2-smartforms/references/form-role-check.md) and give every Form its allowedRoles.
4. Build one open "View as" page with a button per role. `$user` is the signed-in user. Use fixed role names in Create, because native Delete resets the panel's controls. dlbSwitch is a hidden variable with defaultValue `ready`.

~~~json
{"source":"Init","steps":[{"view":"LAB.Role choice","method":"Load","inputs":{"Operator":"$user"},"outputs":{"Name":"txtRole"}}]},
{"source":"btnManager","required":["dlbSwitch"],"guidance":"Reload this page.","steps":[
  {"view":"LAB.Role choice","method":"Delete","inputs":{"Operator":"$user"}},
  {"view":"LAB.Role choice","method":"Create","inputs":{"Operator":"$user","Name":"#Department manager"}}],
 "transfers":{"txtRole":"#Department manager","dlbSwitch":"#ready"}}
~~~

5. Give each role its own landing page and real scope. Usually staff see their own rows with `"AssignedTo=#Officer"` and a manager sees all with `""`.
6. Save the shown role name with each action, next to a [trusted editor](../../k2-smartbox-smartobjects/references/manifest.md#trusted-editor) field for the real user.
7. Filter counts and charts the same way. For a Query use its parameter. Leave unfiltered objects for data everyone may see. In a mixed app use the server's choice from ListPersonas instead of a second object.

## Where the switch happens

Business rules keep asking "which roles does this user hold?". Only the answer changes, in two places.

| Role check | Native source | Switched source |
|---|---|---|
| Protected procedures | Native roster per role | EffectiveRoster, with Actor |
| Menus, buttons and tabs | [CODE_CurrentRoles](native-access.md) | The generated EffectiveRoles procedure, which returns the same Name list |

Bind EffectiveRoles through [nativeRoleMethods](../../k2-sql-smartobjects/references/native-role-methods.md), with AccessOperators and one Access input per role. Ordinary users, and everyone while the switch is disabled, get their native K2 roles. Every Form then uses the same answer in its [role check](../../k2-smartforms/references/form-role-check.md), including a task opened from the native K2 Worklist. K2's own Execute rights on Forms, Views and SmartObjects always follow the real user and cannot be switched. Never change real role membership to simulate a switch.

Changing the role answer alone is not enough. Ownership and self-approval rules also need the Actor.

## Screens

The switcher in the shared header is the only sign of a demo. Never put "viewing as", "demo" or "signed in as" text in records, history, panels or messages.

For server personas bind a header drop-down labelled "View as" to ListPersonas. Its `onChange` [panel rule](../../k2-smartforms/references/smartbox-panels.md) calls SelectPersona, then navigates to the landing page so no earlier rows, files or flags remain. Set `current` on the rule, because K2 also fires a change when the page fills the list. Hide it when the list is empty. Give an application administrator role its own Settings page. Grant the operator Execute on every Form that a persona needs.

Show an application task list filtered by persona. The native K2 Worklist shows tasks for all personas. Opening one in the wrong role is refused by the Form role check. Keep task names neutral, because they are always visible.

## Verify

Run scripts/test-personas.ps1, adding -SqlServer for session-local checks. Open Home in every role and compare them side by side. No role should show only zeros or empty lists. In the app use the operator for full journeys, denied reads and actions, a stale tab and each separation rule. Use a second real user for native Form and SmartObject denial, real task ownership, reassignment and a run with personas disabled. Never report persona results as proof of K2 authorization or separate sign-in. For native SmartBox describe the result as filtered screens.

Finish open persona work before disabling. Afterwards its tasks cannot be resolved until personas are enabled again. Before reusing the app outside a demo, remove the contract block, header control, procedures and synthetic history.
