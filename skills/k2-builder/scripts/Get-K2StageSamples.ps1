# Keep trial additions distinct from captions the user has chosen for the template.
[CmdletBinding()]
param([Parameter(Mandatory)][object[]]$Stages)
$ErrorActionPreference='Stop'
$existing=@($Stages.caption)
$samples=[ordered]@{template='Request records';visit='Site visit';independent='Specialist opinion';interview='Interview';newReview='New review';advice='Advice'}
foreach($key in @($samples.Keys)){
 $text=$samples[$key]
 for($n=2;$text -in $existing;$n++){$text=$samples[$key]+" $n"}
 $samples[$key]=$text
 $existing+=$text
}
[pscustomobject]$samples
