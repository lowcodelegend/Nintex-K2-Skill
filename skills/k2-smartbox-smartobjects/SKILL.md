---
name: k2-smartbox-smartobjects
description: "Use when modelling, publishing or removing native K2 SmartBox SmartObjects, queries and files on their own. Not for SQL tables or a whole new app (k2-builder)."
---

# K2 SmartBox data

**New application?** Use `k2-builder`. Its `k2app.ps1` takes a short `data.json` and runs these tools. Use this skill for data on its own, migrations and repair.

| Need | Read |
|---|---|
| Keys, types, files, updates | [manifest](references/manifest.md), [design](references/smartbox-design.md), [template](assets/smartbox-manifest.template.json) |
| Filter, count, compare, join texts | [queries](references/project-queries.md) |
| Commands and results | [CLI](references/cli.md) |
| Limit who may read or write | [access first](../k2-builder/references/data-first.md), [method rights](../k2-builder/references/smartbox-methods.md), [K2 roles](../k2-builder/references/native-access.md) |

- Run `scripts/k2smartbox.ps1 validate --manifest FILE`, then doctor, plan, `deploy --confirm` and verify, through `k2env.ps1 invoke` for a stored credential.
- One key per object, preferably AutoNumber or AutoGuid. An ID field does not enforce a relation. Choose SQL when foreign keys or all-or-nothing changes are essential.
- SmartBox objects are open to every K2 user until the first grant. A filtered list hides rows but protects nothing.
- Updates add fields. Removing a field or changing a key or type is a migration. Keep existing records.
- `cleanup --confirm` deletes the objects and their records. Check who uses them first. Never edit K2 databases.
