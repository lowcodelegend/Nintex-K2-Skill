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
function Get-DraftContract($view){
 # Keep business bindings by default. Strip only the small presentation surface this helper can review.
 $clone=ConvertFrom-Json -InputObject (ConvertTo-Json -InputObject $view -Compress -Depth 80)
 foreach($field in 'layoutColumns','responsive','semanticButtons','propertyLabels'){ $clone.PSObject.Properties.Remove($field) }
 foreach($field in 'methods','options','properties'){
  if($clone.PSObject.Properties[$field]){$clone.$field=@($clone.$field|Sort-Object -CaseSensitive)}
 }
 foreach($chart in @($clone.charts|Where-Object {$_})){
  foreach($field in 'title','height','emptyState','showLabels','showLegend','type'){ $chart.PSObject.Properties.Remove($field) }
 }
 foreach($cell in @($clone.commandPanel.rows.cells|Where-Object {$_})){
  if($cell.kind -cin 'TextBox','TextArea'){
   if($cell.PSObject.Properties['hint'] -and ($cell.hint -isnot [string] -or $cell.hint.Length -gt 50 -or $cell.hint -match '[<>\x00-\x1F]')){
    throw 'Use a plain text hint of at most 50 characters.'
   }
   $cell.PSObject.Properties.Remove('hint')
  }
 }
 return $clone
}
foreach($name in $old.properties){if($name -cnotin $v.properties){throw 'Missing required property binding.'}}
$baseline=Get-DraftContract $old
$proposed=Get-DraftContract $v
foreach($key in @($baseline.PSObject.Properties.Name+$proposed.PSObject.Properties.Name|Sort-Object -Unique -CaseSensitive)){
 if(!$baseline.PSObject.Properties[$key] -or !$proposed.PSObject.Properties[$key] -or
    (ConvertTo-Json -InputObject $baseline.$key -Compress -Depth 80) -cne (ConvertTo-Json -InputObject $proposed.$key -Compress -Depth 80)){
  throw "View contract changed at $key. Keep data, validation, role, file and rule bindings."
 }
}
if([IO.Path]::GetDirectoryName([IO.Path]::GetFullPath($Destination)) -ne (Split-Path (Resolve-Path -LiteralPath $Manifest).Path)){throw 'Save beside the original to preserve relative dependencies.'}
$list[[array]::IndexOf($list,$old)]=$v
$m.application|Add-Member replaceExisting $false -Force
$m|ConvertTo-Json -Depth 80|Out-File -LiteralPath $Destination -Encoding utf8 -NoClobber
try{& "$PSScriptRoot/Invoke-K2DataPreflight.ps1" Forms $Destination plan}
catch{Remove-Item -LiteralPath $Destination;throw}
'Review draft only. Compare current live definitions and inspect rule references before any targeted update.'
