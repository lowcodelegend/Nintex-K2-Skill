# Protected work and real K2 tasks

Use `workflow.kind = "dispatch"` for a protected operation whose current recipient and next assignment come from persisted business data. Prefer a straightforward K2 approval for a stable route with no cross-store requirements. For child workflow composition compare [stage routing](stage-routing.md) and [state dispatch](state-dispatch.md).

This pattern uses an [advanced SQL SmartObject](../../k2-sql-smartobjects/references/native-role-methods.md), a native workflow, a fixed task Form and an application audit trail. K2 owns assignment and task actioning. The application owns business eligibility and the resulting state. Keep role membership in K2. Design for separate commits.

## Contract

The [working trial](../../k2-builder/references/benchmarks.md) generates `dispatch.json`, `forms.json`, protected procedures and the access contract together. Match a workflow and Form to the actual SmartObject names and Runtime host. An illustrative workflow section follows.

```json
{
  "kind":"dispatch",
  "dispatch":{"smartObject":"EXP_Core_EXP_Dispatch","method":"Execute"},
  "userTask":{
    "name":"EXP.Review claim",
    "assignees":["$resolver"],
    "actions":["Confirm"],
    "requestIdParameter":"WorkId",
    "formUrl":"https://k2.example.test/Runtime/Form/EXP.Task/",
    "instructions":"Record your decision and confirm.",
    "notification":{"enabled":false}
  }
}
```

- Only the stored launch reference comes from the starting Form. The workflow supplies actual instance number, originator FQN, signal (`Start` or `Confirm`) and prior WorkId (zero on first call). The resolver reads the true connected principal independently. It accepts only the verified execution role and the exact persisted launch, origin, cycle and assignment.
- Return one scalar row with WorkId, Assignee and Finished. The workflow exits if finished. Otherwise it assigns a native task, passes the correlation key to the task Form and loops after Confirm. The protected Task read rechecks identity and assignment. Never derive a grant from a serial number, hidden field or URL parameter. Verify the real execution identity before provisioning. Keep Start, participation, assignment and technical reporting permissions separate.
- For approval, return, rejection or completion, the task Form records a validated intent against the current work revision **before** confirming. An unprepared direct Confirm cannot approve the business record. In this recipe it closes that assignment as reissued and creates new work. Preserve the reason, decision maker and task history. Revocation between intent and completion needs an explicit business rule and an acceptance test.
- A case snapshots its ordered template. Independent work gets a separate process. Open required tasks can block completion. Reopening starts a fresh cycle. In the synthetic recipe the operator acknowledges outstanding work after cancellation. Delegate and redirect are different operations. Reconcile the recorded eligible recipient with the native action and test old pages. Without `due`, overdue routing uses an explicit SDK step after the application authorizes escalation. The test outbox is local.

## Deadlines

Add `"due":{"clock":"elapsed"}` under `dispatch` for a native K2 deadline on every task, or use `working` for K2 working hours. The resolver then also returns `DueMinutes` as text, a whole number of minutes from now. On expiry K2 closes the task and calls the resolver with signal `Expired`. Return a new WorkId with its next deadline, or finish. One resolver can send a reminder first, then an overdue alert, then reissue with a long deadline. If a result was recorded before the timer, apply it instead of expiring. The old task link stops working, so check that in a trial.

## Findings from a live trial

- Prove the execution identity first. Have the resolver report the refused caller once in a development database, put that exact name in the Engine role and restore the plain message. Do not assume the K2 service account. An identity K2 cannot resolve leaves the role empty without an error. Retry the failed instance afterwards. It keeps its launch and creates one task.
- Do not advance the record revision for a first assignment, a reissue or a timer. The page reloads before K2 finishes, and the next click would be refused as out of date.
- Cancelling added work in the application leaves its K2 task in the list until someone redirects it or its deadline passes. Refuse the old link and use `due` so the process ends by itself.
- Parallel items for one record share a folio in the K2 task list. Show the item name in the application list and on the task Form.

## Uncertain outcomes

Check the committed launch, current assignment and prior decision first. Compare application receipts, actual K2 instances and reporting events. A lost reply from a decision needs the outstanding task and its business receipt reconciled. Continue only the missing action if the same authorized work is still live. Reuse a matching operation key solely where the command contract guarantees idempotency. An already-bound launch must never create a second assignment. Keep cancelled, transferred and reissued tasks in the audit. A deployment receipt alone cannot establish a working loop.

For a new target recheck resolver metadata, compiled task URL, workflow activation, deployment and execution identities, access, calendar, notification providers and recovery ownership. Validate package coverage in the receiving environment. See [stage composition](../../k2-builder/references/stage-composition.md).
