# Read claim rows and open tasks for one run. Never writes. Run through k2env.ps1 invoke.
param([Parameter(Mandatory)][string]$Manifest,[Parameter(Mandatory)][string]$Locators,[Parameter(Mandatory)][string]$Skills,[Parameter(Mandatory)][string]$Code)
$ErrorActionPreference='Stop'
if($PSVersionTable.PSEdition -eq 'Core'){
 & powershell.exe -NoProfile -NonInteractive -File $PSCommandPath $Manifest $Locators $Skills $Code
 if($LASTEXITCODE){throw 'State check failed.'}
 return
}
. "$Skills/k2-builder/scripts/case-connection.ps1"
$ui=Get-Content -LiteralPath $Locators -Raw -Encoding UTF8|ConvertFrom-Json
$d=$ui.data
if($Code -cnotmatch '^[A-Z]{3,4}$' -or !$d.claim.StartsWith($Code+'_') -or !$ui.process.StartsWith("$Code.")){throw 'Outside this run.'}
foreach($l in 'SmartObjects.Client','Workflow.Management'){[void][Reflection.Assembly]::LoadFrom("$bin\SourceCode.$l.dll")}
$so=New-Object SourceCode.SmartObjects.Client.SmartObjectClientServer
$wm=New-Object SourceCode.Workflow.Management.WorkflowManagementServer
try{
 Open-K2Service $so;Open-K2Service $wm
 $o=$so.GetSmartObject($d.claim)
 $o.MethodToExecute=if($o.ListMethods['GetList']){'GetList'}else{$o.ListMethods[0].Name}
 $t=$so.ExecuteListDataTable($o)
 $caption=@{}
 foreach($n in $d.title,$d.status){
  $p=$o.ListMethods[$o.MethodToExecute].ReturnProperties[$n]
  $caption[$n]=if($t.Columns.Contains($n)){$n}else{$p.Metadata.DisplayName}
 }
 $rows=@(foreach($r in $t.Rows){@{title=[string]$r[$caption[$d.title]];status=[string]$r[$caption[$d.status]]}})
 $tasks=@($wm.GetWorklistItems('',$ui.process,'','','','','')|Where-Object ProcName -eq $ui.process|ForEach-Object {
  @{instance=[int]$_.ProcInstID;task=[string]$_.ActivityDisplayName;user=[string]$_.Destination;folio=[string]$_.Folio}})
 $errors=@($wm.GetProcessInstancesAll($ui.process,'','')|Where-Object {"$($_.Status)" -eq 'Error'}).Count
 @{rows=$rows;tasks=$tasks;errors=$errors}|ConvertTo-Json -Depth 5 -Compress
}finally{foreach($s in $so,$wm){if($s.Connection){$s.Connection.Close()}}}
