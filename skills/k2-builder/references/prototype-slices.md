# Limited component examples

For a complete editable register or a protected SQL approval or investigation use [application trials](benchmarks.md). Use this page for isolated tests only.

Use an isolated local test environment, fresh reserved short codes and synthetic data only. Validate the profile, review permissions, confirm the root is absent, and use a new directory per run. Stop on failures. Keep receipts and backups until verification and retirement. Avoid real notifications.

## Register

Copy assets/patterns/register.json and set a reserved shortCode. Run New-K2Pattern.ps1 -Brief FILE -Directory FRESH -EnvironmentName ENV. Review the shared read contract and plan. Invoke Invoke-K2Solution.ps1 through k2env with deploy SOLUTION confirm, then verify SOLUTION. Expect a header, list and native category report. Compare empty and populated groups to controlled records. Replace one View per [wave guidance](view-waves.md). A shared read demo grants no maintenance UI. For edits, design the write boundary before creating the editor.

## Claims

Use the [SQL fixture](claims.md) for protected transactional writes and dispatch recovery. Use separate owner and reviewer identities. Run the attachment quarantine and stale edit tests. Keep native K2 File coverage on the case fixture. Run test-document-integration.ps1 for external simulations. Require a real library, host and identity tests before accepting any live integration.

## Investigations

Use PowerShell 7.2+ in the Builder skill directory. This publishes four synthetic workflows and grants test process rights. Review definitions first. These examples assume the validated local sandbox and an already reserved QIV.Investigations.

```powershell
$envName='nintex-local'
$d="$HOME/QIV-run"
$b=(Resolve-Path ./scripts).Path
$importer=(& "$b/k2env.ps1" show --name $envName --summary --output json|ConvertFrom-Json).capabilities.workflowImporterSmartObjectId
function Invoke-Fixture([string]$script,[string[]]$arguments){
 & "$b/k2env.ps1" invoke --name $envName --command "$b/$script.ps1" @arguments
 if($LASTEXITCODE){throw 'Inspect checkpoint and reconcile before retrying'}
}
& "$b/New-K2CaseBenchmark.ps1" -Code QIV -Directory $d -EnvironmentName $envName
Invoke-Fixture Invoke-K2Solution @('deploy',"$d/solution.json",'confirm','activate',$importer)
foreach($task in 'Review','Advice','Close','Followup'){
 Invoke-Fixture k2access @('deploy',"$d/$task-rights.json",'confirm')
}
function Invoke-CaseStep([string]$verb,[int]$revision){
 Invoke-Fixture Invoke-K2CaseBenchmark @("$d/coordinator.json",$verb,"$revision",'confirm')
}
Invoke-CaseStep Initialize 0
Invoke-CaseStep Insert 1
Invoke-CaseStep AdHoc 2
Invoke-CaseStep Complete 3
Invoke-CaseStep Complete 4
Invoke-CaseStep Complete 5
Invoke-CaseStep Verify 6
Invoke-Fixture Invoke-K2Solution @('verify',"$d/solution.json")
```

Check Review remains active during insertion and the independent Followup. Verify Advice then Close, three stage rows and four completed engine tasks. The coordinator requires one local writer and serial actions. Its journal and mutex cannot provide distributed transactions. Reconcile pending starts against K2 before recovery. Never delete the journal to retry. For multi-user access use the protected pattern and independently verify all guards.

## Inspect and retire

Use the [shared browser runner](../../k2-smartforms/references/saved-sign-in.md) against forms.json. Check actual counts, empty state, task context, denied access, identity and inherited debug state. Run package plan against the exact category. Record connector and permissions dependencies. Stop if unexpected data, consumers or active workflows appear.

For this case run Invoke-CaseStep Clear 6 after completion. For the register remove only tracked seed rows. For both run Invoke-Fixture Invoke-K2Solution @('cleanup',"$d/solution.json",'confirm') against their own manifests. Check categories and release reservations. Claims have a separate database retirement procedure.
