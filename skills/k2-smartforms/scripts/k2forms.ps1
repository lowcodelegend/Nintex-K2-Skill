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
    & $accessCheck -Stage Forms -Manifest $accessPath -Operation $Arguments[0]
} elseif($accessPath -and (Test-Path -LiteralPath $accessPath -PathType Leaf) -and
    ((Test-Path -LiteralPath (Join-Path (Split-Path (Resolve-Path -LiteralPath $accessPath).Path) 'k2-data-access.json')) -or
     (Select-String -LiteralPath $accessPath -Pattern '"dataAccessManifest"' -Quiet))){
    throw 'Install k2-builder for data access validation.'
}
$exe = Join-Path $skillRoot 'tool\K2SmartFormsCli\bin\Release\k2forms.exe'
if (-not (Test-Path -LiteralPath $exe -PathType Leaf)) { throw 'k2forms.exe is missing; reinstall the k2-smartforms release.' }
$firstOutput = @(& $exe @Arguments 2>&1)
$code = $LASTEXITCODE
$isDeploy = $Arguments.Count -gt 0 -and [string]::Equals($Arguments[0], 'deploy', [StringComparison]::OrdinalIgnoreCase)
$hasResume = @($Arguments | Where-Object { [string]::Equals($_, '--resume', [StringComparison]::OrdinalIgnoreCase) }).Count -gt 0
$knownReplacementRecovery = @($firstOutput | Where-Object {
    [string]$_ -match '^ERROR:\s+REPLACEMENT RECOVERY REQUIRED:'
}).Count -eq 1
if ($code -ne 0 -and $isDeploy -and -not $hasResume -and $knownReplacementRecovery) {
    $firstOutput | Where-Object { [string]$_ -notmatch '^ERROR:' } | Write-Output
    Write-Warning 'Replacement deletion completed; the same deploy command is creating missing artifacts in one bounded fresh-process recovery pass.'
    $recoveryArguments = @($Arguments | Where-Object { $_ -ine '--forms-only' })
    & $exe @recoveryArguments '--resume'
    $code = $LASTEXITCODE
} else {
    $firstOutput | Write-Output
}
$global:LASTEXITCODE = $code
if ($code -ne 0) { Write-Error "k2forms failed with exit code $code." -ErrorAction Continue }
