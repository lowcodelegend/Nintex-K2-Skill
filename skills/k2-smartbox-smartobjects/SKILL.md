---
name: k2-smartbox-smartobjects
description: Model, publish, verify and clean up native K2 SmartBox SmartObjects for simple CRUD, prototypes, small reference lists, files and images.
---

# SmartBox
For data-first work ask about a future app and offer [early discovery](../k2-builder/references/composition.md). Separate [documents and host](../k2-builder/references/documents-and-hosts.md). Prefer [native reporting](../k2-builder/references/native-reporting.md) where feasible.

Start new models with [data-first access](../k2-builder/references/data-first.md). Write and validate k2-data-access.json. Decide whether native grants cover visibility and writes before choosing SmartBox.

For new apps requiring business roles default to [K2-managed access](../k2-builder/references/native-access.md). Configure SmartBox Data Access separately. Review default Full grants. Prove protected writes and direct calls independently of list filters.


Confirm native SmartBox storage. Use SQL when foreign keys, transactional child integrity, complex reporting or approvals require it. An ID field alone provides no relational enforcement.

Follow the builder environment and project feedback process. Copy the [template](assets/smartbox-manifest.template.json). Choose one key per object, preferably AutoNumber or AutoGuid. Keep stable system names and prefix owned display names with the solution code. See [manifest](references/manifest.md) and [design](references/smartbox-design.md).

Use `scripts/k2smartbox.ps1 COMMAND --manifest FILE` through the profile wrapper for explicit credentials. See [CLI](references/cli.md). Run doctor then plan. Review names, service binding, Data category and collisions. Preserve existing records. Updates should be additive. Treat removal, key or type changes as migrations.

For authorized `deploy --confirm`, verify and inspect GUIDs, methods, properties and categories. Exercise representative Create, Load, Save, GetList and authorized test Delete calls through SmartObjects. Use Save for updates. Report live names, keys and limitations.

Never edit K2 databases. Use `cleanup --confirm` only for exact manifest-owned disposable objects after checking consumers. Retain non-empty categories.
