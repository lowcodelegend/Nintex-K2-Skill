# K2 environment profiles

- [Profile reuse, importer setup, short codes and maintenance](environment-reuse.md)

`k2env` stores reusable, non-secret K2 environment facts outside projects and installed skill payloads. Its default root is `%CODEX_HOME%\k2`, falling back to `%USERPROFILE%\.codex\k2`:

```text
k2\
├── credentials\
│   └── spk2-local.credential.clixml
├── config.json
└── environments\
    └── spk2-local.json
```

## First use

Run discovery once on a self-hosted K2 machine. It reads the K2 installation registry key and assembly version, maps the SmartForms applications and public binding from IIS, detects the default K2 security label, and verifies the authenticated management connection plus Designer and Runtime routes.

```powershell
& '<k2-builder-root>\scripts\k2env.ps1' discover --name spk2-local --default --langflow-url 'https://langflow.example.com' --langflow-flow-id '<flow-guid>'
```

Discovery also queries the supported K2 `FormsManager` API for installed themes, Style Profiles, and likely common framework views, including headers and footers. Candidates include their parameters, controls, view events/rule-action counts, version, category, and consumer-form count. It does not query or modify K2 databases.

When the installed default security label is `K2`, onboarding uses Windows Integrated authentication and stores no credential. When another label such as `K2SQL` is the default, `k2env.ps1` securely prompts for the reusable K2 deployment identity. It stores the resulting `PSCredential` under `credentials\` using Windows DPAPI, readable only by the capturing Windows identity; the environment JSON stores only the label, user name, `K2_DEPLOYMENT_PASSWORD` variable name, and opaque credential reference. No plaintext password is written to the profile, repository, command line, or persistent environment. Supply `--security-label LABEL --integrated true|false` only to override incorrect detection. Use `--user-name USER` to prefill the prompt. For unattended onboarding, an already protected orchestration process may supply `--capture-password-environment-variable NAME`; its value is imported into DPAPI storage and is not retained in the profile.

Use `detect-auth --output json` to inspect that decision without connecting or prompting. It also reports `workflowAccount`, the account K2 is set to run workflow steps as.

Run authentication detection from a process that can read the installed Designer configuration. Windows elevation, K2 management credentials and browser login are separate: a limited administrator token can be denied access to Program Files even while K2 management validation succeeds. An access-denied configuration or assembly read is not evidence that a password or DLL is missing. Confirm process elevation and file access before changing the profile or repairing a CLI; after correcting access, rerun detection before diagnosing workflow authoring.

`--langflow-url` records an optional Langflow base URL and probes its unauthenticated `/health_check` plus `/api/v1/version` endpoints. Add `--langflow-flow-id` to inspect the selected assistant flow through `/api/v1/flows/{id}`. The profile stores only non-secret capability facts: configured/available state, normalized base and health URLs, HTTP status, reported version, check time, diagnostic message, selected flow identity, detected Chat Input/Read File component IDs, and granular feature flags for the command portal, session history, streaming, image attachments, document attachments, and case MCP tools. Use `--no-langflow` to make the feature explicitly unavailable. On refresh, an existing URL and matching flow ID are preserved unless a different selection is supplied; on first discovery, `LANGFLOW_SERVER_URL` and `LANGFLOW_FLOW_ID` are used when no explicit choices are present.

After first discovery, inspect `smartForms.styleProfiles`. If `smartForms.styleProfileSelection` is `unselected`, present each profile's display name, system name, category, and GUID and ask which should apply to newly generated forms by default. Persist either the exact selection or a deliberate opt-out:

```powershell
& '<k2-builder-root>\scripts\k2env.ps1' set-style-profile --name spk2-local --style-profile 'PSF UX v1'
& '<k2-builder-root>\scripts\k2env.ps1' set-style-profile --name spk2-local --no-style-profile
```

This default applies to every application in the environment. Change it only when the user asks. Name an application's own profile in that application's manifest.

The selector accepts an unambiguous display name, system name, or GUID. `refresh` re-inventories the server and preserves a selected profile by GUID, or preserves an explicit `none`; if the selected profile disappeared, selection returns to `unselected`.

Then resolve `smartForms.commonHeaderSelection`. Use `inspect-framework` with a hint from the project or live inventory. Confirm whether an existing bundle is wanted. Without one, plan a shared project header for standalone Forms. Inspect live candidates and existing consumer mappings, and agree which callable user initialization/server rules the Form must invoke, how parameter values should be initialized, whether values must instead be transferred to controls on server load, and whether a paired footer has an ordering rule. If no shared framework is wanted, persist a deliberate `none`:

```powershell
& '<k2-builder-root>\scripts\k2env.ps1' inspect-framework --name spk2-local --hint 'Header'
& '<k2-builder-root>\scripts\k2env.ps1' set-common-header --name spk2-local --view '<exact-name-or-guid>' --footer '<exact-name-or-guid>' --instance-name Header --title '' --collapsible false --initialize-event Init --server-rule ServerPreRender --server-load-order rules-then-transfers --parameter 'AppId={{solution.code}}' --control-transfer 'Main Header Data Label={{form.name}}' --control-transfer 'Sub Header Data Label={{application.name}}'
& '<k2-builder-root>\scripts\k2env.ps1' set-common-header --name spk2-local --no-common-header
```

Supported parameter/control-transfer templates are `{{form.name}}`, `{{application.name}}`, `{{application.rootCategoryPath}}`, and `{{solution.code}}`; literal values are also valid. Persist the independently discovered instance name, visible title, collapse setting, and server-load action order. Repeat `--server-rule` when more than one View server rule must be called. `inspect-framework` (and its compatibility alias `inspect-header`) reports parameters, controls, and events plus up to 25 consumer forms. Inspect representative definitions to distinguish inherited View rules from explicit Form lifecycle calls. Server-side View rules do not fire automatically: the generator must call each configured rule from Form server load. All configured control mappings share one transfer-data action; `--server-load-order` determines whether it precedes or follows the rule calls. The selected header and optional footer are persisted by GUID, and refresh preserves the contract only while both still exist.
