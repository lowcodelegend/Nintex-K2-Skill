---
name: k2-builder
description: Build, verify or retire self-hosted K2 Five apps across data, Forms, controls, styles and workflows. Includes environment profiles, roles and a service case generator.
---

# K2 application builder
For new apps follow [composable discovery](references/composition.md) before selecting templates. Ask consequential gaps only. Separate [document storage and host](references/documents-and-hosts.md) from records. Build [native waves](references/view-waves.md) first even for Gantt requests.

For shared registers follow [list and editor choices](../k2-smartforms/references/list-experience.md). Choose common searches or presets, saved filters for admin tasks and paging where needed. Match focused, inline or subform editing to each task.

For new data models start with [data-first access](references/data-first.md). Keep one access manifest across components and validate before provisioning roles or screens.

For a cross-skill benchmark or Meridian operations app use [Meridian](references/meridian.md).

For multi-line quotes with catalogue prices, cross-View rules, transaction receipts and lost-response tests use [quote baskets](references/quote-basket.md).

For a native three-level lookup, conditional section and calculated total use the [quotation recipe](references/quotation.md).

For sequential review, return for correction, resubmission, role routing or a single-task handoff, use [review cycles](references/review-cycle.md).

For shared adaptive Forms, live role transfer and pending review reassignment see [adaptive access](references/adaptive-access.md).

When business roles restrict a new application, default to [K2-managed access](references/native-access.md) for SQL and SmartBox. Use the same guide for caller-only rows, the native current-roles lookup and SmartBox grant planning. Separate record checks from role grants. Omit RBAC when unnecessary. Keep [legacy claims access](references/role-access.md) for existing fixtures.

For multi-line approvals, concurrency, request replay and quarantined attachments, see [transactional claims](references/claims.md).

For a fresh SQL development app with intake, service targets, contacts, activities, a Gantt, worklist and a two-outcome workflow, start with [service-case](references/service-case.md). Run `scripts/new-service-case.ps1` in Deploy mode, or Generate → edit → Apply for custom work. It coordinates the specialists. Load individual contracts only for changed layers. Verify checks persisted artifacts. Exercise creates real records and completes two self-test tasks. See [adaptation and cleanup](references/case-operations.md). Extend existing apps in place.

For every Runtime journey use the shared $k2-smartforms browser runner. Reconnect first, use integrated authentication where configured, then [approved Edge autofill](../k2-smartforms/references/saved-sign-in.md) or attended Keycloak and MFA. Stop on rejection. Verify identity before writes. Verify the real caller’s required Start permissions. Run authorized UI checks automatically and reconcile failures before replay.

For verbose commands pipe success output through `& ./scripts/summarize-k2.ps1 -Log NEW_LOCAL_FILE`. Inspect failures and relevant artifact IDs in the full log. Keep logs private. Do not merge diagnostic streams or treat counts as success.

## Resolve once

- Follow project AGENTS.md. Before the first authorized change run `scripts/initialize-skill-feedback.ps1 -ProjectRoot PATH -SkillOwner k2-builder` with active owners. Maintain [skill feedback](references/skill-feedback.md).
- Use `scripts/k2env.ps1 validate` then `show --summary --output json`. For [onboarding](references/environment-profiles.md) or [reuse and naming](references/environment-reuse.md), load only the relevant section. Project profile settings into manifests. For explicit labels run `k2env.ps1 invoke --name ENV --command ABSOLUTE_SCRIPT ...`. Keep secrets out of files and output. SQL, K2 management and Runtime login are independent.
- Check and reserve a unique 3–4 letter code live before custom builds. Inspect before adopting an existing namespace. Prefix owned artifacts `CODE.`. Resolve selected Style Profile and common framework independently. Honor explicit opt-outs. Gate optional services on their own capabilities.

## Custom solution

1. Start with [solution manifest](references/solution-manifest.md). Specialist manifests own artifact details. Keep dependencies, defaults, ownership, entry points and acceptance scenarios in the solution.
2. Prefer SmartBox and native queries when suitable. Use SQL for relational or transactional requirements. Respect a specified backend. Use [data contracts](references/contracts.md) for indexed master/detail keys and governed lookups with admin maintenance. Keep saved totals authoritative.
3. Register components and styles before dependent Views. Follow [presentation contracts](references/presentation-contracts.md) for field constraints, shared assets and state checks. For [workflow routing](references/workflow-contracts.md) use the master reference and explicit recipients. Only dedicated intake defaults to Start. Task never defaults.
4. Run `scripts/k2build.ps1 validate -Manifest FILE`, then plan. Resolve conflicts before authorized `deploy -Manifest FILE -Confirm`. For requested publication set publish=true and add `-ActivateWorkflows`. Otherwise drafts need separate activation. Preserve successful layers on failure. Inspect partial writes before `-Resume`. Never flatten requirements or overwrite manual edits to pass verification.
5. Verify after integration. Check Start rights, authenticated scenarios and persisted data. Record identifiers and versions in the [ledger](assets/deployment-ledger.template.json). Report [entry points and limitations](references/deployment-handoff.md), distinguishing route checks from actual interactions.

For authorized removal use `cleanup -Manifest FILE -Confirm` in reverse dependency order. Preserve shared artifacts, the reservation and database unless explicitly retiring them. `-DropDatabase` requires explicit data-loss authorization. Use supported tools, never K2 database writes.

For transactional parent and line saves, protected attachments, two-user access tests and dispatch recovery see [claims](references/claims.md).
