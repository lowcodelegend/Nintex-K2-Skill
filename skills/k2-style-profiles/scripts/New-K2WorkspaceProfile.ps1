#requires -Version 7.2
# Generate reviewable, content-addressed Style Profile assets. No deployment or network download.
[CmdletBinding()]
param([Parameter(Mandatory)][string]$Forms,[Parameter(Mandatory)][string]$Output,
 [string]$Palette,[string]$SiteName='K2',[string]$AssetRoot='C:\inetpub')
$ErrorActionPreference='Stop'
$formsSpec=Get-Content -LiteralPath $Forms -Raw -Encoding utf8|ConvertFrom-Json
$code=$formsSpec.application.solutionCode
$root=$formsSpec.application.rootCategoryPath
$runtime=[uri]$formsSpec.verification.runtimeBaseUrl
if($code -cnotmatch '^[A-Z]{3,4}$' -or $root -cnotmatch "^K2 Skills\\$code\.[A-Za-z][A-Za-z0-9 -]{1,44}$" -or
 $runtime.Scheme -cne 'https' -or $runtime.AbsolutePath -cnotmatch '^/Runtime/?$' -or $runtime.UserInfo -or $runtime.Query -or $runtime.Fragment -or
 !$formsSpec.application.forms.Count -or $SiteName -cnotmatch '^[A-Za-z0-9][A-Za-z0-9. -]{0,50}$'){throw 'Check the application namespace, IIS site and HTTPS Runtime.'}
$dest=$ExecutionContext.SessionState.Path.GetUnresolvedProviderPathFromPSPath($Output)
if(Test-Path -LiteralPath $dest){throw 'Use a new project profile folder.'}
if(![IO.Path]::IsPathFullyQualified($AssetRoot) -or !(Test-Path -LiteralPath $AssetRoot -PathType Container)){throw 'Choose an existing IIS assets parent directory.'}
$folder=$code+'Workspace'
$mapping="/$folder"
$physical=Join-Path (Resolve-Path -LiteralPath $AssetRoot).Path $folder
$url=$runtime.GetLeftPart('Authority')+$mapping
$templates=(Resolve-Path "$PSScriptRoot/../assets/workspace").Path
if(!$Palette){$Palette="$templates/palette.json"}
[void][IO.Directory]::CreateDirectory($dest)
Copy-Item -LiteralPath $Palette -Destination "$dest/palette.json"
$adapter="$dest/colours.css"
$build=& "$PSScriptRoot/new-k2-color-scheme.ps1" -Output $adapter -Palette "$dest/palette.json"|ConvertFrom-Json
$audit=& "$PSScriptRoot/test-k2-color-scheme.ps1" -Css $adapter|ConvertFrom-Json
if(!$audit.passed){throw 'Original CSS failed coverage.'}
$min="$dest/colours.min.css"
# Only compact the deterministic generated adapter. Never rewrite arbitrary user sheets.
$lines=[IO.File]::ReadAllLines($adapter)
$compact=($lines|ForEach-Object {$_.Trim()}) -join ''
[IO.File]::WriteAllText($min,$compact,[Text.UTF8Encoding]::new($false))
$verified=& "$PSScriptRoot/test-k2-color-scheme.ps1" -Css $min|ConvertFrom-Json
if(!$verified.passed -or $audit.expectedColourVariables -ne $verified.coveredColourVariables -or
   $audit.expectedContextualDeclarations -ne $verified.coveredContextualDeclarations){throw 'Minified CSS changed the native color contract.'}
$manifestName="$code.Workspace"
$files=@()
foreach($file in 'colours.min.css','workspace.css','workspace.js'){
 if($file -ne 'colours.min.css'){
   $template=[IO.File]::ReadAllText("$templates/$file")
   [IO.File]::WriteAllText("$dest/$file",$template.Replace('__CODE__',$code),[Text.UTF8Encoding]::new($false))
 }
 $suffix=[IO.Path]::GetExtension($file)
 $name=[IO.Path]::GetFileNameWithoutExtension($file)
 $hash=(Get-FileHash -LiteralPath "$dest/$file" -Algorithm SHA256).Hash.ToLowerInvariant().Substring(0,14)
 $files+=@([ordered]@{type=$suffix.TrimStart('.');source=$file;target="$name.$hash$suffix"})
}
$style=[ordered]@{
 schemaVersion=1;name=$formsSpec.name;k2=$formsSpec.k2
 styleProfile=@{systemName=$manifestName;displayName=$manifestName;description='Responsive work queue and case screens.'
   categoryPath=$root;replaceExisting=$false;files=$files}
 hosting=@{enabled=$true;configureIis=$true;siteName=$SiteName;applicationPath="$SiteName/";virtualPath=$mapping;physicalPath=$physical;baseUrl=$url;additionalFiles=@()}
 verification=@{requireHttps=$true;requireDesignerIsolation=$true;verifyHttp=$true;httpTimeoutSeconds=20}
}
$style|ConvertTo-Json -Depth 45|Out-File "$dest/profile.json" -Encoding utf8 -NoClobber
@{variables=$verified.coveredColourVariables;contexts=$verified.coveredContextualDeclarations;sourceHash=$build.sourceSha256;files=$files}|
 ConvertTo-Json -Depth 12|Out-File "$dest/coverage.json" -Encoding utf8 -NoClobber
"PASS $manifestName generated with $($verified.coveredColourVariables) K2 colours in $($verified.coveredContextualDeclarations) selector contexts."
