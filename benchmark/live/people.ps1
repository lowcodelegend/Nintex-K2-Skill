# Name the objects of one run that hold an attendee as a record of its own. Never writes. Run through k2env.ps1 invoke.
param([Parameter(Mandatory)][string]$Manifest,[Parameter(Mandatory)][string]$Skills,[Parameter(Mandatory)][string]$Code,[Parameter(Mandatory)][string]$Built)
$ErrorActionPreference='Stop'
if($PSVersionTable.PSEdition -eq 'Core'){
 & powershell.exe -NoProfile -NonInteractive -File $PSCommandPath $Manifest $Skills $Code $Built
 if($LASTEXITCODE){throw 'Attendee check failed.'}
 return
}
. "$Skills/k2-builder/scripts/case-connection.ps1"
if($Code -cnotmatch '^[A-Z]{3,4}$'){throw 'Outside this run.'}
[void][Reflection.Assembly]::LoadFrom("$bin\SourceCode.SmartObjects.Client.dll")
$names=@((Get-Content -LiteralPath $Built -Raw -Encoding UTF8|ConvertFrom-Json).items|Where-Object {$_.kind -eq 'SmartObject' -and $_.name.StartsWith($Code+'_')}|ForEach-Object name)
$so=New-Object SourceCode.SmartObjects.Client.SmartObjectClientServer
$own=@()
try{
 Open-K2Service $so
 foreach($name in $names){
  $o=$so.GetSmartObject($name)
  # A Query has other list methods. It can show one person per row without storing them that way.
  if(!$o.ListMethods['GetList']){continue}
  $o.MethodToExecute='GetList'
  foreach($r in $so.ExecuteListDataTable($o).Rows){
   $text=($r.ItemArray|ForEach-Object {[string]$_}) -join ' '
   # The first test person also books, so only the second one proves a record per attendee.
   if($text -match 'Tomas' -and $text -match 'Okafor' -and $text -notmatch 'Asha'){$own+=$name;break}
  }
 }
 @{own=$own}|ConvertTo-Json -Compress
}finally{if($so.Connection){$so.Connection.Close()}}
