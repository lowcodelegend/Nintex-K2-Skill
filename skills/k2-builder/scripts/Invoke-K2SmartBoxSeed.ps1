# Add demo rows to project-owned SmartBox objects. Safe to repeat: a row whose match fields already exist is kept.
param([Parameter(Mandatory)][ValidateSet('Plan','Apply')][string]$Operation,
 [Parameter(Mandatory)][string]$Manifest,[string]$SeedFile,[string]$Confirmation)
$ErrorActionPreference='Stop'
if($Operation -eq 'Apply' -and $Confirmation -cne 'confirm'){throw 'Confirm adding the demo rows.'}
if(!$SeedFile){$SeedFile=Join-Path (Split-Path (Resolve-Path -LiteralPath $Manifest).Path) 'seed.json'}
if($PSVersionTable.PSEdition -eq 'Core'){
 & powershell.exe -NoProfile -NonInteractive -File $PSCommandPath $Operation $Manifest $SeedFile $Confirmation
 if($LASTEXITCODE){throw 'Seeding stopped. Fix the reported row, then run it again. Rows already added are kept.'}
 return
}
$data=Get-Content -LiteralPath $Manifest -Raw -Encoding UTF8|ConvertFrom-Json
$seed=Get-Content -LiteralPath $SeedFile -Raw -Encoding UTF8|ConvertFrom-Json
$code=[string]$seed.code
if($code -cnotmatch '^[A-Z]{3,4}$' -or !$data.name.StartsWith("$code.") -or $seed.rows -isnot [array]){throw 'seed.json needs the project code and a rows array.'}
# Check everything offline before the first write.
$known=@{}
$n=0
foreach($row in $seed.rows){
 $at="rows[$n]"
 $n++
 $def=@($data.smartObjects|Where-Object systemName -ceq $row.object)
 if($def.Count -ne 1 -or !$row.object.StartsWith($code+'_')){throw "$at names an unknown object '$($row.object)'."}
 if($row.match -isnot [array] -or !$row.match.Count){throw "$at needs match, a list of fields that identify the row."}
 foreach($field in $row.values.PSObject.Properties){
  $property=@($def[0].properties|Where-Object name -ceq $field.Name)
  if($property.Count -ne 1){throw "$at sets unknown field '$($field.Name)' on $($row.object)."}
  if($property[0].type -in 'AutoNumber','AutoGuid' -or $property[0].systemValue){throw "$at sets '$($field.Name)', which K2 supplies. Omit it."}
  if([string]$field.Value -cmatch '^\$([A-Za-z][A-Za-z0-9]*)$' -and !$known.ContainsKey($Matches[1])){throw "$at uses `$$($Matches[1]) before a row defines it with as."}
 }
 foreach($field in $row.match){if($field -cnotin $row.values.PSObject.Properties.Name){throw "$at matches on '$field' but gives no value for it."}}
 foreach($property in $def[0].properties){
  if($property.required -and $property.name -cnotin $row.values.PSObject.Properties.Name){throw "$at needs a value for required field '$($property.name)'."}
 }
 if($row.as){
  if($known.ContainsKey($row.as)){throw "$at repeats as '$($row.as)'."}
  $known[$row.as]=$true
 }
}
if($Operation -eq 'Plan'){"Ready to add up to $n row(s).";return}
. "$PSScriptRoot/case-connection.ps1"
[void][Reflection.Assembly]::LoadFrom("$bin/SourceCode.SmartObjects.Client.dll")
$inv=[Globalization.CultureInfo]::InvariantCulture
function Format-Seed($value){
 if($null -eq $value -or $value -is [DBNull]){return ''}
 if($value -is [datetime]){return $value.ToString('yyyy-MM-dd',$inv)}
 $text=[Convert]::ToString($value,$inv)
 $number=[decimal]0
 if([decimal]::TryParse($text,[Globalization.NumberStyles]::Number,$inv,[ref]$number)){return $number.ToString('0.############',$inv)}
 return $text
}
$client=New-Object SourceCode.SmartObjects.Client.SmartObjectClientServer
try{
 Open-K2Service $client
 $ids=@{}
 $added=0
 $kept=0
 foreach($row in $seed.rows){
  $def=@($data.smartObjects|Where-Object systemName -ceq $row.object)[0]
  $key=@($def.properties|Where-Object key -eq $true)[0].name
  $values=[ordered]@{}
  foreach($field in $row.values.PSObject.Properties){
   $values[$field.Name]=if([string]$field.Value -cmatch '^\$([A-Za-z][A-Za-z0-9]*)$'){$ids[$Matches[1]]}else{[Convert]::ToString($field.Value,$inv)}
  }
  $list=$client.GetSmartObject($row.object)
  $list.MethodToExecute='GetList'
  $table=$client.ExecuteListDataTable($list)
  # K2 names returned columns after the display name. Go back to the property names.
  foreach($p in $list.ListMethods['GetList'].ReturnProperties){
   $caption=$p.Metadata.DisplayName
   if($caption -and $caption -cne $p.Name -and $table.Columns.Contains($caption)){$table.Columns[$caption].ColumnName=$p.Name}
  }
  $id=$null
  foreach($record in $table.Rows){
   $different=@($row.match|Where-Object {(Format-Seed $record[$_]) -cne (Format-Seed $values[$_])})
   if(!$different.Count){$id=[string]$record[$key];break}
  }
  if($id){$kept++}
  else{
   $new=$client.GetSmartObject($row.object)
   $new.MethodToExecute='Create'
   foreach($name in $values.Keys){$new.Properties[$name].Value=$values[$name]}
   $saved=$client.ExecuteScalar($new)
   $id=[string]$saved.Properties[$key].Value
   $added++
  }
  if(!$id){throw "K2 returned no key for $($row.object)."}
  if($row.as){$ids[$row.as]=$id}
 }
 "Added $added row(s), kept $kept existing row(s)."
}finally{if($client.Connection){$client.Connection.Close()}}
