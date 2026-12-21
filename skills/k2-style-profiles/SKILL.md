---
name: k2-style-profiles
description: Create, deploy and troubleshoot K2 Five Style Profiles, hosted or KSPX-packaged CSS and JavaScript, colour adapters and native navigation enhancements.
---

# K2 Style Profiles
After native acceptance, advanced profiles may substantially adapt presentation. Test focus, pending uploads and script-disabled fallback. Check density at phone and desktop widths. Join related command strips to their collection, collapse hidden cell padding and keep status filtering beside charts when space permits. Preserve the [native workspace](../k2-builder/references/record-experience.md). Style existing controls and keep headings, identity, muted hints and action groups readable without scripts.
For new applications follow [build waves](../k2-builder/references/view-waves.md). Verify a profile-free native baseline before adding a requested profile and reviewed assets.


Follow Builder environment and feedback guidance. Prefer native profile colours when sufficient. For generated workspaces with approved CSS/JS, default to [packaged assets](references/packaged-assets.md) on compatible K2. The project Web Component stays unplaced. Include it and its Style Profile explicitly in P&D. Verify links, public bytes, Designer and Runtime. Avoid IIS changes. See [Less memory](references/less-memory.md).

- [List controls](references/list-controls.md) — responsive native filter tools, Quick Search, preset buttons, wide grids, pagers, focus, forced colours and mobile checks.
- [Colour schemes](references/color-schemes.md) — edit palette.json, generate the adapter from installed Variables_Dynamic.css, and test variable and contextual coverage. Regenerate after K2 upgrades.
- [Manifest](references/manifest.md) — load the adapter first, application styles next and behavior last. Use versioned targets for cache changes. Prefer same-origin HTTPS. Check CSP, asset hashes, exact virtual and physical paths. Preserve mismatched IIS mappings and TLS protections.
- [Design](references/design.md) — scope every selector to `html:not(.designer)` or equivalent. Place `/* k2style: designer-guard */` beside a real early return before Designer DOM changes. Preserve native IDs, validation, accessibility and event handlers. Keep enhancements reversible, idempotent and usable if assets fail.
- Read [runtime checks](references/runtime-checks.md) for guided journeys, loading states or shell behavior. Choose [native tab navigation](references/native-tabs-sidebar.md) or [SmartObject navigation](references/smartobject-sidebar.md) by data source.

For K2 grid search and paging labels use the optional [grid helper](assets/template/case-accessibility.js) on project-owned English Forms. Respect existing labels, localize and retest after refresh. The service-case generator hashes hosted filenames. After manual edits version the targets again and verify actual browser content.

Run `scripts/k2style.ps1 COMMAND --manifest FILE` via the validated environment wrapper. [CLI](references/cli.md) covers doctor, plan, deploy, verify and inspect. Confirm author identity and supported FormsManager operations. Keep replaceExisting=false unless the exact replacement is authorized. Do not check in another person's work.

After authorized `deploy --confirm`, verify GUID, version, check-in and linked resources. Apply the exact profile to modern Forms and verify signed-in desktop and mobile layouts, keyboard focus, errors, reduced motion and Designer isolation. Report any untested paths.

`cleanup --confirm` targets the named unused profile. Only add `--assets` for declared hosted files. Physical and virtual directories remain.
