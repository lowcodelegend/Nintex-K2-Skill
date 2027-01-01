[CmdletBinding(PositionalBinding = $false)]
param([Parameter(ValueFromRemainingArguments = $true)][string[]]$Arguments)
$ErrorActionPreference = 'Stop'
$skillRoot = Split-Path -Parent $PSScriptRoot
$accessCheck=Join-Path (Split-Path $skillRoot -Parent) 'k2-builder/scripts/Invoke-K2DataPreflight.ps1'
$accessPath=if($Arguments.Length -gt 1){$Arguments[1]}
$accessFailure=$null
if($accessPath -and (Test-Path -LiteralPath $accessCheck)){
    try { & $accessCheck -Stage Workflow -Manifest $accessPath -Operation $Arguments[0] }
    catch {
        # The native SmartBox graph check is local. Include its independent errors
        # even if an access declaration is broken. All SDK operations stop here.
        if($Arguments.Count -ne 2 -or $Arguments[0] -cne 'validate' -or
           !(Test-Path -LiteralPath $accessPath -PathType Leaf)){throw}
        $failure=$_
        try{$definition=Get-Content -LiteralPath $accessPath -Raw -Encoding utf8|ConvertFrom-Json -ErrorAction Stop}
        catch{throw $failure}
        if($definition.workflow.kind -isnot [string] -or $definition.workflow.kind -cne 'smartbox-flow'){throw}
        $accessFailure=$failure.Exception.Message
    }
} elseif($accessPath -and (Test-Path -LiteralPath $accessPath -PathType Leaf) -and
    ((Test-Path -LiteralPath (Join-Path (Split-Path (Resolve-Path -LiteralPath $accessPath).Path) 'k2-data-access.json')) -or
     (Select-String -LiteralPath $accessPath -Pattern '"dataAccessManifest"' -Quiet))){
    throw 'Install k2-builder for data access validation.'
}
$exe = Join-Path $skillRoot 'tool\K2WorkflowCli\bin\Release\k2wf.exe'
if (-not (Test-Path -LiteralPath $exe -PathType Leaf)) { throw 'k2wf.exe is missing; reinstall the k2-workflows release.' }
if($null -ne $accessFailure){
    # Windows PowerShell turns redirected stderr into a terminating error under Stop.
    $ErrorActionPreference='Continue'
    try{$output=@(& $exe validate $accessPath 2>&1|ForEach-Object {[string]$_});$failed=$LASTEXITCODE -ne 0}
    finally{$ErrorActionPreference='Stop'}
    $global:LASTEXITCODE=2
    $detail=if($failed){[Environment]::NewLine+($output -join [Environment]::NewLine)}else{''}
    throw "ERROR: Access preflight failed. $accessFailure$detail"
}
& $exe @Arguments
$code = $LASTEXITCODE
$global:LASTEXITCODE = $code
if ($code -ne 0) { Write-Error "k2wf failed with exit code $code." -ErrorAction Continue }
exit $code
