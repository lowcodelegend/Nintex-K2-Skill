# Routing, approvals and workflow shell

## Request workflow baseline

A typical request workflow must establish all of the following:

- A durable request identifier is created before workflow start and is available as the workflow's primary SmartObject reference.
- The request exposes a writable status property and the workflow explicitly maps both identifier and status inputs for every status update.
- Status values cover at least submission/pending, approved, and rejected outcomes using the application's vocabulary.
- Notifications use workflow identities and reference values. Fixed recipients require an explicit business reason.
- The user task has business actions and an enabled task notification when notification is required. Direct routing requires explicit `userTask.assignees` and generation/verification must use those identities exactly; matrix routing must omit direct assignees and use resolver output.
- SmartForms Start integration starts the workflow after the form's create/save action succeeds.
- SmartForms Task integration opens the correct task state with its Serial Number context and exposes the configured task actions.

## Approval-matrix contract

Use a matrix when participants depend on amount, department, another request dimension, or stage. Keep the rules in an application SQL table and expose both that table and its resolver procedure as SmartObjects under `<root>\Data`. Use half-open amount bands, explicit priority, intentional wildcard rules, and a no-more-stages sentinel. Require explicit approver destinations. `$designer` is allowed only when the manifest deliberately requests the deploying identity; never add it automatically.

Create Admin capture/list views and a maintenance form under `<root>\Admin` for every business-managed matrix. Bind normalized dimensions to lookup SmartObjects. The workflow must map the request amount/dimensions into the resolver, assign its task to the returned K2 destination string, loop approvals through later stages, reject immediately, and finish Approved only after `HasApprover=false`. The direct-task Originator override does not apply to matrix-routed tasks.

End-to-end scenarios must cover exact threshold boundaries, each dimension-specific route, wildcard rules, each stage, rejection, and the terminal no-more-stages result. The handoff must identify any deliberately environment-bound `$designer` destination.

## Workflow application shell

- Separate the primary request List view and request capture/details view into named tabs for ordinary workflow applications.
- Add a `My Tasks` tab backed by K2's native Worklist control when users should see and open their allocated tasks from the application shell. Do not replace the Worklist with an application task table; that table may be a business audit model but is not the K2 worklist.
- Preserve native SmartForms Start/Task integration on the same form. Deploy forms before workflows, then reapply workflow integration after any form replacement.
- Authenticated-browser test tab rendering, list-to-details loading, Worklist population, and opening a task. Record any unexecuted interaction as errata.
