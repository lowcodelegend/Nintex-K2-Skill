# Offline check of the small SmartBox pieces, and of the seed, query and rights messages.
$ErrorActionPreference='Stop'
$skills=(Resolve-Path "$PSScriptRoot/../..").Path
# Work on copies, because k2app.ps1 writes its full manifests beside the design files.
$work=Join-Path ([IO.Path]::GetTempPath()) ('K2Samples-'+[guid]::NewGuid().ToString('N'))
[void][IO.Directory]::CreateDirectory($work)
$temp="$work/case.json"
function Invoke-App($folder){(& pwsh.exe -NoProfile -File "$PSScriptRoot/k2app.ps1" check -Path $folder 2>&1|Out-String) -replace '\s+',' '}
function Test-Step($name,[scriptblock]$step){& $step|Out-Null;if($LASTEXITCODE){throw "$name failed for the SmartBox samples."}}
$global:LASTEXITCODE=0
try{
foreach($name in 'supply-order','pieces'){
 Copy-Item -LiteralPath "$skills/k2-builder/assets/$name" -Destination $work -Recurse
 $said=Invoke-App "$work/$name"
 if($LASTEXITCODE -or ($said -replace 'NOTE: No K2 environment profile[^.]*\.') -match 'WARNING|NOTE|CHECK '){throw "The sample $name must check without a warning. $said"}
}
# One fault at a time. Each message has to name the cause and the way out.
foreach($case in @(
 @{file='data.json';edit={param($d)$d.smartObjects[1].properties=@($d.smartObjects[1].properties|Where-Object name -ne 'SupplierName')};without='forms.json','seed.json';expect='Store the name too, such as SupplierName'},
 @{file='queries.json';edit={param($d)$d.queries[0].columns.SupplierName="[SupplierName]+' - '+[Status]"};expect='TRIM('},
 @{file='queries.json';edit={param($d)$d.queries[2].parameters=@{User='Number'};$d.queries[2].where='[OrderId]=@User'};without='workflow.json','forms.json';expect='such as UserWanted'},
 @{file='app.json';edit={param($d)$d.menu|Add-Member Other 'LAB.Nowhere'};expect="opens 'LAB.Nowhere'"},
 @{file='app.json';edit={param($d)$d.PSObject.Properties.Remove('roles')};expect='has no such role'},
 @{file='forms.json';edit={param($d)$d.forms[0].views+='LAB.Missing'};expect="shows 'LAB.Missing'"},
 @{file='forms.json';edit={param($d)$d.forms[1].rules[2].start=$false};expect='No page starts'},
 @{file='workflow.json';edit={param($d)$d.steps[3].yes='waiting';$d.steps[1].yes='waiting'};expect='no rows in LAB_OrderItem'},
 @{file='workflow.json';edit={param($d)$d.steps[0].outputs|Add-Member SupplierId Other;$d.steps[7].inputs.OrderId='Other';$d.steps[8].inputs.OrderId='Other'};expect='a record they do not see'},
 @{file='workflow.json';edit={param($d)$d.steps[0].outputs|Add-Member Supplyer Other};expect='LAB_Order has no field Supplyer'},
 @{file='workflow.json';edit={param($d)$d.steps[0].inputs=@{SupplierId='LaunchRef'}};expect='needs OrderId, the key'},
 @{file='app.json';edit={param($d)$d.shell|Add-Member pills ([pscustomobject]@{Open='good'}) -Force};expect='list of field names'},
 @{file='workflow.json';edit={param($d)$d.steps[0].outputs|Add-Member Note Before;$d.steps[5].inputs|Add-Member Note HasItems;$d.steps[7].inputs|Add-Member Note Before};expect='approved uses Before'},
 @{file='forms.json';edit={param($d)$d.lookups[0].displayProperty='Name'};expect='has no field Name'},
 @{file='forms.json';edit={param($d)$d.forms|Where-Object name -eq 'LAB.Tasks'|ForEach-Object {$_.PSObject.Properties.Remove('tasks');$_.PSObject.Properties.Remove('views')}};expect='shows nothing'},
 @{file='workflow.json';edit={param($d)$d.steps[0].next='nowhere'};expect='nowhere'}
)){
 if(Test-Path -LiteralPath "$work/fault"){Remove-Item -LiteralPath "$work/fault" -Recurse -Force}
 Copy-Item -LiteralPath "$skills/k2-builder/assets/supply-order" -Destination "$work/fault" -Recurse
 foreach($part in $case['without']){Remove-Item -LiteralPath "$work/fault/$part"}
 $d=Get-Content -LiteralPath "$work/fault/$($case.file)" -Raw|ConvertFrom-Json
 & $case.edit $d
 $d|ConvertTo-Json -Depth 30|Set-Content -LiteralPath "$work/fault/$($case.file)" -Encoding utf8
 $said=Invoke-App "$work/fault"
 if(!$said.Contains($case.expect)){throw "The check missed: $($case.expect). $said"}
}
$pieces="$work/supply-order/.k2app"
. "$PSScriptRoot/date-order.ps1"
if((Get-DateOrderWarning @{service='M/d/yyyy';site='dd.MM.yyyy'}) -notmatch 'service account writes dates month first' -or
 (Get-DateOrderWarning @{service='yyyy-MM-dd';site='M/d/yyyy'}) -or (Get-DateOrderWarning @{})){throw 'The date order warning is wrong.'}
$rows='{"code":"LAB","rows":[{"object":"LAB_Supplier","match":["SupplierName"],"values":{"SupplierName":"North","Status":"Active"}},{"object":"LAB_Order","match":["Reason"],"as":"pens","values":{"Reason":"Pens","Status":"Approved"}},{"object":"LAB_OrderItem","match":["OrderId","Item"],"values":{"OrderId":"$pens","Item":"Pen"}}]}'
 Set-Content -LiteralPath $temp -Value $rows -Encoding utf8
 Test-Step 'Seed' {& "$PSScriptRoot/Invoke-K2SmartBoxSeed.ps1" Plan "$pieces/data.json" $temp}
 foreach($case in @(
  @{edit={param($s)$s.rows[2].values.OrderId='$missing'};expect='before a row defines it'},
  @{edit={param($s)$s.rows[0].values|Add-Member Colour Blue};expect="unknown field 'Colour'"},
  @{edit={param($s)$s.rows[1].match=@('Status2')};expect="matches on 'Status2'"},
  @{edit={param($s)$s.rows[1].object='OTH_Order'};expect='unknown object'}
 )){
  $seed=$rows|ConvertFrom-Json
  & $case.edit $seed
  $seed|ConvertTo-Json -Depth 10|Set-Content -LiteralPath $temp -Encoding utf8
  $said=& powershell.exe -NoProfile -NonInteractive -File "$PSScriptRoot/Invoke-K2SmartBoxSeed.ps1" Plan "$pieces/data.json" $temp 2>&1|Out-String
  if(!$LASTEXITCODE -or ($said -replace '\s+',' ') -notmatch [regex]::Escape($case.expect)){throw "Seed check missed: $($case.expect). $said"}
 }
 $queries=Get-Content -LiteralPath "$pieces/queries.json" -Raw|ConvertFrom-Json
 $queries.queries[0].name='LAB.Open'
 $queries|ConvertTo-Json -Depth 10|Set-Content -LiteralPath $temp -Encoding utf8
 $said=try{& "$PSScriptRoot/Resolve-K2ProjectQueries.ps1" "$pieces/data.json" $temp 2>&1|Out-String}catch{$_.Exception.Message}
 if($said -notmatch 'LAB\.Open'){throw "The query message must name the rejected value. $said"}
 # Each case matches what K2 itself accepted or refused on 5.1021.
 foreach($case in @(@('[SupplierId]+1',$false),@('([SupplierId]-1)',$false),@('SUM([SupplierId])-1',$false),@('ROUND([SupplierId]-1,0)',$true),
   @('COALESCE([SupplierId]-1,0)',$true),@("CASE WHEN [SupplierId]>1 THEN [SupplierId]-1 ELSE 0 END",$true),@("CASE WHEN [SupplierName]='A-B' THEN 'Yes' ELSE 'No' END",$true),
   @("[SupplierName]+' - '+[Status]",$false),@("TRIM([SupplierName]+' - '+[Status])",$true))){
  $queries=Get-Content -LiteralPath "$pieces/queries.json" -Raw|ConvertFrom-Json
  $queries.queries[0].columns=[pscustomobject]@{Total=$case[0]}
  $queries|ConvertTo-Json -Depth 10|Set-Content -LiteralPath $temp -Encoding utf8
  $said=try{& "$PSScriptRoot/Resolve-K2ProjectQueries.ps1" "$pieces/data.json" $temp|Out-Null;''}catch{$_.Exception.Message}
  if([bool]$said -eq $case[1] -or ($said -and $said -notmatch $(if($case[0] -match "'"){'TRIM\('}else{'ROUND\('}))){throw "Column arithmetic check is wrong for $($case[0]). $said"}
 }
 # Number inputs reach K2 as text: two of them joined or failed on 5.1021, one beside a number or column worked.
 foreach($case in @(@('@A+@B<=[SupplierId]',$false),@('[SupplierId]<=(@A-@B)',$false),@('@A*@B>[SupplierId]',$false),@('[SupplierId]+@A*@B>1',$false),
   @('@A<=[SupplierId]-@B',$true),@('[SupplierId]+@A<=@B',$true),@('0+@A+@B<=[SupplierId]',$true),@('1*@A*@B>[SupplierId]',$true),@('@A+@B*2>1',$true))){
  $queries=Get-Content -LiteralPath "$pieces/queries.json" -Raw|ConvertFrom-Json
  $queries.queries=@([pscustomobject]@{name='LAB_Fit';source=$queries.queries[0].source;parameters=[pscustomobject]@{A='Number';B='Decimal'};where=$case[0];columns=[pscustomobject]@{Rows='COUNT(*)'}})
  $queries|ConvertTo-Json -Depth 10|Set-Content -LiteralPath $temp -Encoding utf8
  $said=try{& "$PSScriptRoot/Resolve-K2ProjectQueries.ps1" "$pieces/data.json" $temp|Out-Null;''}catch{$_.Exception.Message}
  if([bool]$said -eq $case[1] -or ($said -and $said -notmatch 'number inputs as text')){throw "Number input check is wrong for $($case[0]). $said"}
 }
 $rights=Get-Content -LiteralPath "$pieces/rights-workflow.json" -Raw|ConvertFrom-Json
 $rights|Add-Member view $true
 $rights|ConvertTo-Json -Depth 5|Set-Content -LiteralPath $temp -Encoding utf8
 $said=& powershell.exe -NoProfile -NonInteractive -File "$PSScriptRoot/k2access.ps1" deploy $temp confirm 2>&1|Out-String
 if(!$LASTEXITCODE -or ($said -replace '\s+',' ') -notmatch "unknown setting 'view'"){throw "An unknown rights setting must stop before connecting. $said"}
 @{role=@{name='LAB.Managers';users=@('LAB:one')}}|ConvertTo-Json -Depth 5|Set-Content -LiteralPath $temp -Encoding utf8
 $said=& powershell.exe -NoProfile -NonInteractive -File "$PSScriptRoot/k2access.ps1" ensure-role $temp confirm 2>&1|Out-String
 if(!$LASTEXITCODE -or ($said -replace '\s+',' ') -notmatch 'Add the k2 block'){throw "A role file without its k2 block must say so. $said"}
 $pages=Get-Content -LiteralPath "$pieces/forms.json" -Raw|ConvertFrom-Json
 $pages.k2.integrated=$true
 $pages|ConvertTo-Json -Depth 30|Set-Content -LiteralPath $temp -Encoding utf8
 $said=& powershell.exe -NoProfile -NonInteractive -File "$PSScriptRoot/Test-K2ApprovalRecord.ps1" $temp 'LAB.Missing' 1 2>&1|Out-String
 if(!$LASTEXITCODE -or ($said -replace '\s+',' ') -notmatch 'No task Form named'){throw "An unknown task Form must be named before connecting. $said"}
}finally{if(Test-Path -LiteralPath $work){Remove-Item -LiteralPath $work -Recurse -Force}}
# A failing tool has to fail for the caller too, or a refused deployment reads as done.
foreach($tool in 'k2-smartbox-smartobjects/scripts/k2smartbox.ps1','k2-smartforms/scripts/k2forms.ps1','k2-workflows/scripts/k2wf.ps1','k2-style-profiles/scripts/k2style.ps1','k2-sql-smartobjects/scripts/k2sql.ps1'){
 & pwsh.exe -NoProfile -File "$skills/$tool" validate --manifest "$work-none.json" *>$null
 if(!$LASTEXITCODE){throw "$tool reports success after a failure."}
}
$global:LASTEXITCODE=0
'SmartBox pieces, seed, query and rights message checks passed.'
