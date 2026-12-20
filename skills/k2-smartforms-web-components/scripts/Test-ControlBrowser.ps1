[CmdletBinding(DefaultParameterSetName='Offline')]
param(
    [Parameter(Mandatory,ParameterSetName='Offline')][string[]]$Source,
    [Parameter(Mandatory,ParameterSetName='Baseline')][Parameter(Mandatory,ParameterSetName='Designer')][string]$DesignerUrl,
    [Parameter(Mandatory,ParameterSetName='Baseline')][string]$AbsentTag,
    [Parameter(Mandatory,ParameterSetName='Designer')][string[]]$Tag,
    [Parameter(ParameterSetName='Baseline')][Parameter(ParameterSetName='Designer')][ValidateSet('attended-dev','attended-peer','integrated')][string]$SessionName='attended-dev',
    [Parameter(Mandatory,ParameterSetName='Examples')][switch]$SelfTest
)
$ErrorActionPreference='Stop'
$priorPath=$env:NODE_PATH
$priorSession=$env:K2_TEST_SESSION
$priorEdge=$env:K2_DESIGNER_PROFILE_PID
try {
    if (!$env:NODE_PATH -and (Test-Path -LiteralPath "$HOME/.cache/k2-runtime/node_modules/playwright-core/package.json")) {
        $env:NODE_PATH="$HOME/.cache/k2-runtime/node_modules"
    }
    $node=(Get-Command node.exe -CommandType Application -ErrorAction Stop | Select-Object -First 1).Source
    & $node -e "require.resolve('playwright-core')" 2>$null
    if($LASTEXITCODE){throw 'Make playwright-core available through NODE_PATH or the K2 Runtime browser environment.'}
    if($PSCmdlet.ParameterSetName -in 'Designer','Baseline'){
        if($PSCmdlet.ParameterSetName -eq 'Baseline'){$Tag=@('--absent',$AbsentTag)}
        $env:K2_TEST_SESSION=$SessionName
        $env:K2_DESIGNER_PROFILE_PID=$null
        $verify=Join-Path $PSScriptRoot '../../k2-smartforms/scripts/Get-K2DedicatedEdge.ps1'
        if($SessionName -ne 'integrated' -and $PSVersionTable.PSVersion -ge [version]'7.2' -and (Test-Path -LiteralPath $verify)){
            $session=Get-Content -LiteralPath "$env:LOCALAPPDATA/K2Skills/Sessions/$SessionName.json" -Raw|ConvertFrom-Json
            $edge=& $verify -SessionName $SessionName -Origin $session.runtimeOrigin
            if(!$edge -or $edge.Port -ne $session.port -or !$edge.ProcessId){throw 'Open the dedicated browser first.'}
            $env:K2_DESIGNER_PROFILE_PID=[string]$edge.ProcessId
        }
        & $node "$PSScriptRoot/test-designer.cjs" $DesignerUrl @Tag
        if($LASTEXITCODE){throw 'Designer verification failed or could not be established.'}
    } else {
        $paths=@()
        foreach ($folder in $Source) {
            $paths+=$ExecutionContext.SessionState.Path.GetUnresolvedProviderPathFromPSPath($folder)
            & "$PSScriptRoot/validate-control.ps1" -Source $folder
        }
        & $node "$PSScriptRoot/test-control-isolation.cjs" @paths
        if($LASTEXITCODE){throw 'Control isolation test failed.'}
        if($SelfTest){
            & $node "$PSScriptRoot/test-gantt.cjs"
            if($LASTEXITCODE){throw 'Gantt contract failed.'}
        }
    }
} finally {
    $env:NODE_PATH=$priorPath
    $env:K2_TEST_SESSION=$priorSession
    $env:K2_DESIGNER_PROFILE_PID=$priorEdge
}
