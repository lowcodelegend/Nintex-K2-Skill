# k2style CLI

## Commands

Use [packaged resources](packaged-assets.md) for generated custom workspaces. Run `Test-K2PackagedAssets.ps1` for actual relative URLs and bytes. `New-K2WorkspaceProfile.ps1 -Delivery Iis` is a separate authorized alternative. The Builder Style step needs `-AllowIis` to deploy that alternate draft.

| Command | Mutates | Behavior |
| --- | --- | --- |
| `doctor --manifest <path>` | No | Validate the manifest, local sources, runtime-only guards, safe motion scoping, installed IIS/K2 prerequisites, authenticated K2 management connectivity, effective author context, and the public Style Profile load/deploy/check-in contract. |
| `plan --manifest <path>` | No | Show create/update/conflict state, GUID/version/consumers, IIS mapping, exact ordered files, sources, URLs, and verification scope. |
| `deploy --manifest <path> --confirm` | K2 and any configured file host | Check in and verify the Style Profile. Packaged profiles skip IIS. A hosted manifest may copy files. Creating a new mapping needs explicit `configureIis=true` and `--allow-iis`. An already-current checked-in profile is not versioned again. |
| `verify --manifest <path>` | No | Verify checked-in metadata/category, exact ordered type/URL contract, hosted HTTP status/MIME type, and source/served SHA-256 equality. |
| `inspect --manifest <path> [--definition]` | No | Print GUID, version, names, category, checkout state, consumer count, decoded files, and optionally raw K2 JSON. |
| `cleanup --manifest <path> --confirm [--assets]` | K2; optional files | Delete the exact zero-consumer non-system profile. `--assets` also deletes only declared hosted files, not the directory or virtual directory. |
| `version` | No | Print the CLI version. |
| `selftest` | No | Test K2 authoring JSON round-trip, URL encoding, CSS/JS file order, and additional hosted-asset separation without connecting to K2. |

Exit `0` means success, `2` means usage/manifest/safety validation failed, and `1` means an unexpected K2, IIS, network, or runtime error. Set `K2STYLE_DEBUG=1` to include full exception details.

Mutating commands require `--confirm`. Always run `plan` first.

The executable resolves K2 from `K2_INSTALL_DIR`, the SourceCode registry key, or `C:\Program Files\K2`. It is a Windows x64 .NET Framework CLI and loads proprietary assemblies from the local K2 installation; packages must not redistribute `SourceCode.*.dll`.

Style Profile definition loads, deployment, and check-in all use the same `FormsManager` connection. In non-integrated mode, `doctor` authenticates the configured security-label account and reports a context such as `K2SQL:K2Admin`; K2 stamps that connected identity as author. The CLI never accepts an author override.

## Typical use

```powershell
$tool = 'skills/k2-style-profiles/scripts/k2style.ps1'
$manifest = '.\style-profile-manifest.json'

& $tool doctor --manifest $manifest
& $tool plan --manifest $manifest
& $tool deploy --manifest $manifest --confirm
& $tool inspect --manifest $manifest
& $tool verify --manifest $manifest
```

Use `cleanup --confirm` only for disposable or explicitly retired profiles. If any Form consumes the profile, cleanup stops and reports the consumers.

## Colour-scheme helpers

`new-k2-color-scheme.ps1` reads the target installation's dynamic K2 variable
contract and generates a Runtime-guarded semantic adapter.
`test-k2-color-scheme.ps1` rejects missing variables, missing contextual
redefinitions, and unguarded selectors. `audit-runtime-colors.ps1` then opens
an authenticated Form in headless Edge, confirms the expected stylesheet and
computed variable inventory, records representative native colours/contrast,
captures a screenshot, and rejects page overflow. See
[color-schemes.md](color-schemes.md) for the required sequence.

## Runtime UX validation

For application shells and DOM enhancement, the separate browser validator exercises behavior the management CLI cannot observe:

```powershell
& 'skills/k2-style-profiles/scripts/test-runtime.ps1' `
  -Config '.\runtime-validation.json' `
  -Output '.\runtime-validation-results.json'
```

It validates delivery headers, Designer isolation, cold-load flashing after first contentful paint, cached warm transitions, synchronous transition cover, readiness fail-open, overflow, and browser diagnostics. `k2style` manifest validation also rejects an important native-input border/background override that has no later invalid treatment with equal or greater specificity.

Manifest validation rejects transition, animation, and scroll-behavior declarations applied
through universal selectors. Even a Runtime-scoped selector such as
`html:not(.designer) *` reaches native K2 dropdowns and can break popup positioning under a
reduced-motion preference.

For a Northstar case solution, `capture-browser-page-cdp.mjs --click-name <native-control-name>` clicks the real named K2 action before capture and records invalid controls, visible treatment, summary, ARIA state, focus, selected-screen state, compatibility-probe state, overflow, and diagnostics. Repeat `--click-name` to execute a real multi-screen sequence, use `--dismiss-dialogs` when intermediate actions show native K2 feedback, and add `--palette-probe-text <text>` to open, focus, and query the real command-palette Web Component after navigation. The result also records computed completed-step indicator and tick geometry.

`capture-k2-runtime-ux-evidence.ps1` exposes validation through `-ValidationClickNames` and exact optional `-ExpectedInvalidCounts`. Use `-InteractionClickNames @{ '<Form>' = @('<first>','<next>') }` for an ordered navigation sequence and `-CommandPaletteProbeTexts @{ '<Form>' = '<text>' }` for the post-navigation palette gate. Run guided navigation, validation, completed-tick, and palette paths at desktop and mobile widths at minimum.
