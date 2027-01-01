---
name: k2-style-profiles
description: "Use when changing how K2 Five Forms look: Style Profiles, colours, header or sidebar, hosted or packaged CSS and JavaScript. Not for a whole new app (k2-builder)."
---

# K2 Style Profiles

**New application?** Copy `palette.json` and `design.css` from `assets/shell` into the app's `style` folder and decide both. `k2app.ps1` in `k2-builder` builds and deploys the profile. [The shell](references/shell.md) gives structure and menu, and leaves the look to you.

A custom look covers every page, task pages included: page, headers, rows, fields, buttons, tabs and dialogs. A coloured sidebar beside grey K2 pages is unfinished. Decide it from who uses the app and what they must notice first.

| Need | Read |
|---|---|
| Colours for all native parts | [colour schemes](references/color-schemes.md) |
| Other menus | [tabs as sidebar](references/native-tabs-sidebar.md), [menu from data](references/smartobject-sidebar.md) |
| Lists on wide and small screens | [list controls](references/list-controls.md) |
| Own CSS or JavaScript | [design](references/design.md), [manifest](references/manifest.md), [runtime checks](references/runtime-checks.md) |
| No IIS change, or move with the app | [packaged assets](references/packaged-assets.md) |
| Commands, memory use | [CLI](references/cli.md), [less memory](references/less-memory.md) |

- Scope every selector to Runtime, so Designer stays as it is. Keep pages usable when a file fails to load.
- Hosted files need permission for a virtual directory in IIS. Keep existing mappings.
- Run `scripts/k2style.ps1` plan, `deploy --confirm` (with `--allow-iis` when allowed) and verify, through `k2env.ps1 invoke` for a stored credential. Replace only a profile you own.
- `cleanup --confirm` removes an unused profile. `--assets` also removes its declared files.
