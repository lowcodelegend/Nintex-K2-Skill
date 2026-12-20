# CLI

From the skill directory, choose only the commands required. For scalar-only workflows use start with --data Field=Value. For an existing reviewed draft use activate MANIFEST --id ID --confirm or integrate for rules alone.

```powershell
& '.\scripts\k2wf.ps1' doctor '<manifest.json>'
& '.\scripts\k2wf.ps1' plan '<manifest.json>'
& '.\scripts\k2wf.ps1' render '<manifest.json>' --output '<workflow.json>'
& '.\scripts\k2wf.ps1' export '<manifest.json>' --output '<workflow.json>'
& '.\scripts\k2wf.ps1' export-id '<connection-manifest.json>' --id 35 --output '<reference-workflow.json>'
& '.\scripts\k2wf.ps1' deploy '<manifest.json>' --confirm
& '.\scripts\k2wf.ps1' import-draft '<manifest.json>' --importer '<SmartObject GUID>' --confirm
& '.\scripts\k2wf.ps1' start '<integrated.json>' --item 1 --confirm
& '.\scripts\k2wf.ps1' status '<manifest.json>'
& '.\scripts\k2wf.ps1' worklist '<manifest.json>'
& '.\scripts\k2wf.ps1' instance-data '<manifest.json>' --id 123
& '.\scripts\k2wf.ps1' action '<manifest.json>' --serial '123_16' --action Approve --confirm
& '.\scripts\k2wf.ps1' inspect '<manifest.json>'
& '.\scripts\k2wf.ps1' verify '<manifest.json>'
& '.\scripts\k2wf.ps1' unlock '<manifest.json>' --confirm
& '.\scripts\k2wf.ps1' cleanup '<manifest.json>' --confirm --delete-deployed
& '.\scripts\k2wf.ps1' selftest
```

`doctor <manifest>` verifies the selected Workflow Importer SmartObject using the manifest identity. `plan` previews the intended draft import and Designer steps. `render` does not mutate K2, but SmartForms-integrated rendering reads live SmartObject and form metadata. `export` copies the exact saved Designer JSON without locking it. Direct tasks emit and verify the manifest's explicit assignees; matrix-routed tasks emit and verify their resolver data-field destination. `deploy` imports a Designer draft through JSONata. For publication set publish=true and add --activate to deploy, or activate a reviewed saved draft by exact ID. Run verify. Verification asserts that the integrated form is checked in, plus topology, task assignment, connector geometry, required events, SmartObject mappings, task notification content, item references, Start/Task rules, and the runtime definition. For a non-integrated profile, run live commands through `k2env.ps1 invoke` so the protected password environment variable exists only in the child process. `cleanup --delete-deployed` requires the unchanged form, backup and receipt to restore prior states before deleting an instance-free workflow. The builder-only `--defer-smartforms-integration` option is safe only when a validated solution cleanup will delete the exact manifest-owned integrated Form in the next checkpoint.

`unlock` is an idempotent recovery command for workflows left locked by an interrupted CLI or browser session. K2 locks are client-session-sensitive, so a workflow can appear locked by the same AD username when the browser has a different client identifier. Do not follow the unlock with `GetUserProcessKprx` or use `GetProcessJson` for inspection; those calls reacquire the lock in this K2 build. `inspect`, `export`, and `verify` use the non-locking metadata/version-history path.

Cleanup checks runtime existence/instances once, removes SmartForms integration, unsets the K2 default runtime version, deletes exact runtime definitions without log deletion, then removes the exact Designer JSON/category link and the solution-specific `WFs` category when empty. Even when Designer and runtime definitions are already absent, direct cleanup checks for orphaned SmartForms integration and attempts the bounded category cleanup. Builder cleanup defers integration removal only because it deletes the validated manifest-owned Form next. `--delete-root-category` additionally removes the exact empty application root and is reserved for the final builder checkpoint or explicit standalone ownership.

With `--delete-deployed`, cleanup also removes a remaining native Workflow category-data link only when its type, full workflow name and leaf name all match the manifest. Other links remain. Workflow-provider category names can contain sanitized spaces; cleanup uses the category ID resolved from the manifest path, then deletes the category only after it is empty.

`import-draft` is an alias for `deploy`. Both use the dedicated Workflow Import Service. See [setup and import requirements](workflow-importer.md).

Exit code `0` indicates success, `2` is a validation/safety error, and `1` is an unexpected runtime error.

With a manifest, `doctor` opens the importer SmartObject connection in Integrated or explicit-credential mode. Commands that need Designer assemblies distinguish an unreadable path from a missing file. Check Windows process elevation when a protected assembly is unreadable. Use `K2WF_DEBUG=1` to include the exception stack on unexpected failures.

Development builds run the offline self-tests through the existing MSBuild script. Installed release packages contain compiled tools without vendor DLLs or source.

`selftest` is read-only and verifies explicit direct destinations plus the authoritative approval-matrix data-field destination without connecting to K2.
