# Record workspace defaults

Apply to generated applications. Select only relevant features. Keep the native experience usable with scripts and the Style Profile unavailable. Preserve existing customizations when updating a project.

## Orient the user

- Put the app name, signed-in identity and effective project roles together in the header when roles apply. Use the connected SmartObject caller and current role results. Keep the workflow identity separate. Never authorize from labels, URL parameters or browser state.
- Give unfamiliar or multi-role applications a short About tab. Tell each audience how to start, find work, return for changes and finish. Explain local terms, optional work, deadlines, escalation and where to find help. Derive examples from the chosen stage plan. Identify the initial route separately from the current template.
- Give records an immutable business reference, searchable alongside subject and department. Use an existing scheme first. A project prefix and zero-padded sequence works for a demo. Keep the full key as the sequence grows. Keep internal IDs in bindings or debug state. Use `selectionOnly` on list properties used only for rules. Visibility does not restrict read access.
- Show a compact reference, subject, state and current round on record tabs. Load the parent once and transfer its summary with the key. On switch, clear stale rows, download values, selection flags, reasons and errors before exposing another record. Use an empty-state instruction without a selection. Global Home, Tasks and About need no case lock.
- Prefer two complementary scoped measures when useful, such as status and urgency. Include count labels, a keyboard-accessible list, drill-through and a clear way back. Distinguish informational updates from assigned tasks. Label a local inbox and link messages to the record. A toolbar or unread badge is optional only when supported by read state and accessible navigation.

## Choose the smallest useful surface

Design around the next decision. Sketch the phone layout first. For every tab identify its main object, primary action, secondary actions and empty state. Each additional grid must answer a different question. Remove repeated titles, blank updates and panels that merely restate the selected row. Keep one way back to the record.

| Screen | Default | Check |
|---|---|---|
| Home | Lead with creation, search and actionable records. Use a compact status filter and only useful charts. Put low-priority updates behind an accessible disclosure if discovery and unread cues survive. | Can a keyboard user find the same rows as a chart user and clear the filter? |
| Detail | Show the reference and state once. Show inputs only when editable or when the values explain the record. | Does switching records clear pending reasons, decisions, file content and selection? |
| Files | One file list. Place a native upload in the header when the form designer, binding and transport support it. Prefer a row download when the server can authorize it at click time. | Does the chosen item, version and allowed action remain obvious after refresh? |
| People | One scoped directory with participant status and project roles. Select to add **or** remove. For large directories use bounded server search. | Can a participant enumerate anyone else? Can a revoked user still act? |
| Progress | One ordered sequence with parallel work distinguished. Reveal actions for the chosen stage. Group exceptional changes behind a reason prompt. | Do stage changes affect the current round or future templates as indicated? |
| History | One reverse chronological feed and a short composer only where permitted. | Can a closed case be read without suggesting it can be edited? |
| Tasks | Use an app-scoped worklist and a concise decision screen. Show filenames and findings. | Do stale or reassigned tasks refuse decisions and downloads? |
| Setup and schedule | Separate template editing from live routing. Make simulation tools explicitly synthetic. Prefer one calendar or timeline with an accessible equivalent. | Can staff distinguish pending work, scheduled work and previous rounds? |

## Native acceptance before styling

Walk the app in default Modern with both roles before adding a profile. Check narrow screens, keyboard access, empty results, a closed case and a switch between two records. Use one business noun throughout. Reserve round for a resubmission. Show the submitter in results and the signed-in identity only in the header. Match chart heights declaratively and check rendered plot and legend alignment separately. Collapse optional notifications and the keyboard alternative to chart filtering.

Keep dependent tabs visible but disabled until a successful Open, Save or Submit. Lock again on New. The native hide rule remains the fallback without profile scripts. On this build native IsEnabled alone still allowed clicks. The workspace profile uses the HasRecord output, guards clicks and keyboard activation and restores focus attributes on unlock. Update the dependent names for custom tabs. Never expose tabs withheld by role or use a disabled tab for authorization. Use native labels for read-only details. Group exceptional case actions separately and derive availability from role, stage and state. Recheck each write on the server. Require reasons only during the relevant action. Avoid redundant navigation buttons. Group Save and Submit at the bottom, primary last. Test responsive tables below 450 px where cells can stack. Check reading order, wrapping and remaining vertical padding.

The record template accepts up to three separate intake uploads. Wait for each transfer to complete before saving. A displayed filename alone does not prove the bytes are ready. Test a fast click and confirm stored counts, bytes and rollback on duplicate names. For larger collections use a repeatable child workflow. The advanced profile adds a pending-upload guard and an optional same-form popup. Preserve the native editor, restore focus on Escape and keep input intact. Use a separate native subform when edits require an independent cancellation boundary.

For protected versioned files use the native list toolbar upload and a selected-file download. The profile may expose the authorized latest-version action inline. The upload stays bound to its own control. Keep bytes out of list queries and hidden row fields. Use an authorized fetch for a specific record, document and version. Never construct a public file URL from a key. For metadata, replacement or withdrawal with a reason, prefer a focused subview. Pass the parent and document keys plus revision, recheck the actor and association, refresh on success and restore focus on close. Cancel discards temporary data. Avoid moving live controls between K2 containers with JavaScript.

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

Keep local selection variables out of SmartObject result mappings. Open every Form in Designer and inspect both layout and Rules. A working Runtime can still contain invalid mapping events. Measure the command area with no selection and after selection at desktop and phone widths. Check actual element sizes, blank cell padding, overflow, touch targets and focus return.

Use an ordinary account as well as a privileged one. Exercise empty, draft, submitted, closed and reopened states, switching two records, stale selections, hidden direct calls, document versions, navigation, keyboard focus, phone width and script failure. Check database results and actual workflow history. Preserve any first interruption and identify assisted continuations separately.
