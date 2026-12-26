# Offline check of the approval example, its seed file and the query and report messages.
$ErrorActionPreference='Stop'
$skills=(Resolve-Path "$PSScriptRoot/../..").Path
$example="$skills/k2-builder/assets/examples/smartbox-approval"
function Test-Step($name,[scriptblock]$step){& $step|Out-Null;if($LASTEXITCODE){throw "$name failed for the approval example."}}
$global:LASTEXITCODE=0
Test-Step 'Data' {& "$skills/k2-smartbox-smartobjects/scripts/k2smartbox.ps1" validate --manifest "$example/data.json"}
Test-Step 'Queries' {& "$PSScriptRoot/Resolve-K2ProjectQueries.ps1" "$example/data.json"}
Test-Step 'Access' {& "$PSScriptRoot/Test-K2DataAccess.ps1" -Path "$example/k2-data-access.json" -Manifest "$example/data.json" -Stage SmartBox}
Test-Step 'Forms' {& "$skills/k2-smartforms/scripts/k2forms.ps1" validate --manifest "$example/forms.json"}
$flow=(& "$skills/k2-workflows/scripts/k2wf.ps1" validate "$example/workflow.json" 2>&1|Out-String)
if($LASTEXITCODE -or $flow -match 'WARNING'){throw "The example workflow must validate without a warning. $flow"}
Test-Step 'Seed' {& "$PSScriptRoot/Invoke-K2SmartBoxSeed.ps1" Plan "$example/data.json"}
$temp=Join-Path ([IO.Path]::GetTempPath()) ('K2Seed-'+[guid]::NewGuid().ToString('N')+'.json')
try{
 foreach($case in @(
  @{edit={param($s)$s.rows[2].values.RequestId='$missing'};expect='before a row defines it'},
  @{edit={param($s)$s.rows[0].values|Add-Member Colour Blue};expect="unknown field 'Colour'"},
  @{edit={param($s)$s.rows[1].match=@('Status2')};expect="matches on 'Status2'"},
  @{edit={param($s)$s.rows[1].object='OTH_Request'};expect='unknown object'}
 )){
  $seed=Get-Content -LiteralPath "$example/seed.json" -Raw|ConvertFrom-Json
  & $case.edit $seed
  $seed|ConvertTo-Json -Depth 10|Set-Content -LiteralPath $temp -Encoding utf8
  $said=& powershell.exe -NoProfile -NonInteractive -File "$PSScriptRoot/Invoke-K2SmartBoxSeed.ps1" Plan "$example/data.json" $temp 2>&1|Out-String
  if(!$LASTEXITCODE -or ($said -replace '\s+',' ') -notmatch [regex]::Escape($case.expect)){throw "Seed check missed: $($case.expect). $said"}
 }
 $queries=Get-Content -LiteralPath "$example/queries.json" -Raw|ConvertFrom-Json
 $queries.queries[0].name='EQP.Check'
 $queries|ConvertTo-Json -Depth 10|Set-Content -LiteralPath $temp -Encoding utf8
 $said=try{& "$PSScriptRoot/Resolve-K2ProjectQueries.ps1" "$example/data.json" $temp 2>&1|Out-String}catch{$_.Exception.Message}
 if($said -notmatch 'EQP\.Check'){throw "The query message must name the rejected value. $said"}
}finally{if(Test-Path -LiteralPath $temp){Remove-Item -LiteralPath $temp}}
$global:LASTEXITCODE=0
'Approval example, seed and query message checks passed.'
