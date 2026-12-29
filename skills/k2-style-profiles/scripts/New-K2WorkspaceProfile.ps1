#requires -Version 7.2
# Generate reviewable, content-addressed Style Profile assets. No deployment or network download.
[CmdletBinding()]
param([Parameter(Mandatory)][string]$Forms,[Parameter(Mandatory)][string]$Output,
 [object]$Presentation,[string]$Palette,[ValidateSet('Package','Iis')][string]$Delivery='Package',[string]$SiteName='K2',[string]$AssetRoot='C:\inetpub',
 [ValidateSet('Workspace','Shell')][string]$Layout='Workspace',[string]$Shell,[string]$Design)
$ErrorActionPreference='Stop'
if($Shell -and $Layout -ne 'Shell'){throw 'Choose -Layout Shell to use a shell file.'}
if($Design -and $Layout -ne 'Shell'){throw 'Choose -Layout Shell to use a design file.'}
if($Layout -eq 'Shell'){
 # The shell has no look of its own. Stop until this application has one.
 if(!$Design -or !$Palette){throw 'The shell needs a look. Copy design.css and palette.json from assets/shell, decide both for this application, then pass -Design and -Palette.'}
 $Design=(Resolve-Path -LiteralPath $Design).Path
 if((Get-Content -LiteralPath $Palette -Raw|ConvertFrom-Json).accent -eq '#5f6368'){throw 'palette.json still has the grey placeholder colours. Choose colours for this application.'}
}
if($Layout -eq 'Shell' -and $Presentation){throw 'The shell reads its choices from -Shell. Leave out -Presentation.'}
$formsSpec=Get-Content -LiteralPath $Forms -Raw -Encoding utf8|ConvertFrom-Json
$code=$formsSpec.application.solutionCode
$root=$formsSpec.application.rootCategoryPath
$runtime=[uri]$formsSpec.verification.runtimeBaseUrl
if($code -cnotmatch '^[A-Z]{3,4}$' -or $root -cnotmatch "^(?:[^\\]+\\)+$code\.[A-Za-z][A-Za-z0-9 -]{1,44}$" -or
 $runtime.Scheme -cne 'https' -or $runtime.AbsolutePath -cnotmatch '^/Runtime/?$' -or $runtime.UserInfo -or $runtime.Query -or $runtime.Fragment -or
 !$formsSpec.application.forms.Count -or $SiteName -cnotmatch '^[A-Za-z0-9][A-Za-z0-9. -]{0,50}$'){throw 'Check the application namespace, IIS site and HTTPS Runtime.'}
$dest=$ExecutionContext.SessionState.Path.GetUnresolvedProviderPathFromPSPath($Output)
if(Test-Path -LiteralPath $dest){throw 'Use a new project profile folder.'}
if($Delivery -eq 'Iis' -and (![IO.Path]::IsPathFullyQualified($AssetRoot) -or !(Test-Path -LiteralPath $AssetRoot -PathType Container))){throw 'Choose an existing IIS assets parent directory.'}
if($Delivery -eq 'Package' -and ($PSBoundParameters.ContainsKey('AssetRoot') -or $PSBoundParameters.ContainsKey('SiteName'))){throw 'Select the approved IIS option explicitly before specifying an asset path or site.'}
$folder=$code+'Workspace'
$mapping="/$folder"
$physical=if($Delivery -eq 'Iis'){Join-Path (Resolve-Path -LiteralPath $AssetRoot).Path $folder}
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
if($Layout -eq 'Shell'){
 $choices=if($Shell){(Resolve-Path -LiteralPath $Shell).Path}else{'-'}
 & python.exe -I -B -S -X utf8 "$PSScriptRoot/shell_options.py" (Resolve-Path -LiteralPath $Forms).Path $choices (Resolve-Path "$PSScriptRoot/../assets/shell").Path $dest $Design
 # This run made the folder. Remove it so the corrected run can use the same name.
 if($LASTEXITCODE){Remove-Item -LiteralPath $dest -Recurse -Force;throw 'Check the shell file against forms.json, and design.css.'}
}
foreach($file in 'colours.min.css','workspace.css','workspace.js'){
 if($file -ne 'colours.min.css' -and $Layout -eq 'Workspace'){
   $template=[IO.File]::ReadAllText("$templates/$file")
   if($Presentation -and $Presentation.workspace -and $formsSpec.application.forms.commandFlow.outputs.SessionLabel){
    $options=[ordered]@{landing=$Presentation.workspace;preview=$Presentation.roleSwitcher -eq 'superusers';arabic=$Presentation.languages -eq 'en-ar'}
    if($options.landing -cnotin 'operations','personal','pipeline'){throw 'Invalid landing page.'}
    if($options.preview -and ($Presentation.purpose -ne 'demo' -or $Presentation.access -ne 'roles' -or 'dlbCanSwitch' -notin $formsSpec.application.forms.commandFlow.outputs.CanSwitch)){throw 'Missing trusted preview binding.'}
    if($file -eq 'workspace.js'){
     # Read the same chart and keyboard routes as the native Form. Never
     # guess a field from a caption or collapse a paged or unrelated list.
     $landing=$formsSpec.application.forms|Where-Object name -ceq "$code.Home"
     $options.filters=@(foreach($link in $landing.connections|Where-Object event -ceq 'ChartClick'){
      $read=@($link.actions|Where-Object {$_.filterParameter -and $_.method})
      $reset=@($link.actions|Where-Object {$_.clearSearch -ceq 'txtFind' -and $_.view -ceq "$code.Start"})
      if($read.Count -ne 1 -or $reset.Count -ne 1){continue}
      $source=$formsSpec.application.views|Where-Object name -ceq $link.source
      $chart=$source.charts|Where-Object name -ceq $link.chart
      $field=$chart.categoryProperty
      $binding=$read[0].filterParameter+'=@'+$field
      $routes=@($landing.commandFlow.rules|Where-Object {$_.refresh.($read[0].view) -ceq $binding})
      $fallback=@($formsSpec.application.views|Where-Object {
       $_.name -cin $routes.source -and $_.name -cin $landing.tabs[0].views -and $_.type -ceq 'list' -and
       $_.smartObject -ceq $source.smartObject -and $_.defaultListMethod -ceq $source.defaultListMethod -and
       $_.listSettings.paging -eq $false -and $_.listSettings.filtering -eq $false -and $_.properties.Count -eq 2 -and
       $_.properties[0] -ceq $field -and $_.properties[1] -ceq $chart.valueProperty
      })
      if($fallback.Count -ne 1){continue}
      $labels=@(foreach($key in $fallback[0].properties){
       if($fallback[0].propertyLabels.$key){$fallback[0].propertyLabels.$key}else{$key}
      })
      [ordered]@{key=$link.source+'/'+$link.chart;summary=$fallback[0].name;fields=$labels;tracked=[bool]$reset[0].trackSelection}
     })
     $extra=[IO.File]::ReadAllText("$templates/presentation.js").Replace('__OPTIONS__',($options|ConvertTo-Json -Depth 6 -Compress -EscapeHandling EscapeHtml))
     $words=if($options.arabic){Get-Content "$templates/ar.json" -Raw|ConvertFrom-Json -AsHashtable|ConvertTo-Json -Compress}else{'{}'}
     $extra=$extra.Replace('__LEXICON__',$words)
     $template=$template.Replace('/* presentation module */',$extra)
    }else{$template+=[Environment]::NewLine+[IO.File]::ReadAllText("$templates/presentation.css")}
   }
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
 hosting=@{enabled=($Delivery -eq 'Iis');configureIis=($Delivery -eq 'Iis');siteName=$SiteName;applicationPath="$SiteName/";virtualPath=$mapping;physicalPath=$physical;baseUrl=$url;additionalFiles=@()}
 verification=@{requireHttps=$true;requireDesignerIsolation=$true;verifyHttp=$true;httpTimeoutSeconds=20}
}
if($Delivery -eq 'Package'){& "$PSScriptRoot/New-K2ProfileCarrier.ps1" -Directory $dest -Style $style -Code $code}
else{$style|ConvertTo-Json -Depth 45|Out-File "$dest/profile.json" -Encoding utf8 -NoClobber}
@{variables=$verified.coveredColourVariables;contexts=$verified.coveredContextualDeclarations;sourceHash=$build.sourceSha256;files=$files}|
 ConvertTo-Json -Depth 12|Out-File "$dest/coverage.json" -Encoding utf8 -NoClobber
"PASS $manifestName generated with $($verified.coveredColourVariables) K2 colours in $($verified.coveredContextualDeclarations) selector contexts."
