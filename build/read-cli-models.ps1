# Read public inputs from the actual .NET Framework binaries without starting K2.
param([Parameter(Mandatory)][string]$Skill, [ValidateSet('Release','Debug')][string]$Configuration='Release')
$ErrorActionPreference='Stop'
[Console]::OutputEncoding=[Text.UTF8Encoding]::new($false)
$repo=Split-Path $PSScriptRoot
$entry=@((Get-Content -LiteralPath "$repo/release/skills.json" -Raw|ConvertFrom-Json).skills|Where-Object name -ceq $Skill)
if($entry.Count -ne 1){throw 'Use a known skill.'}
$file=Get-Item -LiteralPath (Join-Path $repo ($entry[0].versionCommand.path.Replace('/Release/',"/$Configuration/")))
$roots=@{k2forms='SmartFormsManifest';k2wf='WorkflowManifest';k2sql='DeploymentManifest'
 k2smartbox='DeploymentManifest';k2style='StyleProfileManifest';k2controls='ComponentManifest'}
if(!$roots.ContainsKey($file.BaseName)){throw 'No .NET manifest.'}
if($file.BaseName -eq 'k2wf'){
 $install=$env:K2_INSTALL_DIR
 if(!$install){$install=(Get-ItemProperty 'HKLM:\SOFTWARE\SourceCode\blackpearl\blackpearl Core').InstallDir}
 [void][Reflection.Assembly]::LoadFrom("$install/K2 smartforms Designer/K2 workflow Designer/bin/Newtonsoft.Json.dll")
}
$assembly=[Reflection.Assembly]::LoadFrom($file.FullName)
$root=$assembly.GetType($file.Directory.Parent.Parent.Name+'.'+$roots[$file.BaseName],$true)
$models=[ordered]@{}
$todo=New-Object 'Collections.Generic.Queue[type]'
function Get-Shape([Type]$T){
 if($T -in [string],[Guid],[DateTime],[TimeSpan],[Uri]){return @{type='string'}}
 if($T -eq [bool]){return @{type='boolean'}}
 if($T -in [int],[long],[byte],[uint32],[int16],[uint64]){return @{type='integer'}}
 if($T -in [decimal],[double],[single]){return @{type='number'}}
 if($T -eq [object]){return @{}}
 if($T.IsEnum){return @{type='string';enum=[Enum]::GetNames($T)}}
 if($T.IsArray){return @{type='array';items=(Get-Shape $T.GetElementType())}}
 if($T.IsGenericType){
  $a=$T.GetGenericArguments()
  switch($T.GetGenericTypeDefinition().Name.Split([char]96)[0]){
   'Nullable' {return @{anyOf=@((Get-Shape $a[0]),@{type='null'})}}
   'Dictionary' {
    if($a[0] -ne [string]){throw "Unsupported dictionary key $($a[0])."}
    return @{type='object';additionalProperties=(Get-Shape $a[1])}
   }
   'List' {return @{type='array';items=(Get-Shape $a[0])}}
  }
 }
 if($T.Assembly -ne $assembly){throw "Unrecognized type $($T.FullName). Add a deliberate schema conversion."}
 $todo.Enqueue($T)
 return @{'$ref'='#/$defs/'+$T.Name}
}
$todo.Enqueue($root)
while($todo.Count){
 $t=$todo.Dequeue()
 if($models.Contains($t.Name)){continue}
 $properties=[ordered]@{}
 $required=@()
 foreach($p in $t.GetProperties([Reflection.BindingFlags]'Instance, Public')){
  if(!$p.GetSetMethod() -or $p.GetIndexParameters().Count){continue}
  $attrs=@($p.GetCustomAttributes($false))
  if(@($attrs|Where-Object {$_.GetType().Name -in 'ScriptIgnoreAttribute','JsonIgnoreAttribute'}).Count){continue}
  $alias=$attrs|Where-Object {$_.GetType().Name -eq 'JsonPropertyAttribute'}
  $h=$attrs|Where-Object {$_.GetType().Name -eq 'ManifestFieldAttribute'}
  $key=if($alias.PropertyName){$alias.PropertyName}else{$p.Name.Substring(0,1).ToLowerInvariant()+$p.Name.Substring(1)}
  if($properties.Contains($key)){throw "Duplicate property $key on $t"}
  $shape=Get-Shape $p.PropertyType
  if($h){
   if($h.Required){$required+=$key}
   if($h.Help){$shape.description=$h.Help}
   if($h.PatternBody){
    if($shape.type -ne 'string'){throw "PatternBody needs a string input: $key on $t"}
    $shape.pattern='^(?:'+$h.PatternBody+')$'
   }
   if($h.ValuePatternBody){
    if($shape.type -ne 'object' -or $shape.additionalProperties.type -ne 'string'){
     throw "ValuePatternBody needs string map values: $key on $t"
    }
    $shape.additionalProperties.pattern='^(?:'+$h.ValuePatternBody+')$'
   }
   if($h.Options){
    $values=@($h.Options.Split('|'))
    if($shape.type -eq 'array'){$shape.items.enum=$values}else{$shape.enum=$values}
   }
   if($h.Min -ne [int]::MinValue){
    $bound=switch($shape.type){'array'{'minItems'}'string'{'minLength'}'object'{'minProperties'}default{'minimum'}}
    $shape[$bound]=$h.Min
   }
   if($h.Max -ne [int]::MaxValue){
    $bound=switch($shape.type){'array'{'maxItems'}'string'{'maxLength'}'object'{'maxProperties'}default{'maximum'}}
    $shape[$bound]=$h.Max
   }
   if($h.AllowNull){$shape=@{anyOf=@($shape,@{type='null'})}}
  }
  $properties[$key]=$shape
 }
 if(!$properties.Count){throw "No public inputs for $t."}
 $m=[ordered]@{type='object';properties=$properties}
 if($required.Count){$m.required=$required}
 $models[$t.Name]=$m
}
[ordered]@{root=$root.Name;models=$models}|ConvertTo-Json -Depth 60 -Compress
