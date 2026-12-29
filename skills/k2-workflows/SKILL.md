---
name: k2-workflows
description: Author, import, activate and verify K2 Five HTML5 Designer workflows including native SmartForms, approval matrices, child processes and worklist actions.
---

# K2 workflows

[Look up k2wf fields](../k2-builder/references/manifest-lookup.md)

Scope worklists by folder and actions by authorized state. See [case actions](../k2-builder/references/record-experience.md#case-actions-and-assignment).
Choose [stage patterns](../k2-builder/references/stage-composition.md) by business need. Clarify runtime insertion before fixing a route. Resolve [document hosting](../k2-builder/references/documents-and-hosts.md) for task links.

Reuse the project [data access manifest](../k2-builder/references/data-first.md). Check execution identity, state transitions and task rights independently.


Run `scripts/k2wf.ps1 COMMAND MANIFEST` through `k2env.ps1 invoke` for non-integrated labels. See [CLI](references/cli.md) and [manifest](references/manifest.md). Create a version-free workflow under WFs.

## Select a pattern

- When a named person or role must decide, give them a K2 task so they know. A page alone suits shared queues or own work.

- For custom native task and method graphs see [SmartBox flow](references/smartbox-flow.md). Validate offline.

- For sequential approvals with corrections use [request-approval with reviewCycle](../k2-builder/references/review-cycle.md). Verify three task states, roles and branches.
- `request-approval` uses the exact master SmartObject as primary item reference. Supply live required Update inputs from persisted Read outputs. Match first and second actions to approvedStatusValue and rejectedStatusValue. Provide explicit assignees or [matrix routing](references/approval-matrices.md), never both. For self-testing use `$originator` and disable both email.enabled and userTask.notification.enabled.
- For one child use call-subworkflow with a deployed target. See [stage routing](references/stage-routing.md) for stage-router and stage-task, [state dispatch](references/state-dispatch.md) for arbitrary transitions, [protected tasks](references/work-dispatch.md) for SQL-backed native work, [design](references/design.md) for case-lifecycle, and [layout](references/workflow-layout.md) for IPC and connector audits. Test each outcome, including rework, and Designer editing.
- For existing HTML5 JSON use json-file. start-end is for smoke tests.

## Publish and verify

1. Check [importer](references/workflow-importer.md) with doctor. Plan before mutation. Render reads live metadata. Review names, replacement, recipients, notifications and state ownership.
2. Integrate a checked-in Form using an unambiguous submit rule after successful persistence. Never bind Save Draft. Set startButtonText for a state caption. Author success messages in the original rule. Dedicated Start may be sole default. Task must remain non-default. For a parent without a user task use startOnly with primarySmartObject.
3. `deploy MANIFEST --confirm` imports a draft. For authorized publication add `--activate` with publish=true. To resume a reviewed draft use `activate MANIFEST --id ID --confirm` or `integrate` for Form rules only. After failures inspect saved IDs. Keep backup XML and receipt.
4. Verify saved graph, runtime definition, checked-in Start and Task bindings, routing and named Start rights. For an authorized SmartForms test use `start MANIFEST --item KEY --confirm` and expectedInitialStatus. SQL Read can echo a missing ID. Scalar-only workflows use `--data Name=Value`. Check status and worklist before confirmed action by exact serial. Verify persisted history. Never blindly retry.
5. `cleanup MANIFEST --delete-deployed --confirm` requires no active instances. Automatic restore requires the unchanged form and receipt. Defer integration removal only when deleting the exact owned Form next. Preserve foreign locks and shared categories.
