#requires -Version 7.2
# Read only. Run between live SDK identity checks. Never approve a checkout or save a Form.
[CmdletBinding()]
param([Parameter(Mandatory)][string]$Manifest,[Parameter(Mandatory)][string]$Inventory,
 [ValidateSet('attended-dev','integrated')][string]$SessionName='attended-dev')
$ErrorActionPreference='Stop'
$source=(Resolve-Path -LiteralPath $Manifest).Path
$receipt=(Resolve-Path -LiteralPath $Inventory).Path
$spec=Get-Content -LiteralPath $source -Raw -Encoding utf8|ConvertFrom-Json
$base=[uri]$spec.verification.runtimeBaseUrl
if($base.Scheme -ne 'https' -or $base.UserInfo -or $base.Query -or $base.Fragment -or $base.AbsolutePath -cnotmatch '^/Runtime/?$'){
 throw 'Expected the solution Runtime URL.'
}
$origin=$base.GetLeftPart('Authority')
$port='integrated'
if($SessionName -ne 'integrated'){
 $edge=& "$PSScriptRoot/Get-K2DedicatedEdge.ps1" -SessionName $SessionName -Origin $origin
 if(!$edge -or $edge.Port -ne 9346 -or !$edge.ProcessId){throw 'Open the dedicated Designer session first.'}
 $port=[string]$edge.Port
}
$prior=$env:NODE_PATH
try{
 if(!$prior -and (Test-Path "$HOME/.cache/k2-runtime/node_modules/playwright-core/package.json")){
  $env:NODE_PATH="$HOME/.cache/k2-runtime/node_modules"
 }
 $node=(Get-Command node.exe -CommandType Application -ErrorAction Stop|Select-Object -First 1).Source
 $output=& $node "$PSScriptRoot/DesignerChecks.cjs" $origin $port $source $receipt
 if($LASTEXITCODE -or @($output).Count -ne 1){throw 'Designer authoring checks failed. Check the exact Form, its Rules, permissions and session.'}
 $output|ConvertFrom-Json
}finally{$env:NODE_PATH=$prior}
