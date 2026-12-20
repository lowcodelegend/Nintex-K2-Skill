# Claims development fixture

For transactional line replacement, isolation and dispatch recovery use PowerShell 7 from this skill. Choose a fresh code, an empty new path and a validated local environment. Generate for review first. Deploy uses a separate fresh directory.

```powershell
./scripts/new-claim-service.ps1 -Code CLM -EnvironmentName nintex-local -Directory "$HOME/CLM-Review" -Mode Generate -ReviewTest
./scripts/new-claim-service.ps1 -Code CLM -EnvironmentName nintex-local -Directory "$HOME/CLM-Test" -Mode Deploy -ReviewTest -Confirm
```

The local SQL fixture separates CLM.ClaimStore from the CLM.Claims procedure facade. Publish only the nine procedures. Review database access and restrict direct SQL access. Preserve ConnectedUserFQN mappings and reject client-supplied identities. The desk displays queues. Supply 1–100 line objects with exactly quantity and price as JSON numbers. Use positive whole quantities and positive prices with at most two decimal places. Avoid quoted prices, exponent notation, duplicate keys and client totals. SaveDraft replaces lines, recomputes totals and enforces revisions. Retain the same request GUID and payload after an uncertain reply. Raise exceptions on all rejections. Honor the broker's ambient transaction. Test stale edits, duplicates, invalid totals and ownership.

Run SDK scripts via `scripts/k2env.ps1 invoke --name ENV --command ABSOLUTE_SCRIPT` followed by the arguments below. Use absolute manifest paths. Keep identity files and receipts private.

- `test-claim-service.ps1 CLAIM_SQL_JSON confirm` writes synthetic rows. Test two distinct signed-in accounts for cross-owner reads and writes. Keep files quarantined until a trusted verdict. A PDF prefix and size check cannot establish safety. No scanner ships here.
- `-ReviewTest` adds a synthetic stage, Start and View Participate for its test originator. Use a separate owner, enroll the assigned test reviewer with the correct threshold in claims.Reviewer and submit a synthetic claim. Run `test-claim-dispatch.ps1 ACCESS_JSON ID Start confirm` once. This deliberately stops before binding. Run Recover twice to prove one matching process, then Approve or Reject and check both systems. Stop on ambiguity. This is an attended SDK exercise. Production needs a monitored dispatcher and task UI.
- `Set-K2ArtifactExecute.ps1 Inspect FILE` reads a local manifest with k2, code and execute containing kind (Form or View), name, id (GUID), user (FQN) and effect (Grant or Deny). Apply with trailing confirm, Verify in both browsers, then Undo with confirm for temporary changes. Check content even on HTTP 200. Enforce row access separately.

For an interrupted decision run `test-claim-dispatch.ps1 ACCESS_JSON ID RecoverDecision confirm`. This never executes a task. It requires exactly one completed Process_Instance and Activity_Instance_Destination for the saved ID, matching folder, name, folio, originator, reviewer, activity and action. Missing history or ambiguity stops recovery. Never infer success from a missing task. Use before deleting workflows.

To test, append `interrupt` after `Approve confirm` or `Reject confirm`. Expect SQL Review before recovery and one revision increment across two recoveries. A private claims.Outcome row binds the action to that revision. Keep RecordOutcome restricted to the trusted dispatcher. Verify the reviewer identity and threshold again on the public Decision call. This recipe assumes one stage and the test originator as reviewer. Existing projects require a reviewed migration of Outcome, RecordOutcome and Decide plus reporting rights.

For teardown verify zero active instances and dependencies, retire owned workflow, Forms and SQL facade, then check store-id.txt against the exact private database service_broker_guid before separately retiring the owned store and releasing the code. Reconcile partial deployments before retries.
