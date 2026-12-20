# Create a review copy, retaining the View name and consumers.
[CmdletBinding()]
param([Parameter(Mandatory)][string]$Manifest,[Parameter(Mandatory)][string]$Replacement,[Parameter(Mandatory)][string]$Destination)
$ErrorActionPreference='Stop'
Set-StrictMode -Off
$m=Get-Content -LiteralPath $Manifest -Raw -Encoding UTF8|ConvertFrom-Json
$v=Get-Content -LiteralPath $Replacement -Raw -Encoding UTF8|ConvertFrom-Json
$list=$m.application.views
$found=@($list|Where-Object name -ceq $v.name)
if($found.Count -ne 1 -or $found[0].reuseExisting -or $found[0].projectTitle){throw 'Select one owned business View.'}
$old=$found[0]
foreach($key in 'name','type','smartObject','defaultListMethod','area','roleMenu','hiddenVariables','parameters','outputs','events','webComponents','lookupControls','validations','validationMethods','conditionalFields','readOnlyProperties','requiredProperties','defaultValues','recordEditorKey','commandPanel','linkedActions','refreshViews','roleBindings','actionPanel'){
 if(($old.$key|ConvertTo-Json -Compress -Depth 40) -cne ($v.$key|ConvertTo-Json -Compress -Depth 40)){throw "View contract changed at $key"}
}
foreach($key in 'methods','options'){
 if(@(Compare-Object -ReferenceObject @($old.$key|Where-Object {$_}) -DifferenceObject @($v.$key|Where-Object {$_}) -CaseSensitive).Count){throw "View contract changed at $key"}
}
foreach($key in 'charts'){
 foreach($side in 'old','new'){
  $entry=if($side -eq 'old'){$old}else{$v}
  $chartContract=@($entry.$key|Where-Object {$_}|Select-Object name,categoryProperty,valueProperty,method,filters|ConvertTo-Json -Depth 30 -Compress)
  if($side -eq 'old'){$baseline=$chartContract -join ''}elseif(($chartContract -join '') -cne $baseline){throw 'Keep chart control and source bindings.'}
 }
}
foreach($key in 'properties'){
 foreach($value in $old.$key){if($value -cnotin $v.$key){throw "Missing required $key binding."}}
}
if('all-methods' -in $v.options -and 'all-methods' -notin $old.options){throw 'Do not broaden access.'}
if([IO.Path]::GetDirectoryName([IO.Path]::GetFullPath($Destination)) -ne (Split-Path (Resolve-Path -LiteralPath $Manifest).Path)){throw 'Save beside the original to preserve relative dependencies.'}
$list[[array]::IndexOf($list,$old)]=$v
$m.application|Add-Member replaceExisting $false -Force
$m|ConvertTo-Json -Depth 80|Out-File -LiteralPath $Destination -Encoding utf8 -NoClobber
try{& "$PSScriptRoot/Invoke-K2DataPreflight.ps1" Forms $Destination plan}
catch{Remove-Item -LiteralPath $Destination;throw}
'Review draft only. Compare current live definitions and inspect rule references before any targeted update.'
