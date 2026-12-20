# Profile reuse, importer setup, short codes and maintenance

## Reuse

Before investigating a K2 environment, validate the selected/default profile:

```powershell
& '<k2-builder-root>\scripts\k2env.ps1' validate
& '<k2-builder-root>\scripts\k2env.ps1' show --summary --output json
```

If validation passes, use the stored values and do not repeat full discovery. Apply this precedence when creating specialist manifests:

`explicit user/manifest value → selected environment profile → tool default`

The environment profile supplies K2 host, ports, integrated-authentication mode, security label, deployment user/credential reference, install directory, detected product build, Designer host token, public base URLs, optional integration capabilities, installed SmartForms legacy themes/Style Profiles/framework candidates, the chosen default Style Profile, the selected common-framework lifecycle/layout contract, and a durable solution-code registry. Normal build discovery reads `capabilities.langflow.available`, `capabilities.langflow.baseUrl`, and `capabilities.langflow.features`. Enable the command portal only when both the instance and `features.commandPortal` are available; enable each attachment path only when its corresponding feature is true. The detected flow and component IDs supply the normal mapping defaults. For SmartForms use `explicit manifest value → selected environment default → deliberate exception`; stop and ask while either selection is `unselected`. `k2forms` automatically consumes the selected header/footer contract unless `application.commonHeader` explicitly selects/overrides it or disables it with a reason. The profile does not replace application-specific SQL database settings.

Project `k2.integratedAuthentication`, `securityLabel`, `domain`, `userName`, and `passwordEnvironmentVariable` into the corresponding K2 connection fields in every specialist manifest. Keep `K2_DEPLOYMENT_PASSWORD` environment-wide; do not invent `CPR_K2_PASSWORD` or another solution-specific K2 password variable. Runtime OIDC/forms login and SQL Server `sa`/Windows Integrated database authentication are separate contexts and do not alter this K2 management identity.

For a non-integrated profile, run deployment and live authoring checks through the environment wrapper so it decrypts the credential only for the child process:

```powershell
& '<k2-builder-root>\scripts\k2env.ps1' invoke --name spk2-local --command `
  '<specialist-root>\scripts\k2forms.ps1' deploy --manifest '.\smartforms-manifest.json' --confirm
```

Rotate or repair the stored credential without changing project manifests:

```powershell
& '<k2-builder-root>\scripts\k2env.ps1' set-deployment-credential --name spk2-local
```

`validate` authenticates through K2 using the effective profile identity and fails if that authoring context is unavailable. If the protected file was copied from another machine or Windows account, recapture it; DPAPI protection is intentionally not portable.

Validation re-probes configured Langflow availability without rerunning full K2 inventory. Langflow is optional: an unreachable or unconfigured instance is reported with check status `unavailable` and sets the capability to `available: false`, but does not invalidate an otherwise healthy K2 profile. Reconfigure or clear it independently:

```powershell
& '<k2-builder-root>\scripts\k2env.ps1' set-langflow --name spk2-local --langflow-url 'https://langflow.example.com' --langflow-flow-id '<flow-guid>'
& '<k2-builder-root>\scripts\k2env.ps1' set-langflow --name spk2-local --no-langflow
```

## Workflow Importer

Check capabilities.workflowImporterSmartObjectId first. If an existing dedicated SmartObject passes k2wf doctor MANIFEST --importer GUID, bind it once with k2env.ps1 bind-workflow-importer --name ENV --id GUID --confirm. Use setup only for a new importer.

To author workflow drafts through the Workflow Import Service, follow the workflow skill's [asset staging and setup instructions](../../k2-workflows/references/workflow-importer.md). After discovery, run:

```powershell
& '<k2-builder-root>\scripts\k2env.ps1' setup-workflow-importer --name '<environment>' --assets-directory '<staged v1 path>' --confirm
```

The profile stores the generated SmartObject GUID in `capabilities.workflowImporterSmartObjectId`. `k2env invoke` passes that selection to `k2wf deploy` and Builder workflow checkpoints. Run Builder through the selected environment profile when deploying workflows. Repeat setup to verify the asset-path configuration after a K2 upgrade.

## Solution short-code uniqueness

Discovery and refresh inventory three- or four-letter prefixes already visible on K2 Forms and Views. Before creating any solution artifacts, check and reserve a code in the selected environment:

```powershell
& '<k2-builder-root>\scripts\k2env.ps1' check-short-code --name spk2-local --code EXP --solution 'EXP.Expense Claims' --live
& '<k2-builder-root>\scripts\k2env.ps1' inspect-short-code --name spk2-local --code EXP
& '<k2-builder-root>\scripts\k2env.ps1' reserve-short-code --name spk2-local --code EXP --solution 'EXP.Expense Claims' --root-category 'K2 Skills\EXP.Expense Claims' --manifest '.\solution-manifest.json' --live
& '<k2-builder-root>\scripts\k2env.ps1' list-short-codes --name spk2-local
```

When creating a new project with no previous registration, combine the check and reservation in one call using only the reserve command above with `--live --new-only`. This rejects any previous registration, even one with the same title. Review existing work before adopting. For ongoing projects, a normal reservation is idempotent for the same solution name and rejects another solution. `--live` refreshes only the targeted prefix instead of trusting the age of broad discovery inventory. `inspect-short-code` reports live Form/View names, categories, GUIDs, versions, and checkout owners. An observed but unreserved code also fails: use `--adopt-existing` only after this inventory proves the artifacts are the same solution created before the registry existed. `release-short-code` requires the matching solution name and `--confirm`; live artifacts can keep a released code observed and therefore unavailable.

## Maintenance

```powershell
& '<k2-builder-root>\scripts\k2env.ps1' list
& '<k2-builder-root>\scripts\k2env.ps1' set-default --name spk2-local
& '<k2-builder-root>\scripts\k2env.ps1' refresh --name spk2-local
```

Use `refresh` after K2 upgrades, IIS binding/application changes, or intentional movement of the K2 server. A failed validation is a reason to inspect the reported check and refresh only when the discovered change is expected.

Use `--root <path>` for isolated tests or centrally managed alternate stores. Do not place profiles or protected credentials in projects or under a skill directory. Do not add passwords, tokens, or SQL credentials to a profile.
