---
name: k2-smartbox-smartobjects
description: Model, publish, verify and clean up native K2 SmartBox SmartObjects for simple CRUD, prototypes, small reference lists, files and images.
---

# SmartBox

[Look up k2smartbox fields](../k2-builder/references/manifest-lookup.md)

Use [native project Queries](references/project-queries.md) for single-object calculations and [method grants](../k2-builder/references/smartbox-methods.md) for a two-account pilot. Run `k2smartbox.ps1 validate --manifest FILE` offline first.
For data-first work ask about a future app and offer [early discovery](../k2-builder/references/composition.md). Separate [documents and host](../k2-builder/references/documents-and-hosts.md). Prefer [native reporting](../k2-builder/references/native-reporting.md) where feasible.

Start new models with [data-first access](../k2-builder/references/data-first.md). Write and validate k2-data-access.json. Decide whether native grants cover visibility and writes before choosing SmartBox.

For new apps requiring business roles default to [K2-managed access](../k2-builder/references/native-access.md). Configure SmartBox Data Access separately. Review default Full grants. Prove protected writes and direct calls independently of list filters.


For [native expense approvals](../k2-builder/references/smartbox-expenses.md) use separate SmartBox method grants for draft, policy and workflow records. Confirm the required store. Consider SQL when foreign keys or atomic changes are essential. An ID field alone provides no relational enforcement.

Follow the builder environment and project feedback process. Copy the [template](assets/smartbox-manifest.template.json). Choose one key per object, preferably AutoNumber or AutoGuid. Keep stable system names and prefix owned display names with the solution code. See [manifest](references/manifest.md) and [design](references/smartbox-design.md).

Use `scripts/k2smartbox.ps1 COMMAND --manifest FILE` through the profile wrapper for explicit credentials. See [CLI](references/cli.md). Run doctor then plan. Review names, service binding, Data category and collisions. Preserve existing records. Updates should be additive. Treat removal, key or type changes as migrations.

For authorized `deploy --confirm`, verify and inspect GUIDs, methods, properties and categories. Exercise representative Create, Load, Save, GetList and authorized test Delete calls through SmartObjects. Use Save for updates. Report live names, keys and limitations.

Never edit K2 databases. Use `cleanup --confirm` only for exact manifest-owned disposable objects after checking consumers. Retain non-empty categories.
