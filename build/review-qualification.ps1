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
Assert-Benchmark ($index.schema -eq 1 -and $index.revision -ceq $installed.revision -and $index.runs.Count -eq 3) 'Revision or run count'
Assert-Benchmark ((($index.runs.kind|Sort-Object -Unique) -join ',') -ceq 'expense,investigation,register' -and
 @($index.runs.operator|Sort-Object -Unique).Count -eq 3 -and @($index.runs.code|Sort-Object -Unique).Count -eq 3) 'Distinct operators and projects'
function Resolve-Child($name){
 Assert-Benchmark ($name -is [string] -and $name -cmatch '^[a-zA-Z0-9_-][a-zA-Z0-9_\-./]*$' -and $name -notmatch '(^|/)\.\.(/|$)') 'Use relative paths under the review root.'
 $path=(Resolve-Path -LiteralPath (Join-Path $base $name)).Path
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
 Assert-Benchmark ($code -cmatch '^[A-Z]{3,4}$' -and $item.operator -cmatch '^[a-zA-Z0-9_-]{2,36}$') 'Use an anonymous operator tag.'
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
  Assert-Benchmark ($retired.code -ceq $code -and $retired.removed -eq $true -and !$retired.continuation -and
   ([DateTimeOffset]$retired.utc) -gt $finish) "Retirement for $code"
 }
 [ordered]@{kind=$item.kind;code=$code;operator=$item.operator;promptSha256=$item.promptSha256;inputSha256=$begin.inputSha256
  started=$begin.started;finished=$end.finished;questions=$item.questions.Count;retired=$isRetired;steps=$end.operations.Count
  proofSha256=Read-Hash "$dir/qualification.json";decisions=$q.intent;waves=$q.waves;findings=$q.findings}
}
$result=[ordered]@{suite=$installed.suite;revision=$installed.revision;versions=$installed.versions;reviewSha256=Read-Hash $Review;runs=@($rows)
 limits=@('Operator isolation and business fit are reviewer attestations','Local package analysis only','External repositories and hosting simulated','No outbound delivery, scanning service or target deployment')}
if($Output){$result|ConvertTo-Json -Depth 100|Out-File -LiteralPath $Output -NoClobber -Encoding utf8}
"PASS $($installed.suite). Three prompts, three operators, eight phases. Review the feature boundaries and operator attestations."
