[CmdletBinding()]
param(
    [Parameter(Mandatory)][string]$Source,
    [Parameter(Mandatory)][string]$Output,
    [switch]$Force
)
$ErrorActionPreference = 'Stop'
$arguments = @('-I','-B','-S','-X','utf8',(Join-Path $PSScriptRoot 'package_control.py'),
    '--source',$ExecutionContext.SessionState.Path.GetUnresolvedProviderPathFromPSPath($Source),
    '--output',$ExecutionContext.SessionState.Path.GetUnresolvedProviderPathFromPSPath($Output))
if ($Force) { $arguments += '--force' }
& python.exe @arguments
$global:LASTEXITCODE = $LASTEXITCODE
if ($LASTEXITCODE -ne 0) { throw "Modern K2 Web Component packaging failed with exit code $LASTEXITCODE." }
