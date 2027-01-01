# Read rows of SmartObjects or queries for k2app.ps1. Never writes to K2. Run through k2env.ps1 invoke.
param([Parameter(Mandatory)][string]$Manifest,[Parameter(Mandatory)][string]$Ask,[Parameter(Mandatory)][string]$Answer)
$ErrorActionPreference='Stop'
if($PSVersionTable.PSEdition -eq 'Core'){
 & powershell.exe -NoProfile -NonInteractive -File $PSCommandPath $Manifest $Ask $Answer
 if($LASTEXITCODE){throw 'K2 did not return the rows.'}
 return
}
. "$PSScriptRoot/case-connection.ps1"
[void][Reflection.Assembly]::LoadFrom("$bin/SourceCode.SmartObjects.Client.dll")
$asks=@((Get-Content -LiteralPath $Ask -Raw -Encoding UTF8|ConvertFrom-Json).asks)
$client=New-Object SourceCode.SmartObjects.Client.SmartObjectClientServer
$inv=[Globalization.CultureInfo]::InvariantCulture
$answers=@()
try{
 Open-K2Service $client
 foreach($item in $asks){
  $o=$client.GetSmartObject([string]$item.object)
  $method=@($o.ListMethods|Where-Object {$_.Name -in 'GetList','List'})[0]
  $o.MethodToExecute=$method.Name
  $inputs=@($method.Parameters|ForEach-Object {$_.Name})
  if($item.field){
   if($item.field -cin $inputs){$method.Parameters[$item.field].Value=[string]$item.value}
   elseif($item.field -cin @($o.Properties|ForEach-Object {$_.Name})){$o.Properties[$item.field].Value=[string]$item.value}
   else{throw "$($item.object) has no field $($item.field)."}
  }
  $open=@($inputs|Where-Object {$_ -cne $item.field})
  if($open.Count){$answers+=@{object=$item.object;total=-1;needs=$open;rows=@()};continue}
  $table=$client.ExecuteListDataTable($o)
  $names=@{};foreach($p in $method.ReturnProperties){$names[$p.Metadata.DisplayName]=$p.Name}
  $rows=@(foreach($row in @($table.Rows|Select-Object -First ([int]$item.top))){
   $r=[ordered]@{}
   foreach($c in $table.Columns){
    $v=$row[$c]
    $label=if($names[$c.ColumnName]){$names[$c.ColumnName]}else{$c.ColumnName}
    $r[$label]=if($v -is [DBNull]){''}elseif($v -is [datetime]){$v.ToString('yyyy-MM-dd HH:mm',$inv)}else{[Convert]::ToString($v,$inv)}
   }
   $r
  })
  $answers+=@{object=$item.object;field=$item.field;total=$table.Rows.Count;rows=$rows}
 }
}finally{if($client.Connection){$client.Connection.Close()}}
[IO.File]::WriteAllText($Answer,(ConvertTo-Json -InputObject @{answers=$answers} -Depth 8),(New-Object Text.UTF8Encoding $false))
