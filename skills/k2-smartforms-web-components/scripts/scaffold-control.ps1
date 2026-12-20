[CmdletBinding()]
param(
    [Parameter(Mandatory = $true)][ValidatePattern('^[a-z][a-z0-9]*(?:-[a-z0-9]+)+$')][string]$TagName,
    [Parameter(Mandatory = $true)][string]$DisplayName,
    [Parameter(Mandatory = $true)][string]$OutputDirectory
)
$ErrorActionPreference = 'Stop'
if ($TagName -cnotmatch '^[a-z][a-z0-9]*(?:-[a-z0-9]+)+$' -or $DisplayName -cnotmatch '^[a-zA-Z0-9][a-zA-Z0-9 -]*[a-zA-Z0-9]$') { throw 'Use a lowercase kebab-case tag and matching alphanumeric title.' }
if (($DisplayName.Trim().ToLowerInvariant() -replace ' +','-') -cne $TagName) { throw 'Match the display name to the tag, e.g. Service Case Gantt and service-case-gantt.' }
$target = if ([IO.Path]::IsPathRooted($OutputDirectory)) {
    [IO.Path]::GetFullPath($OutputDirectory)
} else {
    [IO.Path]::GetFullPath((Join-Path (Get-Location).Path $OutputDirectory))
}
if (Test-Path -LiteralPath $target) { throw "OutputDirectory already exists: $target" }
$template = Join-Path (Split-Path -Parent $PSScriptRoot) 'assets\starter-control'
[void][IO.Directory]::CreateDirectory($target)
foreach ($file in Get-ChildItem -LiteralPath $template -File) {
    $name = $file.Name.Replace('{{TAG_NAME}}', $TagName)
    $text = [IO.File]::ReadAllText($file.FullName)
    $text = $text.Replace('{{TAG_NAME}}', $TagName).Replace('{{DISPLAY_NAME}}', $DisplayName)
    [IO.File]::WriteAllText((Join-Path $target $name), $text, [Text.UTF8Encoding]::new($false))
}
& (Join-Path $PSScriptRoot 'validate-control.ps1') -Source $target
Write-Output "Scaffolded modern K2 Web Component: $target"
