[CmdletBinding(PositionalBinding = $false)]
param([Parameter(ValueFromRemainingArguments = $true)][string[]]$Arguments)
$ErrorActionPreference = 'Stop'
$skillRoot = Split-Path -Parent $PSScriptRoot
$accessCheck=Join-Path (Split-Path $skillRoot -Parent) 'k2-builder/scripts/Invoke-K2DataPreflight.ps1'
$accessPath=$null
for($i=1;$i -lt $Arguments.Length;$i++){
    if($Arguments[$i] -ieq '--manifest'){
        if($accessPath -or $i+1 -ge $Arguments.Length){throw 'Specify one manifest path.'}
        $accessPath=$Arguments[$i+1]
    }
}
if($accessPath -and (Test-Path -LiteralPath $accessCheck)){
    & $accessCheck -Stage SQL -Manifest $accessPath -Operation $Arguments[0]
} elseif($accessPath -and (Test-Path -LiteralPath $accessPath -PathType Leaf) -and
    ((Test-Path -LiteralPath (Join-Path (Split-Path (Resolve-Path -LiteralPath $accessPath).Path) 'k2-data-access.json')) -or
     (Select-String -LiteralPath $accessPath -Pattern '"dataAccessManifest"' -Quiet))){
    throw 'Install k2-builder for data access validation.'
}
$exe = Join-Path $skillRoot 'tool\K2SqlCli\bin\Release\k2sql.exe'
if (-not (Test-Path -LiteralPath $exe -PathType Leaf)) { throw 'k2sql.exe is missing; reinstall the k2-sql-smartobjects release.' }
& $exe @Arguments
$code = $LASTEXITCODE
$global:LASTEXITCODE = $code
if ($code -ne 0) { Write-Error "k2sql failed with exit code $code." -ErrorAction Continue }
exit $code
