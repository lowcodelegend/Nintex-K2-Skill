# Offline check of the small SmartBox pieces, and of the seed, query and rights messages.
$ErrorActionPreference='Stop'
$skills=(Resolve-Path "$PSScriptRoot/../..").Path
$pieces="$skills/k2-builder/assets/pieces"
function Test-Step($name,[scriptblock]$step){& $step|Out-Null;if($LASTEXITCODE){throw "$name failed for the SmartBox pieces."}}
$global:LASTEXITCODE=0
Test-Step 'Data' {& "$skills/k2-smartbox-smartobjects/scripts/k2smartbox.ps1" validate --manifest "$pieces/data.json"}
Test-Step 'Queries' {& "$PSScriptRoot/Resolve-K2ProjectQueries.ps1" "$pieces/data.json"}
Test-Step 'Access' {& "$PSScriptRoot/Test-K2DataAccess.ps1" -Path "$pieces/k2-data-access.json" -Manifest "$pieces/data.json" -Stage SmartBox}
foreach($name in 'save-draft','lines-with-file','start-workflow','decide-task'){
 Test-Step $name {& "$skills/k2-smartforms/scripts/k2forms.ps1" validate --manifest "$pieces/$name.json"}
}
$flow=(& "$skills/k2-workflows/scripts/k2wf.ps1" validate "$pieces/guarded-flow.json" 2>&1|Out-String)
if($LASTEXITCODE -or $flow -match 'WARNING'){throw "The workflow piece must validate without a warning. $flow"}
$rows='{"code":"LAB","rows":[{"object":"LAB_Policy","match":["PolicyKey"],"values":{"PolicyKey":"Default","PartLimit":"5"}},{"object":"LAB_Job","match":["Title"],"as":"pump","values":{"Title":"Pump service","Status":"Approved"}},{"object":"LAB_Line","match":["JobId","Part"],"values":{"JobId":"$pump","Part":"Seal"}}]}'
$temp=Join-Path ([IO.Path]::GetTempPath()) ('K2Seed-'+[guid]::NewGuid().ToString('N')+'.json')
try{
 Set-Content -LiteralPath $temp -Value $rows -Encoding utf8
 Test-Step 'Seed' {& "$PSScriptRoot/Invoke-K2SmartBoxSeed.ps1" Plan "$pieces/data.json" $temp}
 foreach($case in @(
  @{edit={param($s)$s.rows[2].values.JobId='$missing'};expect='before a row defines it'},
  @{edit={param($s)$s.rows[0].values|Add-Member Colour Blue};expect="unknown field 'Colour'"},
  @{edit={param($s)$s.rows[1].match=@('Status2')};expect="matches on 'Status2'"},
  @{edit={param($s)$s.rows[1].object='OTH_Job'};expect='unknown object'}
 )){
  $seed=$rows|ConvertFrom-Json
  & $case.edit $seed
  $seed|ConvertTo-Json -Depth 10|Set-Content -LiteralPath $temp -Encoding utf8
  $said=& powershell.exe -NoProfile -NonInteractive -File "$PSScriptRoot/Invoke-K2SmartBoxSeed.ps1" Plan "$pieces/data.json" $temp 2>&1|Out-String
  if(!$LASTEXITCODE -or ($said -replace '\s+',' ') -notmatch [regex]::Escape($case.expect)){throw "Seed check missed: $($case.expect). $said"}
 }
 $queries=Get-Content -LiteralPath "$pieces/queries.json" -Raw|ConvertFrom-Json
 $queries.queries[0].name='LAB.Drafts'
 $queries|ConvertTo-Json -Depth 10|Set-Content -LiteralPath $temp -Encoding utf8
 $said=try{& "$PSScriptRoot/Resolve-K2ProjectQueries.ps1" "$pieces/data.json" $temp 2>&1|Out-String}catch{$_.Exception.Message}
 if($said -notmatch 'LAB\.Drafts'){throw "The query message must name the rejected value. $said"}
 $rights=Get-Content -LiteralPath "$pieces/rights.json" -Raw|ConvertFrom-Json
 $rights|Add-Member view $true
 $rights|ConvertTo-Json -Depth 5|Set-Content -LiteralPath $temp -Encoding utf8
 $said=& powershell.exe -NoProfile -NonInteractive -File "$PSScriptRoot/k2access.ps1" deploy $temp confirm 2>&1|Out-String
 if(!$LASTEXITCODE -or ($said -replace '\s+',' ') -notmatch "unknown setting 'view'"){throw "An unknown rights setting must stop before connecting. $said"}
}finally{if(Test-Path -LiteralPath $temp){Remove-Item -LiteralPath $temp}}
$global:LASTEXITCODE=0
'SmartBox pieces, seed, query and rights message checks passed.'
