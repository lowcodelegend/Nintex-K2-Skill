# Deliver workspace styling through K2

The [independent builds](l5-results.md) ran on 1.3.1. This follow-up changes delivery of optional custom CSS and JavaScript in 1.4.0. The retained Harbour quality application exercised the new route after acceptance. The change has L4 evidence. It did not trigger three additional application builds.

## What changed

- Native K2 Modern stays first. Simple branding can use [native profile colours](https://help.nintex.com/en-us/k2five/userguide/current/Content/Create/StyleProfile/AdvancedColors.htm). For generated workspaces with custom front-end code, the [Style Profile tools](../skills/k2-style-profiles/references/packaged-assets.md) build a project-specific Web Component containing the palette, layout and browser enhancement. The profile references versioned filenames using relative K2 URLs. The control has no placements.
- Generated files require a project marker outside Designer. The script checks its own source and the Form route. Ordinary controls keep their original tag-scoped CSS checks. The resource handler serves public content. Keep personal data, credentials and business authorization outside these resources.
- The Builder installs and verifies the registered resource control before applying a profile. Removal checks both normal placement dependencies and profile links. The CLI refuses a new IIS mapping without a separate opt-in. Generating a workspace does not require IIS edits.
- Package planning explicitly includes `Control` and `StyleProfile` definitions. `inspect_profile_archive.py` compares the ZIP and ordered native profile links with an actual local KSPX. A plan and an archive answer different questions.

## Evidence on the development VM

The earlier two-file example loaded one styled message with zero component instances. Its KSPX contained the reviewed control ZIP byte for byte and the two ordered filename links. Resource responses matched the originals plus one CRLF. The verifier accepts an exact match or that one suffix.

The migration checked the saved profile, consumers, checkout and actual file hashes. A clean generation from the original native Form and conversion of the previous profile produced identical ZIPs. A browser preview suppressed the old links. K2 then registered the unplaced control and returned all three resources with the expected MIME types and content. The profile retained its ID, advanced from version 1 to 2 and kept four consumers.

Both signed-in users loaded the new files without requests to the previous location. Owner and reviewer schedules showed six and zero rows respectively. At 1366 and 375 pixels all seven tabs were within bounds. The lowest measured solid-background contrast was 6.67:1 in both samples. With the profile script blocked, native creation remained visible. Both the schedule and resource control passed a simultaneous Designer check with zero differences over 695 sampled elements. The 38 Form, View and SmartObject identities and versions were unchanged.

The Control CLI observed zero direct placement dependencies and three profile links. A read-only removal check refused the linked control. The new local plan listed 43 definitions including the two controls and no data. The earlier 41-definition result counted the Gantt ZIP separately. No Harbour archive or target deployment was requested. The K2 filename handler is internal. Check compatibility after upgrades and on each target.

The migration then verified no remaining links across 19 visible Style Profiles and removed the old project-specific mapping and its three hash-checked files. Designer and Runtime worked after the change. The first short Designer check timed out during warm-up. No shared mapping was created. Default Web Site was unchanged.

## Less memory

| Observation in the same IIS worker | Less processes | esbuild children |
|---|---:|---:|
| Before registering the resource control | 29 | 12 |
| After registration and Designer check | 29 | 12 |
| After changing the live Style Profile | 29 | 12 |
| Just after deleting the superseded mapping | 29 | 12 |
| After reopening Designer and Runtime | 31 | 13 |

The earlier deployment stall coincided with SQL physical memory pressure, only 6,720 KB available for a requested 8,536 KB grant, and four waiting grants. The coordinator trimmed the K2 IIS worker's resident set once. Resident memory fell from 8,506 to 30 MiB and the waiting queue cleared within roughly eight seconds. That intervention left private allocations intact. The subsequent migration ran in the same worker.

The observed accumulation is consistent with K2 starting new compiler workers when applications reload after IIS changes. It does not establish a vendor memory leak or make the compiler the sole cause. Avoiding per-project mappings removes that source of configuration changes. See [manual memory measurements and recovery limits](../skills/k2-style-profiles/references/less-memory.md).

## Focused reproduction

Use `python -I -B -S build/test-profile-assets.py`, `skills/k2-package-deployment/tool/tests/Test-PackageConfiguration.ps1` and `build/test-qualification-release.ps1 -PackagePath <suite.zip>`. The first checks both tag lengths, ordinary controls, escaping CSS, changed resources, package omissions and URL order. The release test builds a profile offline from the installed skills and rejects attempted hosting, path traversal, stale URL syntax and a different control. These checks require no new business apps.
