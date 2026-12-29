[CmdletBinding()]
param(
    # The k2-style-profiles skill folder. Needed when this example was copied elsewhere.
    [string]$Skill
)

$ErrorActionPreference = 'Stop'
$root = $PSScriptRoot
if (-not $Skill) { $Skill = Join-Path $root '../../..' }
$output = Join-Path $root 'dist'
$esbuild = 'esbuild@0.25.6'

# The example has no look of its own. Stop until the application has one.
$design = [IO.File]::ReadAllText((Join-Path $root 'design.css')).Replace("`r", '')
$empty = @([regex]::Matches($design, '(?:/\*[ ]*(?<part>[^*\n]+?)[ ]*\*/\s*)?(?<selector>[^{}/*]+)\{\s*\}') | ForEach-Object {
    if ($_.Groups['part'].Success) { ($_.Groups['part'].Value -split ':')[0] } else { $_.Groups['selector'].Value.Trim() }
})
if ($empty.Count) { throw "design.css still has empty rules: $($empty -join '; '). Decide how this application looks, then fill or remove them." }
if ((Get-Content -LiteralPath (Join-Path $root 'palette.json') -Raw | ConvertFrom-Json).accent -eq '#5f6368') { throw 'palette.json still has the grey placeholder colours. Choose colours for this application.' }
New-Item -ItemType Directory -Path $output -Force | Out-Null

# Colours for every native K2 part come from palette.json and this server's own K2 version.
$scheme = Join-Path $Skill 'scripts/new-k2-color-scheme.ps1'
if (-not (Test-Path -LiteralPath $scheme)) { throw 'Pass -Skill with the path of the k2-style-profiles skill folder.' }
$adapter = Join-Path $output 'k2-colours.min.css'
& $scheme -Palette (Join-Path $root 'palette.json') -Output $adapter | Out-Null
$compact = ([IO.File]::ReadAllLines($adapter) | ForEach-Object { $_.Trim() }) -join ''
[IO.File]::WriteAllText($adapter, $compact, [Text.UTF8Encoding]::new($false))
if (-not (& (Join-Path $Skill 'scripts/test-k2-color-scheme.ps1') -Css $adapter | ConvertFrom-Json).passed) { throw 'The colour sheet does not cover every K2 colour.' }

& npx.cmd --yes $esbuild (Join-Path $root 'tabs-sidebar-critical.css') --minify --target=chrome120 "--outfile=$(Join-Path $output 'tabs-sidebar-critical.min.css')"
if ($LASTEXITCODE -ne 0) { throw 'Critical CSS minification failed.' }
$joined = Join-Path $output 'application.css'
[IO.File]::WriteAllText($joined, ([IO.File]::ReadAllText((Join-Path $root 'tabs-sidebar-application.css')) + "`n" + $design), [Text.UTF8Encoding]::new($false))
& npx.cmd --yes $esbuild $joined --minify --target=chrome120 "--outfile=$(Join-Path $output 'tabs-sidebar-application.min.css')"
Remove-Item -LiteralPath $joined
if ($LASTEXITCODE -ne 0) { throw 'Application CSS minification failed.' }
& npx.cmd --yes $esbuild (Join-Path $root 'tabs-sidebar-config.js') --minify --target=chrome120 "--outfile=$(Join-Path $output 'tabs-sidebar-config.min.js')"
if ($LASTEXITCODE -ne 0) { throw 'Native-tabs configuration minification failed.' }
& npx.cmd --yes $esbuild (Join-Path $root 'tabs-sidebar.js') --minify --target=chrome120 "--outfile=$(Join-Path $output 'tabs-sidebar.min.js')"
if ($LASTEXITCODE -ne 0) { throw 'Native-tabs JavaScript minification failed.' }

Get-ChildItem -LiteralPath $output -File | ForEach-Object {
    [pscustomobject]@{
        file = $_.Name
        bytes = $_.Length
        sha256 = [BitConverter]::ToString([Security.Cryptography.SHA256]::Create().ComputeHash([IO.File]::ReadAllBytes($_.FullName))).Replace('-', '')
    }
}
