# Read booking rows and open tasks for one run. Never writes. Run through k2env.ps1 invoke.
param([Parameter(Mandatory)][string]$Manifest,[Parameter(Mandatory)][string]$Locators,[Parameter(Mandatory)][string]$Skills,[Parameter(Mandatory)][string]$Code)
$ErrorActionPreference='Stop'
if($PSVersionTable.PSEdition -eq 'Core'){
 & powershell.exe -NoProfile -NonInteractive -File $PSCommandPath $Manifest $Locators $Skills $Code
 if($LASTEXITCODE){throw 'State check failed.'}
 return
}
. "$Skills/k2-builder/scripts/case-connection.ps1"
$ui=Get-Content -LiteralPath $Locators -Raw -Encoding UTF8|ConvertFrom-Json
# A mapping can give the path from the top category. K2 names a workflow from the application's own folders.
$processes=@($ui.processes|ForEach-Object {$_ -replace ('^(?:K2 Skills\\'+$Code+'\.[^\\]*\\)'),''})
if($Code -cnotmatch '^[A-Z]{3,4}$' -or !$processes.Count -or @($processes|Where-Object {!$_.StartsWith("$Code.")}).Count){throw 'Outside this run.'}
foreach($l in 'SmartObjects.Client','Workflow.Management'){[void][Reflection.Assembly]::LoadFrom("$bin\SourceCode.$l.dll")}
$so=New-Object SourceCode.SmartObjects.Client.SmartObjectClientServer
$wm=New-Object SourceCode.Workflow.Management.WorkflowManagementServer
function Read-Rows($from){
 if(!$from){return}
 if(!$from.object.StartsWith($Code+'_')){throw 'Outside this run.'}
 $o=$so.GetSmartObject($from.object)
 $o.MethodToExecute=if($o.ListMethods['GetList']){'GetList'}else{$o.ListMethods[0].Name}
 $t=$so.ExecuteListDataTable($o);$caption=@{}
 foreach($n in $from.key,$from.status){
  $p=$o.ListMethods[$o.MethodToExecute].ReturnProperties[$n]
  if(!$p){throw "$($from.object) has no property $n."}
  $caption[$n]=if($t.Columns.Contains($n)){$n}else{$p.Metadata.DisplayName}
 }
 foreach($r in $t.Rows){@{key=[string]$r[$caption[$from.key]];status=[string]$r[$caption[$from.status]]}}
}
try{
 Open-K2Service $so;Open-K2Service $wm
 $rows=@(Read-Rows $ui.records);$waiting=@(Read-Rows $ui.waitingList);$errors=0
 $tasks=@(foreach($process in $processes){
  $wm.GetWorklistItems('',$process,'','','','','')|Where-Object ProcName -eq $process|ForEach-Object {
   @{instance=[int]$_.ProcInstID;task=[string]$_.ActivityDisplayName;user=[string]$_.Destination;serial="$($_.ProcInstID)_$($_.ActInstDestID)";folio=[string]$_.Folio;process=$process}}
  $errors+=@($wm.GetProcessInstancesAll($process,'','')|Where-Object {"$($_.Status)" -eq 'Error'}).Count
 })
 @{rows=$rows;waiting=$waiting;tasks=$tasks;errors=$errors}|ConvertTo-Json -Depth 5 -Compress
}finally{foreach($s in $so,$wm){if($s.Connection){$s.Connection.Close()}}}
