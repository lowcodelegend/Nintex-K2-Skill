---
name: k2-smartforms
description: "Use when repairing or extending K2 Five SmartForms: Views, Forms, rules, dashboards, worklists, Runtime tests. Not for a whole new app (k2-builder)."
---

# K2 SmartForms

**New application?** Use `k2-builder`. Its `k2app.ps1` takes a short `forms.json`, fills in the settings and runs these tools. Use this skill for special controls, pages over existing objects and repair.

| Need | Read |
|---|---|
| SmartBox pages, rules, tasks | [panels and rules](references/smartbox-panels.md), [child rows](references/staged-lines.md), [role check](references/form-role-check.md) |
| Generated pages over SQL or other objects | [manifest](references/manifest.md), [design](references/design.md), [fields](references/fields.md), [layout](references/form-layout.md), [validation](references/validation.md), [lookups](references/lookups.md), [defaults](references/generated-defaults.md) |
| Parent and child records | [master-detail](references/master-detail.md), [rule design](references/detail-design.md), [drafts and batches](references/batch-release.md) |
| Lists, tabs, task list, search | [tabs and worklist](references/tabs-search.md), [lists and editors](references/list-experience.md), [guided journeys](references/journey.md) |
| Charts, trackers, custom controls | [visual controls](references/visual-controls.md), [dashboards](references/dashboard-design.md), [design gates](references/design-gates.md) |
| Conditions, tuning, keyboard, languages | [native rules](references/native-rules.md), [keyboard](references/keyboard-interactions.md), [translations](references/localization.md) |
| Test in a browser | [browser checks](references/browser-verification.md), [project routes](references/project-browser.md), [saved sign-in](references/saved-sign-in.md), [anonymous calendar fault](references/anonymous-calendar-runtime.md) |
| Commands, repair, removal | [CLI](references/cli.md), [maintenance](references/maintenance.md) |

- Run `scripts/k2forms.ps1 validate --manifest FILE`, then doctor, plan and `deploy --confirm`, through `k2env.ps1 invoke` for a stored credential. Look up single fields with [k2schema](../k2-builder/references/manifest-lookup.md).
- Replacing a Form loses Designer edits. Use `reconcile --confirm` for supported changes in place. Leave other people's checkouts alone.
- Hiding a control or a page protects nothing. Check rights on the data.
- Start the workflow only after the record is saved, and never from Save draft.
- Deployment proves that the pages exist. Only real use proves that they work: save, reopen, decide, and try an empty entry.
- Never ask for credentials. Never write to K2 databases.
