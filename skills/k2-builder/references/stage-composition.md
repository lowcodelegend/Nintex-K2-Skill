# Process and capability choices

Use none for maintenance. Use simple for a conventional workflow and tracked when a business status or history matters. Prefer the existing review cycle for correction and resubmission. Introduce stage data only for independently managed business phases. A stage may contain many engine tasks or an entire child workflow.

## Configured and dynamic cases

- Store stage definition, order, responsible role, workflow reference, default duration and optionality. Create independent case-specific instances at entry. Carry the selected metadata, actual dates, status, outcome and process correlation. Keep workflow task decisions and destinations under K2 control.
- For configured cases follow a known route. For dynamic cases choose the next pending stage from persisted case data after each child. Do not rely on a fixed branch sequence. Restrict workflow selection to reviewed references. Check live child input, completion and rework contracts in [workflow guidance](../references/workflow-contracts.md).
- On insertion verify authority and case state at the service boundary. Validate the anchor, require a reason and operation key, insert an instance of an allowed stage, preserve the active workflow and audit the change. Keep other cases and definitions untouched. Reject stale writes and duplicate operations. Use a transactional boundary where concurrency requires it. Verify cancellation, completed anchors, retries, delegation and invalid IDs.
- scripts/Resolve-K2Stage.ps1 is a deterministic sequential test model. Pass State and Command objects as in scripts/test-composition.ps1. It does not persist, authorize, dispatch live tasks or implement parallel execution. Use the workflow skill to implement and verify the actual graph. For parallel stages define fan-out, completion and cancellation semantics separately.

For live child tasks, insertion, one additional task and reconciliation checks see [the synthetic single-writer benchmark](prototype-slices.md). Do not expose its test coordinator or shared data to application users.

## Add only selected functions

| Function | Required checks |
|---|---|
| Drafts and correction | Save without Start, submit once, return with reason and resubmit through the correct process |
| Comments and history | Parent-scoped reads, trusted actor and time, append-only decisions |
| Attachments | Follow [document guidance](documents-and-hosts.md) including failure recovery |
| Participants | Separate visibility from task authority and check revocation |
| Ad-hoc work | Trusted creator, actual engine task, correlation, completion and cancellation |
| Notifications | Resolve authorised recipients and safe links, avoid duplicate sends and suppress in fixtures |
| SLA and escalation | Business calendar, due dates, reminders, reassignment and closure |
| Reopening | Explicit transition and preserved prior outcomes |

Use existing specialty generators when their contracts match. Check missing capabilities before promising end-to-end generation.

## Native workflows with protected application data

Choose [the protected presets](benchmarks.md) when their policy matches. A user command checks the current caller, roles, record visibility, revision and operation key. The SQL action records intent. A native Start or Confirm moves the corresponding K2 work. A [dispatch method](../../k2-workflows/references/work-dispatch.md) restricted to the workflow principal reconciles process, launch and work IDs with the application receipt. A Confirm without authorized business intent reissues work. Recheck current roles before accepting an intent. The two systems commit separately. Never promise distributed atomicity or repeat an uncertain start blindly.

The case sequence uses one K2 process per cycle with a resolver loop. Each independent review receives its own correlated process. Next-cycle definition changes leave active instances intact. Require a reason for inserting, moving, skipping or assigning independent work. Protect the manager Setup URL and procedure separately. Delegation and redirection require the manager's authorization plus the matching native worklist action. Escalation requires the explicit SDK transfer with the current work identity. Verify both permission and task ownership. Reminders write the local inbox. There is no periodic sender. The synthetic manager can advance the evaluation date for deadline testing and restore it without altering history or assignment timestamps.
