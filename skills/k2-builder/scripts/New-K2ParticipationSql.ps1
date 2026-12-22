# Render the participation rules in a data access contract as reviewable SQL. Makes no connection.
[CmdletBinding()]
param(
 [Parameter(Mandatory)][string]$Access,
 [string]$OutFile,
 # Defaults to the project schema. A leading # renders session-only objects for tests.
 [ValidatePattern('^(#{1,2}[A-Za-z0-9_]*|\[[A-Z]{3,4}\]\.)\z')][string]$Prefix
)
$ErrorActionPreference='Stop'
Set-StrictMode -Off
& "$PSScriptRoot/Test-K2DataAccess.ps1" $Access -Quiet
$contract=Get-Content -LiteralPath $Access -Raw -Encoding UTF8|ConvertFrom-Json
if(!$contract.participation.Count){throw 'The contract declares no participation rules.'}
if(!$Prefix){$Prefix="[$($contract.code)]."}
function Quote($value){"N'"+([string]$value).Replace("'","''")+"'"}
$rows=[Collections.Generic.List[string]]::new()
$id=0
foreach($group in $contract.participation){
 $subject=Quote $group.object
 $fallback=if($group.whenNoneEligible -ceq 'fallback'){"'Fallback',"+(Quote "$($contract.code).$($group.fallback)")}else{"'Hold',NULL"}
 $rows.Add("INSERT {{p}}ParticipationSubject VALUES($subject,$fallback);")
 foreach($step in $group.steps){$rows.Add("INSERT {{p}}ParticipationStep VALUES($subject,$(Quote $step));")}
 foreach($rule in $group.rules){
  $id++
  $uses=if($rule.applies){@($rule.applies)}else{@('assign','act')}
  $bits=@(($rule.span -ceq 'round'),($rule.repeat -ceq 'block'),('view' -cin $uses),('assign' -cin $uses),('act' -cin $uses)|ForEach-Object {[int]$_}) -join ','
  $rows.Add("INSERT {{p}}ParticipationRule VALUES($id,$subject,$(Quote $rule.name),'$($rule.kind)',$bits);")
  foreach($step in $rule.steps){$rows.Add("INSERT {{p}}ParticipationRuleStep VALUES($id,$(Quote $step));")}
  foreach($relation in $rule.relations){$rows.Add("INSERT {{p}}ParticipationRuleRelation VALUES($id,$(Quote $relation));")}
 }
}
$core=[IO.File]::ReadAllText((Join-Path $PSScriptRoot '../assets/participation.sql')).Replace("`r`n","`n")
$sql=($core+($rows -join "`n")+"`nGO`n").Replace('{{p}}',$Prefix)
if($OutFile){
 if(Test-Path -LiteralPath $OutFile){throw 'Choose a new output file.'}
 [IO.File]::WriteAllText([IO.Path]::GetFullPath($OutFile,$PWD.Path),$sql)
 "Wrote $id participation rules"
}else{$sql}
