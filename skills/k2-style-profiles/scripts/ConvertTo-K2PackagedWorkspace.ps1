#requires -Version 7.2
# Build in a new local folder. Never register a control, modify K2 or configure IIS here.
[CmdletBinding()]
param([Parameter(Mandatory)][string]$Profile,[Parameter(Mandatory)][string]$Output)
$ErrorActionPreference='Stop'
$style=Get-Content -LiteralPath $Profile -Raw -Encoding utf8|ConvertFrom-Json
$from=Split-Path (Resolve-Path -LiteralPath $Profile).Path
$dest=$ExecutionContext.SessionState.Path.GetUnresolvedProviderPathFromPSPath($Output)
if(Test-Path -LiteralPath $dest){throw 'Use a new output folder.'}
if($style.styleProfile.systemName -cnotmatch '^([A-Z]{3,4})\.Workspace$'){throw 'Expected a generated workspace profile.'}
$code=$Matches[1]
if($style.styleProfile.displayName -cne "$code.Workspace" -or $style.packaged -or $style.styleProfile.replaceExisting -or
 !$style.hosting.enabled -or $style.hosting.additionalFiles.Count -or $style.styleProfile.files.Count -ne 3 -or
 ($style.styleProfile.files.source -join ',') -cne 'colours.min.css,workspace.css,workspace.js'){throw 'Review the original workspace and asset order.'}
foreach($file in $style.styleProfile.files){
 $leaf=$file.source
 $source=Get-Item -LiteralPath "$from/$leaf" -Force
 $hash=(Get-FileHash -LiteralPath $source.FullName).Hash.ToLowerInvariant().Substring(0,14)
 if($source.LinkType -or $file.url -or $file.type -cne $source.Extension.TrimStart('.') -or
    $file.target -cne ($source.BaseName+'.'+$hash+$source.Extension)){throw 'Original project sources have changed.'}
}
[void][IO.Directory]::CreateDirectory($dest)
foreach($leaf in 'colours.min.css','workspace.css','workspace.js','palette.json','coverage.json'){
 Copy-Item -LiteralPath "$from/$leaf" -Destination $dest
}
& "$PSScriptRoot/New-K2ProfileCarrier.ps1" -Directory $dest -Style $style -Code $code
