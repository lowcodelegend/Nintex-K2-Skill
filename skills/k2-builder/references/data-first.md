# Data-first access

Start during modelling, including data-only projects. Ask about uncertain security decisions that change the schema. Keep ordinary reference data simple. For a shared authenticated lookup use roles [], scope all and boundary Shared with read methods only. No owner column or K2 role is required. Review maintenance rights separately. For a personal app use roles [], scope owner and allow ["Owner"]. 

For a [dashboard](native-reporting.md), plan a caller-scoped aggregate and a filtered detail read for each useful grouping. Keep the category available as a typed field even if the visible list omits it. Check that each count matches the authorized record keys before styling.

Create k2-data-access.json beside the component manifests. With separate folders put a relative dataAccessManifest path in each component and the later native policy, all pointing to the same file. Prefer explicit references so a missing file fails validation. Adapt [the example](../assets/data-access.example.json) to actual system names and methods. It illustrates independent SQL and SmartBox checks. A Builder solution currently selects one backend. Keep only applicable objects.

## Decide before publishing

1. Record code, logical role suffixes and each object's stable key, storage and visibility. Use no environment GUIDs, user lists or grants at design time. List unresolved security decisions in deferred. Planning warns about them. Resolve before deployment. Future role GUIDs, Form names and navigation can wait without a deferred entry.
2. Use scope owner with a persisted labeled FQN for personal records. Populate on trusted creation and prevent reassignment through ordinary edits. Use partition for department or organization with a stable partition field and trusted entitlement check. Use parent with parent object name and foreignKey on lines, comments and attachments. Scope every child operation through its actual parent. Verify the relationship, prevent reparenting and index filters and joins. Include reports, counts and exports.
3. For each method record action, allow and applicable source states. Require both row scope and an allowed principal. Authenticated means any authenticated user. Owner requires matching persisted owner or trusted creation. Workflow represents separately authorized process execution. Use exact role suffixes for other principals. Model a reviewer queue with a different scope as a distinct protected endpoint. Record state when lifecycle restrictions apply. Check stage, destination, self-approval, revision and ownership atomically at execution.
4. Use ProtectedService for privileged operations. SQL requires serviceObject from verification.smartObjectServiceObjects and each protected method's caller input mapped to ConnectedUserFQN. SmartBoxDataAccess covers named-role reads on all rows or a partition. For personal rows, inherited scopes or restricted writes on SmartBox use a distinct protected facade with verified caller and close raw access. Prefer SQL when this cannot be proven. Inspect all published methods including generated CRUD.

For separation of duties, continuity or conflicts of interest use [participation rules](participation.md).

## Validate and hand off

Run Builder scripts/Test-K2DataAccess.ps1 -Path ./k2-data-access.json before Forms, accounts or a live target exist. Add -Stage SQL, SmartBox, Forms, Workflow or Policy and -Manifest FILE to check a consuming manifest. Add -RequireResolved to reject open decisions.

The PowerShell wrappers check linked contracts on plan, deploy and verify. Builder checks consistency across components. The Forms check covers explicit View bindings, default lists and selected methods. The workflow check covers the primary reference, status key, state field, status update and declared matrix and lifecycle calls. Inspect custom rules, lookup paths, imported JSON, task destinations, transition outcomes, execution identity and raw methods separately. Direct executables bypass wrapper checks.

When business roles are needed follow [native access](native-access.md). Bind logical roles to K2 GUIDs and grant Execute separately. Policy checks compare the data inventory, role sets, row scopes, partition field and applicable SQL bindings. Confirm effective SmartBox grants and associations in Management. Prove authorized and denied direct calls with separate identities, including stale tabs, alternate IDs, changed state and revocation. Static checks cannot establish live enforcement.
