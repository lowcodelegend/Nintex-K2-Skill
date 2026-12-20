# Read-only reconciliation of a saved local plan and the generated Form manifest.
[CmdletBinding()]
param([Parameter(Mandatory)][string]$Manifest,[Parameter(Mandatory)][string]$Plan,[string]$ProfilePlan)
$ErrorActionPreference='Stop'
$m=Get-Content -LiteralPath $Manifest -Raw|ConvertFrom-Json
$lines=Get-Content -LiteralPath $Plan
$root=$m.application.rootCategoryPath
if(!$root -or $lines -notcontains "  Root category: $root" -or $lines -notcontains 'WILL PACKAGE DEFINITIONS:'){throw 'Wrong root or incomplete plan.'}
$defs=@{}
$inside=$false
foreach($line in $lines){
 if($line -eq 'WILL PACKAGE DEFINITIONS:'){$inside=$true;continue}
 if(!$inside){continue}
 if($line -match '^[A-Z]'){$inside=$false;break}
 if($line -match '^  - (Form|View|StyleProfile|SmartObject): (.+) \[.+\]$'){
   $key=$Matches[1]+'/'+$Matches[2]
   if($defs.ContainsKey($key)){throw "Ambiguous definition $key"}
   $defs[$key]=$true
 }
}
if($inside -or !$defs.Count){throw 'Incomplete definition inventory'}
$expected=@(
 foreach($form in $m.application.forms){"Form/$($form.name)"}
 foreach($view in $m.application.views){"View/$($view.name)"}
 if($m.application.styleProfile){"StyleProfile/$($m.application.styleProfile)"}
)
if($ProfilePlan -and $m.application.styleProfile){
 $style=$m.application.styleProfile
 $external=Get-Content -LiteralPath $ProfilePlan
 $inside=$false;$hits=0
 foreach($line in $external){
  if($line -eq 'WILL PACKAGE DEFINITIONS:'){$inside=$true;continue}
  if(!$inside){continue}
  if($line -match '^[A-Z]'){$inside=$false;break}
  if($line -cmatch ('^  - StyleProfile: '+[regex]::Escape($style)+' \[.+\]$')){$hits++}
 }
 if($inside -or $hits -ne 1){throw "Unverified external profile $style"}
 Write-Output "Shared dependency $style verified in separate plan. Deploy that category first."
 $defs["StyleProfile/$style"]=$true
}
$missing=@($expected|Where-Object {!$defs.ContainsKey($_)})
foreach($item in $missing){Write-Warning "Verify external reference or missing definition $item"}
$bindings=@($m.application.views.smartObject)+@($m.application.lookups.smartObject)
foreach($name in $bindings|Where-Object {$_}|Sort-Object -Unique){
 if(!$defs.ContainsKey("SmartObject/$name")){Write-Warning "Verify SmartObject dependency $name"}
}
foreach($v in $m.application.views){
 foreach($control in $v.webComponents){
   $files=@('RuntimeScriptFileNames','DesigntimeScriptFileNames','RuntimeStyleFileNames','DesigntimeStyleFileNames','Icon'|ForEach-Object {$control.properties.$_}|Where-Object {$_})
   Write-Warning "Inspect native archive for $($control.controlType) and resources $($files -join ', '). The plan alone cannot confirm inclusion."
 }
}
if($missing.Count){throw "Reconcile $($missing.Count) missing definitions."}
"PASS $($expected.Count) planned screen and profile definitions. Verify workflow, services, hosted assets, process rights and role membership separately."
