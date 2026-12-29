# SmartBox method rights for a two-account pilot

For custom builds see [Queries](../../k2-smartbox-smartobjects/references/project-queries.md), [panels](../../k2-smartforms/references/smartbox-panels.md) and [workflow graphs](../../k2-workflows/references/smartbox-flow.md).

Use a single claimant and a separate reviewer. Link every specialist manifest with `"dataAccessManifest":"k2-data-access.json"`. The scoped synthetic project uses five logical role aliases. The operator resolves actual identities outside the design.

```json
{
  "schemaVersion":1,"code":"LAB","singleClaimantPilot":true,
  "roles":["Claimants","PolicyAdmins","Managers","Finance","Engine"],
  "objects":[
    {"name":"LAB_Job","key":"JobId","store":"SmartBox","boundary":"SmartBoxMethods","scope":"all","operations":[
      {"method":"GetList","action":"read","allow":["Claimants","Engine"]},
      {"method":"Load","action":"read","allow":["Claimants","Engine"]},
      {"method":"Create","action":"create","allow":["Claimants"]},
      {"method":"Save","action":"update","allow":["Claimants"]},
      {"method":"Delete","action":"delete","allow":["Claimants"]}
    ]}
  ],
  "reports":[{"name":"LAB_Cost","source":"LAB_Job","method":"List","sourceMethod":"GetList"}]
}
```

Include each actual SmartObject once. Declare only methods required by its consumers. Every capture command panel needs Load. Every workflow call needs Engine on that exact method, or GetList on a Query source. Readers of a projected Query need source GetList. Users with multiple roles receive the union. Role names in this contract have no application prefix. Use `$role:LAB.Managers` in task assignees. For Forms and Views, supply `screens.json` with `{"code":"LAB","grants":{"LAB.Home":["Claimants"],"LAB.My jobs":["Claimants"]}}` covering every Form and View. Method and screen grants are independent.

Check the union of each user's roles. The owner holds Claimants and PolicyAdmins. The reviewer holds Managers and Finance. Engine is the workflow account, which `k2env.ps1 detect-auth` reports. It is usually not the deployment account. `Set-K2SmartBoxMethods.ps1` warns when Engine differs from it. Start one workflow straight after `Apply` and read the stored result.

| Store | Check every method, including Load and GetList |
|---|---|
| Private draft, child lines and files | Owner edits. Engine reads for submission. No reviewer access, including through a Query source. |
| Submitted snapshot | Engine creates. Reviewers read this copy. Preserve actual File bytes when required. |
| Approval progress | Engine writes. Give each person who tracks progress a read route. Client fields cannot establish outcomes. |
| Questions and replies | Separate contributions when different people own the writes. |
| Policy history | Authorized editors append. Omit Save and Delete. Verify the [trusted editor](../../k2-smartbox-smartobjects/references/manifest.md#trusted-editor). |

Before finalizing, trace each review screen back through its Query to the store. Move review reads to the submitted copy if they would require raw draft access. Test direct Load and GetList as both users. A unique business key with atomic Create can prevent duplicate acceptance. Check retries and partial writes.

For each child, keep the foreign key on the data SmartObject and give the child its own method grants. With `SmartBoxMethods`, use `scope: "all"` and omit `parent` and `foreignKey` in the access file. Those fields mean inherited row authorization.

These grants cover whole objects. A protected service is needed for inherited row checks, multiple private claimants or a multi-object transaction. Validate with `Test-K2DataAccess.ps1 -Path k2-data-access.json -Manifest FILE -Stage SmartBox` and repeat for Forms and Workflow.
