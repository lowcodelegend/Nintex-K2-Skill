# Shared workspace and live role handoff

This fixture mirrors role membership into SQL. For new role-sensitive applications use [K2-managed access](native-access.md). SmartObject ACL readback does not prove direct method protection.

Start with [role access](role-access.md) on an isolated development profile. Add `-Adaptive` alongside `-RoleAccessFile` on Generate or Deploy. The shared entry is `CODE.Workspace`. Each direct role grants its own destination and the common workspace. Multi-role users see the union. The existing role pages remain available. This template does not add a workflow to claims.

## Native screen

The dedicated capture View uses roleMenu, a map of role keys to exact declared Form names. Each button is hidden initially. A single List call on initialization, refresh or save maps CanROLE outputs to controls and transfers their values to IsVisible and IsEnabled. The native Navigate action uses a validated HTTPS Runtime path. No label scripts or custom styling are needed.

Use the generated View and workspace.sql together. The procedure gets ConnectedUserFQN from K2. Only Requesters may read or save their own personal note. Check ownership, role and expected revision inside the transaction. The editable field demonstrates conditional write access. For different business fields adapt the command, output contract, bindings and tests together. Never put protected data in debug controls.

Access changes take effect on the next server operation. An idle page can retain previously rendered data. Refresh access discards unsaved text. If a requester loses that role but retains another, the stale save returns an explicit denied notice, clears the input and removes unavailable actions. A revision conflict throws. Losing the last role may block the entire Form or SmartObject. Verify fresh direct links in the same signed-in session. Neither a hidden control nor an empty page proves revocation.

## Replace one direct member

Use approved, verified FQNs. The script supports one existing direct user and one successor per project role. Groups, bulk edits, shared roles and multiple simultaneous transfers require separate design. From the builder directory run in PowerShell 7.

```powershell
$move=@{Directory=$dir;EnvironmentName='nintex-local';Role='Requester';From=$old;To=$new}
& ./scripts/Move-K2RoleMember.ps1 @move
& ./scripts/Move-K2RoleMember.ps1 @move -Mode Apply -Confirm
```

Plan validates the deployment and writes local planning files. Apply stages a manifest and journal under a directory lock. The store removes the outgoing entitlement first. The SDK checks role GUID, description and exact membership, updates the role and verifies readback. The script updates project receipts and verifies all ACLs including the outgoing account before granting the successor data access. Standard Reviewer transitions grant no high-value threshold. Keep local plans, receipts and completed journals private. Use a single trusted project directory and exclude other administrators from concurrent edits.

On interruption inspect the live role, store, task and files. Use `-Mode Resume -Confirm` with identical parameters after reconciliation. Never edit receipts to force completion. The operation spans services without a distributed transaction. K2 permission caches may lag. If the successor is not verified, keep the data gate closed. Unrestricted platform accounts are excluded from ordinary ACL assertions.

## Test a warm session

Use dedicated authenticated browsers with a synthetic requester who also retains Administrator. Choose a fresh workspace with an empty personal note. Ensure a different approved account is ready to receive Requester. Stage and revoke are test writes.

```powershell
$t=@{Manifest="$dir/claim-forms.json";Code=$code;Authentication='Attended';SessionName='attended-peer'}
$test='../k2-smartforms/scripts/Test-K2Runtime.ps1'
& $test @t -Journey workspace-stage -ExpectedRoles Requester,Administrator -Confirm
& ./scripts/Move-K2RoleMember.ps1 @move -Mode Apply -PauseAfterRevoke -Confirm
& $test @t -Journey workspace-revoke -ExpectedRoles Administrator -Confirm
& ./scripts/Move-K2RoleMember.ps1 @move -Mode Resume -Confirm
& $test @t -Journey workspace-check -ExpectedRoles Administrator
```

The deliberate pause leaves neither user authorized for the transferred data. The staged tab is identified in memory. Never reuse it after navigation or refresh. Verify SQL retained the previous revision and did not store the pending edit. Check the successor with workspace-check and their exact role list. For a normal transfer omit the pause.

## Pending workflow task

Use a separate [review-cycle](review-cycle.md) project with the project coordinator role as FirstReviewer and a different final destination. Use Get-K2ReviewTasks.ps1 through the validated profile. Confirm the instance, current owner, destination ID and item ID. Set Role to 'Case Coordinators' in the move arguments and supply -Instance, -Destination and -Item to both Plan and Apply. This mode expects exactly one available first review in the process. It updates the owned role, rereads the worklist, redirects only if the prior member still owns that exact item, then verifies one successor. A claim or completion can race the change. Stop and reconcile on ambiguity. Check the successor can act, the former owner has no matching task and the SQL stage advances once. No automatic watcher is installed.
