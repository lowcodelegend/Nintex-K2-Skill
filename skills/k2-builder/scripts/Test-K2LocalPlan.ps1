#requires -Version 7.2
# Local analysis only. No package creation, dataset inclusion or target access.
[CmdletBinding()]
param([Parameter(Mandatory)][string]$Directory,[Parameter(Mandatory)][string]$EnvironmentName,
 [Parameter(Mandatory)][string]$EvidenceDirectory)
$ErrorActionPreference='Stop'
$dir=(Resolve-Path -LiteralPath $Directory).Path
$evidence=[IO.Directory]::CreateDirectory([IO.Path]::GetFullPath($EvidenceDirectory)).FullName
$manifest="$dir/forms.json"
$spec=Get-Content -LiteralPath $manifest -Raw|ConvertFrom-Json
$code=$spec.application.solutionCode
$pd=(Resolve-Path "$PSScriptRoot/../../k2-package-deployment/scripts").Path
if($code -cnotmatch '^[A-Z]{3,4}$' -or !$spec.name.StartsWith("$code.") -or
 $spec.application.rootCategoryPath -cne "K2 Skills\$($spec.name)"){throw 'Unexpected project root.'}
# A filename URL creates no placement dependency. Put the registered resources
# in the local plan and the native include list, without adding a dummy View.
$include=@()
$carrier=$null
if($spec.application.styleProfile){
 $profilePath="$dir/style/profile.json"
 $style=Get-Content -LiteralPath $profilePath -Raw|ConvertFrom-Json
 if($style.packaged){
  $carrier=& "$PSScriptRoot/../../k2-style-profiles/scripts/Test-K2PackagedAssets.ps1" -Profile $profilePath -Code $code
  $live=Get-Content -LiteralPath "$dir/style/carrier-live.json" -Raw|ConvertFrom-Json
  if($live.tag -cne $carrier.tag -or $live.sha256 -cne $carrier.sha256 -or !$live.id -or [guid]$live.id -eq [guid]::Empty){throw 'Invalid asset registration receipt.'}
  $include+=@{type='Control';name=$carrier.tag}
 }
}
foreach($component in $spec.application.views.webComponents|Where-Object {$_}){
 if($component.controlType -cne ($code.ToLowerInvariant()+'-case-gantt')){throw 'Review additional controls independently.'}
 $include+=@{type='Control';name=$component.controlType}
}
$out="$evidence/analysis.json"
$log="$evidence/plan.log"
@{schemaVersion=1;name="$($spec.name) analysis";source=$spec.k2;package=@{
 rootCategoryPath=$spec.application.rootCategoryPath;outputFile="release/$code.kspx";configFile="release/$code.package.xml"
 description='Local analysis';catalogScope='project';validate=$true;includeDependencies=$true;artifacts=$include;excludeTypes=@();smartObjectData=@()
}}|ConvertTo-Json -Depth 16|Out-File -FilePath $out -NoClobber -Encoding utf8
foreach($command in 'doctor','plan'){
 & "$PSScriptRoot/k2env.ps1" invoke --name $EnvironmentName --command "$pd/k2package.ps1" $command $out > "$evidence/$command.log"
 if($LASTEXITCODE){throw "Local $command failed for $code."}
}
& "$pd/Compare-K2FormPlan.ps1" -Manifest $manifest -Plan $log
$lines=Get-Content -LiteralPath $log
$defs=@{}
$inInventory=$false
foreach($line in $lines){
 if($line -ceq 'WILL PACKAGE DEFINITIONS:'){$inInventory=$true;continue}
 if(!$inInventory){continue}
 if($line -cmatch '^[A-Z]'){break}
 if($line -cmatch '^  - ([a-zA-Z][a-zA-Z0-9 ]*): (.+) \[.+\]$'){ $defs[$Matches[1]+'/'+$Matches[2]]=$true }
}
foreach($selection in $include){
 if(!$defs.ContainsKey("Control/$($selection.name)")){throw 'Explicit modern control omitted from package plan.'}
}
$data=Get-Content -LiteralPath "$dir/data.json" -Raw|ConvertFrom-Json
$objects=@($data.smartObjects.systemName)+@($data.k2.smartObjects.nativeRoleMethods.smartObject)
if(Test-Path -LiteralPath "$dir/report.json"){$objects+=@((Get-Content -LiteralPath "$dir/report.json" -Raw|ConvertFrom-Json).reportingObject)}
foreach($name in $objects|Where-Object {$_}|Sort-Object -Unique){if(!$defs.ContainsKey("SmartObject/$name")){throw "Missing project SmartObject in local plan: $name"}}
$trial=Get-Content -LiteralPath "$dir/trial.json" -Raw|ConvertFrom-Json
if($trial.process){
 $name=($trial.process -split '\\')[-1]
 foreach($key in "HTML5Process/$($trial.process)","Workflow/$name"){
  if(!$defs.ContainsKey($key)){throw "Missing workflow definition in local plan: $key"}
 }
}
$start=[array]::IndexOf($lines,'SMARTOBJECT DATA INCLUDED:')
$stop=[array]::IndexOf($lines,'SMARTOBJECT DATA NOT PACKAGED:')
if($start -lt 0 -or $stop -ne $start+2 -or $lines[$start+1] -cne '  - None.'){throw 'Inspect every dataset before preparing a package.'}
$providers=@{}
foreach($name in $objects|Where-Object {$_}|Sort-Object -Unique){
 $expected=if($data.k2.serviceInstance){'sql'}elseif($name -ceq "$($code)_Reporting"){'query'}else{'smartbox'}
 $hits=@($lines|Where-Object {$_.StartsWith("  - $($name): storage=", [StringComparison]::Ordinal)})
 if($hits.Count -ne 1 -or !$hits[0].StartsWith("  - $($name): storage=$expected;", [StringComparison]::Ordinal)){
  throw "Check live storage provider for $name."
 }
 if($expected -eq 'query' -and (!$defs.ContainsKey("SmartObject/$($code)_Record") -or
       !$hits[0].EndsWith("target access for $($code)_Record", [StringComparison]::Ordinal))){
  throw 'Verify the expected reporting Query dependency.'
 }
 $providers[$name]=$expected
}
$references=@()
if($data.k2.serviceInstance){
 $service=[string]$data.k2.serviceInstance.systemName
 if(!($lines|Where-Object {$_.StartsWith("  - Service Instance: $service [")})){throw 'Check external service resolution in the package plan.'}
 $references+=$service
}
$assets=@()
if($spec.application.styleProfile){
 $style=Get-Content "$dir/style/profile.json" -Raw|ConvertFrom-Json
 if(!$defs.ContainsKey('StyleProfile/'+$spec.application.styleProfile) -or $style.styleProfile.systemName -cne $spec.application.styleProfile -or
   !$style.styleProfile.files.Count){throw 'Missing profile or hosted file inventory.'}
 if($carrier){
  $assets+=@([ordered]@{kind='profile-control';name=$carrier.tag;sha256=$carrier.sha256
    requirement='Check the archive for the exact ZIP, filename links and resources. Verify the actual target separately.'})
 }else{
  foreach($item in $style.styleProfile.files){
   if($item.source -cnotmatch '^[a-zA-Z0-9_.-]+[.](?:css|js)$' -or $item.url){throw 'Review the external asset.'}
   $hash=(Get-FileHash -LiteralPath "$dir/style/$($item.source)" -Algorithm SHA256).Hash
   $leaf=[IO.Path]::GetFileNameWithoutExtension($item.source)+'.'+$hash.Substring(0,14).ToLowerInvariant()+[IO.Path]::GetExtension($item.source)
   if($item.target -cne $leaf){throw 'The hosted file revision does not match the local source.'}
   $assets+=@([ordered]@{kind='hosted';name=$leaf;sha256=$hash;requirement='Provision hosting and validate the bytes and URL on the target.'})
  }
 }
}
foreach($component in $spec.application.views.webComponents|Where-Object {$_}){
 $tag=$component.controlType
 if($tag -cne ($code.ToLowerInvariant()+'-case-gantt')){throw 'Review additional controls independently.'}
 $owned=Get-Content "$dir/control/live.json" -Raw|ConvertFrom-Json
 $zip="$dir/control/$tag.zip"
 $hash=(Get-FileHash -LiteralPath $zip -Algorithm SHA256).Hash
 if($owned.tag -cne $tag -or $hash -cne $owned.sha256){throw 'Control registration and ZIP do not match.'}
 & "$PSScriptRoot/../../k2-smartforms-web-components/scripts/validate-control.ps1" -Package $zip -MatchSource "$dir/control/source" -Tag $tag -Placement $manifest
 $assets+=@([ordered]@{kind='modern-control';name=$tag;sha256=$hash;requirement='Inspect archive and target registration independently. Local plan does not prove ZIP inclusion.'})
}
[ordered]@{mode='local-analysis';catalogScope='project';providers=$providers;checkedUtc=[datetime]::UtcNow.ToString('o')
 formsSha256=(Get-FileHash -LiteralPath $manifest).Hash
 planSha256=(Get-FileHash -LiteralPath $log).Hash
 artifactsVerifiedOnTarget=$false;assets=$assets;references=$references;code=$code;definitions=@($defs.Keys|Sort-Object);datasets=@();promoted=$false;
 external=@('User identities, grants, K2 role memberships, workflow Start and local connection configuration','SQL schema and data if used','Hosted assets and connectors if used')
}|ConvertTo-Json -Depth 8|Out-File -LiteralPath "$evidence/inventory.json" -NoClobber -Encoding utf8
"PASS $($defs.Count) local definitions. No target changes."
