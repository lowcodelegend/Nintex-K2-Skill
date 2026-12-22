# One account, several demo people

Use only for a synthetic demo where one signed-in user should show every role. Default is off. Keep real accounts for departmental and production apps. This is simulated identity inside the application's own procedures. K2 still sees one user.

Set applicationDesign purpose demo, access roles, storage sql or smartbox-sql and roleSwitcher personas. Add this to k2-data-access.json. Both settings must be present.

~~~json
"demoPersonas":{"operators":"Presenters","startAs":"rowan","people":[
  {"key":"rowan","name":"Rowan Hale","title":"Requester","roles":["Requesters"]},
  {"key":"noor","name":"Noor Vale","title":"Reviewer","roles":["Reviewers"]}]}
~~~

Operators is a declared K2 role used only for switching. Omit startAs to start as the signed-in user. A persona has only its listed roles and never the operator's. The contract rejects native SmartBox permissions because they follow the real user.

## Generate and connect

Run scripts/New-K2PersonaSql.ps1 -Access k2-data-access.json -OutFile personas.sql, review it and add it to the owned SQL. Personas start disabled. A deployer runs SetDemoPersonas with Enabled 1 and the real TaskOperator. Never publish that procedure as a SmartObject.

1. Bind Caller to ConnectedUserFQN and Operators to the native K2 role result, as in [role methods](../../k2-sql-smartobjects/references/native-role-methods.md). Call ResolveActor first in every read and write. Keep the raw procedures private.
2. Pass each native role result through EffectiveRoster. Use Actor and the effective rosters for every owner, role, participation, list, count, export and file check. One path that still uses Caller shows the wrong person's data.
3. Load the actor with the page and return it as Expected on every write. Another tab may have switched person.
4. Store both Actor and Caller in history. Show them as "Name (demo persona), signed in as User".
5. Assign business work to a persona, then use ResolveTaskUser for the K2 task destination. Store the persona with the task. On completion compare the stored persona with Actor and the K2 task owner with Caller.
6. Keep workflow service calls on their real identity. Do not apply personas to them.

## Screens

Put a native drop-down bound to ListPersonas in the shared header. On change call SelectPersona, then reload the landing page so no earlier rows, files or flags remain. Hide it when the list is empty. Keep a visible "Demo persona" label. Take menu flags from the effective roles. Grant the operator Execute on every Form that a persona needs.

Show an application task list filtered by persona. The native K2 Worklist shows tasks for all personas, so leave it out of the persona journey or say what it contains.

## Verify

Run scripts/test-personas.ps1, adding -SqlServer for session-local checks. In the app use the operator for full journeys, denied reads and actions, a stale tab and each separation rule. Use a second real user for native Form and SmartObject denial, real task ownership, reassignment and a run with personas disabled. Never report persona results as proof of K2 authorization or separate sign-in.

Finish open persona work before disabling. Afterwards its tasks cannot be resolved until personas are enabled again. Before reusing the app outside a demo, remove the contract block, header control, procedures and synthetic history.
