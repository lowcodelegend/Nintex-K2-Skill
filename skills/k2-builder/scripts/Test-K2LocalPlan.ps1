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
$out="$evidence/analysis.json"
$log="$evidence/plan.log"
@{schemaVersion=1;name="$($spec.name) analysis";source=$spec.k2;package=@{
 rootCategoryPath=$spec.application.rootCategoryPath;outputFile="release/$code.kspx";configFile="release/$code.package.xml"
 description='Local analysis';validate=$true;includeDependencies=$true;artifacts=@();excludeTypes=@();smartObjectData=@()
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
 if($line -cmatch '^  - ([a-zA-Z]+): (.+) \[.+\]$'){ $defs[$Matches[1]+'/'+$Matches[2]]=$true }
}
$data=Get-Content -LiteralPath "$dir/data.json" -Raw|ConvertFrom-Json
$objects=@($data.smartObjects.systemName)+@($data.k2.smartObjects.nativeRoleMethods.smartObject)
if(Test-Path -LiteralPath "$dir/report.json"){$objects+=@((Get-Content -LiteralPath "$dir/report.json" -Raw|ConvertFrom-Json).reportingObject)}
foreach($name in $objects|Where-Object {$_}|Sort-Object -Unique){if(!$defs.ContainsKey("SmartObject/$name")){throw "Missing project SmartObject in local plan: $name"}}
[ordered]@{mode='local-analysis';code=$code;definitions=@($defs.Keys|Sort-Object);datasets=@();promoted=$false;
 external=@('User identities, grants and local connection configuration','SQL schema and data if used','Hosted assets and connectors if used')
}|ConvertTo-Json -Depth 8|Set-Content -LiteralPath "$evidence/inventory.json" -Encoding utf8
"PASS $($defs.Count) local definitions. No target changes."
