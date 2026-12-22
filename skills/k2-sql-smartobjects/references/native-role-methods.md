# Guarded application procedures with K2 roles

Use for a **new, dedicated** SQL service when business actions require both live K2 membership and transactional row checks. Keep membership in K2 Management. Distinguish execution permission on the Form, the caller, business operations, record visibility and workflow handoff. For a simple owner-only app the trusted caller and procedure predicates can suffice. For an existing service preserve its contract and plan an explicit migration.

## Model before UI

1. Decide the row key, owner FQN including security label, protected relationships, permitted actors and states, revision and operation key. Add indexes for the actual predicates. Treat direct method calls as entry points. Reuse [the access contract](../../k2-builder/references/data-first.md) for List, commands, files, reports, work and any raw route. No default grants for unclassified objects.
2. Keep [K2 roles](../../k2-builder/references/native-access.md) scoped to the project. Create approved roles, capture the IDs and designate the membership administrator. Separate the engine from applicants and reviewers. Account for unrestricted accounts, service identities and overlapping roles.
3. Use [the Builder recipe](../../k2-builder/references/benchmarks.md) for a matching local synthetic app. Inspect `New-K2RecordData.ps1`, the generated `data.json` and `k2-data-access.json`, along with [the procedure templates](../../k2-builder/assets/records/queries.ps1). For other apps compose the same contracts in the specialist manifest. Do not copy sandbox identities, test clocks or broad service-account grants.

## SmartObject assembly

Under `k2.smartObjects` use `protectedService: true`, `createNew: true`, `updateExisting: false` and `deleteRemoved: false`. These are create-only. One declaration per exposed broker procedure. This extract illustrates an authorized List.

```json
{
  "nativeRoleMethods": [
    {"smartObject":"EXP_Core_EXP_Board","serviceObject":"EXP-Board","method":"List",
     "roles":{"AccessOwn":"EXP.Submitters","AccessReview":"EXP.Reviewers"}}
  ],
  "systemValueMappings": [
    {"smartObject":"EXP_Core_EXP_Board","method":"List","target":"Caller","value":"ConnectedUserFQN"}
  ]
}
```

- Use `List` for reads and `Execute` for commands. Verify the SQL broker's actual method and field metadata. Specify exactly the selected service objects in `verification.smartObjectServiceObjects`, disable automatic `smokeTestListMethods` and set the explicit expected count. Use a new project-prefixed database and service instance. Generated protected publication excludes raw CRUD and preserves a private `.protected.xml` and `.database-id`. Keep the receipts for Verify and reviewed removal. A confirmed cleanup with `--drop-database` renames them with a `.removed-` suffix so the same manifest can be deployed again.
- The advanced method runs native URM `User.GetRoleUserNames` for each **fixed** role and maps the resulting MultiValue to its `AccessName` text parameter. The SQL procedure takes `@Caller nvarchar(256)` and one `nvarchar(max)` envelope per role. Every returned row includes typed `MaskAccessName` outputs containing empty values, for example `CAST(N'<values/>' AS nvarchar(16)) AS MaskAccessOwn`. This prevents forwarding the role roster. Verify empty results separately. Keep Caller, role inputs and masks out of user inputs. File input/output names belong in `fileInputs` and `fileOutputs` on the selected method.
- Match full identities in the XML values as in [security.sql](../../k2-builder/assets/records/security.sql). Missing role or malformed input gives no grant. Filter **before** joins, TOP, summaries and paging. Protect every child by the parent. Recheck relevant state and revision inside the write transaction. Validate idempotency keys against actor, action and content. Roll back on rejection. Only the verified engine may invoke [dispatch](../../k2-workflows/references/work-dispatch.md).
- Protect direct database, service definition, SmartObject design and alternative procedure access. A direct SQL caller with arbitrary EXECUTE could supply role inputs. Enforce least privilege on these paths. URM is read before the SQL call. Group expansion, caching and concurrent membership changes need target-specific tests. A strict atomic cross-system revocation guarantee may require a separately reviewed service.

## Prove the boundary

Inspect deployed URM bindings, fixed role names, caller mapping, output masks and complete method inventory. Test zero, one and multiple rows, spoofed input, changed membership from an open page, forbidden operations, competing updates and prior-task reuse. Reconcile K2 history with the database. Document any group resolution and revocation delay. For promotion keep schema, grants, roles, service bindings, engine identity and manual checks in the release plan. No custom broker is required by this recipe.
