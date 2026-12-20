# Generate and verify a complete application

Use for **new, synthetic, local** projects on Windows with an authorized K2 environment, HTTPS Runtime and two dedicated test accounts. Match business intent in [discovery](composition.md). If policies, roles or data shape differ, compose with specialist skills. Use [component examples](prototype-slices.md) for a read-only register, a SmartBox coordinator or isolated smoke tests.

## Choose one brief

Copy one JSON file into a private work directory. Change `shortCode` (3–4 uppercase letters), `title` and the business choices. Preserve the required capabilities. Start from the business request and explain material assumptions. `Resolve-K2Trial.ps1 -Brief FILE` validates the supported combination. A trial exercises the whole preset, including its listed features.

- [Shared register](../assets/patterns/equipment.json) uses SmartBox CRUD and a separate single-source Query. Title and RecordId are implicit. Set `fields` with Text names or `Units:Number` and `Cost:Decimal`. Require Title and the form's mandatory fields. Choose a separate text `reportGroup`. Adjust `listExperience` for search, presets and editor tasks per [list choices](../../k2-smartforms/references/list-experience.md). Remove optional tasks that don't fit. This preset explicitly permits shared synthetic edits. Never use it for confidential or owner-scoped records.
- [Expense](../assets/patterns/expense-desk.json) supports draft lines, totals, receipts, return, correction, approval, rejection and finance from the inclusive `financeFrom` amount in `currency`. Enter a decimal string and a three-letter currency. `requireDocument` is independent. Optional `stagePlan` overrides `approval` and `finance` captions and business days, e.g. `{"approval":{"caption":"Lead review","days":3},"finance":{"caption":"Budget check","days":2}}`. The ordinary reviewer holds both review and finance for the test. Separate actors require additional accounts and tests.
- [Investigation](../assets/patterns/investigation-desk.json) provides protected participation, comments, versioned documents, stage templates and snapshots, optional and independent work, transfers, reminders, escalation and lifecycle actions. The `stagePlan` slots are `review`, `optional` and `closure` with the same options. Days are integers 1–30. To omit Gantt remove `gantt` from capabilities. Keep `timeline` for a native schedule. [Stage behavior](stage-composition.md) covers business and workflow boundaries.

Protected presets use application-owned SQL on localhost, advanced SmartObjects with connected user mappings and K2 roles, native Forms and real K2 work. No new broker. K2 File values are stored in the protected application database. The inbox is local. Email is disabled. Allow the synthetic clock, policy and test membership changes only on these isolated projects.

All begin unstyled. To add a Style Profile with scoped hosted CSS and JS set `applicationDesign.styleProfile` and `customCode` true. Select those extensions only with user approval. A requested Gantt keeps its native list. The later control wave registers a project-specific package after Designer isolation checks. Use separate hosting and registration plans for promotion.

## Run from the installed Builder directory in PowerShell 7

Validate `scripts/k2env.ps1` first. A protected trial needs a local workflow importer and an authorized database creator. Supply a private JSON identity map with `owner`, `peer` and, for protected workflows, `engine`. Values are distinct qualified K2 names. The owner manages the synthetic app, the peer is an ordinary reviewer and the engine is the actual execution identity. No credentials. Never print identity files or commit output. Use [dedicated Edge](../../k2-smartforms/references/saved-sign-in.md) on the same VM, owner first. Confirm both sign-ins before writes. Add `-UseSavedSignIn` only for explicitly approved browser autofill. Stop on rejection or MFA.

```powershell
$b=(Resolve-Path ./scripts).Path
$run=@{
  EnvironmentName=$envName
  Directory=$freshDirectory
  Accounts=$identityFile
  Brief=$briefFile
  RequireRelease=$true
}
# Add $run.UseSavedSignIn=$true when authorized.
# Add $run.SimulateConnectors=$true for isolated provider tests on protected apps.
& "$b/Invoke-K2Qualification.ps1" @run
# After verifying intent, environment, ownership and authorization
& "$b/Invoke-K2Qualification.ps1" @run -Confirm
& "$b/Test-K2ApplicationEvidence.ps1" -Directory $freshDirectory -RequireRelease
```

Preview makes no deployment. Confirm uses a new directory, checks and reserves the code live, publishes the project, tests both users and verifies stored state. It runs inspection, verification and local package analysis on every requested wave. Never separately reserve the code first for this runner. Keep the installation unchanged until it returns. Live trials run sequentially. The register intentionally amends a chart View, checks the consumer IDs and replays its keyboard and chart selections. Temporary paging data is removed after checking traversal. The protected trial compares SQL state with K2 reporting. `-SimulateConnectors` tests local bytes with mock SharePoint and custom hosts. No external communication or target import.

## Review and cleanup

- Review `run.json`, `run-result.json`, `qualification.json`, per-wave plans and `evidence`. Read the records supporting each claim. `scripts/test-qualification.ps1 -Directory DIR` checks that altered copies fail offline. The evidence gate validates consistency. Record the prompt, installed release, independent operator, changes and assistance separately. Any code repair needs a fresh trial for independent acceptance.
- On interruption, keep the output. Inspect the last browser receipt, applied roles, business revisions, operation receipts, task history and current K2 state. Never replay Deploy, Test, Start or a decision on timeout. For inspection and recovery see [individual operations](application-operations.md).
- Keep a requested flagship. Retire a disposable trial only with removal authorization and verified ownership. Use `Invoke-K2Application.ps1 Retire -EnvironmentName $envName -Directory $freshDirectory -Evidence "$freshDirectory/evidence" -Confirm`. It removes the project's data, definitions, roles, assets and reservation. Verify `evidence/retired.json` and namespace availability. Preserve unrelated projects and local proof.
