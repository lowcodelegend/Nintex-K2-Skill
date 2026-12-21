# Run through k2env invoke. The reporting principal has no application role.
param([ValidateSet('Authorize','Deny','Inspect','Verify')][string]$Operation,[string]$Manifest,[string]$Output,[string]$Confirmation)
$ErrorActionPreference='Stop'
if($PSVersionTable.PSEdition -eq 'Core'){
 & powershell.exe -NonInteractive -NoProfile -File $PSCommandPath @PSBoundParameters
 if($LASTEXITCODE){throw 'K2 process or access verification failed.'}
 return
}
. "$PSScriptRoot/case-connection.ps1"
. "$PSScriptRoot/record-database.ps1"
try{
 if($m.name -cne $data.name -or $m.k2.host -ne $data.k2.host){throw 'Expected the project data manifest.'}
 foreach($lib in 'SmartObjects.Client','Workflow.Management'){[void][Reflection.Assembly]::LoadFrom("$bin/SourceCode.$lib.dll")}
$folder=Join-Path (Split-Path $bin) 'Host Server\Bin'
foreach($dll in 'Common','Interfaces','Client'){[void][Reflection.Assembly]::LoadFrom("$folder\SourceCode.Authorization.$dll.dll")}
$ac=New-Object SourceCode.Authorization.Client.AuthorizationClient
try{Open-K2Service $ac;$actor=$ac.GetCurrentUser()}finally{if($ac.Connection){$ac.Connection.Close()};$ac.Dispose()}
 $wm=New-Object SourceCode.Workflow.Management.WorkflowManagementServer
 $cl=New-Object SourceCode.SmartObjects.Client.SmartObjectClientServer
 $owner=(Read-TrialFile role-Submitters).role.Users[0]
 $peer=(Read-TrialFile role-Reviewers).role.Users[0]
 $engine=(Read-TrialFile role-Engine).role.Users[0]
 foreach($role in $trial.roles){
  if($role -cnotin 'Submitters','Reviewers','Managers','Finance','Engine','Superusers' -or
    $actor -in (Read-TrialFile "role-$role").role.Users){throw 'Require a separate reporting identity.'}
 }
 Open-K2Service $wm
 $pset=$wm.GetProcSet($trial.process)
 if(!$pset.ProcSetID -or $pset.FullName -cne $trial.process){throw 'Workflow mismatch.'}
 $id=$pset.ProcSetID
 $rows=@($wm.GetProcessUserPermissions($id)|Where-Object UserName -eq $actor)
 if($Operation -eq 'Authorize' -and !$rows.Count){
  if($Confirmation -cne 'confirm'){throw 'Confirm project-only report access.'}
  $rights=New-Object SourceCode.Workflow.Management.Permissions
  $row=New-Object SourceCode.Workflow.Management.ProcSetPermissions
  $row.ProcSetID=$id;$row.UserName=$actor;$row.View=$true
  [void]$rights.Add($row)
  if(!$wm.UpdateOrAddProcUserPermissions($id,$rights)){throw 'Reporter assignment failed.'}
  $rows=@($wm.GetProcessUserPermissions($id)|Where-Object UserName -eq $actor)
 }
 if($rows.Count -ne 1 -or !$rows[0].View -or $rows[0].Admin -or $rows[0].Start){throw 'Verify separate workflow report rights.'}
 if($Operation -eq 'Authorize'){'Verified independent workflow reporting access.';return}
 Open-K2Service $cl
 function Call-Method([string]$name,[string]$method,[hashtable]$inputs){
  $o=$cl.GetSmartObject($name)
  $o.MethodToExecute=$method
  $selected=$o.AllMethods|Where-Object Name -ceq $method
  if(!$selected -or @($selected.Parameters|Where-Object Name -match '^(Caller$|Access|Mask)').Count){throw 'Unexpected identity parameter.'}
  foreach($field in $inputs.Keys){$selected.Parameters[$field].Value=[string]$inputs[$field]}
  # Exercise the public object as a user without any project role.
  foreach($p in $o.Properties|Where-Object Name -like 'MaskAccess*'){$p.Value="<values><value>$actor</value></values>"}
  if($name -like '*_ChangeRecord' -and (!$selected.InputProperties['FileIn'] -or $selected.InputProperties['FileIn'].Type -ne 'File' -or $selected.Parameters['FileIn'])){throw 'Expected native upload input property.'}
  try{$table=$cl.ExecuteListDataTable($o)}
  catch{
   $msg=$_.Exception.InnerException.BrokerData.Message -join ' '
   if(($name -like '*_ChangeRecord' -and $msg -like '*No application role*') -or
      ($name -like '*_Dispatch' -and $msg -like '*Workflow service only*')){return $null}
   throw 'Unexpected SDK rejection. Inspect the protected service.'
  }
  if($method -eq 'Execute' -or $table.Rows.Count){throw "Direct-call denial failed on $name."}
 }
 if($Operation -eq 'Deny'){
  $record=Read-TrialScalar 'SELECT ISNULL(MIN(RecordId),1) FROM __APP__.Record'
  foreach($op in $data.k2.smartObjects.nativeRoleMethods){
   $params=@{}
   $suffix=$op.smartObject.Split('_')[-1]
   if($suffix -ceq 'ChangeRecord'){
    $verbs=@('New','Save','Open','Fetch','OpenWork','Submit','Approve','Complete','Define','Cancel')
    foreach($verb in $verbs){
      Call-Method $op.smartObject $op.method @{Verb=$verb;KeyIn=$record;ChildIn=1;WorkIn=1}
    }
    continue
   }
   if($suffix -ceq 'Dispatch'){$params=@{LaunchRef=[guid]::NewGuid().ToString();Signal='Start';Origin=$owner;InstanceNo='1';PriorWork=0}}
   if($suffix -cin 'Files','Lines','Audit','Progress','Participants','Candidates','People'){$params=@{Parent=$record}}
   Call-Method $op.smartObject $op.method $params
  }
  if($Output){
   [ordered]@{code=$code;checked=[datetime]::UtcNow.ToString('o');record=$record;caller='nonmember'
     methods=@($data.k2.smartObjects.nativeRoleMethods.smartObject)
     actions=$verbs
   }|ConvertTo-Json -Depth 6|Out-File -LiteralPath $Output -Encoding utf8 -NoClobber
  }
  "PASS direct denial on $($data.k2.smartObjects.nativeRoleMethods.Count) methods including task, history, file and approval paths."
  return
 }
 if(!$Output -or (Test-Path -LiteralPath $Output)){throw 'Choose a new private report file.'}
 function Get-Report($kind,$instance){
  $o=$cl.GetSmartObject($kind);$o.MethodToExecute='List'
  $o.Properties['ProcessInstanceID'].Value=[string]$instance
  $t=$cl.ExecuteListDataTable($o)
  return ,$t
 }
 $runs=Read-TrialTable 'SELECT * FROM __APP__.DispatchRun WHERE InstanceNo IS NOT NULL ORDER BY InstanceNo'
 if((Read-TrialScalar "SELECT COUNT(*) FROM __APP__.DispatchRun WHERE State IN ('Ready','Running')") -or
   (Read-TrialScalar "SELECT COUNT(*) FROM __APP__.Work WHERE ClosedAt IS NULL") -or
   @($wm.GetWorklistItems('',$trial.process,'','','','','')|Where-Object ProcName -eq $trial.process).Count -or
   @($wm.GetProcessInstancesAll($trial.process,'','')|Where-Object Status -notin 'Completed','Deleted').Count){
   throw 'Unfinished work requires reconciliation.'
 }
 if(!$runs.Rows.Count -and $Operation -eq 'Verify'){throw 'No launched instances.'}
 $proof=[ordered]@{code=$code;verifiedUtc=[datetime]::UtcNow.ToString('o');process=$trial.process;active=0;instances=@()}
 foreach($r in $runs.Rows){
  $instance=[int]$r.InstanceNo
  $work=Read-TrialTable @'
SELECT w.WorkId,w.Assignee,w.Alternate,w.TransferMode,w.Outcome,w.DecidedBy,w.Decision,s.Routing,s.Caption
FROM __APP__.Work w JOIN __APP__.Stage s ON w.StageId=s.StageId
JOIN __APP__.DispatchRun d ON w.LaunchRef=d.LaunchRef WHERE d.InstanceNo=@pi ORDER BY w.WorkId
'@ @{pi=$instance}
  for($attempt=0;$attempt -lt 15;$attempt++){
   $procs=Get-Report Process_Instance $instance
   $activities=Get-Report Activity_Instance_Destination $instance
   $ended=@($activities.Rows|Where-Object Status -eq 'Completed'|Sort-Object {[int]$_.'Activity Instance Destination ID'})
   if($procs.Rows.Count -eq 1 -and $procs.Rows[0].Status -eq 'Completed' -and $ended.Count -eq $work.Rows.Count){break}
   Start-Sleep -Seconds 1
  }
  if($attempt -eq 15 -or $r.State -notin 'Finished','Cancelled' -or $r.LaunchedBy -ne $owner -or $procs.Rows[0].Originator -ne $r.LaunchedBy){throw "Check process state and origin for $instance."}
  $run=[ordered]@{number=$instance;record=[int]$r.RecordId;cycle=[int]$r.Cycle;state=$r.State;independent=($r.IndependentStage -isnot [DBNull]);decisions=@()}
  $expectedName=($trial.process -split '\\')[-1]
  foreach($row in @($procs.Rows)+@($activities.Rows)){
   if($row.'Process Instance ID' -ne $instance -or $row.'Process Name' -cne $expectedName -or $row.Folio -cne $procs.Rows[0].Folio -or
      $row.Status -notin 'Completed','Expired'){throw "Mismatched history for $instance."}
  }
  $expired=@($activities.Rows|Where-Object Status -eq 'Expired')
  for($j=0;$j -lt $ended.Count;$j++){
   $act=$ended[$j];$item=$work.Rows[$j];$expected=$item.Assignee
   if($item.TransferMode -isnot [DBNull]){$expected=$item.Alternate}
   if($act.'Final Action' -cne 'Confirm' -or $act.'Activity Display Name' -cne "$code.Review work" -or
      $act.Destination -ne $expected -or $expected -notin $owner,$peer -or
      ($item.Outcome -notin 'Reissued','Cancelled' -and ($item.DecidedBy -ne $expected -or $item.Outcome -ne $item.Decision))){
     throw "Task and business decision diverged in $instance."
   }
   if($item.TransferMode -eq 'Delegate' -and !@($expired|Where-Object {$_.'Activity Instance Destination ID' -eq $act.'Activity Instance Destination ID' -and $_.Destination -eq $item.Assignee}).Count){throw 'Delegation did not expire original work.'}
   $run.decisions+=@{work=[int]$item.WorkId;outcome=$item.Outcome;role=$item.Routing;transfer=[string]$item.TransferMode;actor=if($expected -eq $owner){'owner'}else{'peer'}}
  }
  $proof.instances+=$run
 }
 $proof|ConvertTo-Json -Depth 12|Out-File -LiteralPath $Output -Encoding utf8 -NoClobber
 "PASS $($runs.Rows.Count) native processes reconciled, including origins, task recipients, confirmations and final state."
}finally{
 foreach($service in @($cl,$wm)){if($service -and $service.Connection){$service.Connection.Close()}}
 $db.Dispose()
}
