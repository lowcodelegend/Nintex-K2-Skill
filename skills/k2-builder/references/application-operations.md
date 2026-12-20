# Individual application operations

Prefer [the qualification runner](benchmarks.md) for a new synthetic application. Use individual steps to pause for design review or reconcile an interrupted run. The order is significant. Do not combine separate runs to claim independent acceptance.

Use `& "$b/Invoke-K2Application.ps1" STEP @argsForApp` with a PowerShell hashtable containing `EnvironmentName` and `Directory`. Include `Accounts` for generation and for browser actions. Add `UseSavedSignIn=$true` only for approved saved sign-in. Use one private directory per application. A code has one live owner.

| Step | Additional arguments and effect |
|---|---|
| Generate | `-Brief FILE`. New directory only. Resolve the preset, generate the native solution, validate. No deployment. |
| Deploy | `-Confirm`. Reserve namespace, provision dependencies, publish, check roles and record deployed IDs. |
| Test | `-Evidence DIR/evidence -Confirm`. New evidence path. Creates records, exercises errors, performs real task actions on protected apps and checks persistent state. |
| Inspect | `-Evidence DIR/evidence`. Check both users, Runtime, Designer and stored state. On the styled register add `-Confirm` for temporary paging records. |
| Simulate | Optional, after native Inspect on protected records. `-Evidence DIR/evidence`. Read stored test documents, test simulated repositories and hosting in isolation. |
| Verify | `-Evidence DIR/evidence`. Verify current definitions, permissions, dependencies and stored state. Record local checksums. |
| Analyze | `-Evidence DIR/plan-native` or a fresh plan directory for the current wave. Call the local package planner and inspect the emitted inventory. |
| Style or Control | `-Evidence DIR/evidence -Confirm`. Only the next agreed wave. Back up, provision owned assets, reconcile, and check IDs and consumers. Repeat Inspect, Verify and Analyze before proceeding. |
| Retire | `-Evidence DIR/evidence -Confirm`. Destructive. Only for a verified matching trial with permission to remove it and its data. |

For an individual run use `Test-K2ApplicationEvidence.ps1 -Directory DIR -IndividualSteps`. This checks the individual receipts. It cannot establish release or independent provenance.

## Interrupted execution

1. Stop at the first uncertain operation. Look at the last completed step, partial receipt, project inventory and current versions. Keep the original receipt. Reconnect to the same two dedicated sessions and check the expected identities. Never infer success from an HTTP redirect or re-submit because an acknowledgement was lost.
2. Inspect the matching business key and operation receipt. For work, compare the launch reference, dispatch receipt, open task, assignment, decision and actual process report. Confirm before resuming any action which might duplicate a workflow. If `reviewer-trial.json` remains, check the one project role and follow `Invoke-K2ReviewerTrial.ps1` Restore before continuing. Never apply a competing role change.
   For a stopped transfer check the launch and active work in the **application** database against the native process, activity, destination, transfer mode, decision and close time. An application grant alone never moves the task. If K2 has already moved it, do not issue another redirect. If the original assignee still holds it, verify exactly one eligible assignment, all actors and the intended destination before allowing the pending action. A partial Share requires separate checks on both worklists. Preserve all receipts. No continuation can qualify a build.
3. Use `Test-K2RecordHistory.ps1` through `k2env.ps1 invoke` with `Verify DATA NEW-OUTPUT` for completed trials and `Deny DATA NEW-OUTPUT` for the independent nonmember checks. `Test-K2RecordState.ps1 Verify DATA EVIDENCE` writes the initial terminal inventory. Its `Retire` mode compares current data with that inventory without removing data. The matching register uses `Test-K2RegisterData.ps1 Check DATA TEST-RECEIPT`.
4. If only the last schedule read failed after all completed decisions, first reconcile workflow and stored state. After checking both accounts, `node "$formsScripts/record-journey.cjs" DIR ACCOUNTS DIR/evidence/schedule-recovery.json confirm schedule-read` repeats only that read. On authorized Retire, add `-Continuation schedule-recovery` for this separate receipt. A reviewed continuation after reconciling an interruption may also support Retire, Inspect, Style, Control or Verify in a development project, using its basename inside evidence. The tool checks both identities, ordered task events, actual workflow history and current SQL state. It never completes a qualification. Do not amend an incomplete browser receipt. Rebuild in a fresh namespace after a material repair.
5. A partial deployment, changed record, live task, changed control or unexpected consumer needs specific reconciliation. Preserve the namespace if cleanup is uncertain. Re-read environment availability after cleanup. Never delete a project based solely on its prefix.
