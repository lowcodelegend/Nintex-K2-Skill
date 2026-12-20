# Disposable local sandbox. One case, originator tasks, no notifications. Do not point this runner at production.
param([Parameter(Mandatory)][string]$Manifest,[Parameter(Mandatory)][ValidateSet('Initialize','Insert','Complete','AdHoc','Verify','Clear')][string]$Operation,
 [int]$ExpectedRevision,[string]$Confirmation)
$ErrorActionPreference='Stop'
if($PSVersionTable.PSEdition -eq 'Core'){
 & powershell.exe -NoProfile -NonInteractive -File $PSCommandPath $Manifest $Operation $ExpectedRevision $Confirmation
 if($LASTEXITCODE){throw 'Inspect the case checkpoint before retry.'}
 return
}
if($Operation -ne 'Verify' -and $Confirmation -cne 'confirm'){throw 'Mutation requires confirm.'}
. "$PSScriptRoot/case-connection.ps1"
$code=$m.code
if($m.synthetic -isnot [bool] -or $code -cnotmatch '^[A-Z]{3,4}$' -or $m.synthetic -ne $true -or $k.host -notin 'localhost','127.0.0.1',$env:COMPUTERNAME){throw 'Use only the local synthetic fixture.'}
$actor=if($k.integrated){[Security.Principal.WindowsIdentity]::GetCurrent().Name}elseif($k.domain){"$($k.domain)\$($k.userName)"}else{$k.userName}
if($m.startUser -ne ($k.securityLabel+':'+$actor)){throw 'Unexpected coordinator account.'}
if(($m.definitions.key -join ',') -cne 'Review,Advice,Close,Followup'){throw 'Unexpected stage definitions.'}
foreach($def in $m.definitions){
 if($def.key -cnotin 'Review','Advice','Close','Followup' -or $def.workflow -cne "$code.Investigations WFs\$code.$($def.key)"){throw 'Unexpected process.'}
}
foreach($lib in 'SmartObjects.Client','Workflow.Client','Workflow.Management'){[void][Reflection.Assembly]::LoadFrom("$bin/SourceCode.$lib.dll")}
$api=New-Object SourceCode.SmartObjects.Client.SmartObjectClientServer
$engine=New-Object SourceCode.Workflow.Client.Connection
$manager=New-Object SourceCode.Workflow.Management.WorkflowManagementServer
$ledger=$path+'.journal.json'
$lock=New-Object System.Threading.Mutex($false,"Local\K2SyntheticStage$code")
if(!$lock.WaitOne(0)){throw 'Another writer is active.'}
function Save-Checkpoint {
 $temp=$ledger+'.tmp'
 [IO.File]::WriteAllText($temp,($journal|ConvertTo-Json -Depth 30))
 if(Test-Path -LiteralPath $ledger){[IO.File]::Replace($temp,$ledger,$ledger+'.bak')}else{[IO.File]::Move($temp,$ledger)}
}
function New-ObjectCall($entity,$method,$values){
 $obj=$api.GetSmartObject($code+'_'+$entity)
 $obj.MethodToExecute=$method
 foreach($key in $values.Keys){$obj.Properties[$key].Value=[string]$values[$key]}
 $obj
}
function List-Rows($entity){
 $table=$api.ExecuteListDataTable((New-ObjectCall $entity GetList @{}))
 foreach($row in $table.Rows){$row}
}
function Write-ObjectRow($entity,$values){
 $idName=$entity+'Id'
 if($values.ContainsKey($idName)){
  if(!@($journal.created|Where-Object {$_.entity -eq $entity -and $_.id -eq $values[$idName]}).Count){throw 'Unknown update key.'}
  $null=$api.ExecuteScalar((New-ObjectCall $entity Save $values))
 }else{
  $result=$api.ExecuteScalar((New-ObjectCall $entity Create $values))
  $id=[int]$result.Properties[$idName].Value
  if(!$id){throw "No $entity identity."}
  $journal.created+=@([pscustomobject]@{entity=$entity;id=$id})
  Save-Checkpoint
  $id
 }
}
function Add-Event($label,$detail){
 $null=Write-ObjectRow Event @{RecordId=$journal.caseId;Action=$label;ActorFqn='TEST:coordinator';OccurredAt=[datetime]::UtcNow.ToString('s');Outcome=$detail}
}
function Get-Task($stage){
 $tasks=@($engine.OpenWorklist()|Where-Object {$_.ProcessInstance.FullName -ceq $stage.workflow -and $_.ProcessInstance.ID -eq $stage.processId -and $_.ProcessInstance.Folio -ceq $stage.folio})
 if($tasks.Count -ne 1){throw 'Missing or ambiguous bound task. Never restart on uncertainty.'}
 $tasks[0]
}
function Start-Stage($stage){
 if($stage.processId -or $stage.folio){throw 'Stage already reserved.'}
 $stage|Add-Member folio "$code case $($journal.caseId) $($stage.id) $($journal.run)" -Force
 Save-Checkpoint
 $instance=$engine.CreateProcessInstance($stage.workflow)
 $instance.Folio=$stage.folio
 $instance.DataFields['RequestId'].Value=[string]$journal.caseId
 $engine.StartProcessInstance($instance,$true)
 $active=@($manager.GetProcessInstancesAll($stage.workflow,'','')|Where-Object Folio -ceq $stage.folio)
 if($active.Count -ne 1){throw 'Uncertain process start. Inspect folio.'}
 $number=[int]$active[0].ID
 if(!$number){$number=[int]$active[0].ProcInstID}
 if(!$number){throw 'No process identity.'}
 $stage|Add-Member processId $number -Force
 $stage|Add-Member started ([datetime]::UtcNow.ToString('s')) -Force
 Save-Checkpoint
 $null=Get-Task $stage
 Add-Event 'Started' "$($stage.definition) #$number"
}
function Complete-Stage($stage){
 $task=Get-Task $stage
 $item=$engine.OpenWorklistItem($task.SerialNumber)
 if(!$item.Actions['Complete']){throw 'No expected outcome.'}
 $item.Actions['Complete'].Execute()
 for($retry=0;$retry -lt 15;$retry++){
  $finished=$true
  foreach($kind in 'Process_Instance','Activity_Instance_Destination'){
   $o=$api.GetSmartObject($kind);$o.MethodToExecute='List'
   $o.Properties['ProcessInstanceID'].Value=[string]$stage.processId
   $t=$api.ExecuteListDataTable($o)
   if(!$t.Rows.Count){$finished=$false;break}
   if($t.Rows.Count -ne 1){throw 'Ambiguous workflow evidence.'}
   $row=$t.Rows[0]
   if($row.Status -ne 'Completed'){$finished=$false;break}
   if($row.Folio -cne $stage.folio -or $row.'Process Instance ID' -ne $stage.processId -or $row.'Process Name' -cne "$code.$($stage.definition)"){throw 'Process mismatch.'}
   if($kind -eq 'Process_Instance' -and $row.Originator -ne $m.startUser){throw 'Unexpected originator.'}
   if($kind -eq 'Activity_Instance_Destination' -and ($row.Destination -ne $m.startUser -or $row.'Final Action' -cne 'Complete' -or $row.'Activity Display Name' -cne "$code.Perform $($stage.definition)")){throw 'Unexpected task outcome.'}
  }
  if($finished){break}
  Start-Sleep -Seconds 1
 }
 if(!$finished){throw 'Missing completed history. Reconcile before continuing.'}
 Add-Event 'Completed' "$($stage.definition) #$($stage.processId)"
}
function Sync-Case {
 foreach($stage in $journal.instances){
  $definition=$journal.definitions|Where-Object key -ceq $stage.definition
  $values=@{RecordId=$journal.caseId;StageDefinitionId=$definition.rowId;Label=$stage.definition;Sequence=$stage.sequence;WorkflowName=$stage.workflow;ResponsibleRole=$stage.role;Status=$stage.status}
  if($stage.rowId){$values.StageInstanceId=$stage.rowId}
  if($stage.processId){$values.ProcessId=$stage.processId;$values.StartedAt=$stage.started}
  if($stage.outcome){$values.Outcome=$stage.outcome;$values.CompletedAt=$stage.completed}
  if(!$stage.rowId){
   $values.OperationId=[guid]::NewGuid().ToString()
   $stage|Add-Member rowId (Write-ObjectRow StageInstance $values)
   Save-Checkpoint
  }else{Write-ObjectRow StageInstance $values}
 }
 $current=$journal.instances|Where-Object status -eq Active
 $status=if($current){$current.definition}else{'Closed'}
 Write-ObjectRow Record @{RecordId=$journal.caseId;Title='Synthetic investigation';Reference=$journal.run;Severity='Standard';Status=$status}
}
function Assert-Snapshot {
 $stored=@(List-Rows StageInstance)
 if($stored.Count -ne $journal.instances.Count){throw 'Unexpected stage count.'}
 foreach($stage in $journal.instances){
  $row=$stored|Where-Object StageInstanceId -eq $stage.rowId
  if(!$row -or $row.RecordId -ne $journal.caseId -or $row.Sequence -ne $stage.sequence -or $row.Status -cne $stage.status -or $row.WorkflowName -cne $stage.workflow -or ($stage.processId -and $row.ProcessId -ne $stage.processId)){throw 'SmartBox stage mismatch.'}
  if($stage.status -eq 'Active'){$null=Get-Task $stage}
  if($stage.outcome -and $row.Outcome -cne $stage.outcome){throw 'Unexpected stage outcome.'}
 }
 $record=@(List-Rows Record)
 $current=$journal.instances|Where-Object status -eq Active
 $expected=if($current){$current.definition}else{'Closed'}
 if($record.Count -ne 1 -or $record[0].RecordId -ne $journal.caseId -or $record[0].Status -cne $expected -or $record[0].Reference -ne $journal.run){throw 'Case mismatch.'}
}
try{
 Open-K2Service $api
 Open-K2Service $manager
 $c.Port=$k.workflowPort
 $engine.Open($k.host,$c.ToString())
 $entities='Record','StageDefinition','StageInstance','Comment','Document','Event','Participant','TaskLink'
 $resolver="$PSScriptRoot/Resolve-K2Stage.ps1"
 if($Operation -eq 'Initialize'){
  if((Test-Path -LiteralPath $ledger) -or $ExpectedRevision -ne 0){throw 'Use an empty fixture.'}
  foreach($entity in $entities){if(@(List-Rows $entity).Count){throw "Existing $entity rows."}}
  $journal=[pscustomobject]@{run=[guid]::NewGuid().ToString();caseId=0;mode='dynamic';instances=@();definitions=$m.definitions;created=@();revision=0;pending='Initialize';ended=$false}
  Save-Checkpoint
  $journal.caseId=Write-ObjectRow Record @{Title='Synthetic investigation';Reference=$journal.run;Status='New';Severity='Standard'}
  $n=0
  foreach($def in $journal.definitions){
   $def|Add-Member rowId (Write-ObjectRow StageDefinition @{Label=$def.key;Sequence=(++$n);WorkflowName=$def.workflow;ResponsibleRole=$def.role;TargetDays=3;Optional=$def.onDemand})
  }
  $null=Write-ObjectRow Comment @{RecordId=$journal.caseId;Body='Check supporting evidence';AuthorFqn='TEST:coordinator';CreatedAt=[datetime]::UtcNow.ToString('s')}
  $null=Write-ObjectRow Participant @{RecordId=$journal.caseId;ParticipantFqn='TEST:participant';Relationship='Observer'}
  $file='<file><name>evidence.txt</name><content>U3ludGhldGlj</content></file>'
  $fileId=Write-ObjectRow Document @{RecordId=$journal.caseId;FileName='evidence.txt';Status='Test';OperationId=[guid]::NewGuid();Content=$file}
  $read=$api.ExecuteScalar((New-ObjectCall Document Load @{DocumentId=$fileId}))
  if($read.Properties['Content'].Value -notmatch 'U3ludGhldGlj'){throw 'File round trip failed.'}
  $journal=& $resolver $journal @{caseId=$journal.caseId;revision=0;action='Initialize'}
 }else{
  $journal=Get-Content -LiteralPath $ledger -Raw -Encoding UTF8|ConvertFrom-Json
  if($journal.pending -or $ExpectedRevision -ne $journal.revision){throw 'Interrupted or stale request. Inspect checkpoint.'}
  Assert-Snapshot
  $active=$journal.instances|Where-Object status -eq Active
  if($Operation -eq 'Verify'){Write-Output "Stage snapshot verified at revision $ExpectedRevision";return}
  if($Operation -eq 'Clear'){
   if(!$journal.ended){throw 'Complete running work first.'}
   foreach($entity in $entities){
    foreach($row in @(List-Rows $entity)){
     if(!@($journal.created|Where-Object {$_.entity -eq $entity -and $_.id -eq $row.($entity+'Id')}).Count){throw 'Unexpected rows. Refusing cleanup.'}
    }
   }
   foreach($entry in @($journal.created|Sort-Object {$_.entity -eq 'Record'})){
    $values=@{};$values[$entry.entity+'Id']=$entry.id
    $null=$api.ExecuteScalar((New-ObjectCall $entry.entity Delete $values))
   }
   foreach($entity in $entities){if(@(List-Rows $entity).Count){throw "Remaining $entity data."}}
   Write-Output 'Removed tracked fixture rows.';return
  }
  if(!$active){throw 'Already closed.'}
  if($Operation -eq 'Insert'){
   $journal=& $resolver $journal @{caseId=$journal.caseId;revision=$ExpectedRevision;action='Insert';after=$active.id;definition='Advice';id='extra';actor='TEST:coordinator';reason='Legal opinion'}
   $journal.pending='Insert';Save-Checkpoint
   Add-Event 'Inserted' 'Legal opinion'
  }elseif($Operation -eq 'AdHoc'){
   if($journal.extraTask){throw 'Already created.'}
   $journal.pending='AdHoc'
   $stage=[pscustomobject]@{workflow=($journal.definitions|Where-Object key -eq Followup).workflow;id='Independent';definition='Followup'}
   $journal|Add-Member extraTask $stage
   Start-Stage $stage
   $link=Write-ObjectRow TaskLink @{RecordId=$journal.caseId;AssignedTo='TEST:coordinator';ProcessId=$stage.processId}
   Complete-Stage $stage
   Write-ObjectRow TaskLink @{TaskLinkId=$link;RecordId=$journal.caseId;AssignedTo='TEST:coordinator';ProcessId=$stage.processId;Outcome='Complete'}
   $journal.revision++
  }elseif($Operation -eq 'Complete'){
   $journal.pending='Complete';Save-Checkpoint
   Complete-Stage $active
   $active|Add-Member completed ([datetime]::UtcNow.ToString('s')) -Force
   $journal=& $resolver $journal @{caseId=$journal.caseId;revision=$ExpectedRevision;action='Complete';id=$active.id;outcome='Complete'}
  }
 }
 $active=$journal.instances|Where-Object status -eq Active
 if($active -and !$active.processId){Start-Stage $active}
 Sync-Case
 Assert-Snapshot
 $journal.pending=$null;Save-Checkpoint
 Write-Output "Revision $($journal.revision), stage $($active.definition), closed=$($journal.ended), checked $($journal.instances.Count) stage rows"
}finally{
 $lock.ReleaseMutex();$lock.Dispose()
 if($engine){$engine.Close()}
 foreach($conn in $api.Connection,$manager.Connection){if($conn){$conn.Close()}}
}
