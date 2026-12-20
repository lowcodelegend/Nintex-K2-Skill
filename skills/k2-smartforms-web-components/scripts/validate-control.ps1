[CmdletBinding(DefaultParameterSetName='Source')]
param(
    [Parameter(Mandatory,ParameterSetName='Source')][string]$Source,
    [Parameter(Mandatory,ParameterSetName='Package')][string]$Package,
    [Parameter(ParameterSetName='Package')][string]$MatchSource,
    [string]$Placement,
    [string]$Tag
)
$ErrorActionPreference = 'Stop'
$arguments = @('-I','-B','-S','-X','utf8',(Join-Path $PSScriptRoot 'validate_web_component.py'))
if ($PSCmdlet.ParameterSetName -eq 'Source') {
    $arguments += @('--source',$ExecutionContext.SessionState.Path.GetUnresolvedProviderPathFromPSPath($Source))
} else {
    $arguments += @('--package',$ExecutionContext.SessionState.Path.GetUnresolvedProviderPathFromPSPath($Package))
}
if ($MatchSource) { $arguments += @('--match-source',$ExecutionContext.SessionState.Path.GetUnresolvedProviderPathFromPSPath($MatchSource)) }
if ($Placement) { $arguments += @('--placement',$ExecutionContext.SessionState.Path.GetUnresolvedProviderPathFromPSPath($Placement)) }
if ($Tag) { $arguments += @('--tag',$Tag) }
& (Get-Command python.exe -CommandType Application -ErrorAction Stop | Select-Object -First 1).Source @arguments
$global:LASTEXITCODE = $LASTEXITCODE
if ($LASTEXITCODE -ne 0) { throw "Modern K2 Web Component validation failed with exit code $LASTEXITCODE." }
