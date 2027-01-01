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
$accessFailure=$null
if($accessPath -and (Test-Path -LiteralPath $accessCheck)){
    try { & $accessCheck -Stage Forms -Manifest $accessPath -Operation $Arguments[0] }
    catch {
        # Only the literal offline validate command can also return independent shape errors.
        # All SDK operations still stop immediately, including plan, verify and deploy.
        if($Arguments.Count -ne 3 -or $Arguments[0] -cne 'validate' -or $Arguments[1] -cne '--manifest'){throw}
        $accessFailure=$_.Exception.Message
    }
} elseif($accessPath -and (Test-Path -LiteralPath $accessPath -PathType Leaf) -and
    ((Test-Path -LiteralPath (Join-Path (Split-Path (Resolve-Path -LiteralPath $accessPath).Path) 'k2-data-access.json')) -or
     (Select-String -LiteralPath $accessPath -Pattern '"dataAccessManifest"' -Quiet))){
    throw 'Install k2-builder for data access validation.'
}
$exe = Join-Path $skillRoot 'tool\K2SmartFormsCli\bin\Release\k2forms.exe'
if (-not (Test-Path -LiteralPath $exe -PathType Leaf)) { throw 'k2forms.exe is missing; reinstall the k2-smartforms release.' }
# Windows PowerShell turns redirected stderr into a terminating error under Stop.
# Relax that for the capture only, so the recovery message below is always read.
$ErrorActionPreference = 'Continue'
try { $firstOutput = @(& $exe @Arguments 2>&1 | ForEach-Object { [string]$_ }); $code = $LASTEXITCODE }
finally { $ErrorActionPreference = 'Stop' }
if($null -ne $accessFailure){
    $global:LASTEXITCODE=2
    $detail=if($code -ne 0){[Environment]::NewLine+($firstOutput -join [Environment]::NewLine)}else{''}
    throw "ERROR: Access preflight failed. $accessFailure$detail"
}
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
exit $code
