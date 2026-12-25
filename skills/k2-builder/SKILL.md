---
name: k2-builder
description: Build, verify, repair or retire self-hosted K2 Five apps across SmartObjects, Forms, controls, styles and workflows. Includes app discovery, environment profiles, roles and authenticated trials.
---

# K2 application builder

Read only relevant guides. [Look up fields](references/manifest-lookup.md) with `scripts/k2schema.ps1 k2forms PanelControl.kind`. Validate with the specialist CLI.

Choose [layouts](references/gallery.md) and [workspace defaults](references/record-experience.md). Pair [charts with filtered lists](references/native-reporting.md). Test roles, mobile and denials before styling.

Use [discovery](references/composition.md) for material gaps. In an interactive build, ask about consequential choices. In an explicitly unattended build, use documented defaults and record assumptions. Separate [record access](references/data-first.md), [documents and hosting](references/documents-and-hosts.md) and [presentation waves](references/view-waves.md). Verify native Forms first. Use [packaged assets](../k2-style-profiles/references/packaged-assets.md) for approved CSS/JS. Preserve IIS. Add Gantt separately.

## Patterns

- Examples, not limits. If none fits, build a custom app. [Two-account SmartBox expenses](references/smartbox-expenses.md), [register, SQL expenses or investigation trials](references/benchmarks.md), or [Meridian](references/meridian.md).
- [SQL service desk](references/service-case.md) includes intake, worklist, Gantt and workflow. `scripts/new-service-case.ps1` supports Deploy or Generate, edit and Apply. Exercise writes records and completes two tasks. [Cleanup](references/case-operations.md).
- [Quotations](references/quotation.md) for lookups and totals, [baskets](references/quote-basket.md) for multi-line pricing and replay, [claims](references/claims.md) for quarantine and dispatch recovery.
- [Review cycles](references/review-cycle.md) for returns and handoffs. [Adaptive access](references/adaptive-access.md) for changing roles.
- Separate [K2 roles](references/native-access.md) from record checks. Preserve [legacy access](references/role-access.md) on existing fixtures. Choose [lists and editors](../k2-smartforms/references/list-experience.md) by task.

## Environment

Follow project AGENTS.md. Before the first authorized change run `scripts/initialize-skill-feedback.ps1 -ProjectRoot PATH -SkillOwner k2-builder` with active owners. Maintain [skill feedback](references/skill-feedback.md).

Run `scripts/k2env.ps1 validate` then `show --summary --output json`. Use [onboarding](references/environment-profiles.md) or [reuse and naming](references/environment-reuse.md). For explicit labels use `k2env.ps1 invoke --name ENV --command ABSOLUTE_SCRIPT ...`. Check each capability. Keep secrets out of files and logs. Separate SQL, management and Runtime identities.

Check and reserve a unique 3–4 letter code live for custom builds. The trial runner does this itself. Prefix owned artifacts `CODE.`. Inspect existing namespaces and extend in place. Resolve Style Profile and common framework separately. Respect opt-outs.

## Custom solutions

SmartBox [method access](references/smartbox-methods.md) links to specialist guidance.

1. Start from the [solution manifest](references/solution-manifest.md). Link each specialist manifest and one access contract. Specify ownership, dependencies, entry points and tests. Prefer SmartBox and native queries for suitable data. Use SQL for transactional or relational needs. Respect a specified backend. See [data contracts](references/contracts.md) for indexed parent keys, governed lookups, admin maintenance and totals.
2. Follow [presentation contracts](references/presentation-contracts.md) and [workflow routing](references/workflow-contracts.md). Register dependencies before consumers. Use explicit recipients. Only dedicated intake defaults to Start.
3. Run `scripts/k2build.ps1 validate -Manifest FILE`, then plan. Review collisions before authorized `deploy -Manifest FILE -Confirm`. For requested publication set publish=true and add `-ActivateWorkflows`. Verify after integration. Preserve manual edits and inspect partial writes before `-Resume`.
4. Use the SmartForms browser runner. Reconnect first, then integrated authentication, approved [Edge autofill](../k2-smartforms/references/saved-sign-in.md) or attended OIDC/MFA. Stop on rejection. Verify identity and Start rights before writes. Test automatically and reconcile failures before retrying. Check stored data. Record versions in the [ledger](assets/deployment-ledger.template.json). Report [entry points, evidence and limits](references/deployment-handoff.md).
5. For authorized removal use `cleanup -Manifest FILE -Confirm` in reverse dependency order. Preserve shared assets, reservation and database unless explicitly retiring them. `-DropDatabase` needs data-loss authorization. Use supported APIs. Never write to K2 system tables.

For verbose commands pipe output through `& ./scripts/summarize-k2.ps1 -Log NEW_LOCAL_FILE`. Keep logs private and diagnostic streams separate. Inspect failures and IDs in the full log.
