#requires -Version 7.2
# A reversible membership check for one disposable project, with no live workflow assignments.
[CmdletBinding()]
param([Parameter(Mandatory)][ValidateSet('Plan','Suspend','Restore')][string]$Step,
 [Parameter(Mandatory)][string]$Directory,[Parameter(Mandatory)][string]$EnvironmentName,[switch]$Confirm)
$ErrorActionPreference='Stop'
$Manifest=Join-Path $Directory 'data.json'
. "$PSScriptRoot/record-database.ps1"
try{
 if($trial.kind -cne 'investigation' -or $trial.roles -ccontains 'Finance'){throw 'Only a synthetic investigation has a single-role reviewer.'}
 $original=Read-TrialFile role-Reviewers
 $manager=Read-TrialFile role-Managers
 $policy=Read-TrialFile policy
 $peer=$original.role.Users[0]
 $owner=$manager.role.Users[0]
 $rolePath="$trialRoot/role-Reviewers.json"
 $receipt=[guid](Get-Content -LiteralPath "$rolePath.role-id" -Raw)
 if($original.role.name -cne "$code.Reviewers" -or $manager.role.name -cne "$code.Managers" -or
    $original.role.description -cne "Managed by $($data.name)" -or $original.process -or $manager.process -or
    $original.role.Users.Count -ne 1 -or $manager.role.Users.Count -ne 1 -or $peer -eq $owner -or
    $owner -cne (Read-TrialFile role-Submitters).role.Users[0] -or $policy.code -cne $code -or
    [guid]($policy.roles|Where-Object name -ceq "$code.Reviewers").id -ne $receipt){throw 'Unexpected project or member assignment.'}
 $marker="$trialRoot/reviewer-trial.json"
 $record=[ordered]@{code=$code;role=$receipt.ToString();database=$databaseKey.ToString();created=[datetime]::UtcNow.ToString('o')}
 $restoring=$Step -eq 'Restore'
 if($Step -ne 'Plan' -and !$Confirm){throw 'Confirm the temporary single-role transition.'}
 if($restoring){
  $state=Read-TrialFile 'reviewer-trial'
  if($state.code -cne $code -or [guid]$state.role -ne $receipt -or [guid]$state.database -ne $databaseKey){throw 'Unrelated trial journal.'}
 }else{
  if(Test-Path -LiteralPath $marker){throw 'Inspect the previous trial. Restore its membership first.'}
  if((Read-TrialScalar 'SELECT COUNT(*) FROM __APP__.Work WHERE ClosedAt IS NULL') -or
     (Read-TrialScalar "SELECT COUNT(*) FROM __APP__.DispatchRun WHERE State NOT IN ('Cancelled','Finished')")){throw 'Do not interrupt assigned work.'}
 }
 function Invoke-ProjectTool($name,[string[]]$tokens){
  $global:LASTEXITCODE=0
  & "$PSScriptRoot/k2env.ps1" invoke --name $EnvironmentName --command "$PSScriptRoot/$name.ps1" @tokens
  if($LASTEXITCODE){throw "Failed to verify $name."}
 }
 $file="$trialRoot/member-$([guid]::NewGuid().ToString('N')).json"
 $change=@{name=$original.role.name;hostName=$original.k2.host;port=$original.k2.port;roleId=$receipt.ToString();from=$peer;to=$owner}
 if($restoring){$change.from=$owner;$change.to=$peer}
 $change|ConvertTo-Json|Out-File -LiteralPath $file -Encoding utf8 -NoClobber
 try{
  Invoke-ProjectTool k2access @('verify',"$trialRoot/role-Managers.json")
  if(!$restoring){
   Invoke-ProjectTool Set-K2OwnedMember @('Plan',$rolePath,$file)
   if($Step -eq 'Plan'){return}
   $record|ConvertTo-Json|Out-File -LiteralPath $marker -Encoding utf8 -NoClobber
  }
  Invoke-ProjectTool Set-K2OwnedMember @('Apply',$rolePath,$file,'confirm')
  if($restoring){
   Invoke-ProjectTool k2access @('verify',$rolePath)
   Remove-Item -LiteralPath $marker
   "PASS $code original reviewer restored."
  }else{"PASS $code single reviewer temporarily moved."}
 }finally{Remove-Item -LiteralPath $file}
}finally{$db.Dispose()}
