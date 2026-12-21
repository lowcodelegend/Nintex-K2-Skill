# k2forms CLI

Use `scripts/k2forms.ps1 validate --manifest FILE` before deployment to check local bindings, rules, panel and list settings. It reads the manifest and linked data contract. The separate doctor and plan commands inspect live dependencies.


Generation and `verify` reject missing/conflicting View context on Form SetControlProperties actions and unscoped View sources inside Form validation expressions. These checks complement authoring-model hydration; successful XML round trips alone do not prove that K2 Designer or P&D can resolve a rule reference.

## Commands

| Command | Mutates K2 | Behavior |
| --- | --- | --- |
| `doctor --manifest` | No | Validate JSON, K2 connectivity, theme, Style Profile, native Worklist registration, SmartObjects, executable lookup Lists/types, methods, Admin contracts, tab layout, required method-input coverage, and required/read-only Create mappings. |
| `plan --manifest` | No | Show creates, replacements, application/Admin categories, lookup bindings, tabs/Worklist, external dependencies, and verification scope. |
| `deploy --manifest --confirm [--resume \| --forms-only]` | Yes | Generate and verify. `--resume` preserves existing declared artifacts and creates only missing ones; `--forms-only` preserves Views and replaces Forms only. |
| `verify --manifest` | No | Validate live definitions, installed Designer authoring-model hydration, installed Form-control availability flags such as `UnavailableOnFormLevel`, required metadata-initialized Boolean properties plus their `DisplayValue`/`NameValue`/`Value` triples, placed dropdown bindings, literal defaults, mutually exclusive master-detail Save paths and post-Create hydration, bypass controls/rules, tab order/content, Worklist properties/navigation rule, GUID references, category, theme, Style Profile, explicit legacy-theme mode, check-in state, and runtime routes. |
| `reconcile --manifest --confirm` | Yes | Update every manifest-declared Form in place: remove declined Style Profile bindings and exact known common header/footer layout/rule dependencies; for master-detail Forms also restore one parent-key-filtered/not-blank detail load after every master Read path. Preserve Form identity/category/business Views and unrelated actions, check in, and run full verification. Clean Forms are not versioned again. |
| `repair-view --manifest --view <exact-name> --expected-id <guid> --backup <path> --confirm` | Yes | Regenerate one exact manifest-declared View. Set its live GUID on the Authoring View, root control, and rule references before serialization. Verify the generated definition and back up the current definition before checkout, deployment, verification, and check-in through K2 management APIs. Refuse identity, name, category, primary SmartObject, Form-dependency, or checkout-state drift and undo a failed draft. |
| `inspect --manifest` | No | Print exact artifact GUIDs, versions, types, categories, Style Profile, legacy-theme mode, and checkout state. |
| `controls --manifest [--name <control>]` | No | Inventory registered K2 controls or inspect one control's supported metadata. |
| `find-control-usage --manifest --type <control>` | No | Locate live View examples using a registered control through supported management APIs. |
| `view-definition --manifest --view <exact-name>` | No | Return the complete live View definition through the supported management API for read-only field, layout, rule, identity, and generator diagnosis. |
| `view-control-definition --manifest --view <name> --type <control>` | No | Return one selected control and its related rule fragments for generator development. |
| `form-definition --manifest --form <exact-name>` | No | Return one live Form definition through the supported management API for layout, rule, state, and integration diagnosis. |
| `checkin --manifest --form <exact-name> --confirm` | Yes | Check in one exact manifest-declared form without regenerating or replacing it; report its checkout owner and resulting version. |
| `cleanup --manifest --confirm` | Destructive | Delete exact declared forms then non-reusable views and their owned validation patterns after environment-wide external dependency checks; remove exact empty fixed SmartForms descendant categories bottom-up. |
| `cleanup --manifest --confirm --manifest-only` | Destructive | Fast builder path: skip broad dependency discovery and delete exact declared Forms/non-reusable Views from their owned category or strict-ancestor orphan category; preserve reusable View dependencies and their validation patterns; remove exact empty fixed descendants. |
| `cleanup --manifest --confirm --delete-root-category` | Destructive | Additionally delete the exact application root after fixed descendants, but only when it has no remaining child categories or artifact links. Reserved for the final builder checkpoint or explicit standalone ownership. |
| `version` | No | Print the CLI version. |
| `selftest` | No | Verify identity-key normalization, required/read-only inputs, two-column label-above grouping/colon/hidden-cell behavior, control-scoped lookup sources/population/defaults, valid Button help events, bypass-button suppression, native chart composition, editable-list structural rejection, and idempotent multi-child workflow-state reconciliation without connecting to K2. |

Exit `0` means success, `2` means manifest/usage/safety validation failed, and `1` means an unexpected K2, network, or runtime error occurred. Set `K2FORMS_DEBUG=1` for full exception details.

Pre-fill verification uses the authoritative base-state rule even when workflow integration adds Start/Task states. Stored generated dates and GUIDs are validated by format, not by comparing them with a freshly generated value; a Form does not drift merely because UTC midnight passed. Other literals remain exact checks. Never remove workflow states or regenerate a valid Form to work around these verifier assumptions.

For interactive OIDC/forms-login Runtime checks, use `scripts/k2forms-runtime-browser.ps1 Start|Status|Wait|Capture|Stop`. This attended helper is separate from the management CLI: it launches visible Edge in the current user's desktop session, attaches only after authentication returns to the recorded Runtime origin, and writes redacted JSON plus screenshot evidence. Read [browser-verification.md](browser-verification.md) before use.

The CLI resolves K2 from `K2_INSTALL_DIR`, the SourceCode registry key, or `C:\Program Files\K2`. It is a 64-bit .NET Framework executable and loads the installed K2 client assemblies at runtime. Packages must not redistribute proprietary `SourceCode.*.dll` files.

Use `checkin` when verification finds a deliberately preserved form checked out after a supported Designer or workflow-integration edit. It refuses forms outside the manifest and relies on K2 authorization for the reported checkout owner. Do not use it to publish another designer's unreviewed work.

Use `repair-view` only for a generator defect where replacement would break an existing View GUID dependency. First prove the same update against a disposable View, supply the exact observed GUID, and use a new backup path. A temporary name suffix from K2 can change the generated Init event. The CLI restores the owning View name on its root, event sources and ViewID references before matching members. Check existing selection rules after deployment. The command does not delete or recreate the View, does not overwrite rollback evidence, and never edits K2 databases directly.

Prefer `--resume` after an unrelated interruption instead of repeating a full replacement. It treats existing artifacts as interruption checkpoints and the final verifier still checks the complete manifest. On K2 5.10, deleted Form/View identity metadata survives every connection and `FormsManager` refresh for the lifetime of the current CLR; creating in that process can allocate a hidden suffixed View identity before failing. Replacement therefore pre-renders all Views, deletes Forms before Views, emits one exact `REPLACEMENT RECOVERY REQUIRED` marker before any create, and lets the PowerShell entry point complete missing artifacts in one bounded fresh-process pass as part of the original ordinary `deploy` command. Callers do not run `--resume`, and unrelated deployment failures are never retried. Use `--forms-only` when Views are known-good and stable GUIDs matter; it fails fast if any declared View is absent and uses the same one-command fresh-process replacement boundary.

Use `--manifest-only` only when a validated solution manifest is the ownership boundary. It avoids one external-Form lookup per View, accepts only the expected or a strict-ancestor orphan category, and relies on K2 to reject remaining dependency violations. It discards current-identity cleanup drafts but refuses foreign checkouts.
