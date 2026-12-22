# Offline validation only. The harness has checked all file references and project boundaries.
# The caller supplies just manifests and a snapshot of the trusted tools.
[CmdletBinding()]
param([Parameter(Mandatory)][string]$Skills,[Parameter(Mandatory)][string]$Folder,
      [Parameter(Mandatory)][ValidateSet('data','workflow','forms','delivery')][string]$Stage,
      [switch]$SchemaOnly)
$ErrorActionPreference='Stop'
$ProgressPreference='SilentlyContinue'
$PSStyle.OutputRendering='PlainText'
$base=Join-Path (Resolve-Path -LiteralPath $Skills).Path 'k2-builder/scripts'
$folder=(Resolve-Path -LiteralPath $Folder).Path
$problems=[Collections.Generic.List[object]]::new()
function Invoke-Check([string]$name,[scriptblock]$test){
 $global:LASTEXITCODE=0
 $lines=[Collections.Generic.List[string]]::new()
 try {
  & $test 2>&1|ForEach-Object {$lines.Add([string]$_)}
  if($LASTEXITCODE -ne 0){throw "CLI exit $LASTEXITCODE"}
 } catch {
  $lines.Add($_.Exception.Message)
  $messages=@($lines -split '\r?\n'|Where-Object {$_ -match '^(error|invalid|failed|warning|\s*[-!])' }|Select-Object -First 12)
  if(!$messages.Count){$messages=@(($lines|Select-Object -Last 8) -join ' ')}
  foreach($msg in $messages){
   $problems.Add([ordered]@{tool=$name;error=$msg.Replace($folder,'out').Replace($Skills,'skills').Replace($HOME,'HOME')})
  }
 }
}
$schemas=[ordered]@{'data.json'='k2smartbox';'k2-data-access.json'='data-access';'queries.json'='queries'
 'workflow.json'='k2wf';'forms.json'='k2forms';'solution.json'='k2build'}
foreach($entry in $schemas.GetEnumerator()){
 $manifest=Join-Path $folder $entry.Key
 if(!(Test-Path -LiteralPath $manifest -PathType Leaf)){continue}
 $result=& "$base/Test-K2ManifestSchema.ps1" -Cli $entry.Value -Manifest $manifest
 foreach($issue in ($result.issues|Select-Object -First 14)){
  $location=if($issue.at){" See $($entry.Value) $($issue.at)."}else{''}
  $problems.Add([ordered]@{tool=$entry.Key+$issue.pointer;error=$issue.message+$location;hint=$true})
 }
}
if(!$SchemaOnly){
 Invoke-Check 'k2smartbox validate' { & "$Skills/k2-smartbox-smartobjects/scripts/k2smartbox.ps1" validate --manifest "$folder/data.json" }
 Invoke-Check 'native Query check' { $null=& "$base/Resolve-K2ProjectQueries.ps1" -Manifest "$folder/data.json" }
if(Test-Path -LiteralPath "$folder/workflow.json"){
 Invoke-Check 'k2wf validate' { & "$Skills/k2-workflows/scripts/k2wf.ps1" validate "$folder/workflow.json" }
}
if(Test-Path -LiteralPath "$folder/forms.json"){
 Invoke-Check 'k2forms validate' { & "$Skills/k2-smartforms/scripts/k2forms.ps1" validate --manifest "$folder/forms.json" }
}
if(Test-Path -LiteralPath "$folder/solution.json"){
 Invoke-Check 'k2build validate' { & "$base/k2build.ps1" validate -Manifest "$folder/solution.json" }
}
}
ConvertTo-Json -InputObject @($problems) -Depth 6 -Compress
