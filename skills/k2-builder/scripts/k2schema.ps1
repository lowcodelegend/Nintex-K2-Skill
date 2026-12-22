#requires -Version 7.5
<#
.SYNOPSIS
Inspect one part of an installed CLI manifest. No project files, K2 connection or network.
.EXAMPLE
./k2schema.ps1 k2forms application.views.commandPanel.rows.cells
.EXAMPLE
./k2schema.ps1 k2forms PanelControl.kind
.EXAMPLE
./k2schema.ps1 k2forms 'PanelControl.kind,PanelControl.style'
.EXAMPLE
./k2schema.ps1 k2wf -Types
#>
[CmdletBinding()]
param([Parameter(Position=0)][string]$Cli,[Parameter(Position=1)][Alias('Type')][string[]]$At,
 [switch]$Types,[switch]$Json,[switch]$Stdio,[string]$Only)
$ErrorActionPreference='Stop'
. "$PSScriptRoot/manifest-contracts.ps1"
$catalog=@{}
$maxPaths=8
$maxSelectorLength=200
$commands=@($K2SchemaOwners.psbase.Keys)
if($Only){
 $commands=@($Only.Split(','))
 if(@($commands|Where-Object {$_ -cnotin $K2SchemaOwners.psbase.Keys}).Count){throw 'Invalid CLI in lookup allow-list.'}
}
function Format-K2Field($node){
 if($node['$ref']){$kind=$node['$ref'].Split('/')[-1]}
 elseif($node['anyOf']){$kind=($node['anyOf']|ForEach-Object {Format-K2Field $_}) -join '|'}
 elseif($node.Contains('const')){$kind=[string]$node['const']}
 elseif($node['enum']){$kind=$node['enum'] -join '|'}
 elseif($node['items']){$kind='['+(Format-K2Field $node['items'])+']'}
 elseif($node['additionalProperties'] -is [Collections.IDictionary]){
  $kind='{key: '+(Format-K2Field $node['additionalProperties'])+'}'
 }elseif($node['type']){$kind=$node['type']}
 else{$kind='any'}
 foreach($limit in 'minLength','maxLength','minItems','maxItems','minimum','maximum','minProperties','maxProperties','pattern','uniqueItems'){
  if($node.Contains($limit)){$kind+=" $limit=$($node[$limit])"}
 }
 if($node['description']){$kind+=' '+$node['description']}
 $kind
}
function Get-K2RootSuggestions($root,[string]$field){
 # Suggest only actual names in this schema. Do not silently accept a short
 # JSON path or turn a user-supplied alias into a declared member.
 $defs=$root['$defs']
 $top=if($root['$ref']){$defs[$root['$ref'].Split('/')[-1]]}else{$root}
 $foundPaths=foreach($key in $top['properties'].psbase.Keys){
  if($key -ieq $field -or $key -ieq ($field+'s')){"root.$key"}
  $child=$top['properties'][$key]
  if($child['items']){$child=$child['items']}
  if($child['$ref']){$child=$defs[$child['$ref'].Split('/')[-1]]}
  if(!$child['properties']){continue}
  foreach($part in $child['properties'].psbase.Keys){
   if($part -ieq $field -or $part -ieq ($field+'s')){"root.$key.$part"}
  }
 }
 if($foundPaths){return $foundPaths}
 if($defs -and $field.Length -ge 4){
  foreach($name in $defs.psbase.Keys){
   if($name -ieq ($field+'Settings') -or $name -ieq ($field+'Definition') -or
      $name.EndsWith($field,[StringComparison]::OrdinalIgnoreCase)){$name}
  }
 }
}
function Get-K2FieldInfo([string]$name,[string]$selector){
 if($name -cnotin $commands){throw "Choose one CLI from $($commands -join ', ')."}
 if($selector.Length -gt $maxSelectorLength){throw "Use a type or a dotted property path up to $maxSelectorLength characters."}
 $selector=$selector -creplace '\.([0-9]{1,4})(?=\.|$)','[$1]'
 if($selector -cnotmatch '^(?:[A-Za-z][A-Za-z0-9_]*(?:\[[0-9]{0,4}\])?(?:\.[A-Za-z][A-Za-z0-9_]*(?:\[[0-9]{0,4}\])?)*)?$'){
  throw 'Use a type or a dotted property path, e.g. application.views.commandPanel. Omit array indexes.'
 }
 if(!$catalog.ContainsKey($name)){$catalog[$name]=Get-K2Contract $name}
 $root=$catalog[$name]
 $defs=$root['$defs']
 if($selector -ieq 'types'){
  return [ordered]@{cli=$name;types=@(if($defs){$defs.psbase.Keys})}
 }
 $parts=@($selector -split '\.'|Where-Object {$_})
 $node=$root
 $location='root'
 # A model may qualify a copied type name with the index it came from.
 # A declared root field takes priority over this shorthand.
 if($parts.Count -gt 1 -and $parts[0] -ceq 'types' -and
    (!$root['properties'] -or !$root['properties'].Contains('types'))){
  if(!$defs -or $parts[1] -cnotin $defs.psbase.Keys){throw 'Use a type or a dotted property path. Check types for exact model names.'}
  $parts=@($parts|Select-Object -Skip 1)
 }
 if($parts.Count -and $parts[0] -ieq 'root'){$parts=@($parts|Select-Object -Skip 1)}
 elseif($parts.Count -and $defs){
  # Allow the short CLR name only at the start of a lookup. Always return the
  # canonical type. Never infer a JSON property or shadow a declared root field.
  $typeName=$parts[0]
  if($typeName -cnotin $defs.psbase.Keys -and $typeName -cmatch '^[A-Z]' -and
     (!$root['properties'] -or $typeName -notin $root['properties'].psbase.Keys) -and
     ($typeName+'Definition') -cin $defs.psbase.Keys){
   $typeName+='Definition'
  }
  if($typeName -cin $defs.psbase.Keys){
   $location=$typeName;$node=$defs[$location]
   $parts=@($parts|Select-Object -Skip 1)
  }
 }
 $model=$null
 $collection=$null
 $context=@()
 $member=$null
 foreach($part in $parts+@($null)){
  $array=$node.Contains('items')
  if($array){
   $collection=Format-K2Field $node
   $node=$node['items']
  }elseif($null -ne $part -and !$node['properties'] -and
          $node['additionalProperties'] -is [Collections.IDictionary] -and $node['additionalProperties']['$ref']){
   # A named dictionary value can be inspected without inventing a project-specific key.
   $collection=Format-K2Field $node
   $node=$node['additionalProperties']
  }
  $fromRef=$node.Contains('$ref')
  if($node['$ref']){
   if($node['description']){$context+=$node['description']}
   $model=$node['$ref'].Split('/')[-1]
   if(!$defs -or $model -cnotin $defs.psbase.Keys){throw 'Unknown local type reference. Regenerate the CLI schema.'}
   $node=$defs[$model]
  }
  if($null -eq $part){break}
  # Accept an exact type label copied from the preceding result, never skip unrelated segments.
  if($fromRef -and $part -ceq $model -and
     (!$node['properties'] -or !$node['properties'].Contains($part))){continue}
  # Also accept a copied array-item segment, unless it names a real field.
  if($array -and $part -ceq 'items' -and
     (!$node['properties'] -or !$node['properties'].Contains('items'))){continue}
  $indexed=$part.EndsWith(']')
  if($indexed){$part=$part.Split('[')[0]}
  $fields=$node['properties']
  if(!$fields){throw "$location has no child fields. $(Format-K2Field $node)"}
  if($part -cnotin $fields.psbase.Keys){
   if($defs -and $part -cin $defs.psbase.Keys){
    # Suggest the real field path. A type is not a substitute for the member in JSON.
    $children=foreach($key in $fields.psbase.Keys){
     $child=$fields[$key]
     if($child['items']){$child=$child['items']}
     if($child['additionalProperties'] -is [Collections.IDictionary]){$child=$child['additionalProperties']}
     if($child['$ref'] -ceq ('#/$defs/'+$part)){"$location.$key"}
    }
    if($children){throw "Unknown field on $location. Inspect $($children -join ' or ') or use $part alone."}
    throw "Unknown field on $location. $part is a type. Query it by itself."
   }
   if($location -ceq 'root'){
    $options=@(Get-K2RootSuggestions $root $part|Select-Object -First 3)
    if($options){throw "Unknown field on root. Inspect $($options -join ' or ')."}
   }
   throw "Unknown field on $location. Choose $($fields.psbase.Keys -join ', '). Use types for model names."
  }
  $member=$part -cin $node['required']
  $node=$fields[$part]
  $collection=$null
  $location+=".$part"
  if($indexed -and !$node.Contains('items')){throw "Use a type or a dotted property path. $location is not an array."}
  $model=$null
 }
 $result=[ordered]@{cli=$name;at=$location}
 if($null -ne $member){$result.isRequired=$member}
 if($context.Count){$result.context=$context -join ' '}
 if($model){$result.model=$model}
 if($node['properties']){
  if($collection){$result.collection=$collection}
  $result.fields=[ordered]@{}
  foreach($key in $node['properties'].psbase.Keys){
   $result.fields[$key]=Format-K2Field $node['properties'][$key]
  }
  if($node['required']){$result.required=$node['required']}
 }elseif($collection){$result.value=$collection}
 else{$result.value=Format-K2Field $node}
 $result
}
function Get-K2Lookup([string]$name,[string]$selection){
 # Bound the whole request. A comma can never be part of a manifest identifier.
 $paths=$selection.Split(',')
 if($selection.Length -gt $maxSelectorLength -or $paths.Count -gt $maxPaths -or
    ($selection -and @($paths|Where-Object {[string]::IsNullOrWhiteSpace($_)}).Count)){
  throw "Use a type or up to $maxPaths comma-separated paths within $maxSelectorLength characters."
 }
 $failed=$false
 $items=foreach($path in $paths){
  $selector=$path.Trim()
  try{Get-K2FieldInfo $name $selector}
  catch{
   $message=$_.Exception.Message
   # Keep valid siblings on a mixed type or member lookup. Invalid syntax,
   # file paths and missing contracts still reject the whole request.
   if($paths.Count -eq 1 -or $message -cnotmatch '^(Unknown field on |[a-zA-Z0-9_.]+ has no child fields)'){throw}
   $failed=$true
   [ordered]@{cli=$name;at=$selector;error=$message}
  }
 }
 if($failed){
  $lines=$items|ForEach-Object {
   if($_.Contains('error')){"$($_.cli) $($_.at) - $($_.error)"}
   else{Format-K2Contract $_}
  }
  throw ('Check the unresolved manifest selectors.'+[Environment]::NewLine+($lines -join [Environment]::NewLine))
 }
 $items
}
function Format-K2Contract($record){
 if($record.Contains('types')){
  if(!$record.types.Count){return 'Inline fields only. Start at root and follow a dotted path.'}
  return ($record.types -join ', ')
 }
 $title="$($record.cli) $($record.at)"
 if($record.isRequired){$title+=' (required)'}
 if($record.collection){$title+=" $($record.collection)"}
 elseif($record.model){$title+=" ($($record.model))"}
 if($record.value){return ("$title = $($record.value) $($record.context)").TrimEnd()}
 if($record.required){$title+=' * required'}
 if($record.context){$title+=" $($record.context)"}
 $lines=foreach($key in $record.fields.psbase.Keys){
  $mark=if($key -cin $record.required){'*'}else{''}
  "$mark$key $($record.fields[$key])"
 }
 (@($title)+$lines) -join [Environment]::NewLine
}
if($Stdio){
 if($Json -or $At -or $Cli -or $Types){throw 'Use -Stdio alone or with -Only.'}
 . "$PSScriptRoot/manifest-stdio.ps1"
 Start-K2SchemaStdio
 return
}
if(!$Cli){$commands;return}
if($Types){$At='types'}
$info=Get-K2Lookup $Cli ($At -join ',')
if($Json){ConvertTo-Json -InputObject $info -Depth 8 -Compress}
else{($info|ForEach-Object {Format-K2Contract $_}) -join [Environment]::NewLine}
