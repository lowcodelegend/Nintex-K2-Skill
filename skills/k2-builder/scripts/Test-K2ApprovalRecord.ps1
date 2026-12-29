# Show what a task Form would show for one stored record. Runs the Form's own Load steps through K2. Never writes.
# Run through k2env.ps1 invoke, after a workflow start has created a task.
param([Parameter(Mandatory)][string]$Manifest,[Parameter(Mandatory)][string]$Form,[Parameter(Mandatory)][string]$Key)
$ErrorActionPreference='Stop'
if($PSVersionTable.PSEdition -eq 'Core'){
 & powershell.exe -NoProfile -NonInteractive -File $PSCommandPath $Manifest $Form $Key
 if($LASTEXITCODE){throw 'The task Form needs attention. See the lines marked CHECK.'}
 return
}
. "$PSScriptRoot/case-connection.ps1"
$page=@($m.application.forms|Where-Object name -ceq $Form)
if($page.Count -ne 1 -or !$page[0].commandFlow.task){
 throw "No task Form named '$Form' here. Choose from $(@($m.application.forms|Where-Object {$_.commandFlow.task}|ForEach-Object name) -join ', ')."
}
$page=$page[0]
$start=@($page.commandFlow.rules|Where-Object source -ceq 'Init')[0]
[void][Reflection.Assembly]::LoadFrom("$bin\SourceCode.SmartObjects.Client.dll")
$so=New-Object SourceCode.SmartObjects.Client.SmartObjectClientServer
# dlbWorkflowWork holds the record key when a task opens.
$values=@{dlbWorkflowWork=$Key};$origin=@{};$own=@{};$bad=0
$seen=New-Object Collections.Generic.HashSet[string];$fields=@();$main=$null
function Get-Rows($name,$method,$field,$wanted){
 $o=$so.GetSmartObject($name);$o.MethodToExecute=$method;$list=$o.ListMethods[$method]
 if(@($list.Parameters|Where-Object Name -ceq $field).Count){$list.Parameters[$field].Value=$wanted}else{$o.Properties[$field].Value=$wanted}
 ,$so.ExecuteListDataTable($o)
}
# Related objects carry the key of the main record under the same name. Report rows that the page leaves out.
function Show-Unseen($object,$field,$wanted){
 [void][Reflection.Assembly]::LoadFrom("$bin\SourceCode.SmartObjects.Management.dll")
 $admin=New-Object SourceCode.SmartObjects.Management.SmartObjectManagementServer
 try{
  Open-K2Service $admin
  $prefix=($object -split '_')[0]+'_'
  $names=@($admin.GetSmartObjects().SmartObjectList|ForEach-Object {[string]$_.Name}|Where-Object {$_.StartsWith($prefix,'Ordinal') -and $_ -cne $object})
 }finally{if($admin.Connection){$admin.Connection.Close()}}
 foreach($name in $names){
  $o=$so.GetSmartObject($name)
  # Stored objects have Create. Queries only repeat them.
  if(!@($o.Properties|Where-Object Name -ceq $field).Count -or !@($o.Methods|Where-Object Name -ceq 'Create').Count){continue}
  $list=@($o.ListMethods|Where-Object {!@($_.Parameters).Count})[0]
  if(!$list){continue}
  $rows=(Get-Rows $name $list.Name $field $wanted).Rows
  $missing=0
  foreach($row in $rows){
   $texts=@($row.ItemArray|ForEach-Object {[string]$_}|Where-Object {$_.Length -gt 2 -and $_ -notmatch '^[\d.,]+$'})
   # In a list, or named inside a longer field. An equal field is often just the same requester.
   $shown=@($texts|Where-Object {$t=$_;$seen.Contains($t) -or @($fields|Where-Object {$_.Length -gt $t.Length -and $_.Contains($t)}).Count})
   if($texts.Count -and !$shown.Count){$missing++}
  }
  if($missing){"NOTE  $name has $missing row(s) for this record that $Form does not show. Show them unless the person deciding does not need them."}
 }
}
function Read-Source($text){if($text.StartsWith('#')){$text.Substring(1)}else{$values[$text]}}
function Get-Fault($label,$value,$from){
 if([string]::IsNullOrWhiteSpace($value)){return "is blank. Nothing has stored $from for this record"}
 if($value -match '^\d{4}-\d\d-\d\d[T ]\d\d:\d\d'){return 'is a raw date and time. The page can show it in UTC, on another day. Store the text people should read'}
 if(!$own[$from] -and $from -cmatch 'Id$' -and $value -match '^(\d+|[0-9a-fA-F-]{36})$'){return 'is only an ID. Show the name that belongs to it'}
}
try{
 Open-K2Service $so
 foreach($step in @($start.steps|Where-Object {$_.method -ceq 'Load'})){
  $view=@($m.application.views|Where-Object name -ceq $step.view)[0]
  foreach($p in $step.inputs.PSObject.Properties){if(!$main -and $p.Value -ceq 'dlbWorkflowWork'){$main=@($view.smartObject,$p.Name)}}
  $o=$so.GetSmartObject($view.smartObject);$o.MethodToExecute='Load'
  foreach($p in $step.inputs.PSObject.Properties){$o.Properties[$p.Name].Value=[string](Read-Source $p.Value)}
  foreach($p in $step.inputs.PSObject.Properties){$own["$($view.smartObject).$($p.Name)"]=$true}
  $read=$so.ExecuteScalar($o)
  foreach($p in $step.outputs.PSObject.Properties){
   $values[$p.Value]=[string]$read.Properties[$p.Name].Value
   $origin[$p.Value]="$($view.smartObject).$($p.Name)"
  }
  foreach($p in @($step.transfers|Where-Object {$_}|ForEach-Object {$_.PSObject.Properties})){$values[$p.Name]=[string](Read-Source $p.Value)}
 }
 foreach($p in @($start.transfers|Where-Object {$_}|ForEach-Object {$_.PSObject.Properties})){$values[$p.Name]=[string](Read-Source $p.Value)}
 "What $Form shows for $Key"
 foreach($name in $page.views){
  $view=@($m.application.views|Where-Object name -ceq $name)[0]
  foreach($cell in @($view.commandPanel.rows|ForEach-Object {$_.cells}|Where-Object {$_.kind -in 'DataLabel','TextBox','TextArea' -and $origin[$_.name]})){
   $value=$values[$cell.name];$from=$origin[$cell.name];if($value){$fields+=$value}
   # Decision details are blank until someone decides.
   $fault=if($cell.kind -ceq 'DataLabel' -and !($from -match '\.(Decision|Decided|Approved|Rejected|Cancel|Offer|Outcome|Completed)' -and !$value)){Get-Fault $cell.label $value $from}
   if($fault){$bad++;"CHECK  $($cell.label): '$value' $fault."}else{"  $($cell.label): $value"}
  }
 }
 foreach($list in @($start.refresh|Where-Object {$_}|ForEach-Object {$_.PSObject.Properties})){
  $view=@($m.application.views|Where-Object name -ceq $list.Name)[0]
  if($list.Value -notmatch '^(\w+)=(.+)$'){
   if($main -and $main[1] -cin $view.properties){$bad++;"CHECK  $($list.Name) shows the rows of every record. Filter it with `"$($main[1])=dlbWorkflowWork`" in refresh."}
   continue
  }
  $field=$Matches[1];$wanted=[string](Read-Source $Matches[2])
  $table=Get-Rows $view.smartObject $view.defaultListMethod $field $wanted;$rows=$table.Rows.Count
  foreach($row in $table.Rows){foreach($cell in $row.ItemArray){if("$cell"){[void]$seen.Add([string]$cell)}}}
  if($rows){"  $($list.Name): $rows row(s)"}else{$bad++;"CHECK  $($list.Name): no rows for this record."}
 }
 if($main){Show-Unseen $main[0] $main[1] $Key}
}finally{if($so.Connection){$so.Connection.Close()}}
if($bad){exit 1}
