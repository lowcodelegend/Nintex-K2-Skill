---
name: k2-builder
description: Build, verify, repair or retire self-hosted K2 Five apps across SmartObjects, Forms, controls, styles and workflows. Includes app discovery, environment profiles, roles and authenticated trials.
---

# K2 application builder
Choose [examples and layouts](references/gallery.md) at discovery. Apply [workspace defaults](references/record-experience.md). Plan [each breakdown and its filtered records](references/native-reporting.md) together. Test native roles, mobile and denials before styling.

Use [discovery](references/composition.md) for new projects. Ask consequential gaps only. For data first, ask if a wider app is planned. Separate [record access](references/data-first.md), [documents and hosting](references/documents-and-hosts.md) and [presentation waves](references/view-waves.md). Verify native Forms first. For approved CSS or JS use [packaged assets](../k2-style-profiles/references/packaged-assets.md) by default. Leave IIS unchanged. Add the requested Gantt separately.

## Choose by need

- For two-account expense approvals with SmartBox storage use [native expense claims](references/smartbox-expenses.md). For synthetic registers, SQL expense approvals or investigations use [application trials](references/benchmarks.md). Adapt the relevant brief. Use the installed release for independent runs. For Meridian operations use [Meridian](references/meridian.md).
- For a fresh SQL service desk with intake, contacts, targets, activities, worklist, Gantt and two-outcome workflow use [service case](references/service-case.md). `scripts/new-service-case.ps1` supports Deploy or Generate, edit and Apply. Exercise creates real records and finishes two tasks. See [adaptation and cleanup](references/case-operations.md).
- For [quotations](references/quotation.md) use native lookups, conditional sections and calculated totals. For multi-line pricing, cross-View rules, transactional writes and replay use [quote baskets](references/quote-basket.md). For quarantine and dispatch recovery see [transactional claims](references/claims.md).
- For handoffs, sequential reviews or returns see [review cycles](references/review-cycle.md). For a shared Form, role changes and pending assignments see [adaptive access](references/adaptive-access.md).
- Apply [K2-managed access](references/native-access.md) when business roles matter. Keep SQL or SmartBox record checks separate. Use [legacy access](references/role-access.md) for existing fixtures. Choose [list tools and editors](../k2-smartforms/references/list-experience.md) by task.

## Work in the right environment

Follow project AGENTS.md. Before the first authorized change run `scripts/initialize-skill-feedback.ps1 -ProjectRoot PATH -SkillOwner k2-builder` with active owners. Maintain [skill feedback](references/skill-feedback.md).

Run `scripts/k2env.ps1 validate` then `show --summary --output json`. Use [onboarding](references/environment-profiles.md) or [reuse and naming](references/environment-reuse.md). For explicit labels use `k2env.ps1 invoke --name ENV --command ABSOLUTE_SCRIPT ...`. Check each capability. Keep secrets out of files and logs. SQL, K2 management and Runtime identities are independent.

Check and reserve a unique 3–4 letter code live for custom builds. The trial runner does this itself. Prefix owned artifacts `CODE.`. Inspect existing namespaces and extend in place. Resolve Style Profile and common framework separately. Respect opt-outs.

## Custom solutions

1. Start from the [solution manifest](references/solution-manifest.md). Link each specialist manifest and one access contract. Specify ownership, dependencies, entry points and tests. Prefer SmartBox and native queries for suitable data. Use SQL for transactional or relational needs. Respect a specified backend. See [data contracts](references/contracts.md) for indexed parent keys, governed lookups, admin maintenance and totals.
2. Follow [presentation contracts](references/presentation-contracts.md) and [workflow routing](references/workflow-contracts.md). Register dependencies before consumers. Use explicit recipients. Only dedicated intake defaults to Start.
3. Run `scripts/k2build.ps1 validate -Manifest FILE`, then plan. Review collisions before authorized `deploy -Manifest FILE -Confirm`. For requested publication set publish=true and add `-ActivateWorkflows`. Verify after integration. Preserve manual edits and inspect partial writes before `-Resume`.
4. Use the SmartForms browser runner. Reconnect first, then integrated authentication, approved [Edge autofill](../k2-smartforms/references/saved-sign-in.md) or attended OIDC/MFA. Stop on rejection. Verify identity and Start rights before writes. Test automatically and reconcile failures before retrying. Check stored data. Record versions in the [ledger](assets/deployment-ledger.template.json). Report [entry points, evidence and limits](references/deployment-handoff.md).
5. For authorized removal use `cleanup -Manifest FILE -Confirm` in reverse dependency order. Preserve shared assets, reservation and database unless explicitly retiring them. `-DropDatabase` needs data-loss authorization. Use supported APIs. Never write to K2 system tables.

For verbose commands pipe success output through `& ./scripts/summarize-k2.ps1 -Log NEW_LOCAL_FILE`. Keep logs private and diagnostic streams separate. Inspect failures and IDs in the full log.
