[CmdletBinding()]
param(
    [Parameter(Mandatory = $true)]
    [ValidateSet('corporate-workflow', 'expense-claim', 'request-management', 'smartbox-request', 'smartbox-approval')]
    [string]$Name,

    [Parameter(Mandatory = $true)]
    [string]$Destination,

    [switch]$Force
)

$ErrorActionPreference = 'Stop'
Set-StrictMode -Version 3.0

function Assert-ExampleReference {
    param(
        [Parameter(Mandatory = $true)][string]$ExampleRoot,
        [Parameter(Mandatory = $true)][string]$RelativePath,
        [Parameter(Mandatory = $true)][string]$DeclaredBy
    )
    if ([string]::IsNullOrWhiteSpace($RelativePath) -or [IO.Path]::IsPathRooted($RelativePath)) {
        throw "Example reference must be a non-empty relative path ($DeclaredBy): $RelativePath"
    }
    $root = [IO.Path]::GetFullPath($ExampleRoot).TrimEnd('\')
    $target = [IO.Path]::GetFullPath((Join-Path $root $RelativePath))
    if (-not $target.StartsWith($root + '\', [StringComparison]::OrdinalIgnoreCase)) {
        throw "Example reference escaped its root ($DeclaredBy): $RelativePath"
    }
    if (-not (Test-Path -LiteralPath $target -PathType Leaf)) {
        throw "Bundled example reference is missing ($DeclaredBy): $RelativePath"
    }
}

function Assert-ExampleIntegrity {
    param([Parameter(Mandatory = $true)][string]$ExampleRoot)
    $solutionPath = Join-Path $ExampleRoot 'solution-manifest.json'
    $solution = if (Test-Path -LiteralPath $solutionPath -PathType Leaf) {
        Get-Content -LiteralPath $solutionPath -Raw | ConvertFrom-Json
    } else {
        $null
    }
    $smartObjectsRelative = if ($null -ne $solution -and $null -ne $solution.components.smartObjects) {
        [string]$solution.components.smartObjects.manifest
    } elseif (Test-Path -LiteralPath (Join-Path $ExampleRoot 'data.json') -PathType Leaf) {
        'data.json'
    } else {
        'manifest.json'
    }
    $smartObjectsPath = Join-Path $ExampleRoot $smartObjectsRelative
    if (-not (Test-Path -LiteralPath $smartObjectsPath -PathType Leaf)) {
        throw "Bundled example has no SmartObjects manifest: $smartObjectsPath"
    }
    $smartObjects = Get-Content -LiteralPath $smartObjectsPath -Raw | ConvertFrom-Json
    $databaseScripts = if ($null -ne $smartObjects.PSObject.Properties['database'] -and
        $null -ne $smartObjects.database -and
        $null -ne $smartObjects.database.PSObject.Properties['scripts']) {
        @($smartObjects.database.scripts)
    } else {
        @()
    }
    foreach ($script in $databaseScripts) {
        if ($null -ne $script) {
            Assert-ExampleReference $ExampleRoot ([string]$script) "$smartObjectsRelative database.scripts"
        }
    }

    if ($null -ne $solution) {
        if ($null -ne $solution.components.PSObject.Properties['smartObjects'] -and
            $null -ne $solution.components.smartObjects) {
            Assert-ExampleReference $ExampleRoot ([string]$solution.components.smartObjects.manifest) 'solution-manifest.json components.smartObjects'
        }
        if ($null -ne $solution.components.PSObject.Properties['forms'] -and
            $null -ne $solution.components.forms) {
            Assert-ExampleReference $ExampleRoot ([string]$solution.components.forms.manifest) 'solution-manifest.json components.forms'
        }
        $exampleWorkflows = if ($null -ne $solution.components.PSObject.Properties['workflows']) {
            @($solution.components.workflows)
        } else {
            @()
        }
        foreach ($workflow in $exampleWorkflows) {
            if ($null -ne $workflow) {
                Assert-ExampleReference $ExampleRoot ([string]$workflow.manifest) 'solution-manifest.json components.workflows'
            }
        }
    }
}

$sourceRoot = [IO.Path]::GetFullPath((Join-Path $PSScriptRoot '..\assets\examples'))
$source = [IO.Path]::GetFullPath((Join-Path $sourceRoot $Name))
if (-not $source.StartsWith($sourceRoot.TrimEnd('\') + '\', [StringComparison]::OrdinalIgnoreCase)) {
    throw "Example source escaped its asset root: $source"
}
if (-not (Test-Path -LiteralPath $source -PathType Container)) {
    throw "Bundled example was not found: $Name"
}
Assert-ExampleIntegrity $source

$destinationPath = [IO.Path]::GetFullPath($Destination)
if (Test-Path -LiteralPath $destinationPath) {
    if (-not (Test-Path -LiteralPath $destinationPath -PathType Container)) {
        throw "Destination exists and is not a directory: $destinationPath"
    }
    $existing = @(Get-ChildItem -LiteralPath $destinationPath -Force)
    if ($existing.Count -gt 0 -and -not $Force) {
        throw "Destination is not empty. Use -Force to overwrite matching files: $destinationPath"
    }
} else {
    New-Item -ItemType Directory -Path $destinationPath | Out-Null
}

$sourcePrefix = $source.TrimEnd('\') + '\'
foreach ($file in Get-ChildItem -LiteralPath $source -Recurse -File -Force) {
    $relative = $file.FullName.Substring($sourcePrefix.Length)
    $target = [IO.Path]::GetFullPath((Join-Path $destinationPath $relative))
    if (-not $target.StartsWith($destinationPath.TrimEnd('\') + '\', [StringComparison]::OrdinalIgnoreCase)) {
        throw "Example file escaped the destination: $relative"
    }
    $parent = Split-Path -Parent $target
    if (-not (Test-Path -LiteralPath $parent)) {
        New-Item -ItemType Directory -Path $parent -Force | Out-Null
    }
    Copy-Item -LiteralPath $file.FullName -Destination $target -Force:$Force
}

Assert-ExampleIntegrity $destinationPath

$owners = @('k2-builder')
if ($Name -like 'smartbox-*') {
    $owners += 'k2-smartbox-smartobjects'
} else {
    $owners += 'k2-sql-smartobjects'
}
if ($Name -eq 'smartbox-approval') { $owners += 'k2-smartforms', 'k2-workflows' }
$solutionManifestPath = Join-Path $destinationPath 'solution-manifest.json'
if (Test-Path -LiteralPath $solutionManifestPath -PathType Leaf) {
    $solutionManifest = Get-Content -LiteralPath $solutionManifestPath -Raw | ConvertFrom-Json
    if ($null -ne $solutionManifest.components.PSObject.Properties['forms'] -and
        $null -ne $solutionManifest.components.forms) {
        $owners += 'k2-smartforms'
    }
    if ($null -ne $solutionManifest.components.PSObject.Properties['workflows'] -and
        @($solutionManifest.components.workflows).Count -gt 0) {
        $owners += 'k2-workflows'
    }
}
$feedbackInitializer = Join-Path $PSScriptRoot 'initialize-skill-feedback.ps1'
$global:LASTEXITCODE = 0
& $feedbackInitializer -ProjectRoot $destinationPath -SkillOwner $owners | Out-Null
if ($LASTEXITCODE -ne 0) {
    throw "Skill-feedback initialization failed with exit code $LASTEXITCODE."
}

Write-Output "Copied $Name example to $destinationPath"
