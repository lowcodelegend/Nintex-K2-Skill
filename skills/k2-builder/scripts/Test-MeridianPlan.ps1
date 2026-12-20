[CmdletBinding()]
param([Parameter(Mandatory)][ValidatePattern('^[A-Z]{2}$')][string]$Prefix,[Parameter(Mandatory)][string]$Directory,[Parameter(Mandatory)][string]$EnvironmentName)
$dir=(Resolve-Path -LiteralPath $Directory).Path
$ErrorActionPreference='Stop'
$pd=(Resolve-Path "$PSScriptRoot/../../k2-package-deployment/scripts").Path
foreach($code in "${Prefix}S","${Prefix}Q","${Prefix}X"){
 $manifest=(Get-ChildItem -LiteralPath "$dir/$code" -Filter '*-forms.json' -File).FullName
 $spec=Get-Content -LiteralPath $manifest -Raw|ConvertFrom-Json
 if(!$spec.name.StartsWith("$code.") -or $spec.application.rootCategoryPath -cne "K2 Skills\$($spec.name)"){throw 'Unexpected application root.'}
 $out="$dir/$code/local-plan.json"
 @{schemaVersion=1;name="$($spec.name) analysis";source=$spec.k2;package=@{
    rootCategoryPath=$spec.application.rootCategoryPath;outputFile="release/$code.kspx";configFile="release/$code.package.xml"
    description='Local analysis';validate=$true;includeDependencies=$true;artifacts=@();excludeTypes=@();smartObjectData=@()
 }}|ConvertTo-Json -Depth 14|Set-Content $out
 & "$PSScriptRoot/k2env.ps1" invoke --name $EnvironmentName --command "$pd/k2package.ps1" plan $out > "$dir/$code/local-plan.log"
 if($LASTEXITCODE){throw "Local plan failed for $code"}
 $shared=@{}
 if($code -ne "${Prefix}S"){$shared.ProfilePlan="$dir/${Prefix}S/local-plan.log"}
 & "$pd/Compare-K2FormPlan.ps1" -Manifest $manifest -Plan "$dir/$code/local-plan.log" @shared
}
