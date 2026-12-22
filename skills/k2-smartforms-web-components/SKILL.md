---
name: k2-smartforms-web-components
description: Build, validate, package, register and troubleshoot modern K2 5.9+ SmartForms Web Component controls including Gantt schedules. Check Designer isolation and Runtime behavior.
---

# Modern K2 controls

[Look up k2controls fields](../k2-builder/references/manifest-lookup.md)

For new applications follow [build waves](../k2-builder/references/view-waves.md) even for explicit advanced controls. Verify the native alternative first and complete the requested component afterward.


For an unplaced [Style Profile asset control](../k2-style-profiles/references/packaged-assets.md), use the dedicated generator and check profile links before removal. It never goes on a Form or View. The following placement rules apply to ordinary controls.

Use native controls when sufficient. Follow the builder environment and feedback process. Use SmartForms for placement and rules and Style Profiles for application styling.

1. Read the [manifest contract](references/manifest-contract.md). Scaffold with `scripts/scaffold-control.ps1` or adapt `assets/case-gantt`. Use an application-specific lowercase tag. Match the display name, tag, both registrations and placement. Prefix resource filenames with the full tag.
2. **Designer can load your CSS even on a page without your control.** Start every selector branch, including responsive rules, with the exact tag or `:host(exact-tag)`. Use a static light DOM preview, external scoped CSS and isolated Runtime markup. Follow the [isolation rules](references/isolation.md). Keep helpers private and avoid global mutations.
3. Extend K2BaseControl. Support actual property changes, keyboard interaction, fallback states and accessible errors. For one list binding consume `args.NewItems`. Keep authorization and persistence server-side. Use K2 rules for events, data loading and navigation.
4. Follow [testing](references/testing.md). Validate source, rehearse trusted code with `scripts/Test-ControlBrowser.ps1 -Source DIR`, package with `scripts/package-control.ps1`, then compare the ZIP, source and SmartForms placement. A ZIP passing static checks still needs browser verification.
5. Follow [deployment](references/deployment.md). Inspect dependencies and protect the current ZIP. Use the profile and exact control ID for updates. Check fresh Designer without instances, test real placements and verify each affected signed-in Runtime journey. Stop on layout changes, missing assets or mismatched hashes. Retain evidence and report skipped checks.
