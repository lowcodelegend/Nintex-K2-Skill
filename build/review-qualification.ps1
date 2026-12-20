#requires -Version 7.2
# Review a set of private trials. Independence and prompt fidelity still require a human or supervising agent.
[CmdletBinding()]
param([Parameter(Mandatory)][string]$Review,
 [string]$SkillsRoot=(Join-Path $HOME '.codex/skills'),
 [string]$Output)
$ErrorActionPreference='Stop'
Set-StrictMode -Off
function Assert-Benchmark($condition,$label){if(!$condition){throw "Review failed. $label"}}
function Read-Json([string]$file){Get-Content -LiteralPath $file -Raw -Encoding utf8|ConvertFrom-Json -Depth 100}
function Read-Hash([string]$file){(Get-FileHash -LiteralPath $file -Algorithm SHA256).Hash}
$index=Read-Json $Review
$base=Split-Path (Resolve-Path -LiteralPath $Review).Path
$builder=(Resolve-Path -LiteralPath "$SkillsRoot/k2-builder/scripts").Path
$installed=& "$builder/Get-K2ApplicationBuild.ps1" -RequireRelease
Assert-Benchmark ($index.schema -eq 1 -and $index.revision -ceq $installed.revision -and $index.runs -is [array] -and $index.runs.Count -eq 3) 'Revision or run count'
Assert-Benchmark ((($index.runs.kind|Sort-Object -Unique) -join ',') -ceq 'expense,investigation,register' -and
 @($index.runs.operator|Sort-Object -Unique).Count -eq 3 -and @($index.runs.code|Sort-Object -Unique).Count -eq 3) 'Distinct operators and projects'
foreach($name in 'promptSha256','output','input'){
 $values=@($index.runs|ForEach-Object {$_.$name})
 Assert-Benchmark (@($values|Where-Object {$_ -is [string] -and $_.Length -gt 0}|Sort-Object -Unique).Count -eq 3) 'Separate business prompts and input and output paths'
}
function Resolve-Child($name){
 Assert-Benchmark ($name -is [string] -and $name -cmatch '^[a-zA-Z0-9_-][a-zA-Z0-9_\-./]*$' -and $name -notmatch '(^|/)\.\.(/|$)') 'Use relative paths under the review root.'
 $child=$base
 foreach($part in ($name -split '/')){
  Assert-Benchmark ($part -and $part -notin '.','..') 'Invalid path segment'
  $child=Join-Path $child $part
  Assert-Benchmark (!((Get-Item -LiteralPath $child -Force).Attributes -band [IO.FileAttributes]::ReparsePoint)) 'Use plain local files and directories.'
 }
 $path=(Resolve-Path -LiteralPath $child).Path
 Assert-Benchmark ($path.StartsWith($base+[IO.Path]::DirectorySeparatorChar,[StringComparison]::OrdinalIgnoreCase)) 'Review path'
 $path
}
function Get-ProofText($value){$value|ConvertTo-Json -Depth 100 -Compress}
$last=$null
$rows=foreach($item in $index.runs){
 $dir=Resolve-Child $item.output
 $source=Resolve-Child $item.input
 $prompt=Resolve-Child $item.prompt
 $code=$item.code
 Assert-Benchmark ($code -is [string] -and $code -cmatch '^[A-Z]{3,4}$' -and $item.operator -is [string] -and $item.operator -cmatch '^[a-zA-Z0-9_-]{2,36}$') 'Use an anonymous operator tag.'
 Assert-Benchmark ($item.isolated -is [bool] -and $item.isolated -and $item.requestMatched -is [bool] -and $item.requestMatched -and
    $item.repairs -is [array] -and !$item.repairs.Count -and $item.questions -is [array] -and
    $item.interventions -is [array] -and !$item.interventions.Count) "Review the run history for $code."
 Assert-Benchmark ((Read-Hash $prompt) -ceq $item.promptSha256 -and (Get-Item -LiteralPath $prompt).Length -gt 40) "Original prompt for $code"
 $begin=Read-Json "$dir/run.json"
 $end=Read-Json "$dir/run-result.json"
 Assert-Benchmark ($begin.code -ceq $code -and $begin.kind -ceq $item.kind -and $begin.inputSha256 -ceq (Read-Hash $source)) "Original input for $code"
 $start=([DateTimeOffset]$begin.started)
 $finish=([DateTimeOffset]$end.finished)
 Assert-Benchmark ($finish -gt $start -and (!$last -or $last -lt $start)) 'Runs must be sequential.'
 $last=$finish
 # Host maintenance is recorded separately. It cannot excuse a repair, retry or change to the running build.
 $maintenance=foreach($event in $item.infrastructureEvents){
  Assert-Benchmark ($event.operation -ceq 'iis-working-set-trim' -and $event.restarted -is [bool] -and !$event.restarted -and
    ([DateTimeOffset]$event.utc) -gt $start -and ([DateTimeOffset]$event.utc) -lt $finish) 'Review infrastructure timeline'
  [ordered]@{operation=$event.operation;utc=$event.utc;restarted=$false}
 }
 $q=& "$builder/Test-K2ApplicationEvidence.ps1" -Directory $dir -RequireRelease -PassThru
 $saved=Read-Json "$dir/qualification.json"
 Assert-Benchmark ((Get-ProofText $saved) -ceq (Get-ProofText $q)) "Retained qualification differs for $code."
 $phases=@($q.findings.phase|Sort-Object -Unique)
 $needed=if($item.kind -eq 'register'){1,2,3,4,5,8}else{1..8}
 Assert-Benchmark (($phases -join ',') -ceq ($needed -join ',')) "Phase coverage for $code"
 $brief=Read-Json "$dir/brief.json"
 $expected='native,style'
 if($item.kind -eq 'register'){
  Assert-Benchmark ($brief.listExperience.presets.Count -ge 2 -and 'inline' -cin $brief.listExperience.tasks -and
   'subform' -cin $brief.listExperience.tasks -and 'savedFilters' -cin $brief.listExperience.tasks) 'Register interaction coverage'
 }else{
  Assert-Benchmark ($brief.requireDocument -and $begin.simulation -and
    @($q.findings|Where-Object boundary -ceq simulation).Count -eq 2) 'Evidence and provider coverage'
  if($item.kind -eq 'expense'){
   Assert-Benchmark ($brief.spendingReport -and $brief.revisedSubjectHint -and $brief.stagePlan.approval.caption -and [decimal]::Parse($brief.financeFrom,[cultureinfo]::InvariantCulture) -gt 0) 'Expense threshold, stages, metrics and View update'
  }else{
   $expected+=',control'
   Assert-Benchmark ($brief.exampleCase.drafts.Count -ge 2 -and $brief.stagePlan.review.caption -and $brief.stagePlan.optional.caption -and $brief.stagePlan.closure.caption) 'Case switching and business stages'
  }
 }
 Assert-Benchmark (($q.waves.name -join ',') -ceq $expected) "Wave coverage for $code"
 $isRetired=Test-Path -LiteralPath "$dir/evidence/retired.json"
 if($item.kind -eq 'investigation'){Assert-Benchmark (!$isRetired) 'Retain the flagship.'}
 else{
  Assert-Benchmark ($isRetired) "Missing retirement evidence for $code"
  $retired=Read-Json "$dir/evidence/retired.json"
  $ordinary=if($item.kind -ceq 'register'){!$retired.PSObject.Properties['continuation']}
   else{$retired.continuation -is [string] -and $retired.continuation.Length -eq 0}
  Assert-Benchmark ($ordinary -and $retired.code -ceq $code -and $retired.removed -is [bool] -and $retired.removed -and
   ([DateTimeOffset]$retired.utc) -gt $finish) "Retirement for $code"
 }
 $observations=@($q.findings|ForEach-Object {
  $sourceName=$_.browser
  foreach($check in $_.checks){"$sourceName/$check"}
 }|Sort-Object -Unique)
 $detail=[ordered]@{observations=$observations.Count;receipts=@($q.findings.browser|Sort-Object -Unique).Count}
 if($item.kind -ceq 'register'){
  $records=@('created','paged','edited','restored'|ForEach-Object {Read-Json "$dir/evidence/register-$_.json"})
  $detail.storeChecks=$records.Count
  $detail.storeType='SmartObject readbacks'
 }else{
  $sql=Read-Json "$dir/evidence/state.json"
  $native=Read-Json "$dir/evidence/workflows.json"
  $after=Read-Json "$dir/evidence/deny-after.json"
  $detail.storeType='SQL checks'
  $detail.storeChecks=$sql.verified.Count
  $detail.instances=$native.instances.Count
  $detail.active=$native.active
  $detail.decisions=$sql.counts.Work
  $detail.deniedMethods=$after.methods.Count
 }
 [ordered]@{kind=$item.kind;code=$code;operator=$item.operator;promptSha256=$item.promptSha256;inputSha256=$begin.inputSha256
  started=$begin.started;finished=$end.finished;questions=$item.questions.Count;retired=$isRetired;steps=$end.operations.Count
  infrastructureEvents=@($maintenance);proofSha256=Read-Hash "$dir/qualification.json";checks=$detail;decisions=$q.intent;waves=$q.waves;findings=$q.findings}
}
# Include interruptions in the denominator. They never contribute successful feature checks.
$earlier=foreach($item in $index.interrupted){
 $dir=Resolve-Child $item.output
 $start=Read-Json "$dir/run.json"
 $retired=Read-Json (Resolve-Child $item.retirement)
 $match=@($rows|Where-Object kind -ceq $start.kind)
 Assert-Benchmark ($match.Count -eq 1 -and $start.code -cmatch '^[A-Z]{3,4}$' -and $start.code -notin $index.runs.code -and
  $start.build.revision -ceq $installed.revision -and $start.build.mode -ceq 'release' -and
  $match[0].promptSha256 -ceq (Read-Hash (Resolve-Child $item.prompt)) -and
  $start.inputSha256 -ceq (Read-Hash (Resolve-Child $item.input)) -and !(Test-Path -LiteralPath "$dir/qualification.json")) 'Interrupted run provenance'
 $removed=($retired.removed -is [bool] -and $retired.removed) -or ($retired.outcome -ceq 'interrupted deployment retired' -and
  $retired.qualified -is [bool] -and !$retired.qualified)
 $lastDone=Get-ChildItem -LiteralPath $dir -Filter '*.done.json' -File|ForEach-Object {Read-Json $_.FullName}|Sort-Object ended|Select-Object -Last 1
 Assert-Benchmark ($removed -and $retired.code -ceq $start.code -and $lastDone.code -ceq $start.code -and
  $lastDone.phase -cin 'native','style','control' -and $lastDone.step -cmatch '^[A-Za-z]+$' -and
  $start.started -le $lastDone.ended -and $lastDone.ended -lt $retired.utc -and $retired.utc -lt $match[0].started) 'Check retirement and sequence of the interrupted attempt'
 [ordered]@{code=$start.code;kind=$start.kind;lastWave=$lastDone.phase;lastComplete=$lastDone.step;retired=$true}
}
Assert-Benchmark (@($earlier|ForEach-Object {$_.code}|Sort-Object -Unique).Count -eq @($earlier|ForEach-Object {$_.code}).Count) 'Duplicate interrupted attempt'
$result=[ordered]@{suite=$installed.suite;revision=$installed.revision;versions=$installed.versions;reviewSha256=Read-Hash $Review;runs=@($rows)
 limits=@('Operator isolation and business fit are reviewer attestations','Local package analysis only','External repositories and hosting simulated','No outbound delivery, scanning service or target deployment')}
if($index.interrupted){$result.interrupted=@($earlier)}
if($Output){$result|ConvertTo-Json -Depth 100|Out-File -LiteralPath $Output -NoClobber -Encoding utf8}
"PASS $($installed.suite). Three prompts, three operators, eight phases. Review the feature boundaries and operator attestations."
