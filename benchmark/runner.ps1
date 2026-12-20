#requires -Version 7.2
# All writes go through the installed qualification runner. Model output is data only.
[CmdletBinding()]
param(
 [Parameter(Mandatory)][ValidateSet('Release','Check','Preview','Apply','Verify','Retire')][string]$Step,
 [Parameter(Mandatory)][string]$SkillsRoot,
 [string]$Directory, [string]$Brief, [string]$EnvironmentName, [string]$Accounts,
 [ValidatePattern('^[A-Z]{3,4}$')][string]$Code,
 [ValidatePattern('^[A-F0-9]{64}$')][string]$InputHash,
 [ValidatePattern('^[a-f0-9]{40}$')][string]$Revision,
 [switch]$UseSavedSignIn, [switch]$Confirm
)
$ErrorActionPreference='Stop'
$ProgressPreference='SilentlyContinue'
$base=(Resolve-Path -LiteralPath "$SkillsRoot/k2-builder/scripts").Path
function Read-ObjectFile([string]$path){
 Get-Content -LiteralPath $path -Raw -Encoding utf8|ConvertFrom-Json -Depth 100
}
function Check-Benchmark([bool]$valid,[string]$message){if(!$valid){throw $message}}
if($Step -eq 'Release'){
 & "$base/Get-K2ApplicationBuild.ps1" -RequireRelease|ConvertTo-Json -Depth 20 -Compress
 return
}
if($Step -eq 'Verify'){
 $q=& "$base/Test-K2ApplicationEvidence.ps1" -Directory $Directory -RequireRelease -PassThru
 $prior=Read-ObjectFile "$Directory/qualification.json"
 Check-Benchmark (($q|ConvertTo-Json -Compress -Depth 25) -ceq ($prior|ConvertTo-Json -Compress -Depth 25)) 'Qualification changed.'
 Check-Benchmark ($q.code -ceq $Code -and $q.kind -ceq 'investigation') 'Unexpected project.'
 [ordered]@{local=@($q.findings|Where-Object boundary -ceq local).Count
             simulated=@($q.findings|Where-Object boundary -ceq simulation).Count
             revision=$q.revision;code=$q.code}|ConvertTo-Json -Compress
 return
}
Check-Benchmark ($InputHash -and $Code -and $Brief -and (Get-FileHash -LiteralPath $Brief).Hash -ceq $InputHash) 'Different input.'
$b=Read-ObjectFile $Brief
Check-Benchmark ($b.shortCode -ceq $Code -and $b.pattern -ceq 'investigation' -and $b.synthetic -is [bool] -and $b.synthetic) 'Expected a fresh synthetic investigation.'
$resolved=& "$base/Resolve-K2Trial.ps1" -Brief $Brief
Check-Benchmark ($resolved.kind -ceq 'investigation' -and $resolved.plan.access -ceq 'roles' -and
 $resolved.plan.storage -ceq 'sql' -and $resolved.plan.documents -ceq 'k2' -and $resolved.plan.uiHost -ceq 'k2' -and
 $resolved.plan.wave -ceq 'native') 'Only the local protected investigation runner is authorized.'
if($Step -eq 'Check'){
 [ordered]@{kind=$resolved.kind;waves=$resolved.plan.waves;code=$Code}|ConvertTo-Json -Compress
 return
}
$build=& "$base/Get-K2ApplicationBuild.ps1" -RequireRelease
Check-Benchmark ($build.revision -ceq $Revision -and [version]$build.suite -ge [version]'1.4.0') 'Use the original packaged delivery release, at least 1.4.0.'
Check-Benchmark ($EnvironmentName -and $Accounts -and $Directory -and $Code -cnotin 'HQSL','HBQI','TVRQ','SVQN','ZSTI') 'Supply an environment, account map and an unused non-reference code.'
if($Step -eq 'Retire'){
 Check-Benchmark ($Confirm.IsPresent -and (Split-Path -Leaf $Directory) -ceq $Code) 'Retire only a confirmed runner-owned project.'
 $r=Read-ObjectFile "$Directory/run.json"
 $done=Read-ObjectFile "$Directory/run-result.json"
 Check-Benchmark ($r.code -ceq $Code -and $r.kind -ceq 'investigation' -and $r.inputSha256 -ceq $InputHash -and
     $done.code -ceq $Code -and $done.build.revision -ceq $Revision -and
     !(Test-Path -LiteralPath "$Directory/evidence/retired.json")) 'Inspect the original run before retiring.'
 $null=& "$base/Test-K2ApplicationEvidence.ps1" -Directory $Directory -RequireRelease -PassThru
 & "$base/Invoke-K2Application.ps1" Retire -EnvironmentName $EnvironmentName -Directory $Directory -Accounts $Accounts -Evidence "$Directory/evidence" -Confirm
 $retired=Read-ObjectFile "$Directory/evidence/retired.json"
 Check-Benchmark ($retired.code -ceq $Code -and $retired.removed -is [bool] -and $retired.removed) 'Removal not confirmed.'
 return
}
Check-Benchmark ($Confirm.IsPresent -eq ($Step -eq 'Apply')) 'Separate preview and write.'
& "$base/Invoke-K2Qualification.ps1" -EnvironmentName $EnvironmentName -Brief $Brief -Directory $Directory -Accounts $Accounts -SimulateConnectors -RequireRelease -UseSavedSignIn:$UseSavedSignIn -Confirm:$Confirm
