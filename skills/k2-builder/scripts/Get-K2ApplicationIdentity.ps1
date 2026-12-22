# SDK inventory of generated artifacts. No credentials, payloads or connection metadata.
param([Parameter(Mandatory)][string]$Manifest,[Parameter(Mandatory)][string]$Destination,[string]$Archive)
$ErrorActionPreference='Stop'
if($PSVersionTable.PSEdition -eq 'Core'){
 & powershell.exe -NoProfile -NonInteractive -File $PSCommandPath @PSBoundParameters
 if($LASTEXITCODE){throw 'SDK identity inspection failed.'}
 return
}
. "$PSScriptRoot/case-connection.ps1"
foreach($lib in 'SmartObjects.Management','Forms.Management'){
 [void][Reflection.Assembly]::LoadFrom("$bin\SourceCode.$lib.dll")
}
$dir=Split-Path $path
$code=$m.application.solutionCode
$root=$m.application.rootCategoryPath
if($code -cnotmatch '^[A-Z]{3,4}$' -or !$root.Contains('\') -or !$root.Split('\')[-1].StartsWith("$code.")){throw 'Invalid namespace.'}
$data=Get-Content -LiteralPath "$dir/data.json" -Raw -Encoding UTF8|ConvertFrom-Json
$objects=@($data.smartObjects.systemName)+@($data.k2.smartObjects.nativeRoleMethods.smartObject)
if(Test-Path -LiteralPath "$dir/report.json"){$objects+=@((Get-Content -LiteralPath "$dir/report.json" -Raw -Encoding UTF8|ConvertFrom-Json).reportingObject)}
if(Test-Path -LiteralPath "$dir/queries.json"){
 $batch=Get-Content -LiteralPath "$dir/queries.json" -Raw -Encoding UTF8|ConvertFrom-Json
 if($batch.code -cne $code){throw 'Wrong native Query batch.'}
 $objects+=@($batch.queries.name)
}
$so=New-Object SourceCode.SmartObjects.Management.SmartObjectManagementServer
$s=New-Object SourceCode.Forms.Management.FormsManager
$inventory=[ordered]@{code=$code;root=$root;artifacts=@()}
try{
 Open-K2Service $s
 if($Archive){
  if(Test-Path -LiteralPath $Archive){throw 'Use a fresh private backup folder.'}
  [void][IO.Directory]::CreateDirectory($Archive)
 }
 foreach($kind in 'Form','View'){
  $plural=$kind+'s'
  foreach($record in $m.application.$plural){
   $name=$record.name
   if(!$name.StartsWith("$code.") -or $record.reuseExisting){throw "Outside owned artifacts: $name"}
   $info=if($kind -eq 'View'){$s.GetView($name)}else{$s.GetForm($name)}
   if($info.Name -cne $name -or $info.IsCheckedOut -or !($info.CategoryPath+'\').StartsWith($root+'\')){throw "Inspect checkout and location for $name."}
   if($Archive){
    $xml=if($kind -eq 'View'){$s.GetViewDefinition($info.Guid)}else{$s.GetFormDefinition($info.Guid)}
    $xml|Out-File -LiteralPath "$Archive/$kind-$($info.Guid).xml" -Encoding utf8 -NoClobber
   }
   $consumers=@()
   if($kind -eq 'View'){$consumers=@($s.GetFormsForView($info.Guid).Forms|ForEach-Object {[string]$_.Guid}|Sort-Object -Unique)}
   $inventory.artifacts+=[ordered]@{kind=$kind;name=$name;id=[string]$info.Guid;version=$info.Version;consumers=$consumers}
  }
 }
 Open-K2Service $so
 foreach($name in $objects|Where-Object {$_}|Sort-Object -Unique){
  if(!$name.StartsWith($code+'_')){throw 'External data binding.'}
  [xml]$xml=$so.GetSmartObjectDefinition($name)
  $id=$xml.DocumentElement.GetAttribute('guid')
  if(!$id -or $xml.DocumentElement.GetAttribute('name') -cne $name){throw "Missing live definition for $name"}
  $inventory.artifacts+=[ordered]@{kind='SmartObject';name=$name;id=$id}
 }
 $inventory|ConvertTo-Json -Depth 20|Out-File -LiteralPath $Destination -Encoding UTF8 -NoClobber
}finally{foreach($service in @($so,$s)){if($service.Connection){$service.Connection.Close()}}}
