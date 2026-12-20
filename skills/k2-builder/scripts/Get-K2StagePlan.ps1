# Validate the editable slots of a protected trial. Routing is a business contract.
[CmdletBinding()]
param([Parameter(Mandatory)]$Brief)
$ErrorActionPreference='Stop'
$spec=if($Brief -is [string]){Get-Content -LiteralPath $Brief -Raw -Encoding utf8|ConvertFrom-Json}else{$Brief}
if($spec.pattern -ceq 'expense'){
 $slots=@(
  [ordered]@{key='approval';caption='Approval';days=3;role='Review';optional=$false;position=100},
  [ordered]@{key='finance';caption='Finance check';days=2;role='Finance';optional=$false;position=200}
 )
}elseif($spec.pattern -ceq 'investigation'){
 $slots=@(
  [ordered]@{key='review';caption='Initial review';days=2;role='Review';optional=$false;position=100},
  [ordered]@{key='optional';caption='Further enquiries';days=3;role='Review';optional=$true;position=200},
  [ordered]@{key='closure';caption='Closure';days=1;role='Manage';optional=$false;position=90000}
 )
}else{throw 'Choose a supported process before defining stages.'}
if($spec.PSObject.Properties['stagePlan']){
 if($spec.stagePlan -isnot [pscustomobject]){throw 'Use stagePlan with named stages.'}
 foreach($property in $spec.stagePlan.PSObject.Properties){
  $key=$property.Name
  $stage=$slots|Where-Object key -ceq $key
  $setting=$property.Value
  if(!$stage -or $setting -isnot [pscustomobject] -or @($setting.PSObject.Properties.Name|Where-Object {$_ -cnotin 'caption','days'}).Count){
   throw "Review stage $key. These slots support caption and days. Design other routing separately."
  }
  if($setting.PSObject.Properties['caption']){
   $caption=$setting.caption
   if($caption -isnot [string] -or $caption -cnotmatch '\A[\p{L}\p{Nd}][\p{L}\p{Nd} -]{0,68}[\p{L}\p{Nd}]\z' -or $caption -match '  '){
    throw 'Use a 2-70 character stage name with letters, numbers, spaces and hyphens.'
   }
   $stage.caption=$caption
  }
  if($setting.PSObject.Properties['days']){
   if(($setting.days -isnot [int] -and $setting.days -isnot [long]) -or $setting.days -lt 1 -or $setting.days -gt 30){throw 'Use 1 to 30 business days.'}
   $stage.days=$setting.days
  }
 }
}
$seen=@()
foreach($stage in $slots){
 if($stage.caption -in $seen){throw 'Duplicate stage name.'}
 $seen+=$stage.caption
 [pscustomobject]$stage
}
