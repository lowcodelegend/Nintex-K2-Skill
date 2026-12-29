# Package Style Profile assets with the app

Start with a semantic, unstyled K2 Modern Form. For colour-only work consider [native profile colours](https://help.nintex.com/en-us/k2five/userguide/current/Content/Create/StyleProfile/AdvancedColors.htm). For an approved workspace with custom CSS or JavaScript on compatible self-hosted K2 5.9+, use one **unplaced** modern Web Component per project. A Style Profile links to its static files. This requires K2 control registration, no server extension and no IIS edits.

Use only public browser assets. Never include identities, credentials, data, private configuration or authorization decisions. This K2 resource handler allowed anonymous reads. It is internal. Verify support, exact paths, CSP, content types and caching on every target. If custom controls are prohibited, use native styling or an approved existing [file host](manifest.md). Never provision infrastructure to get around a policy or a failed registration.

## Generate

The Builder Style step performs the following work after native verification. Use PowerShell 7 and the installed sibling skills. To prepare a workspace locally, choose **one** command with a fresh output directory. For a multi-page app read [the shell](shell.md).

```powershell
& ./scripts/New-K2WorkspaceProfile.ps1 -Forms $forms -Output $newStyle
# A complete app layout. Its look comes from your design.css.
& ./scripts/New-K2WorkspaceProfile.ps1 -Forms $forms -Output $newStyle -Layout Shell -Shell $shell -Palette $palette -Design $design
# Or convert a previously generated three-file workspace without touching live assets.
& ./scripts/ConvertTo-K2PackagedWorkspace.ps1 -Profile $oldProfile -Output $newStyle
```

The output contains the reviewed sources, palette, `carrier/`, a reproducible `<code>-profile-assets.zip`, checksum and `profile.json`. The manifest disables hosting and IIS. The adapter and layout CSS require a project-specific marker on a Runtime Form outside Designer. The script checks the current file URL and Form route before applying the marker. The static preview warns against placement and an accidental Runtime instance stays hidden. The control exposes no business data. Test script failure with the native Form still usable.

An independent custom profile may use its own approved carrier contract. A tag by itself never relaxes scoping checks. The built-in generator only accepts the project workspace layout and guarded script. Do not rename an unrelated control to get special validation.

## Register and verify

1. Confirm permission to register a public control. Capture the absent tag and a clean Designer baseline. Check source and ZIP with the [modern control tools](../../k2-smartforms-web-components/references/testing.md). Register once, retain the returned ID and verify the registered ZIP hash. Recheck Designer **before** linking any files.
2. Use only typed relative URLs. On the verified server a CSS URL has this shape. For JavaScript use `GETCUSTOMCONTROLSCRIPTFILE` and the declared script filename.

```text
/Runtime/Runtime/AnonymousResources.ashx?method=GETCUSTOMCONTROLSTYLEFILE&controlName=abc-profile-assets&fileName=abc-profile-assets-layout-0123456789abcd.css
```

3. Use `fileName` for profile links. Omitting the filename returned a two-byte response with status 200 on one test. Keep URL order, spelling and casing. Supply decoded URLs to [k2style](cli.md). A Designer edit may reject a handler ending in `.ashx`. Read back every stored link.
4. Run the local contract check and add the plain HTTPS Runtime base for actual responses.

```powershell
& ./scripts/Test-K2PackagedAssets.ps1 -Code ABC -Profile "$newStyle/profile.json" -RuntimeBaseUrl $runtime
```

   This compares original sources, control directory, ZIP, registered-link contract, ordered filename URLs, status, MIME and content. Only exact bytes or one appended CRLF are accepted. The control CLI checks the **registered** ZIP separately. Generic profile verification alone checks metadata for URL-only resources.
5. Apply the checked-in profile to the Forms. In a new signed-in tab confirm one request per resource, zero carrier elements, the intended script effect and computed styling. Check narrow widths, keyboard, script fallback and an unrelated Form. Compare Designer with and without the control stylesheet. Keep functional controls such as a Gantt separate.

## Changes, packaging and retirement

For a switch, back up the definition and inspect ID, version, category, checkout and consumers. Verify the replacement URLs first. Update the same profile after authorization. Check ID stability, new version, consumer set, Forms and resource traffic. Recheck direct references before retiring old assets. A zero placement count can coexist with live Style Profile links. Use `check-removal --tag TAG --expected-id GUID` before changing a control. To revise the assets of one live project profile, back up, then deploy the control with `--expected-id GUID --linked-profile GUID` and update the profile straight away with `replaceExisting` true. Pages load unstyled between the two steps. Any other linked profile blocks the change. Remove only an owned, unused control after its last profile link is gone.

Explicitly include both the control and the Style Profile in [Package and Deployment](../../k2-package-deployment/references/manifest.md). Check the native inventory and the actual KSPX with `scripts/inspect_profile_archive.py` in that skill. A plan alone cannot prove inclusion. A local sample on build 5.1021.26324.1 loaded two named assets with no placement and the archive contained the matching ZIP. The three-file generated workspace passed live checks separately. No cross-server import was tested.

For this VM's memory behavior and alternatives, see [Less and asset hosting](less-memory.md).
