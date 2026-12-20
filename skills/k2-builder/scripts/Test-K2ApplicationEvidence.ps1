#requires -Version 7.2
# Offline consistency checks. Independent prompt provenance and operator interventions still require review.
[CmdletBinding(DefaultParameterSetName='Run')]
param([Parameter(Mandatory)][string]$Directory,[string]$Output,[switch]$PassThru,
 [Parameter(ParameterSetName='Run')][switch]$RequireRelease,
 [Parameter(ParameterSetName='Individual')][switch]$IndividualSteps)
$ErrorActionPreference='Stop'
Set-StrictMode -Off
$dir=(Resolve-Path -LiteralPath $Directory).Path
function Require-Result($ok,[string]$label){if(!$ok){throw "Insufficient evidence. $label"}}
function Read-Proof([string]$relative){
 $file=[IO.Path]::GetFullPath("$dir/$relative")
 if(!$file.StartsWith($dir+[IO.Path]::DirectorySeparatorChar,[StringComparison]::OrdinalIgnoreCase) -or !(Test-Path -LiteralPath $file -PathType Leaf)){throw "Missing $relative."}
 Get-Content -LiteralPath $file -Raw -Encoding utf8|ConvertFrom-Json
}
$brief=Read-Proof 'brief.json'
$accepted=& "$PSScriptRoot/Resolve-K2Trial.ps1" -Brief $brief
$discovery=Read-Proof 'discovery.json'
$trial=Read-Proof 'trial.json'
$code=$brief.shortCode
$kind=$accepted.kind
$waves=@($accepted.plan.waves)
$data=Read-Proof 'data.json'
$screens=Read-Proof 'forms.json'
$homeForm=$screens.application.forms|Where-Object name -ceq "$code.Home"
$grid=$screens.application.views|Where-Object name -ceq "$code.Record List"
$focused=$homeForm.viewSettings."$code.Record List".collapsible
$inline=@($screens.application.views|Where-Object {$_.listSettings.editOnDoubleClick}).Count -gt 0
$dialog=@($screens.application.forms|Where-Object subformEditor).Count -gt 0
$savedFilters=@($screens.application.views|Where-Object name -ceq "$code.Saved searches").Count -gt 0
$rows=[Collections.Generic.List[object]]::new()
$waveResults=[Collections.Generic.List[object]]::new()
$simulation=(Test-Path -LiteralPath "$dir/evidence/providers.json")
$journeys=@{}
function Read-Journey([string]$key,[switch]$Single){
 if(!$journeys[$key]){$journeys[$key]=Read-Proof "evidence/$key.json"}
 $item=$journeys[$key]
 Require-Result ($item.complete -is [bool] -and $item.complete -and !$item.stoppedAt -and $item.code -ceq $code -and
   $item.journey -ceq $kind -and $item.schema -eq 1 -and $item.started -and $item.finished -gt $item.started) "Incomplete $key"
 $null=Find-Check $item 'owner identity'
 if(!$Single){$null=Find-Check $item 'peer identity'}
 if(!$IndividualSteps){
  $at=@($end.operations|Where-Object {$_.step -ceq 'Test'})
  if($key -match '^(native|style|control)-proof$'){$part=$Matches[1];$at=@($end.operations|Where-Object {$_.step -ceq 'Inspect' -and $_.phase -ceq $part})}
  elseif($key -like 'paging-*'){$at=@($end.operations|Where-Object {$_.step -ceq 'Inspect' -and $_.phase -ceq 'style'})}
  elseif($key -ceq 'connector-proof'){$at=@($end.operations|Where-Object step -ceq Simulate)}
  Require-Result ($at.Count -eq 1 -and $item.started -ge $at[0].started -and $item.finished -le $at[0].ended) "Wrong run or wave for $key"
 }
 return $item
}
function Find-Check($source,[string]$label){
 $hit=@($source.passed|Where-Object event -ceq $label)
 Require-Result ($hit.Count -eq 1) "Missing or duplicate browser check $label"
 $hit[0]
}
function Add-Finding([int]$phase,[string]$title,[string]$key,[string[]]$events,[string]$support,[switch]$Single,[switch]$Simulated){
 $browser=Read-Journey $key -Single:$Single
 foreach($event in $events){$null=Find-Check $browser $event}
 $rows.Add([ordered]@{phase=$phase;feature=$title;browser="$key.json";checks=$events;corroboration=$support;boundary=if($Simulated){'simulation'}else{'local'}})
}
function Compare-Versions($old,$new,[string[]]$changed){
 Require-Result ($old.code -ceq $code -and $new.code -ceq $code -and $old.root -ceq $new.root -and $old.artifacts.Count -eq $new.artifacts.Count) 'Inconsistent inventory'
 foreach($entry in $old.artifacts){
  $match=@($new.artifacts|Where-Object {$_.name -ceq $entry.name -and $_.kind -ceq $entry.kind})
  Require-Result ($match.Count -eq 1 -and $entry.id -and $match[0].id -ceq $entry.id -and ($match[0].consumers -join ',') -ceq ($entry.consumers -join ',')) "Changed consumers or ID at $($entry.name)"
  if($entry.name -cin $changed){Require-Result ($match[0].version -gt $entry.version) "Expected new version at $($entry.name)"}
  else{Require-Result ($match[0].version -eq $entry.version) "Unexpected change at $($entry.name)"}
 }
}
Require-Result ($trial.kind -ceq $kind -and $trial.code -ceq $code -and $trial.synthetic -eq $true -and $data.name -ceq "$code.$($brief.title)" -and
 $screens.application.rootCategoryPath -ceq "K2 Skills\$($data.name)" -and $screens.application.solutionCode -ceq $code -and $homeForm) 'Project identity'
Require-Result ($discovery.readyForGeneration -and !$discovery.questions.Count -and !$discovery.pending.Count) 'Unresolved decisions'
foreach($key in 'scope','architecture','storage','access','documents','uiHost','process','waves','capabilities','concurrency','portability'){
 Require-Result (($discovery.$key -join ',') -ceq ($accepted.plan.$key -join ',')) "Changed discovery answer $key"
}
$build=[ordered]@{mode='individual'}
if(!$IndividualSteps){
 $run=Read-Proof 'run.json'
 $end=Read-Proof 'run-result.json'
 $build=$run.build
 Require-Result ($run.code -ceq $code -and $end.code -ceq $code -and $run.kind -ceq $kind -and $build.mode -cin 'source','release','development' -and
  $run.inputSha256 -cmatch '^[A-F0-9]{64}$' -and $run.generatedBriefSha256 -ceq (Get-FileHash -LiteralPath "$dir/brief.json").Hash -and
  $run.simulation -eq $simulation -and ($end.build|ConvertTo-Json -Compress -Depth 10) -ceq ($build|ConvertTo-Json -Compress -Depth 10)) 'Run provenance'
 if($RequireRelease){
  $local=& "$PSScriptRoot/Get-K2ApplicationBuild.ps1" -RequireRelease
  Require-Result (($local|ConvertTo-Json -Depth 10 -Compress) -ceq ($build|ConvertTo-Json -Depth 10 -Compress)) 'Different installed release'
 }
 $required=@('native-Generate','native-Deploy','native-Test')
 foreach($part in $waves){
  if($part -ne 'native'){$required+="$part-$part"}
  $required+="$part-Inspect"
  if($simulation -and $part -eq 'native'){$required+='native-Simulate'}
  $required+=@("$part-Verify","$part-Analyze")
 }
 $steps=@($end.operations|ForEach-Object {$_.phase+'-'+$_.step})
 Require-Result (($steps -join ',') -ceq ($required -join ',')) 'Missing or reordered run step'
 $last=$run.started
 foreach($item in $end.operations){
  $receipt=Read-Proof "$($item.phase)-$($item.step).done.json"
  Require-Result ($item.code -ceq $code -and $item.started -ge $last -and $item.ended -ge $item.started -and
    ($item|ConvertTo-Json -Compress) -ceq ($receipt|ConvertTo-Json -Compress)) "Step timing or receipt $($item.step)"
  $last=$item.ended
 }
 Require-Result ($last -le $end.finished) 'Incomplete run'
}
. "$PSScriptRoot/trial-evidence-waves.ps1"
if($kind -eq 'register'){. "$PSScriptRoot/trial-evidence-register.ps1"}
else{. "$PSScriptRoot/trial-evidence-records.ps1"}
$audit=& "$PSScriptRoot/Test-K2TrialIntent.ps1" -Directory $dir
if(!$IndividualSteps -or (Test-Path "$dir/design-checks.json")){
 $recorded=Read-Proof 'design-checks.json'
 Require-Result ((ConvertTo-Json $audit -Compress -Depth 20) -ceq (ConvertTo-Json $recorded -Compress -Depth 20)) 'Changed design contract'
}
$intentJourney=if($kind -eq 'register'){'test'}else{$kind}
$features=switch($kind){
 register {@('two records and live Query chart','cancel, confirmed delete and reopen')}
 expense {@('workflow started from saved parent','return reason, reviewer download, correction and resubmission')}
 investigation {@('retained snapshot, runtime insertion, ordering and optional skip with reason','role reassignment, access denied and verified restoration')}
}
$checks=if($kind -eq 'register'){@('debug propagation','empty state and blank save rejected')}else{
 @('empty list, ordinary reviewer and submitter permissions','upload, revision, invalid version, download both versions and compare content')
}
Add-Finding 1 "Independent project contracts and native $kind behavior" $intentJourney $features 'solution.json, forms.json, data.json, plan-native/inventory.json'
Add-Finding 2 'Data-first questions, incomplete choices refused and selected design in Runtime' $intentJourney $checks 'brief.json, discovery.json, design checks, native-verify.json'
$claims=[ordered]@{schema=1;code=$code;kind=$kind;mode=$build.mode;intent=$audit;suite=$build.suite;revision=$build.revision
 versions=$build.versions;completedUtc=$end.finished;waves=$waveResults;findings=$rows
 exclusions=@('Independent operator and prompt provenance require review','No target deployment or promotion','No external notification delivery','No live external repository, embedded site or malware scanning')}
if($Output){$claims|ConvertTo-Json -Depth 20|Out-File -LiteralPath $Output -Encoding utf8 -NoClobber}
if($PassThru){return [pscustomobject]$claims}
"PASS $code. $($rows.Count) corroborated feature groups in $($waves.Count) waves. Independent review still required."
