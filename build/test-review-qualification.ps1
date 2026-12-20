#requires -Version 7.2
# Exercise the coordinator's gate offline. Keep source receipts and the supplied review unchanged.
[CmdletBinding()]
param([Parameter(Mandatory)][string]$Review,
 [string]$SkillsRoot=(Join-Path $HOME '.codex/skills'))
$ErrorActionPreference='Stop'
Set-StrictMode -Version 3
$file=(Resolve-Path -LiteralPath $Review).Path
$checker=Join-Path $PSScriptRoot review-qualification.ps1
$original=Get-Content -LiteralPath $file -Raw -Encoding utf8
$hash=(Get-FileHash -LiteralPath $file).Hash
$valid=& $checker -Review $file -SkillsRoot $SkillsRoot
if($valid -notlike 'PASS *'){throw 'Supply a verified joint review first.'}
function Assert-Refused([string]$label,[string]$message,[scriptblock]$modify){
 $index=ConvertFrom-Json $original -Depth 100
 & $modify $index
 $sample=Join-Path (Split-Path $file) ("review-test-"+[guid]::NewGuid().ToString('N')+'.json')
 $index|ConvertTo-Json -Depth 100|Out-File -LiteralPath $sample -Encoding utf8 -NoClobber
 try{
  try{
   $null=& $checker -Review $sample -SkillsRoot $SkillsRoot
  }catch{
   if(!$_.Exception.Message.StartsWith("Review failed. $message",[StringComparison]::Ordinal)){throw}
   "PASS rejected $label"
   return
  }
  throw "Review accepted $label"
 }finally{Remove-Item -LiteralPath $sample -Force}
}
Assert-Refused 'different suite' 'Revision' {param($index) $index.revision='missing'}
Assert-Refused 'missing project' 'Revision' {param($index) $index.runs=$index.runs[0..1]}
Assert-Refused 'one operator twice' 'Distinct operators' {param($index) $index.runs[0].operator=$index.runs[1].operator}
Assert-Refused 'repeated prompt' 'Separate business prompts' {param($index) $index.runs[0].promptSha256=$index.runs[2].promptSha256}
Assert-Refused 'other directory' 'Use relative paths' {param($index) $index.runs[0].output='../other'}
Assert-Refused 'incorrect prompt' 'Original prompt' {param($index) $index.runs[0].promptSha256='0'*64}
Assert-Refused 'wrong brief' 'Original input' {param($index) $index.runs[0].input=$index.runs[1].prompt}
Assert-Refused 'assisted build' 'Review the run history' {param($index) $index.runs[0].interventions=@('assistance')}
Assert-Refused 'repair' 'Review the run history' {param($index) $index.runs[0].repairs=@('repair')}
Assert-Refused 'missing judgment' 'Review the run history' {param($index) $index.runs[0].requestMatched=$false}
Assert-Refused 'invalid isolation flag' 'Review the run history' {param($index) $index.runs[0].isolated='true'}
Assert-Refused 'nonsequential timestamps' 'Runs must be sequential' {param($index) $index.runs=$index.runs[1,0,2]}
Assert-Refused 'host event that restarted IIS' 'Review infrastructure timeline' {param($index)
 $index.runs[0]|Add-Member -NotePropertyName infrastructureEvents -NotePropertyValue @(@{operation='iis-working-set-trim';utc='2026-01-01T00:00:00Z';restarted=$true}) -Force
}
Assert-Refused 'host event outside trial' 'Review infrastructure timeline' {param($index)
 $index.runs[0]|Add-Member -NotePropertyName infrastructureEvents -NotePropertyValue @(@{operation='iis-working-set-trim';utc='1970-01-01T00:00:00Z';restarted=$false}) -Force
}
$reviewed=ConvertFrom-Json $original -Depth 100
if($reviewed.PSObject.Properties['interrupted'] -and $reviewed.interrupted.Count){
 Assert-Refused 'different original input on interruption' 'Interrupted run provenance' {param($index) $index.interrupted[0].input=$index.runs[0].prompt}
 Assert-Refused 'wrong retirement after interruption' 'Check retirement and sequence' {param($index) $index.interrupted[0].retirement=$index.runs[0].input}
 Assert-Refused 'duplicate interruption' 'Duplicate interrupted' {param($index) $index.interrupted+=@($index.interrupted[0])}
}
if((Get-FileHash -LiteralPath $file).Hash -cne $hash){throw 'Review changed during testing.'}
'PASS joint review accepted once and refused all inconsistent copies.'
