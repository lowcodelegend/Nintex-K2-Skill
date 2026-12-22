#requires -Version 7.2
# Repeatable application steps. Never automate prompts by guessing an environment, identities or approvals.
[CmdletBinding()]
param([Parameter(Mandatory,Position=0)][ValidateSet('Generate','Deploy','Verify','Test','Features','Analyze','Style','Control','Inspect','Simulate','Retire')][string]$Step,
 [Parameter(Mandatory)][string]$EnvironmentName,[Parameter(Mandatory)][string]$Directory,
 [string]$Brief,[string]$Accounts,[string]$Evidence,[ValidatePattern('^[A-Za-z][A-Za-z0-9-]{0,60}$')][string]$Continuation,[switch]$UseSavedSignIn,[switch]$AllowIis,[switch]$Confirm)
$ErrorActionPreference='Stop'
Set-StrictMode -Off
if($Continuation -and $Step -notin 'Retire','Inspect','Style','Control','Verify'){throw 'Continuation is limited to reviewed development waves and retirement.'}
$b=$PSScriptRoot
$e="$b/k2env.ps1"
. "$b/application-environment.ps1"
$f=(Resolve-Path "$b/../../k2-smartforms/scripts").Path
function Read-Artifact($file){Get-Content -LiteralPath $file -Raw -Encoding utf8|ConvertFrom-Json}
function Invoke-Bound([string]$file,[string[]]$options){
 $global:LASTEXITCODE=0
 & $e invoke --name $EnvironmentName --command (Resolve-Path -LiteralPath $file).Path @options
 if($LASTEXITCODE){throw "Profile operation failed at $(Split-Path $file -Leaf)."}
}
function Save-Artifact($file,$value){$value|ConvertTo-Json -Depth 80|Out-File -LiteralPath $file -Encoding utf8 -NoClobber}
function Compare-Inventory($first,$current,$allowed=''){
 $a=Read-Artifact $first
 $z=Read-Artifact $current
 if($a.code -cne $z.code -or $a.root -cne $z.root -or !$a.artifacts.Count -or $a.artifacts.Count -ne $z.artifacts.Count){throw 'Project namespace or inventory changed.'}
 foreach($item in $a.artifacts){
  $other=@($z.artifacts|Where-Object {$_.name -ceq $item.name -and $_.kind -ceq $item.kind})
  if($other.Count -ne 1 -or $other[0].id -ne $item.id -or ($item.consumers -join ',') -ne ($other[0].consumers -join ',')){throw "Identity or consumers changed for $($item.name)."}
  if($item.name -cin @($allowed)){
   if([int]$other[0].version -le [int]$item.version){throw 'In-place update did not advance the expected version.'}
  }elseif($other[0].version -ne $item.version){throw "Unexpected version change at $($item.name)."}
 }
}
$sessionOptions=@()
if($UseSavedSignIn){$sessionOptions=@('--saved-read',"$PSHOME/pwsh.exe")}
function Start-Journey($file,$log,[string[]]$extra=@()){
 if(!$Accounts){throw 'Provide a private map of owner and peer test identities.'}
 if(!$env:NODE_PATH -and (Test-Path -LiteralPath "$HOME/.cache/k2-runtime/node_modules/playwright-core")){$env:NODE_PATH="$HOME/.cache/k2-runtime/node_modules"}
 & node "$f/$file.cjs" $dir (Resolve-Path -LiteralPath $Accounts).Path $log confirm @extra @sessionOptions
 if($LASTEXITCODE -or !(Read-Artifact $log).complete){throw "Stopped at $file. Review the test receipt before any further writes."}
}
if($Step -in 'Deploy','Test','Style','Control','Retire' -and !$Confirm){throw 'Confirm the exact synthetic deployment and operation with -Confirm.'}
if($Step -eq 'Generate'){
 if(!$Brief){throw 'Provide a brief file.'}
 $intent=Read-Artifact $Brief
 $accepted=& "$b/Resolve-K2Trial.ps1" -Brief $intent
 $decisions=$accepted.plan
 if($intent.pattern -cin 'expense','investigation'){
  if(!$Accounts){throw 'Provide a private map of test users and the workflow execution principal.'}
  & "$b/New-K2RecordData.ps1" -Brief $Brief -Directory $Directory -EnvironmentName $EnvironmentName -Accounts $Accounts
  & "$b/New-K2RecordForms.ps1" -Directory $Directory
 }else{
  & "$b/New-K2Pattern.ps1" -Brief $Brief -Directory $Directory -EnvironmentName $EnvironmentName
 }
}
$dir=(Resolve-Path -LiteralPath $Directory).Path
$solution="$dir/solution.json"
$forms="$dir/forms.json"
$data="$dir/data.json"
$summary=Read-Artifact $solution
$spec=Read-Artifact $forms
$code=$summary.shortCode
$root=$summary.application.rootCategoryPath
if($code -cnotmatch '^[A-Z]{3,4}$' -or !$summary.name.StartsWith("$code.") -or !$root.Contains('\') -or $root.Split('\')[-1] -cne $summary.name -or
 $spec.application.rootCategoryPath -cne $root -or $spec.application.solutionCode -cne $code){throw 'Mismatched project namespace.'}
if($Step -eq 'Generate'){
 & "$f/k2forms.ps1" validate --manifest $forms
 if($LASTEXITCODE){throw 'Fix local Forms validation before deploying any artifacts.'}
 Save-Artifact "$dir/discovery.json" $decisions
 & "$b/k2build.ps1" validate -Manifest $solution
 $structure=& "$b/Test-K2TrialIntent.ps1" -Directory $dir -Initial
 Save-Artifact "$dir/design-checks.json" $structure
 "PASS checked the project boundary, shared header and discovery decisions before deployment."
 return
}
if($Step -eq 'Analyze'){
 if(!$Evidence){throw 'Choose a new private evidence directory.'}
 & "$b/Test-K2LocalPlan.ps1" -Directory $dir -EnvironmentName $EnvironmentName -EvidenceDirectory $Evidence
 return
}
$trial=Read-Artifact "$dir/trial.json"
if($trial.code -cne $code -or $trial.synthetic -isnot [bool] -or !$trial.synthetic -or $trial.kind -cnotin 'register','expense','investigation'){throw 'Expected a generated synthetic application.'}
$protected=$trial.kind -cne 'register'
if($Continuation -and !$protected){throw 'Register retirement uses the original SDK and browser key receipt.'}
if($protected){
 $design=Read-Artifact "$dir/brief.json"
 $source=Read-Artifact $data
 $expected=@('Submitters','Reviewers','Managers','Engine')
 if($trial.kind -ceq 'expense'){$expected+='Finance'}
 if($design.applicationDesign.roleSwitcher -ceq 'superusers'){$expected+='Superusers'}
 if($design.pattern -cne $trial.kind -or $design.synthetic -ne $true -or
    $source.name -cne $summary.name -or $source.database.name -cne $summary.name -or
    $source.database.server -cne 'localhost' -or !$source.k2.smartObjects.protectedService -or
    $trial.process -cne "$($summary.name) WFs\$code.Route work" -or
    ($trial.roles -join ',') -cne ($expected -join ',')){throw 'Unexpected trial details.'}
 foreach($role in $trial.roles){
  $definition=Read-Artifact "$dir/role-$role.json"
  if($definition.role.name -cne "$code.$role" -or $definition.role.description -cne "Managed by $($summary.name)"){throw 'Role namespace or ownership changed.'}
 }
 if((Read-Artifact "$dir/rights.json").process -cne $trial.process){throw 'Workflow rights mismatch.'}
}
if($Step -eq 'Features'){
 if(!$protected -or !$Accounts -or !$Evidence -or !$Confirm -or !$spec.application.styleProfile){throw 'Use a styled synthetic record workspace, test accounts, a private evidence folder and -Confirm.'}
 [void][IO.Directory]::CreateDirectory($Evidence)
 Start-Journey workspace-features "$Evidence/features-$([guid]::NewGuid().ToString('N')).json" @('features',$EnvironmentName,"$PSHOME/pwsh.exe")
 return
}
if(Test-Path -LiteralPath "$dir/reviewer-trial.json"){throw 'Check membership. Use Invoke-K2ReviewerTrial Restore before continuing.'}
$deployed="$dir/deployed.json"
if($Step -eq 'Deploy'){
 if(Test-Path -LiteralPath $deployed){throw 'Already deployed. Verify instead of repeating.'}
 & "$f/k2forms.ps1" validate --manifest $forms
 if($LASTEXITCODE){throw 'Fix the local Forms contract before reservation.'}
 Invoke-TrialEnvironment reserve-short-code --name $EnvironmentName --code $code --solution $summary.name --root-category $root --manifest $solution --live --new-only
 if($protected){
  $importer=(Invoke-TrialEnvironment show --name $EnvironmentName --summary --output json|ConvertFrom-Json).capabilities.workflowImporterSmartObjectId
  if(!$importer){throw 'An active workflow importer is required for this trial.'}
  foreach($role in $trial.roles){Invoke-Bound "$b/k2access.ps1" @('ensure-role',"$dir/role-$role.json",'confirm')}
  Invoke-Bound "$b/Invoke-K2Solution.ps1" @('deploy',$solution,'confirm','activate',$importer)
  Invoke-Bound "$b/k2access.ps1" @('deploy',"$dir/rights.json",'confirm')
  & "$b/New-K2RecordPolicy.ps1" -Directory $dir
  Invoke-Bound "$b/Set-K2RolePolicy.ps1" @('Apply',"$dir/policy.json",'confirm')
  Invoke-Bound "$b/Test-K2RecordHistory.ps1" @('Authorize',$data,"$dir/deployed.json",'confirm')
 }else{Invoke-Bound "$b/Invoke-K2Solution.ps1" @('deploy',$solution,'confirm')}
 Invoke-Bound "$b/Get-K2ApplicationIdentity.ps1" @($forms,$deployed)
 return
}
$now="$dir/check-$([guid]::NewGuid().ToString('N')).json"
try{
 Invoke-Bound "$b/Get-K2ApplicationIdentity.ps1" @($forms,$now)
 Compare-Inventory $deployed $now
}finally{if(Test-Path -LiteralPath $now){Remove-Item -LiteralPath $now}}
if($protected){
 foreach($role in $trial.roles){Invoke-Bound "$b/k2access.ps1" @('verify',"$dir/role-$role.json")}
 Invoke-Bound "$b/k2access.ps1" @('verify',"$dir/rights.json")
 Invoke-Bound "$b/Set-K2RolePolicy.ps1" @('Verify',"$dir/policy.json")
}
. "$b/workspace-presentation.ps1"
if($Step -in 'Verify','Retire','Style','Control','Inspect'){Test-WorkspaceAssets}
if($Step -eq 'Verify'){
 if($protected){Invoke-Bound "$b/Test-K2RecordHistory.ps1" @('Deny',$data)}
 Invoke-Bound "$b/Invoke-K2Solution.ps1" @('verify',$solution)
 if($Evidence){
  $ev=(Resolve-Path -LiteralPath $Evidence).Path
  Assert-WorkspaceBaseline
  $wave=(& "$b/Resolve-K2Application.ps1" -Design $summary.applicationDesign -RequireReady).wave
  $fingerprint=[ordered]@{}
  foreach($file in 'deployed.json','solution.json','forms.json','data.json','brief.json','trial.json','discovery.json','k2-data-access.json'){
   $fingerprint[$file]=(Get-FileHash -LiteralPath "$dir/$file" -Algorithm SHA256).Hash
  }
  if($protected){
   foreach($file in 'dispatch.json','application.sql','rights.json','policy.json'){
    $fingerprint[$file]=(Get-FileHash -LiteralPath "$dir/$file" -Algorithm SHA256).Hash
   }
  }else{$fingerprint['report.json']=(Get-FileHash -LiteralPath "$dir/report.json" -Algorithm SHA256).Hash}
  if($spec.application.styleProfile){
   $fingerprint['style/profile.json']=(Get-FileHash -LiteralPath "$dir/style/profile.json").Hash
   if((Read-Artifact "$dir/style/profile.json").packaged){
    foreach($file in 'style/carrier-live.json','style/resources.json','style/owned.json'){
     $fingerprint[$file]=(Get-FileHash -LiteralPath "$dir/$file").Hash
    }
   }
  }
  $proof=[ordered]@{code=$code;kind=$trial.kind;wave=$wave;verifiedUtc=[datetime]::UtcNow.ToString('o');sha256=$fingerprint}
  $file="$ev/$wave-verify.json"
  if(Test-Path -LiteralPath $file){
   $prior=Read-Artifact $file
   foreach($name in $fingerprint.Keys){if($prior.sha256.$name -cne $fingerprint[$name]){throw 'Trial changed since prior verification. Check the source and receipts.'}}
   # An early verification does not cover a later browser inspection.
   $screen="$ev/$wave-proof.json"
   if((Test-Path -LiteralPath $screen) -and $prior.verifiedUtc -lt (Read-Artifact $screen).finished){
    Save-Artifact "$ev/$wave-before-inspection-$([guid]::NewGuid().ToString('N')).json" $prior
    $proof|ConvertTo-Json -Depth 80|Set-Content -LiteralPath $file -Encoding utf8
   }
  }else{Save-Artifact $file $proof}
 }
 return
}
if(!$Evidence){throw 'Provide a private evidence directory.'}
$ev=[IO.Path]::GetFullPath($Evidence)
if($Step -eq 'Test'){
 if(!$Accounts -or (Test-Path -LiteralPath $ev)){throw 'Use a private identity map and a new evidence folder.'}
 & "$f/Test-K2ApplicationSessions.ps1" -Manifest $forms -Accounts $Accounts -UseSavedSignIn:$UseSavedSignIn
}
if($Step -eq 'Simulate'){
 if(!$protected){throw 'Simulation requires the completed local document scenario.'}
 if((Test-Path -LiteralPath "$ev/providers.json") -or (Test-Path -LiteralPath "$ev/connector-proof.json")){throw 'Review the existing connector receipts.'}
 Assert-WorkspaceBaseline
 & "$f/Test-K2ApplicationSessions.ps1" -Manifest $forms -Accounts $Accounts -UseSavedSignIn:$UseSavedSignIn
 $capture="$ev/connector-$([guid]::NewGuid().ToString('N')).json"
 Start-Journey record-connector $capture
 & "$b/test-document-integration.ps1" -Manifest $data -Proof $capture -Receipt "$ev/providers.json"
 Save-Artifact "$ev/connector-proof.json" (Read-Artifact $capture)
 & "$b/Test-K2RecordState.ps1" Retire $data $ev
 return
}
if($Step -in 'Style','Control','Inspect'){
 if(!$protected -and $Step -eq 'Control'){throw 'The schedule component requires the investigation pattern.'}
 Invoke-WorkspaceWave
 return
}
if($protected){
 & "$b/Invoke-K2RecordTrial.ps1" -Step $Step -Directory $dir -Evidence $ev -Accounts $Accounts -EnvironmentName $EnvironmentName -Confirm:$Confirm
 return
}
$test="$ev/test.json"
$check="$b/Test-K2RegisterData.ps1"
if($Step -eq 'Retire'){
 Invoke-Bound $check @('Purge',$data,$test,'confirm')
 if($spec.application.styleProfile){
  Invoke-Bound "$f/k2forms.ps1" @('cleanup','--manifest',$forms,'--manifest-only','--confirm')
  Remove-WorkspaceAssets
 }
 Invoke-Bound "$b/Invoke-K2Solution.ps1" @('cleanup',$solution,'confirm')
 Release-TrialNamespace
 Save-Artifact "$ev/retired.json" @{code=$code;utc=[datetime]::UtcNow.ToString('o');removed=$true}
 return
}
if($Step -ne 'Test' -or (Test-Path -LiteralPath $ev)){throw 'Test needs a fresh evidence folder.'}
[void][IO.Directory]::CreateDirectory($ev)
$report=Read-Artifact "$dir/report.json"
$v=$spec.application.views|Where-Object name -ceq $report.view
if(!$v.charts[0].height){throw 'This trial needs a grouped report.'}
$before=(Read-Artifact $deployed).artifacts|Where-Object name -ceq $v.name
if(!$before.id -or $before.consumers.Count -ne 1){throw 'Trial requires one owned chart consumer.'}
Start-Journey register-journey $test
Invoke-Bound $check @('Check',$data,$test,'read',"$ev/register-created.json")
if(@($spec.application.forms|Where-Object subformEditor).Count -or @($spec.application.views|Where-Object {$_.listSettings.editOnDoubleClick}).Count){
 Start-Journey register-editors "$ev/edit.json" @('edit')
 Invoke-Bound $check @('CheckEdit',$data,$test,'read',"$ev/register-edited.json")
 Start-Journey register-editors "$ev/restore.json" @('restore')
 Invoke-Bound $check @('Check',$data,$test,'read',"$ev/register-restored.json")
}
Copy-Item -LiteralPath $deployed -Destination "$ev/before.json"
$replacement="$ev/appearance.json"
$v.charts[0].height=[int]$v.charts[0].height+15
Save-Artifact $replacement $v
$draft="$dir/reviewed-forms.json"
& "$b/Update-K2ViewDraft.ps1" -Manifest $forms -Replacement $replacement -Destination $draft
Invoke-Bound "$f/k2forms.ps1" @('repair-view','--manifest',$draft,'--view',$v.name,'--expected-id',$before.id,'--backup',"$ev/chart-before.xml",'--confirm')
Invoke-Bound "$f/k2forms.ps1" @('verify','--manifest',$draft)
Invoke-Bound "$b/Get-K2ApplicationIdentity.ps1" @($draft,"$ev/after.json")
Compare-Inventory $deployed "$ev/after.json" $v.name
Copy-Item -LiteralPath $forms -Destination "$ev/forms-before.json"
Copy-Item -LiteralPath $draft -Destination $forms
Copy-Item -LiteralPath "$ev/after.json" -Destination $deployed
try{
 Invoke-Bound $check @('Page',$data,$test,'confirm')
 Start-Journey register-pages "$ev/pages.json"
}finally{
 if(Test-Path -LiteralPath "$test.paging.json"){Invoke-Bound $check @('Restore',$data,$test,'confirm',"$ev/register-paged.json")}
}
"PASS tested $code with two accounts. Keep the synthetic receipt for retirement."
