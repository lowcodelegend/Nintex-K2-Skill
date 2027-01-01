# Other K2 work

| Need | Read |
|---|---|
| First connection, more servers, short codes | [environment profiles](environment-profiles.md), [reuse and naming](environment-reuse.md) |
| Look up manifest fields | [field lookup](manifest-lookup.md) |
| Unclear scope, several apps or stages | [discovery](composition.md), [prototype slices](prototype-slices.md), [build waves](view-waves.md), [stages](stage-composition.md) |
| SQL, brokers or several specialists in one solution | [solution manifest](solution-manifest.md) with `k2build.ps1`, [data contracts](contracts.md), [presentation](presentation-contracts.md), [workflow routing](workflow-contracts.md) |
| Limit who may read or write | [access first](data-first.md), [method rights](smartbox-methods.md), [K2 roles](native-access.md), [changing roles](adaptive-access.md), [older fixtures](role-access.md), [participation](participation.md) |
| Page design | [layouts](gallery.md), [record workspace](record-experience.md), [lists and editors](../../k2-smartforms/references/list-experience.md), [charts](native-reporting.md), [About page](about.md) |
| Files and external hosts | [documents and hosting](documents-and-hosts.md), [packaged style files](../../k2-style-profiles/references/packaged-assets.md) |
| Ready-made applications | [SmartBox expenses](smartbox-expenses.md), [register, SQL expenses, investigation](benchmarks.md), [SQL service desk](service-case.md) and its [operations](case-operations.md), [quotations](quotation.md), [baskets](quote-basket.md), [claims](claims.md), [review cycles](review-cycle.md), [Meridian](meridian.md) |
| Demo people | [personas](demo-personas.md) |
| Run and hand over | [operations](application-operations.md), [handoff](deployment-handoff.md), [browser sign-in](../../k2-smartforms/references/saved-sign-in.md), [browser checks](../../k2-smartforms/references/project-browser.md) |
| A project that lasts | [skill feedback](skill-feedback.md) |

## For every route

- Run `k2env.ps1 validate` first. Call specialist tools through `k2env.ps1 invoke --name ENV --command ABSOLUTE_SCRIPT ...`, which supplies the stored credential. Keep secrets out of files and logs.
- Reserve a unique 3–4 letter code and start every name with it. Inspect an existing solution and extend it in place. Preserve manual edits and shared items.
- Validate, plan, then deploy with authorization. Inspect partial writes before you resume. Never write to K2 system tables.
- Use SmartBox unless the data needs transactions, foreign keys or joins. Then use SQL. Respect a named backend.
- Separate management, Runtime and database identities. Stop on a rejected sign-in.
- Removal needs `cleanup ... -Confirm`, in reverse order. Dropping a database needs its own permission.
