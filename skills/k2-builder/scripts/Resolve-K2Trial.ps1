#requires -Version 7.2
# Narrow deployment contract for the three end-to-end demos. For other designs use the specialist builders.
[CmdletBinding()]
param([Parameter(Mandatory)]$Brief)
$ErrorActionPreference='Stop'
Set-StrictMode -Off
$s=if($Brief -is [string]){Get-Content -LiteralPath $Brief -Raw -Encoding utf8|ConvertFrom-Json}else{$Brief}
if($s -isnot [pscustomobject] -or $s.applicationDesign -isnot [pscustomobject]){throw 'Supply a brief with an applicationDesign.'}
$p=& "$PSScriptRoot/Resolve-K2Application.ps1" -Design $s.applicationDesign -RequireReady
$kind=if($s.PSObject.Properties['pattern']){$s.pattern}else{'register'}
if($kind -isnot [string] -or $kind -cnotin 'register','expense','investigation'){throw 'Choose a known trial pattern or use a specialist builder.'}
if($s.shortCode -isnot [string] -or $s.shortCode -cnotmatch '\A[A-Z]{3,4}\z' -or $s.title -isnot [string] -or $s.title -cnotmatch '\A[\p{L}\d][\p{L}\d &-]{1,70}\z' -or $s.title.Trim() -cne $s.title){throw 'Choose a three or four letter code and a simple title.'}
function Check-Fields($source,[string[]]$allowed){
 $extra=@($source.PSObject.Properties.Name|Where-Object {$_ -cnotin $allowed})
 if($extra){throw "Review these additional requirements with the relevant skill before generation. $($extra -join ', ')"}
}
$register=$kind -ceq 'register'
if($p.roleSwitcher -eq 'roles'){throw 'Generated trials use distinct accounts. Build the role switcher from the access contract in a custom application.'}
if($register -and ($p.roleSwitcher -ne 'off' -or $p.languages -ne 'en')){throw 'Use a record workspace or a custom SmartForms implementation for preview and localization.'}
$source=if($register){'equipment'}else{"$kind-desk"}
$recipe=Get-Content "$PSScriptRoot/../assets/patterns/$source.json" -Raw -Encoding utf8|ConvertFrom-Json
$goal=& "$PSScriptRoot/Resolve-K2Application.ps1" -Design $recipe.applicationDesign -RequireReady
$keys=@($recipe.PSObject.Properties.Name)+@('pattern')
if(!$register){
 $keys+=@('stagePlan','revisedSubjectHint','about')
 if($s.PSObject.Properties['about']){
  if($s.about -isnot [pscustomobject]){throw 'Provide an About audience and business need.'}
  Check-Fields $s.about @('audience','need')
  foreach($field in 'audience','need'){
   $text=$s.about.$field
   if($text -isnot [string] -or $text -cnotmatch "\A[\p{L}\d][\p{L}\p{M}\d ,.?!'’&()/-]{9,229}\z" -or $text.Trim() -cne $text){
    throw "Provide about.$field as 10-230 characters of plain text."
   }
  }
 }
 if($s.PSObject.Properties['revisedSubjectHint'] -and ($s.revisedSubjectHint -isnot [string] -or
     $s.revisedSubjectHint -cnotmatch '\A[\p{L}\d][\p{L}\p{M}\d ,.?&()-]{1,49}\z' -or
     $s.revisedSubjectHint.Trim() -cne $s.revisedSubjectHint -or $s.revisedSubjectHint -eq 'Short summary')){
  throw 'Use a distinct revisedSubjectHint with 2-50 characters of plain text.'
 }
}
if($kind -eq 'expense'){
 $keys+='spendingReport'
 if($s.PSObject.Properties['spendingReport'] -and $s.spendingReport -isnot [bool]){throw 'Use a Boolean spendingReport for the dedicated native spending overview.'}
}
if($kind -eq 'investigation'){
 $keys+='exampleCase'
 if($s.PSObject.Properties['exampleCase']){
  $example=$s.exampleCase
  if($example -isnot [pscustomobject] -or $example.drafts -isnot [array] -or
    $example.drafts.Count -lt 1 -or $example.drafts.Count -gt 3){throw 'Provide an exampleCase and one to three synthetic drafts.'}
  $entries=@($example)+@($example.drafts)
  for($i=0;$i -lt $entries.Count;$i++){
   $item=$entries[$i]
   if($item -isnot [pscustomobject]){throw 'Provide each example as a record.'}
   $fields=@('subject','department','description')
   if($i -eq 0){$fields+='impact';Check-Fields $item ($fields+@('drafts'))}else{Check-Fields $item $fields}
   foreach($field in $fields){
    $value=$item.$field
    $limit=@{subject=58;department=36;description=280;impact=140}[$field]
    if($value -isnot [string] -or $value.Length -gt $limit -or $value.Length -lt 3 -or $value.Trim() -cne $value -or
       $value -cnotmatch "\A[\p{L}\d][\p{L}\p{M}\d ,.'!?&()/-]*\z" -or
       ($field -eq 'subject' -and ($value -notmatch '\s' -or $value -in 'In progress','New case','Create case','Short summary'))){
     throw "Use short, plain synthetic exampleCase $field text with no personal data."
    }
   }
  }
  if(@($entries.subject|Sort-Object -Unique).Count -ne $entries.Count){throw 'Use distinct sample subjects.'}
 }
}
Check-Fields $s $keys
Check-Fields $s.applicationDesign @('scope','purpose','discovery','architecture','storage','access','process','documents','uiHost','capabilities','atomicWrites','relationalIntegrity','crossObjectReporting','styleProfile','customCode','concurrency','portability','wave','workspace','roleSwitcher','languages')
foreach($key in 'scope','purpose','architecture','storage','access','process','documents','uiHost','concurrency','wave'){
 if($p.$key -cne $goal.$key){throw "This trial needs $key $($goal.$key). Use a separate design for $($p.$key)."}
}
if('style' -in $p.waves -and $s.applicationDesign.PSObject.Properties['customCode'] -and !$s.applicationDesign.customCode){throw 'This Style wave includes scoped JS and CSS. Use a separate profile for native styling tokens only.'}
if($p.portability -eq 'definitions-only' -and 'style' -in $p.waves){throw 'This Style wave needs separately hosted assets.'}
$unsupported=@($p.capabilities|Where-Object {$_ -cnotin $goal.capabilities})
if($unsupported -or $s.applicationDesign.crossObjectReporting){throw "Unimplemented trial capabilities require a specialist. $($unsupported -join ', ')"}
$missing=@($goal.capabilities|Where-Object {$_ -cnotin $p.capabilities -and $_ -notin 'timeline','gantt' -and !($register -and $_ -eq 'search')})
if($missing){throw "This composed trial includes additional behavior. Review it before selecting this recipe. $($missing -join ', ')"}
if($register){
 if($s.syntheticSharedEdits -isnot [bool] -or !$s.syntheticSharedEdits -or $s.fields -isnot [array] -or !$s.fields.Count -or
   $s.reportGroup -isnot [string] -or $s.required -isnot [array] -or 'Title' -cnotin $s.required){throw 'Explicitly opt into a shared synthetic register with a grouping field and required Title.'}
 $names=@('RecordId','Title')
 $textFields=@()
 foreach($entry in $s.fields){
  if($entry -isnot [string] -or $entry -cnotmatch '\A([a-zA-Z][a-zA-Z0-9_]{0,55})(?::(Text|Number|Decimal))?\z' -or $Matches[1] -in $names){throw "Review this register field. $entry"}
  $names+=$Matches[1]
  if(!$Matches[2] -or $Matches[2] -eq 'Text'){$textFields+=$Matches[1]}
 }
 if($s.reportGroup -cnotin $textFields -or @($s.required|Where-Object {$_ -cnotin $names -or $_ -eq 'RecordId'}).Count){throw 'Require visible fields and group on a separate text field.'}
}else{
 if($s.synthetic -isnot [bool] -or !$s.synthetic){throw 'Use a new synthetic deployment only.'}
 if($s.title -cnotmatch '\A[a-zA-Z][a-zA-Z0-9 -]{1,44}\z' -or $s.requireDocument -isnot [bool]){throw 'Use a simple 2-45 character protected application title and a Boolean requireDocument.'}
 if($kind -eq 'expense' -and ($s.currency -isnot [string] -or $s.currency -cnotmatch '\A[A-Z]{3}\z' -or $s.financeFrom -isnot [string] -or
    $s.financeFrom -cnotmatch '\A(0|[1-9][0-9]{0,7})(\.[0-9]{1,2})?\z')){throw 'Specify a three-letter currency and financeFrom as a nonnegative decimal string with at most two fractional digits.'}
 $null=& "$PSScriptRoot/Get-K2StagePlan.ps1" -Brief $s
}
[pscustomobject]@{kind=$kind;plan=$p}
