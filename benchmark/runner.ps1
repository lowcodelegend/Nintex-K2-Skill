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
 $q=& "$base/Test-K2SmartBoxEvidence.ps1" -Directory $Directory -RequireRelease
 $prior=Read-ObjectFile "$Directory/qualification.json"
 Check-Benchmark (($q|ConvertTo-Json -Compress -Depth 25) -ceq ($prior|ConvertTo-Json -Compress -Depth 25)) 'Qualification changed.'
 Check-Benchmark ($q.code -ceq $Code -and $q.kind -ceq 'smartbox-expenses') 'Unexpected project.'
 [ordered]@{local=$q.local;simulated=$q.simulated;revision=$q.revision;code=$q.code}|ConvertTo-Json -Compress
 return
}
Check-Benchmark ($InputHash -and $Code -and $Brief -and (Get-FileHash -LiteralPath $Brief).Hash -ceq $InputHash) 'Different input.'
$b=Read-ObjectFile $Brief
Check-Benchmark ($b.shortCode -ceq $Code -and $b.pattern -ceq 'smartbox-expenses' -and $b.synthetic -is [bool] -and $b.synthetic) 'Expected an isolated SmartBox submission.'
$r=& "$base/Resolve-K2SmartBoxClaims.ps1" -Brief $b
Check-Benchmark ($r.kind -ceq 'smartbox-expenses' -and $r.storage -ceq 'smartbox' -and ($r.waves -join ',') -ceq 'native') 'Only the native expense pilot is allowed.'
if($Step -eq 'Check'){
 [ordered]@{kind=$r.kind;waves=$r.waves;code=$Code}|ConvertTo-Json -Compress
 return
}
$build=& "$base/Get-K2ApplicationBuild.ps1" -RequireRelease
Check-Benchmark ($build.revision -ceq $Revision -and [version]$build.suite -ge [version]'1.12.0') 'Use the original installed release, 1.12.0 or later.'
Check-Benchmark ($EnvironmentName -and $Accounts -and $Directory -and $Code -cnotin 'CPR','RQB','LON','KUEC','QBM') 'Supply a fresh trial code and a private identity map.'
Check-Benchmark ($Confirm.IsPresent -eq ($Step -in 'Apply','Retire')) 'Separate preview and confirmed operations.'
& "$base/Invoke-K2SmartBoxClaims.ps1" -EnvironmentName $EnvironmentName -Brief $Brief -Directory $Directory -Accounts $Accounts -RequireRelease -UseSavedSignIn:$UseSavedSignIn -Confirm:$Confirm -Retire:($Step -eq 'Retire')
