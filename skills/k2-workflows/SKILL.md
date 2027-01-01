---
name: k2-workflows
description: "Use when authoring, importing, publishing or repairing K2 Five HTML5 workflows, approval matrices and child processes. Not for a whole new app (k2-builder)."
---

# K2 workflows

**New application?** Use `k2-builder`. Its `k2app.ps1` takes a short `workflow.json` and runs these tools. Use this skill for other patterns, existing workflows and repair.

| Need | Read |
|---|---|
| Your own steps over SmartBox data | [SmartBox flow](references/smartbox-flow.md) |
| Sequential approval with corrections | [review cycle](../k2-builder/references/review-cycle.md), [approval matrix](references/approval-matrices.md) |
| Stages, changing routes, child workflows | [stage routing](references/stage-routing.md), [state dispatch](references/state-dispatch.md), [stage patterns](../k2-builder/references/stage-composition.md) |
| Protected tasks over SQL | [work dispatch](references/work-dispatch.md) |
| Long-running cases, diagram layout | [design](references/design.md), [layout](references/workflow-layout.md) |
| Fields, commands | [manifest](references/manifest.md), [CLI](references/cli.md) |
| Importer setup | [importer](references/workflow-importer.md) |

- Run `scripts/k2wf.ps1 validate FILE`, then plan and `deploy FILE --activate --confirm`, through `k2env.ps1 invoke` for a stored credential. Without `--activate` you get a draft.
- Nobody can start a new workflow until someone has the Start right. `verify` warns about it.
- When a named person or role must decide, give them a K2 task. A page alone suits shared queues.
- The workflow runs as its own account. Check what that account may read and write.
- A published workflow proves nothing about its branches. Start one record per outcome and read what is stored. Start them one at a time and never repeat an uncertain write.
- `cleanup --delete-deployed --confirm` needs all its instances finished.
