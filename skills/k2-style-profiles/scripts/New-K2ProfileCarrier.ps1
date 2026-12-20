#requires -Version 7.2
# Common offline step after generation or explicit conversion of an existing workspace.
[CmdletBinding()]
param([Parameter(Mandatory)][string]$Directory,[Parameter(Mandatory)]$Style,[Parameter(Mandatory)][string]$Code)
$ErrorActionPreference='Stop'
$dest=(Resolve-Path -LiteralPath $Directory).Path
if($Code -cnotmatch '^[A-Z]{3,4}$' -or (Test-Path -LiteralPath "$dest/profile.json") -or
   $Style.styleProfile.systemName -cne "$Code.Workspace"){throw 'Check the project code and fresh destination.'}
$tools=(Resolve-Path "$PSScriptRoot/../../k2-smartforms-web-components/scripts").Path
$raw=& python.exe -I -B -S -X utf8 "$tools/profile_assets.py" build $Code $dest
if($LASTEXITCODE){throw 'Could not build an isolated control for the Style Profile.'}
$bundle=$raw|ConvertFrom-Json
$Style.styleProfile.files=@($bundle.files)
$Style.hosting=[ordered]@{enabled=$false;configureIis=$false;additionalFiles=@()}
# Generic CLI verification covers the stored links. Test-K2PackagedAssets checks the real response bytes.
$Style.verification.verifyHttp=$false
$receipt=[ordered]@{tag=$bundle.tag;package=$bundle.package;sha256=$bundle.sha256}
if($Style -is [Collections.IDictionary]){$Style['packaged']=$receipt}
else{$Style|Add-Member -NotePropertyName packaged -NotePropertyValue $receipt}
$Style|ConvertTo-Json -Depth 45|Out-File -LiteralPath "$dest/profile.json" -Encoding utf8 -NoClobber
"PASS $($bundle.tag). Register the ZIP before applying the Style Profile. No placement or IIS changes."
