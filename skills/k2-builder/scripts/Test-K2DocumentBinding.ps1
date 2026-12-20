# Read-only. Run via k2env invoke <solution manifest> <profile-backed data manifest>.
param([Parameter(Mandatory)][string]$Solution,[Parameter(Mandatory)][string]$Manifest)
$ErrorActionPreference='Stop'
if($PSVersionTable.PSEdition -eq 'Core'){
 & powershell.exe -NonInteractive -NoProfile -File $PSCommandPath $Solution $Manifest
 if($LASTEXITCODE){throw 'Document SmartObject inspection failed.'}
 return
}
$d=(Get-Content -LiteralPath $Solution -Raw -Encoding UTF8|ConvertFrom-Json).applicationDesign
if($d.documents -notin 'sharepoint','custom'){throw 'Select an external repository.'}
$binding=$d.documentBinding
if(!$binding.repository -or !$binding.connector -or !$binding.identity -or !$binding.stableId){throw 'Specify repository, connector, identity mode and stable ID.'}
. "$PSScriptRoot/case-connection.ps1"
[void][Reflection.Assembly]::LoadFrom("$bin/SourceCode.SmartObjects.Client.dll")
$client=New-Object SourceCode.SmartObjects.Client.SmartObjectClientServer
try{
 Open-K2Service $client
 $o=$client.GetSmartObject($binding.connector)
 foreach($purpose in 'upload','download','metadata'){
  $method=@($o.AllMethods|Where-Object Name -ceq $binding.$purpose)
  if($method.Count -ne 1){throw "Missing or ambiguous $purpose method."}
  $inputs=@($method[0].InputProperties|ForEach-Object {$_.Name})+@($method[0].Parameters|ForEach-Object {$_.Name})
  $outputs=@($method[0].ReturnProperties|ForEach-Object {$_.Name})
  if($purpose -eq 'metadata' -and $binding.stableId -cnotin $outputs){throw 'Stable ID absent from metadata results.'}
  if($purpose -eq 'upload' -and (!$binding.fileInput -or $binding.fileInput -cnotin $inputs)){throw 'Map fileInput to an upload input.'}
  if($purpose -eq 'download' -and (!$binding.fileOutput -or $binding.fileOutput -cnotin $outputs)){throw 'Map fileOutput to a download result.'}
  [pscustomobject]@{purpose=$purpose;inputs=$inputs;outputs=$outputs;verified='Metadata only'}
 }
}finally{if($client.Connection){$client.Connection.Close()}}
