---
name: k2-smartforms
description: Create and repair self-hosted K2 Five SmartForms Views, native rules, master-detail forms, dashboards, Worklists, demo buttons and Runtime tests over existing SmartObjects.
---

# SmartForms
Prefer native tab visibility, read-only labels, responsive tables and list toolbar uploads. Keep actions scoped to the selection. Use [record workspace defaults](../k2-builder/references/record-experience.md) before adding Views. Prefer one list with contextual actions per collection. Check control visibility, record access and Designer mappings separately.
Before provisioning run `scripts/k2forms.ps1 validate --manifest FILE` for local checks. See [dashboards](references/dashboard-design.md) for chart and keyboard selections.

For new applications use [replaceable Views and native waves](../k2-builder/references/view-waves.md), [native reporting](../k2-builder/references/native-reporting.md) and [host-aware documents](../k2-builder/references/documents-and-hosts.md). Verify the native shell before requested enhancements.

Reuse the project [data access manifest](../k2-builder/references/data-first.md). Bind only declared endpoints and methods. Keep ownership server-controlled.

Use effective destination rights for navigation. Hidden controls and Form parameters cannot authorize data access.

For atomic draft editors and checked-in definition round trips see [batch and release checks](references/batch-release.md).

Apply [project defaults](references/generated-defaults.md). Prefer eligible server-load rules. Use [native role and row checks](../k2-builder/references/native-access.md) on protected operations. Include tblDebug with inherited showDebugTables on every Form and View. Use a shared app header unless embedded. Use section subtitles, conditional guidance and deliberate action placement. Run `scripts/Test-K2Runtime.ps1` for approved UI tests across skills. Reuse dedicated sessions. Support Windows authentication, approved [Edge autofill](references/saved-sign-in.md) and attended OIDC or MFA. Never ask for credentials.

Use the validated builder environment and its feedback initialization for project changes. Keep Runtime sign-in separate from management credentials. Run `scripts/k2forms.ps1 COMMAND --manifest FILE` through `k2env.ps1 invoke` for explicit labels. Use the [CLI](references/cli.md) for inspection and repair options. Use supported APIs, never K2 database writes.

## Read by task

[Manifest example](references/manifest.md) and [design](references/design.md) index the available modes. Follow only the relevant links.

- CRUD and admin forms — [fields](references/fields.md), [layout](references/form-layout.md), [validation](references/validation.md) and [lookups](references/lookups.md). Inspect live method inputs. Keep keys bound. Use controlled lookup sources for foreign keys and countries. Mirror SQL constraints on editable fields and reuse existing validation pattern GUIDs.
- Repeating children — [master-detail](references/master-detail.md) and [rule design](references/detail-design.md). Give each child its own editable list and mapped parent key. Verify parent Create result and Read by source field or bound control FieldID, then reopen after editing a child. Use a transactional service for atomic writes.
- [Guided journeys](references/journey.md), [tabs, Worklist and search](references/tabs-search.md). See [List tools and editors](references/list-experience.md). Prefer compact summaries and child lists, purpose-built search or presets for daily work, native filters for saved or admin searches, paging when needed. Choose focused details, inline correction or a contained subform by task. Remove duplicate titles with untitledViews. Keep Read on capture Views.
- [Charts, metrics, trackers and registered components](references/visual-controls.md). Author custom controls in k2-smartforms-web-components. Use modern themes and explicitly selected framework assets. Check [design gates](references/design-gates.md) when composing controls.

## Deploy or change

Run doctor and plan, review dependencies and collisions, then authorized `deploy --confirm`. It verifies metadata. Keep checked-in versions and preserve foreign checkouts. Replacement can lose Designer edits. Use `reconcile --confirm` for supported in-place changes, then verify.

For a demo helper set `form.preFill.enabled=true` with optional `values` keyed by exact `ViewName.Property` for valid text. Lookups use live rows. To remove it set false with disabledReason. Omit the setting for unrelated edits. Check task-state visibility and repeat to confirm no version churn.

Integrate workflows after base check-in. Verify Validate → Create → StartProcess, task LoadProcess and WorkflowSubmit serial/action bindings. Recheck detail loads after integration. [Keyboard interactions](references/keyboard-interactions.md) cover validation and modal focus. [Browser checks](references/browser-verification.md) need the signed-in user and a loopback-only helper. Test actual saves, responsive layout and reload. For affected builds see [anonymous calendar](references/anonymous-calendar-runtime.md). Redirects prove reachability only.

For confirmed cleanup preserve reused Views and patterns. `--manifest-only` skips external dependency discovery and belongs only to a verified owned solution. See [maintenance](references/maintenance.md).

For sequential cross-View quote commands, aggregate conditions and protected line edits use [quote baskets](../k2-builder/references/quote-basket.md).

For one native roleMenu with editable fields and warm-session revocation tests see [adaptive access](../k2-builder/references/adaptive-access.md).

For role-specific pages and buttons, use [role access](../k2-builder/references/role-access.md). Secure direct Form, View and method calls separately.

For generated review cycles use `Test-K2Runtime.ps1` with `review-start` then `review-task` per decision. See the sibling k2-builder review-cycle recipe for identity, key and replay checks.

Develop sequentially. Use [native rules and optimization checks](references/native-rules.md) for conditional fields, cascading lookups, button semantics, edit safety and measured tuning.
