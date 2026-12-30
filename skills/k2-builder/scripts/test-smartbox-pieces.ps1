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
. "$PSScriptRoot/flow-review.ps1"
$app=(Get-Content -LiteralPath "$pieces/start-workflow.json" -Raw|ConvertFrom-Json).application
$route=(Get-Content -LiteralPath "$pieces/guarded-flow.json" -Raw|ConvertFrom-Json).workflow
$review={Set-StrictMode -Version 3.0;@(Get-FlowWarning $app @{'LAB.Route job'=$route})}
if(@(& $review).Count){throw 'A page that starts its workflow needs no warning.'}
# The page now also stores rows, and nothing counts them before the task.
$app.views+=[pscustomobject]@{name='LAB.Lines';smartObject='LAB_Line'}
$app.forms[0].commandFlow.rules[1].steps+=[pscustomobject]@{view='LAB.Lines';method='SaveLines';inputs=[pscustomobject]@{JobId='dlbKey'}}
if((& $review) -notmatch 'no rows in LAB_Line'){throw 'A task without a row count needs a warning.'}
$route.smartBoxFlow.steps[1].yes='count'
$route.smartBoxFlow.steps+=[pscustomobject]@{id='count';call='LAB_Count.List';inputs=[pscustomobject]@{JobKey='LaunchRef'};outputs=[pscustomobject]@{HasLines='HasLines'};next='hasLines'},[pscustomobject]@{id='hasLines';when='HasLines';equals='Yes';yes='waiting';no='end'}
if(@(& $review).Count){throw 'Counted rows need no warning.'}
$app.forms[0].commandFlow.rules[1].start=$false
if((& $review) -notmatch "No page starts 'LAB.Route job'"){throw 'A workflow that no page starts needs a warning.'}
. "$PSScriptRoot/date-order.ps1"
if((Get-DateOrderWarning @{service='M/d/yyyy';site='dd.MM.yyyy'}) -notmatch 'service account writes dates month first' -or
 (Get-DateOrderWarning @{service='yyyy-MM-dd';site='M/d/yyyy'}) -or (Get-DateOrderWarning @{})){throw 'The date order warning is wrong.'}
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
 # Each case matches what K2 itself accepted or refused on 5.1021.
 foreach($case in @(@('[JobId]+1',$false),@('([JobId]-1)',$false),@('SUM([JobId])-1',$false),@('ROUND([JobId]-1,0)',$true),
   @('COALESCE([JobId]-1,0)',$true),@("CASE WHEN [JobId]>1 THEN [JobId]-1 ELSE 0 END",$true),@("CASE WHEN [Title]='A-B' THEN 'Yes' ELSE 'No' END",$true))){
  $queries=Get-Content -LiteralPath "$pieces/queries.json" -Raw|ConvertFrom-Json
  $queries.queries[0].columns=[pscustomobject]@{Total=$case[0]}
  $queries|ConvertTo-Json -Depth 10|Set-Content -LiteralPath $temp -Encoding utf8
  $said=try{& "$PSScriptRoot/Resolve-K2ProjectQueries.ps1" "$pieces/data.json" $temp|Out-Null;''}catch{$_.Exception.Message}
  if([bool]$said -eq $case[1] -or ($said -and $said -notmatch 'ROUND\(')){throw "Column arithmetic check is wrong for $($case[0]). $said"}
 }
 # Number inputs reach K2 as text: two of them joined or failed on 5.1021, one beside a number or column worked.
 foreach($case in @(@('@A+@B<=[JobId]',$false),@('[JobId]<=(@A-@B)',$false),@('@A*@B>[JobId]',$false),@('[JobId]+@A*@B>1',$false),
   @('@A<=[JobId]-@B',$true),@('[JobId]+@A<=@B',$true),@('0+@A+@B<=[JobId]',$true),@('1*@A*@B>[JobId]',$true),@('@A+@B*2>1',$true))){
  $queries=Get-Content -LiteralPath "$pieces/queries.json" -Raw|ConvertFrom-Json
  $queries.queries=@([pscustomobject]@{name='LAB_Fit';source=$queries.queries[0].source;parameters=[pscustomobject]@{A='Number';B='Decimal'};where=$case[0];columns=[pscustomobject]@{Jobs='COUNT(*)'}})
  $queries|ConvertTo-Json -Depth 10|Set-Content -LiteralPath $temp -Encoding utf8
  $said=try{& "$PSScriptRoot/Resolve-K2ProjectQueries.ps1" "$pieces/data.json" $temp|Out-Null;''}catch{$_.Exception.Message}
  if([bool]$said -eq $case[1] -or ($said -and $said -notmatch 'number inputs as text')){throw "Number input check is wrong for $($case[0]). $said"}
 }
 $rights=Get-Content -LiteralPath "$pieces/rights.json" -Raw|ConvertFrom-Json
 $rights|Add-Member view $true
 $rights|ConvertTo-Json -Depth 5|Set-Content -LiteralPath $temp -Encoding utf8
 $said=& powershell.exe -NoProfile -NonInteractive -File "$PSScriptRoot/k2access.ps1" deploy $temp confirm 2>&1|Out-String
 if(!$LASTEXITCODE -or ($said -replace '\s+',' ') -notmatch "unknown setting 'view'"){throw "An unknown rights setting must stop before connecting. $said"}
 @{role=@{name='LAB.Managers';users=@('LAB:one')}}|ConvertTo-Json -Depth 5|Set-Content -LiteralPath $temp -Encoding utf8
 $said=& powershell.exe -NoProfile -NonInteractive -File "$PSScriptRoot/k2access.ps1" ensure-role $temp confirm 2>&1|Out-String
 if(!$LASTEXITCODE -or ($said -replace '\s+',' ') -notmatch 'Add the k2 block'){throw "A role file without its k2 block must say so. $said"}
 $said=& powershell.exe -NoProfile -NonInteractive -File "$PSScriptRoot/Test-K2ApprovalRecord.ps1" "$pieces/decide-task.json" 'LAB.Missing' 1 2>&1|Out-String
 if(!$LASTEXITCODE -or ($said -replace '\s+',' ') -notmatch 'No task Form named'){throw "An unknown task Form must be named before connecting. $said"}
}finally{if(Test-Path -LiteralPath $temp){Remove-Item -LiteralPath $temp}}
$global:LASTEXITCODE=0
'SmartBox pieces, seed, query and rights message checks passed.'
