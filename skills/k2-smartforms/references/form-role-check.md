# Check the role before a Form loads

Use in every application with business roles. The Form asks which roles the caller holds before any other rule. Without a match it shows a refusal, stops and requests no business data. Content starts hidden, so a failed lookup also leaves the page closed.

```json
"application":{
  "roleAccess":{"smartObject":"LAB_CurrentRoles"},
  "forms":[
    {"name":"LAB.Home","allowedRoles":["*"]},
    {"name":"LAB.Approvals","allowedRoles":["LAB.Managers","LAB.Auditors"]}
  ]}
```

Once roleAccess is present every Form must declare allowedRoles. Use `["*"]` only for a page open to everyone, such as a landing page or role switcher. Include task Forms. Names must match what the lookup returns. Set `roleAccess.homeForm` to an open Form, so a refused page offers a way back. The refusal names roles without the app prefix.

| Lookup | Use | Settings |
|---|---|---|
| CODE_CurrentRoles | Real users with [K2 roles](../../k2-builder/references/native-access.md) | smartObject only |
| Generated EffectiveRoles | SQL app with the [demo role switcher](../../k2-builder/references/demo-personas.md) | smartObject only. The header shows the role |
| CODE_DemoRole | SmartBox app with the demo role switcher | method GetList, userProperty Operator, showCurrent true |

The lookup needs one row per role and no required inputs. Set userProperty only if the object holds rows for several users.

This check runs in the browser when the page opens. It does not replace Form Execute rights, SmartObject rights or SQL rules. A page already open keeps its content after a role change, so protected writes still need a server check. K2 can also complete a task without opening its Form. Tab captions stay visible on a refused tabbed Form.

Test each Form with an allowed role, a wrong role, no role and a direct link. Open a real task in the wrong role, and check that no business data arrives in the browser.
