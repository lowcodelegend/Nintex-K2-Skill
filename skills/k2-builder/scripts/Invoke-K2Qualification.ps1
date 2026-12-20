#requires -Version 7.2
# Run synchronously on a new, authorized local synthetic project. Never re-submit an uncertain operation.
[CmdletBinding()]
param([Parameter(Mandatory)][string]$EnvironmentName,[Parameter(Mandatory)][string]$Brief,
 [Parameter(Mandatory)][string]$Directory,[Parameter(Mandatory)][string]$Accounts,
 [switch]$UseSavedSignIn,[switch]$SimulateConnectors,[switch]$RequireRelease,[switch]$Confirm)
$ErrorActionPreference='Stop'
Set-StrictMode -Off
$b=$PSScriptRoot
$dir=$ExecutionContext.SessionState.Path.GetUnresolvedProviderPathFromPSPath($Directory)
if(Test-Path -LiteralPath $dir){throw 'Choose a new directory. Check previous receipts before resuming individual operations.'}
$source=(Resolve-Path -LiteralPath $Brief).Path
$identity=(Resolve-Path -LiteralPath $Accounts).Path
$intent=Get-Content -LiteralPath $source -Raw -Encoding utf8|ConvertFrom-Json
$code=$intent.shortCode
$design=& "$b/Resolve-K2Trial.ps1" -Brief $intent
if($SimulateConnectors -and $design.kind -eq 'register'){throw 'Choose the file simulation only for a document application.'}
$build=& "$b/Get-K2ApplicationBuild.ps1" -RequireRelease:$RequireRelease
$actors=Get-Content -LiteralPath $identity -Raw -Encoding utf8|ConvertFrom-Json
if(!$actors.owner -or !$actors.peer -or $actors.owner -eq $actors.peer -or
 @($actors.PSObject.Properties.Name|Where-Object {$_ -cnotin 'owner','peer','engine'}).Count){throw 'Use the private principal map with two different subjects and no credentials.'}
$inputHash=(Get-FileHash -LiteralPath $source).Hash
$started=[datetime]::UtcNow.ToString('o')
$waves=$design.plan.waves
[ordered]@{code=$code;pattern=$design.kind;environment=$EnvironmentName;waves=$waves;simulation=[bool]$SimulateConnectors
 build=$build.mode;suite=$build.suite;creates='New synthetic application and test data';publishesWorkflow=($design.kind -ne 'register')
}|ConvertTo-Json -Depth 6
if(!$Confirm){'Preview only. Review the brief and authorize deployment before proceeding.';return}
$ev="$dir/evidence"
$ops=[Collections.Generic.List[object]]::new()
function Invoke-Stage([string]$step,[string]$phase='native'){
 $params=@{EnvironmentName=$EnvironmentName;Directory=$dir;Accounts=$identity;UseSavedSignIn=$UseSavedSignIn}
 if($step -eq 'Generate'){$params.Brief=$source}
 if($step -in 'Test','Inspect','Style','Control','Simulate','Verify'){$params.Evidence=$ev}
 if($step -eq 'Analyze'){$params.Evidence="$dir/plan-$phase"}
 if($step -in 'Deploy','Style','Control','Test' -or ($step -eq 'Inspect' -and $design.kind -eq 'register' -and $phase -eq 'style')){$params.Confirm=$true}
 $current=& "$b/Get-K2ApplicationBuild.ps1" -RequireRelease:$RequireRelease
 if(($current|ConvertTo-Json -Depth 10 -Compress) -cne ($build|ConvertTo-Json -Depth 10 -Compress)){
  throw "The build changed before $phase $step. Preserve the interrupted run and inspect its receipts."
 }
 $begin=[datetime]::UtcNow.ToString('o')
 "Running $code $phase $step"
 try{
  $global:LASTEXITCODE=0
  & "$b/Invoke-K2Application.ps1" $step @params
  if($LASTEXITCODE -ne 0){throw "Child process exited with status $LASTEXITCODE."}
 }catch{
  Write-Warning "Stopped in $phase $step. Preserve this directory. Inspect the live state and any outstanding tasks before individual recovery."
  throw
 }
 $entry=[ordered]@{code=$code;phase=$phase;step=$step;started=$begin;ended=[datetime]::UtcNow.ToString('o')}
 $ops.Add($entry)
 $entry|ConvertTo-Json|Out-File -LiteralPath "$dir/$phase-$step.done.json" -Encoding utf8 -NoClobber
}
Invoke-Stage Generate
if($inputHash -ne (Get-FileHash -LiteralPath $source).Hash){throw 'Brief changed during generation.'}
[ordered]@{code=$code;kind=$design.kind;started=$started;inputSha256=$inputHash;generatedBriefSha256=(Get-FileHash "$dir/brief.json").Hash
 simulation=[bool]$SimulateConnectors;build=$build
}|ConvertTo-Json -Depth 12|Out-File -LiteralPath "$dir/run.json" -Encoding utf8 -NoClobber
Invoke-Stage Deploy
Invoke-Stage Test
foreach($phase in $waves){
 if($phase -ne 'native'){Invoke-Stage $phase $phase}
 Invoke-Stage Inspect $phase
 if($phase -eq 'native' -and $SimulateConnectors){Invoke-Stage Simulate $phase}
 Invoke-Stage Verify $phase
 Invoke-Stage Analyze $phase
}
$after=& "$b/Get-K2ApplicationBuild.ps1" -RequireRelease:$RequireRelease
if(($after|ConvertTo-Json -Depth 10 -Compress) -cne ($build|ConvertTo-Json -Depth 10 -Compress)){throw 'Build changed during the run.'}
[ordered]@{code=$code;operations=$ops;finished=[datetime]::UtcNow.ToString('o');build=$after
}|ConvertTo-Json -Depth 12|Out-File -LiteralPath "$dir/run-result.json" -Encoding utf8 -NoClobber
& "$b/Test-K2ApplicationEvidence.ps1" -Directory $dir -RequireRelease:$RequireRelease -Output "$dir/qualification.json"
