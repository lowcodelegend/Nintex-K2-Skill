# Separate SDK readback of browser effects. Use a fresh, dedicated SmartBox demo.
param([Parameter(Mandatory)][ValidateSet('Check','CheckEdit','Page','Purge','Restore')][string]$Action,
 [Parameter(Mandatory)][string]$Manifest,[Parameter(Mandatory)][string]$Evidence,[string]$Confirmation)
$ErrorActionPreference='Stop'
if($Action -notin 'Check','CheckEdit' -and $Confirmation -cne 'confirm'){throw 'Explicit confirmation required.'}
if($PSVersionTable.PSEdition -eq 'Core'){
 & powershell.exe -NoProfile -NonInteractive -File $PSCommandPath $Action $Manifest $Evidence $Confirmation
 if($LASTEXITCODE){throw 'Register data verification failed.'}
 return
}
. "$PSScriptRoot/case-connection.ps1"
$dir=Split-Path $path
function Read-Evidence($file){Get-Content -Raw -LiteralPath $file -Encoding UTF8|ConvertFrom-Json}
$brief=Read-Evidence "$dir/brief.json"
$trial=Read-Evidence "$dir/trial.json"
$run=Read-Evidence $Evidence
$code=$brief.shortCode
$name=$code+'_Record'
$group=$brief.reportGroup
if($brief.syntheticSharedEdits -isnot [bool] -or !$brief.syntheticSharedEdits -or $brief.applicationDesign.purpose -cne 'demo' -or
 $code -cnotmatch '^[A-Z]{3,4}$' -or $trial.code -cne $code -or $trial.kind -cne 'register' -or !$trial.synthetic -or $run.code -cne $code -or
 $run.journey -ne 'register' -or $m.smartObjects.Count -ne 1 -or $m.smartObjects[0].systemName -cne $name -or
 $m.application.rootCategoryPath -cne "K2 Skills\$code.$($brief.title)" -or $group -cnotin $brief.fields){throw 'Require the dedicated synthetic grouped register.'}
$ids=@($run.passed|Where-Object event -ceq 'two records and live Query chart')
$receipt="$Evidence.paging.json"
$expected=if($Action -ceq 'CheckEdit'){$code+' Revised display'}else{$code+' Wide display'}
[void][Reflection.Assembly]::LoadFrom("$bin\SourceCode.SmartObjects.Client.dll")
$cl=New-Object SourceCode.SmartObjects.Client.SmartObjectClientServer
function Get-RegisterRows {
 $list=$cl.GetSmartObject($name);$list.MethodToExecute='GetList'
 return ,($cl.ExecuteListDataTable($list))
}
function Confirm-Sample($table){
 if(!$run.complete -or $ids.Count -ne 1 -or !$ids[0].one -or !$ids[0].two -or $ids[0].one -eq $ids[0].two){throw 'Browser evidence missing.'}
 if($table.Rows.Count -ne 1 -or $table.Rows[0].RecordId -ne $ids[0].one -or $table.Rows[0].Title -cne $expected -or $table.Rows[0][$group] -cne 'Displays'){throw 'Durable row mismatch.'}
 foreach($field in $brief.fields){if($field -cne $group -and $table.Rows[0][$field] -cne "Sample $field 1"){throw "Unexpected data in $field"}}
 $query=$cl.GetSmartObject($code+'_Reporting');$query.MethodToExecute='RecordCount'
 $matches=$cl.ExecuteListDataTable($query)
 if($matches.Rows.Count -ne 1 -or $matches.Rows[0][$group] -cne 'Displays' -or $matches.Rows[0].Total -ne 1){throw 'Query does not match the retained item.'}
 'PASS browser record, updated group, deleted ID and Query total persisted ('+$Action+')'
}
function Remove-Sample($id) {
 $del=$cl.GetSmartObject($name);$del.MethodToExecute='Delete';$del.Properties['RecordId'].Value=$id
 [void]$cl.ExecuteScalar($del)
}
try{
 Open-K2Service $cl
 $rows=Get-RegisterRows
 if($Action -eq 'Restore'){
  $ticket=Read-Evidence $receipt
  if($ticket.code -cne $code -or $ticket.marker -cnotmatch '^Page[0-9a-f]{10}$'){throw 'Wrong paging receipt.'}
  foreach($row in $rows.Rows){
   if($row.Title -clike "$($ticket.marker) *" -and $row[$group] -ceq $ticket.marker){
    if($row.Title -cnotmatch '^Page[0-9a-f]{10} (0[1-9]|1[0-9]|2[0-3])$'){throw 'Unknown paging item.'}
    foreach($field in $brief.fields){if($row[$field] -cne $ticket.marker){throw 'A page record was edited. Inspect it first.'}}
    Remove-Sample $row.RecordId
   }
  }
  $rows=Get-RegisterRows
 }
 Confirm-Sample $rows
 if($Action -eq 'Purge'){
  Remove-Sample $ids[0].one
  if((Get-RegisterRows).Rows.Count){throw 'Synthetic data remains.'}
  'PASS register empty'
 }
 if($Action -eq 'Page'){
  $marker='Page'+[guid]::NewGuid().ToString('N').Substring(0,10)
  @{code=$code;marker=$marker}|ConvertTo-Json|Out-File -LiteralPath $receipt -Encoding utf8 -NoClobber
  foreach($index in 1..23){
   $obj=$cl.GetSmartObject($name);$obj.MethodToExecute='Create'
   $obj.Properties['Title'].Value=('{0} {1:00}' -f $marker,$index)
   foreach($field in $brief.fields){$obj.Properties[$field].Value=$marker}
   [void]$cl.ExecuteScalar($obj)
  }
  if((Get-RegisterRows).Rows.Count -ne 24){throw 'Page seed failed.'}
  'PASS 24 unique records across three pages'
 }
}finally{if($cl.Connection){$cl.Connection.Close()}}
