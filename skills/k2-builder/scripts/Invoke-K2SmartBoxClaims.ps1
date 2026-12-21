#requires -Version 7.2
# A single fresh, native two-account trial. Never replay an uncertain write.
[CmdletBinding()]
param([Parameter(Mandatory)][string]$EnvironmentName,[Parameter(Mandatory)][string]$Brief,
 [Parameter(Mandatory)][string]$Directory,[Parameter(Mandatory)][string]$Accounts,
 [switch]$UseSavedSignIn,[switch]$RequireRelease,[switch]$Confirm,[switch]$Retire)
$ErrorActionPreference='Stop'
Set-StrictMode -Off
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
$box=(Resolve-Path "$b/../../k2-smartbox-smartobjects/scripts/k2smartbox.ps1").Path
$forms="$f/k2forms.ps1"
$wf=(Resolve-Path "$b/../../k2-workflows/scripts/k2wf.ps1").Path
$records="$b/Invoke-K2ExpenseRecords.ps1"
$queries="$b/Invoke-K2SmartBoxQueries.ps1"
$methods="$b/Set-K2SmartBoxMethods.ps1"
$acl="$b/Set-K2RolePolicy.ps1"
$access="$b/k2access.ps1"
$identify="$b/Get-K2ApplicationIdentity.ps1"
$dir=$ExecutionContext.SessionState.Path.GetUnresolvedProviderPathFromPSPath($Directory)
$ev="$dir/evidence"
$data="$dir/data.json"
$report="$dir/policy.json"
$solution="$dir/solution.json"
$flow="$dir/routing.json"
$ui="$dir/forms.json"
$identity=(Resolve-Path -LiteralPath $Accounts).Path
$design=& "$b/Resolve-K2SmartBoxClaims.ps1" -Brief $Brief
$code=$design.code
if((Split-Path -Leaf $dir) -cne $code){throw 'Use the assigned code as the project folder name.'}
$settings=Invoke-TrialEnvironment show --name $EnvironmentName --summary --output json|ConvertFrom-Json
if(!$settings.lastValidatedUtc -or $settings.k2.host -notin 'localhost','127.0.0.1',$env:COMPUTERNAME -or
 !$settings.capabilities.workflowImporterSmartObjectId){throw 'A validated local K2 environment with a workflow importer is required.'}
$oldImporter=$env:K2_WORKFLOW_IMPORTER_SMARTOBJECT_ID
$build=& "$b/Get-K2ApplicationBuild.ps1" -RequireRelease:$RequireRelease
function Test-ExpenseAssets($to){
 Invoke-Bound $identify @($ui,$to)
 Compare-Inventory "$dir/deployed.json" $to
 Invoke-Bound $box @('verify','--manifest',$data)
 Invoke-Bound $forms @('verify','--manifest',$ui)
 Invoke-Bound $wf @('verify',$flow)
 Invoke-Bound $acl @('Verify',$report)
 Invoke-Bound $access @('verify',"$dir/rights.json")
}

function Invoke-Segment([string]$name,[scriptblock]$command){
 Write-Output "Running $code native $name"
 $start=[datetime]::UtcNow.ToString('o')
 . $command
 $row=[ordered]@{code=$code;phase='native';step=$name;started=$start;ended=[datetime]::UtcNow.ToString('o')}
 Save-Artifact "$dir/native-$name.done.json" $row
 $stages.Add($row)
}
function Start-BrowserChecks([string]$mode,[string]$file){
 $sessionOptions=@()
 if($UseSavedSignIn){$sessionOptions=@('--saved-read',"$PSHOME/pwsh.exe")}
 if(!$env:NODE_PATH -and (Test-Path "$HOME/.cache/k2-runtime/node_modules/playwright-core")){$env:NODE_PATH="$HOME/.cache/k2-runtime/node_modules"}
 if(Test-Path -LiteralPath $file){throw 'Choose fresh browser evidence.'}
 & node "$f/expense-journey.cjs" $dir $identity $file confirm $mode @sessionOptions
 if($LASTEXITCODE -ne 0){throw "Stopped in $mode. Do not repeat an uncertain operation."}
 $result=Read-Artifact $file
 if(!$result.complete -or $result.code -cne $code -or $result.journey -cne $design.kind){throw 'Incomplete browser test.'}
}
function Test-ExpensePlan($target){
 & "$b/New-K2SmartBoxClaims.ps1" -EnvironmentName $EnvironmentName -Directory $target -Brief $Brief -Accounts $identity
 & "$b/k2build.ps1" validate -Manifest "$target/solution.json"
 if($LASTEXITCODE){throw 'Local manifest validation failed.'}
 Invoke-Bound $forms @('validate','--manifest',"$target/forms.json")
 Invoke-Bound $box @('plan','--manifest',"$target/data.json")
 Invoke-Bound $wf @('plan',"$target/routing.json")
}
try{
 $env:K2_WORKFLOW_IMPORTER_SMARTOBJECT_ID=[guid]$settings.capabilities.workflowImporterSmartObjectId
 if($Retire){
  if(!$Confirm){throw 'Confirm retirement.'}
  $proof=& "$b/Test-K2SmartBoxEvidence.ps1" -Directory $dir -RequireRelease:$RequireRelease
  $original=Read-Artifact "$dir/qualification.json"
  if(($proof|ConvertTo-Json -Depth 25 -Compress) -cne ($original|ConvertTo-Json -Depth 25 -Compress)){throw 'Qualification evidence changed.'}
  $begin=Read-Artifact "$dir/run.json"
  if($begin.inputSha256 -cne (Get-FileHash -LiteralPath $Brief).Hash -or $begin.environment -cne $EnvironmentName){throw 'Wrong target or submission.'}
  . "$b/../assets/expenses/retire.ps1"
  return
 }
 if(Test-Path -LiteralPath $dir){throw 'Fresh project required. Inspect previous runs instead of replaying writes.'}
 $inputHash=(Get-FileHash -LiteralPath $Brief).Hash
 $status=@(Invoke-TrialEnvironment check-short-code --name $EnvironmentName --code $code --live)
 if($status -cnotcontains "Short code $code is available in environment '$EnvironmentName'."){throw 'Code is already in use.'}
 if(!$Confirm){
  $parent=(Resolve-Path -LiteralPath (Split-Path -Parent $dir)).Path
  $leaf='preview-'+[guid]::NewGuid().ToString('N')
  $temp=Join-Path $parent $leaf
  if(Test-Path -LiteralPath $temp){throw 'Preview folder exists.'}
  try{Test-ExpensePlan $temp}
  finally{
   if(Test-Path -LiteralPath $temp){
    $item=Get-Item -LiteralPath $temp
    if($item.FullName -cne $temp -or $item.Parent.FullName -cne $parent -or $item.Name -cne $leaf -or
       !$item.PSIsContainer -or $item.LinkType -or @(Get-ChildItem -LiteralPath $temp -Force|Where-Object {$_.PSIsContainer -or $_.LinkType -or $_.Extension -ne '.json'}).Count){
     throw 'Review unexpected preview folder contents.'
    }
    Remove-Item -LiteralPath $item.FullName -Recurse -Force
   }
  }
  'Preview complete. No deployment, document upload or task action.'
  return
 }
 $started=[datetime]::UtcNow.ToString('o')
 $stages=[Collections.Generic.List[object]]::new()
 Invoke-Segment Generate {
  Test-ExpensePlan $dir
  if((Get-FileHash -LiteralPath $Brief).Hash -cne $inputHash){throw 'Input changed during generation.'}
  [void][IO.Directory]::CreateDirectory($ev)
  Save-Artifact "$dir/run.json" ([ordered]@{kind=$design.kind;code=$code;build=$build;started=$started;inputSha256=$inputHash
    generatedBriefSha256=(Get-FileHash -LiteralPath "$dir/brief.json").Hash;environment=$EnvironmentName;simulation=$true})
 }
 $summary=Read-Artifact $solution
 $trial=Read-Artifact "$dir/trial.json"
 $root=$summary.application.rootCategoryPath
 Invoke-Segment Deploy {
  Invoke-TrialEnvironment reserve-short-code --name $EnvironmentName --code $code --solution $summary.name --root-category $root --manifest $solution --live --new-only
  foreach($role in $trial.roles){Invoke-Bound $access @('ensure-role',"$dir/role-$role.json",'confirm')}
  & "$b/New-K2SmartBoxPolicy.ps1" -Directory $dir
  Invoke-Bound $box @('deploy','--manifest',$data,'--confirm')
  Invoke-Bound $records @('Seed',$data,'confirm')
  Invoke-Bound $records @('VerifySeed',$data)
  Invoke-Bound $methods @('Apply',$data,'confirm')
  Invoke-Bound $methods @('Verify',$data)
  Invoke-Bound $queries @('Deploy',$data,'confirm')
  Invoke-Bound $queries @('Verify',$data)
  Invoke-Bound $forms @('plan','--manifest',$ui)
  Invoke-Bound $forms @('deploy','--manifest',$ui,'--confirm')
  Invoke-Bound $identify @($ui,"$dir/deployed.json")
  Invoke-Bound $acl @('Plan',$report)
  Invoke-Bound $acl @('Apply',$report,'confirm')
  Invoke-Bound $wf @('render',$flow,'--output',"$dir/graph.json")
  Invoke-Bound $wf @('deploy',$flow,'--confirm','--activate')
  Invoke-Bound $access @('deploy',"$dir/rights.json",'confirm')
  Invoke-Bound $records @('Authorize',$data,'confirm')
  $evidence=@(Invoke-Bound $acl @('Verify',$report))
  Save-Artifact "$ev/access.json" @{code=$code;effective=@($evidence|Where-Object {$_ -match '^Verified \d+ ACLs\.'});checked=$true}
  $evidence
 }
 Invoke-Segment Test {
  & "$f/Test-K2ApplicationSessions.ps1" -Manifest $ui -Accounts $identity -UseSavedSignIn:$UseSavedSignIn
  Save-Artifact "$ev/scenario.json" @{code=$code;id=[guid]::NewGuid().ToString('N').Substring(0,8);date=(Get-Date).AddDays(-1).ToString('yyyy-MM-dd')}
  Start-BrowserChecks claims "$ev/journey.json"
 }
 Invoke-Segment Inspect {
  Invoke-Bound $records @('History',$data)
  Test-ExpenseAssets "$ev/inventory.json"
 }
 Invoke-Segment Export {
  Invoke-Bound $records @('Post',$data,'confirm')
  Invoke-Bound $records @('State',$data)
  Start-BrowserChecks register "$ev/register.json"
 }
 Invoke-Segment Verify {
  $current=& "$b/Get-K2ApplicationBuild.ps1" -RequireRelease:$RequireRelease
  if(($current|ConvertTo-Json -Depth 20 -Compress) -cne ($build|ConvertTo-Json -Depth 20 -Compress)){throw 'Build changed during execution.'}
  if((Get-FileHash -LiteralPath $Brief).Hash -cne $inputHash){throw 'Brief changed during execution.'}
 }
 Save-Artifact "$dir/run-result.json" ([ordered]@{code=$code;build=$build;operations=@($stages);finished=[datetime]::UtcNow.ToString('o')})
 $proof=& "$b/Test-K2SmartBoxEvidence.ps1" -Directory $dir -RequireRelease:$RequireRelease
 Save-Artifact "$dir/qualification.json" $proof
 "Completed $code. Review the evidence and score before confirmed retirement."
}finally{$env:K2_WORKFLOW_IMPORTER_SMARTOBJECT_ID=$oldImporter}
