# Record workspace defaults

Apply to generated applications. Select only relevant features. Keep the native experience usable with scripts and the Style Profile unavailable. Preserve existing customizations when updating a project.

## Orient the user

- Put the app name, signed-in identity and effective project roles together in the header when roles apply. Use the connected SmartObject caller and current role results. Keep the workflow identity separate. Never authorize from labels, URL parameters or browser state.
- Give unfamiliar or multi-role applications a short About tab. Tell each audience how to start, find work, return for changes and finish. Explain local terms, optional work, deadlines, escalation and where to find help. Derive examples from the chosen stage plan. Identify the initial route separately from the current template.
- Give records an immutable business reference, searchable alongside subject and department. Use an existing scheme first. A project prefix and zero-padded sequence works for a demo. Keep the full key as the sequence grows. Keep internal IDs in bindings or debug state. Use `selectionOnly` on list properties used only for rules. Visibility does not restrict read access.
- Show a compact reference, subject, state and current round on record tabs. Load the parent once and transfer its summary with the key. On switch, clear stale rows, download values, selection flags, reasons and errors before exposing another record. Use an empty-state instruction without a selection. Global Home, Tasks and About need no case lock.
- Prefer two complementary scoped measures when useful, such as status and urgency. Include count labels, a keyboard-accessible list, drill-through and a clear way back. Distinguish informational updates from assigned tasks. Label a local inbox and link messages to the record. A toolbar or unread badge is optional only when supported by read state and accessible navigation.

## Intake and files

- Start with labelled inputs. Keep required markers and guidance outside watermarks. Put status, reference, date and last-change feedback below inputs and hide irrelevant metadata on new records. Use one primary action per decision and place secondary actions together. Keep destructive choices apart.
- Offer direct submission and optional draft saving. Validate current unsaved fields, evidence, ownership and version together. Persist the record, initial file, stage snapshot and one pending launch atomically where supported. Start only from a committed ticket. Reconcile uncertain starts before retry. If child lines need a persisted parent, explain that dependency and prefer staged children where available.
- Include an initial native upload on intake when files are part of the request. Check the empty native envelope as well as real content. Reject invalid files and keep mandatory evidence enforced on the service. Preserve filename, size, type, ownership and version checks.
- No selected file means add only if editable. A selection enables retrieval, version choice and clear selection. Offer versioning and withdrawal only when mutable. Group upload with its action. Clear after mutation, record change or withdrawal. Keep a valid selection after download. Never show a previous download for a new selection.
- Closed history stays readable to authorized users. Hide the composer when commenting is unavailable. Display a clear read-only state and preserve prior rounds.

## Case actions and assignment

- Show stage sequence, active state, assignee and due date. Parallel work is a separate lane. Use [native Progress](../../k2-smartforms/references/visual-controls.md) for a stable finite lifecycle. For runtime insertion, skipping or reordering, show the ordered stage instances as the source of truth. A fixed tracker may summarize only stable milestones.
- Specify each action's role, record state, selected stage or file, required input, server check and refresh. Render the eligible subset. Gate insertions on an active review and show where new work will go. Distinguish adding an optional stage, launching independent work and editing future templates. Hide impossible actions and explain prerequisites. Confirm destructive actions. Ask for a cancellation or reopening reason only after the user chooses that intent. Provide a way back.
- Use one compact action area. For many parameterized operations offer a list of allowed actions and a focused native subview or subform. Pass stable keys and expected revision, recheck permission on save, return only the result and refresh affected panels. Keep commonly repeated edits inline. Do not rely on profile JavaScript for authorization or essential transitions.
- Scope People lookup to eligible identities and display project roles. Keep the relationship on this record distinct from project membership. If only Participant exists, show it read-only and explain its rights. For multiple relationships offer a separate role choice from assignable roles. Validate identity and role again on save. Never invite by editing project membership.
- Set `tabs[].worklist.processFolder` to the exact shared workflow folder for this app. Verify assigned tasks from that folder appear and other folders stay out, including after user filters and refresh. A filter does not grant or revoke task rights.

## Check before handoff

Use an ordinary account as well as a privileged one. Exercise empty, draft, submitted, closed and reopened states, switching two records, stale selections, hidden direct calls, document versions, navigation, keyboard focus, phone width and script failure. Check database results and actual workflow history. Preserve any first interruption and identify assisted continuations separately.
