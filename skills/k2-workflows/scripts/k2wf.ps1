[CmdletBinding(PositionalBinding = $false)]
param([Parameter(ValueFromRemainingArguments = $true)][string[]]$Arguments)
$ErrorActionPreference = 'Stop'
$skillRoot = Split-Path -Parent $PSScriptRoot
$accessCheck=Join-Path (Split-Path $skillRoot -Parent) 'k2-builder/scripts/Invoke-K2DataPreflight.ps1'
$accessPath=if($Arguments.Length -gt 1){$Arguments[1]}
if($accessPath -and (Test-Path -LiteralPath $accessCheck)){
    & $accessCheck -Stage Workflow -Manifest $accessPath -Operation $Arguments[0]
} elseif($accessPath -and (Test-Path -LiteralPath $accessPath -PathType Leaf) -and
    ((Test-Path -LiteralPath (Join-Path (Split-Path (Resolve-Path -LiteralPath $accessPath).Path) 'k2-data-access.json')) -or
     (Select-String -LiteralPath $accessPath -Pattern '"dataAccessManifest"' -Quiet))){
    throw 'Install k2-builder for data access validation.'
}
$exe = Join-Path $skillRoot 'tool\K2WorkflowCli\bin\Release\k2wf.exe'
if (-not (Test-Path -LiteralPath $exe -PathType Leaf)) { throw 'k2wf.exe is missing; reinstall the k2-workflows release.' }
& $exe @Arguments
$code = $LASTEXITCODE
$global:LASTEXITCODE = $code
if ($code -ne 0) { Write-Error "k2wf failed with exit code $code." -ErrorAction Continue }
