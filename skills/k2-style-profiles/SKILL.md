---
name: k2-style-profiles
description: Create, deploy and troubleshoot K2 Five Style Profiles, hosted or KSPX-packaged CSS and JavaScript, colour adapters and native navigation enhancements.
---

# K2 Style Profiles

[Look up k2style fields](../k2-builder/references/manifest-lookup.md)

Use [layout examples](../k2-builder/references/gallery.md) to enhance the [native workspace](../k2-builder/references/record-experience.md). Check [native languages](../k2-smartforms/references/localization.md), RTL, focus and script fallback.
For new applications follow [build waves](../k2-builder/references/view-waves.md). Verify a native baseline before adding a requested profile.


Follow Builder environment and feedback guidance. Prefer profile colours. For approved CSS/JS use [packaged assets](references/packaged-assets.md) on compatible K2. For several pages add the [shell](references/shell.md). Recommend its header language selector and ask which languages are needed. Its Web Component stays unplaced. Include both explicitly in P&D. Verify links, bytes, Designer and Runtime. Avoid IIS changes. [Less memory](references/less-memory.md).

A custom or branded profile styles the whole application, task Forms included: page, View and list headers, rows, fields, buttons, tabs, dialogs and font. A coloured header or sidebar over grey K2 pages is unfinished. Generate the [colour sheet](references/color-schemes.md) first: one palette covers all native parts. The design is yours. `k2style plan` warns about uncoloured parts.

- [List controls](references/list-controls.md) — progressive columns, mobile layouts, filters and paging.
- [Manifest](references/manifest.md) — load the adapter first, application styles next and behavior last. Prefer same-origin HTTPS. Check CSP, asset hashes, exact virtual and physical paths. Preserve mismatched IIS mappings and TLS protections.
- [Design](references/design.md) — scope every selector to `html:not(.designer)` or equivalent. Place `/* k2style: designer-guard */` beside a real early return before Designer DOM changes. Preserve native IDs, validation, accessibility and event handlers. Keep enhancements reversible, idempotent and usable if assets fail.
- Read [runtime checks](references/runtime-checks.md) for guided journeys, loading states or shell behavior. Choose [native tab navigation](references/native-tabs-sidebar.md) or [SmartObject navigation](references/smartobject-sidebar.md) by data source.

For K2 grid search and paging labels use the optional [grid helper](assets/template/case-accessibility.js) on project-owned English Forms. After manual edits version hosted filenames again and check the browser.

Run `scripts/k2style.ps1 COMMAND --manifest FILE` via the validated environment wrapper. [CLI](references/cli.md) covers doctor, plan, deploy, verify and inspect. Confirm author identity and supported FormsManager operations. Keep replaceExisting=false unless the exact replacement is authorized. Do not check in another person's work.

After authorized `deploy --confirm`, verify GUID, version, check-in and linked resources. Apply the exact profile to modern Forms and verify signed-in desktop and mobile layouts, keyboard focus, errors, reduced motion and Designer isolation. Report untested paths.

`cleanup --confirm` targets the named unused profile. Only add `--assets` for declared hosted files. Physical and virtual directories remain.
