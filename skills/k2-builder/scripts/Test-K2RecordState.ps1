#requires -Version 7.2
# Independent SQL checks on the generated application only. Never open the K2 database.
param([Parameter(Mandatory)][ValidateSet('Empty','Escalation','Verify','Retire')][string]$Operation,
 [Parameter(Mandatory)][string]$Manifest,[Parameter(Mandatory)][string]$Directory)
$ErrorActionPreference='Stop'
. "$PSScriptRoot/record-database.ps1"
try{
 $run=Get-Content -LiteralPath "$Directory/scenario.json" -Raw|ConvertFrom-Json
 if($run.code -cne $code -or $run.id -cnotmatch '^[0-9a-f]{8}$'){throw 'Expected the project test receipt.'}
 $expense=$trial.kind -eq 'expense'
 $owner=(Read-TrialFile role-Submitters).role.Users[0]
 $peer=(Read-TrialFile role-Reviewers).role.Users[0]
 $engine=(Read-TrialFile role-Engine).role.Users[0]
 $title="$code $($run.id) "+$(if($expense){'Site visit'}else{'Incident report'})
 $example=(Read-TrialFile brief).exampleCase
 if($example){$title=$example.subject}
 $evidence=[ordered]@{code=$code;id=$run.id;kind=$trial.kind;database=[string]$databaseKey;verified=@()}
 function Confirm-Check([string]$label,$actual,$expected){
  if($actual -is [DBNull] -or $null -eq $actual -or $actual -ne $expected){throw "Independent state mismatch for $label."}
  $evidence.verified+=@($label)
 }
 $tables=@('Policy','Holiday','StageDefinition','Record','ExpenseLine','Participant','Document','DocumentVersion','Stage','DispatchRun','Work','DispatchReceipt','ConfigurationLog','History','Notice','OperationReceipt')
 $sizes=[ordered]@{}
 foreach($table in $tables){$sizes[$table]=Read-TrialScalar "SELECT COUNT(*) FROM __APP__.[$table]"}
 Confirm-Check 'all tables inventoried' (Read-TrialScalar "SELECT COUNT(*) FROM sys.tables WHERE is_ms_shipped=0") $tables.Count
 $evidence.counts=$sizes
 $slots=@(& "$PSScriptRoot/Get-K2StagePlan.ps1" -Brief (Read-TrialFile brief))
 foreach($slot in $slots){
  $target=@{caption=$slot.caption;duration=$slot.days;role=$slot.role;optional=[int]$slot.optional;position=$slot.position}
  Confirm-Check "stage policy $($slot.key)" (Read-TrialScalar "SELECT COUNT(*) FROM __APP__.StageDefinition WHERE Caption=@caption AND Routing=@role AND SortOrder=@position AND DurationDays=@duration AND Skippable=@optional AND Active=1" $target) 1
 }
 if($Operation -eq 'Empty'){
  foreach($table in $tables|Where-Object {$_ -notin 'Policy','StageDefinition'}){Confirm-Check "empty $table" $sizes[$table] 0}
  Confirm-Check 'new project policy' (Read-TrialScalar 'SELECT DefinitionRevision FROM __APP__.Policy') 1
  Confirm-Check 'new identities' (Read-TrialScalar "SELECT COUNT(*) FROM sys.identity_columns WHERE last_value IS NOT NULL AND OBJECT_NAME(object_id)<>'StageDefinition'") 0
  'PASS new, empty trial.';return
 }
 $bind=@{user=$owner;peer=$peer;engine=$engine;title=$title;second=($title+' correction')}
 if($example){
  $labels=@('@title')
  for($i=0;$i -lt $example.drafts.Count;$i++){
   $labels+="@item$i"
   $bind["item$i"]=$example.drafts[$i].subject
  }
  $scope="SELECT COUNT(*) FROM __APP__.Record WHERE OwnerFqn<>@user OR Subject NOT IN ("+($labels -join ',')+')'
 }else{
  $scope="SELECT COUNT(*) FROM __APP__.Record WHERE OwnerFqn<>@user OR Subject NOT IN (@title,@second)"
 }
 Confirm-Check 'only test-owned records' (Read-TrialScalar $scope $bind) 0
 Confirm-Check 'only expected actors' (Read-TrialScalar "SELECT COUNT(*) FROM __APP__.History WHERE ActorFqn NOT IN (@user,@peer,@engine)" $bind) 0
 Confirm-Check 'authorized test writes' (Read-TrialScalar "SELECT COUNT(*) FROM __APP__.OperationReceipt WHERE Caller NOT IN (@user,@peer)" $bind) 0
 $ids=@((Read-TrialTable 'SELECT RecordId FROM __APP__.Record ORDER BY RecordId').Rows.RecordId)
 if(!$ids.Count){throw 'No records to verify.'}
 $firstId=[int]$ids[0]
 $secondId=[int]$ids[1]
 if($Operation -eq 'Escalation'){
  $work=Read-TrialScalar "SELECT w.WorkId FROM __APP__.Work w JOIN __APP__.Stage s ON s.StageId=w.StageId WHERE s.RecordId=$firstId AND w.Alternate=@user AND w.Assignee=@peer AND w.TransferMode='Escalate' AND w.ClosedAt IS NULL" $bind
  if($expense -or $work -lt 1){throw 'Missing manager decision.'}
  return [int]$work
 }
 Confirm-Check 'no unfinished work' (Read-TrialScalar 'SELECT COUNT(*) FROM __APP__.Work WHERE ClosedAt IS NULL OR Outcome IS NULL') 0
 Confirm-Check 'settled dispatch runs' (Read-TrialScalar "SELECT COUNT(*) FROM __APP__.DispatchRun WHERE State NOT IN ('Finished','Cancelled') OR InstanceNo IS NULL") 0
 Confirm-Check 'one intent and receipt per task' (Read-TrialScalar 'SELECT COUNT(*) FROM __APP__.DispatchReceipt WHERE PriorWork>0') $sizes.Work
 Confirm-Check 'one process per launch' (Read-TrialScalar 'SELECT COUNT(*) FROM __APP__.DispatchReceipt WHERE PriorWork=0') $sizes.DispatchRun
 Confirm-Check 'completed stage captions' (Read-TrialScalar @'
SELECT COUNT(*) FROM __APP__.Work w JOIN __APP__.Stage s ON w.StageId=s.StageId
 WHERE w.Outcome IN ('Approve','Return','Complete','Reject') AND NOT EXISTS (
 SELECT 1 FROM __APP__.History h WHERE h.RecordId=s.RecordId AND h.Cycle=s.Cycle AND h.ActionName=w.Outcome AND
 h.ActorFqn=w.DecidedBy AND h.Note IN (CONCAT(s.Caption,CASE WHEN NULLIF(w.DecisionNote,N'') IS NOT NULL THEN N'. '+w.DecisionNote ELSE N'' END),CONCAT(s.Caption,N' '+NCHAR(183)+N' ',ISNULL(w.DecisionNote,N''))))
'@) 0
 Confirm-Check 'one assignment notice per task' (Read-TrialScalar "SELECT COUNT(*) FROM __APP__.Work w JOIN __APP__.Notice n ON n.DistinctKey=CONCAT('Work/',w.WorkId) AND n.EventType='Assignment' AND n.Recipient=w.Assignee") $sizes.Work
 Confirm-Check 'only expected recipients' (Read-TrialScalar "SELECT COUNT(*) FROM __APP__.Notice WHERE Recipient NOT IN (@user,@peer)" $bind) 0
 Confirm-Check 'two retained versions' (Read-TrialScalar 'SELECT COUNT(*) FROM __APP__.DocumentVersion WHERE DocumentId=1') 2
 Confirm-Check 'withdrawn secondary file' (Read-TrialScalar "SELECT COUNT(*) FROM __APP__.Document WHERE DocumentId=2 AND Withdrawn=1 AND RecordId=$firstId") 1
 $versions=Read-TrialTable 'SELECT VersionNo,FileValue,ByteCount FROM __APP__.DocumentVersion WHERE DocumentId=1 ORDER BY VersionNo'
 foreach($v in $versions.Rows){
  [xml]$doc=$v.FileValue
  $bytes=[Convert]::FromBase64String($doc.file.content)
  $part=if($v.VersionNo -eq 1){'Receipt '}else{'Revised receipt '}
  Confirm-Check 'file metadata' $doc.file.name "Note-$($run.id).txt"
  Confirm-Check 'attachment length' $v.ByteCount $bytes.Length
  Confirm-Check 'stored bytes' ([Text.Encoding]::UTF8.GetString($bytes)) ($part+$run.id+[char]10)
 }
 if($expense){
  $low=[decimal]::Parse($run.lower,[cultureinfo]::InvariantCulture)
  Confirm-Check 'currency' (Read-TrialScalar 'SELECT Currency FROM __APP__.Policy') (Read-TrialFile brief).currency
  Confirm-Check 'threshold amount' (Read-TrialScalar 'SELECT ThresholdAmount FROM __APP__.Policy') ([decimal]::Parse((Read-TrialFile brief).financeFrom,[cultureinfo]::InvariantCulture))
  Confirm-Check 'two expense claims' $sizes.Record 2
  Confirm-Check 'claim total' (Read-TrialScalar "SELECT Amount FROM __APP__.Record WHERE RecordId=$firstId AND Status='Approved' AND Cycle=2") ([decimal]::Parse($run.total,[cultureinfo]::InvariantCulture))
  Confirm-Check 'correction and finance route' (Read-TrialScalar "SELECT COUNT(*) FROM __APP__.Stage WHERE RecordId=$firstId AND Cycle=2 AND Status='Completed' AND Routing IN ('Review','Finance')") 2
  Confirm-Check 'below or at threshold' (Read-TrialScalar "SELECT COUNT(*) FROM __APP__.Stage WHERE RecordId=$secondId AND Routing='Finance'") ([int]((Read-TrialScalar 'SELECT ThresholdAmount FROM __APP__.Policy') -le $low))
  Confirm-Check 'return, approval and rejection' (Read-TrialScalar "SELECT COUNT(*) FROM __APP__.Notice WHERE Recipient=@user AND EventType IN ('Approved','Rejected','Changes requested')" $bind) 3
  if((Read-TrialFile brief).spendingReport){
   Confirm-Check 'all visible amounts' (Read-TrialScalar 'SELECT SUM(Amount) FROM __APP__.Record') ($low+[decimal]::Parse($run.total,[cultureinfo]::InvariantCulture))
   Confirm-Check 'approved spending' (Read-TrialScalar "SELECT SUM(Amount) FROM __APP__.Record WHERE Status='Approved'") ([decimal]::Parse($run.total,[cultureinfo]::InvariantCulture))
  }
  Confirm-Check 'declined claim' (Read-TrialScalar "SELECT Amount FROM __APP__.Record WHERE RecordId=$secondId AND Status='Rejected'") $low
  Confirm-Check 'no self approval' (Read-TrialScalar 'SELECT COUNT(*) FROM __APP__.Work WHERE DecidedBy<>@peer OR DecidedBy IS NULL' $bind) 0
  Confirm-Check 'all line totals' (Read-TrialScalar 'SELECT COUNT(*) FROM __APP__.Record r WHERE r.Amount<>(SELECT ISNULL(SUM(Amount),0) FROM __APP__.ExpenseLine l WHERE l.RecordId=r.RecordId)') 0
  Confirm-Check 'line selection and removal' $sizes.ExpenseLine (1+$run.parts.Count)
  Confirm-Check 'process count' $sizes.DispatchRun 3
 }else{
  if($example){
   Confirm-Check 'sampled case count' $sizes.Record (1+$example.drafts.Count)
   $cases=@($example)+@($example.drafts)
   for($i=0;$i -lt $cases.Count;$i++){
    $item=$cases[$i]
    $argsCase=@{id=$ids[$i];name=$item.subject;details=$item.description;team=$item.department;user=$owner}
    $where=if(!$i){
     $argsCase.reason=$item.impact
     "Status='Cancelled' AND Priority='High' AND Justification=@reason AND Cycle=2"
    }else{"Status='Draft' AND Priority='Normal' AND Revision=1 AND Cycle=0"}
    $check="SELECT COUNT(*) FROM __APP__.Record WHERE RecordId=@id AND Subject=@name AND Department=@team AND Details=@details AND OwnerFqn=@user AND $where"
    Confirm-Check "sampled case $($i+1)" (Read-TrialScalar $check $argsCase) 1
   }
   Confirm-Check 'no draft stage or file' (Read-TrialScalar "SELECT (SELECT COUNT(*) FROM __APP__.Stage WHERE RecordId<>$firstId)+(SELECT COUNT(*) FROM __APP__.Document WHERE RecordId<>$firstId)") 0
  }else{Confirm-Check 'one case' $sizes.Record 1}
  $sample=& "$PSScriptRoot/Get-K2StageSamples.ps1" -Stages $slots
  Confirm-Check 'real business date restored' (Read-TrialScalar 'SELECT DayShift FROM __APP__.Policy') 0
  $advances=Read-TrialScalar "SELECT COUNT(*) FROM __APP__.ConfigurationLog WHERE Operation='AdvanceDay'"
  if($advances -lt 1){throw 'Expected an audited simulation.'}
  Confirm-Check 'bounded deadline simulation' (Read-TrialScalar "SELECT COUNT(*) FROM __APP__.ConfigurationLog WHERE Operation='ResetDay'") $advances
  Confirm-Check 'plan reasons recorded' (Read-TrialScalar "SELECT COUNT(*) FROM __APP__.History WHERE (ActionName='MoveUp' AND Note LIKE N'%[.·] Read prior records before optional follow-up') OR (ActionName='AddWork' AND Note LIKE N'%[.·] Seek independent advice') OR (ActionName='Insert' AND Note LIKE N'%[.·] Verify the site conditions')") 3
  Confirm-Check 'configured holiday' $sizes.Holiday 1
  Confirm-Check 'retired template retained by active snapshot' (Read-TrialScalar "SELECT COUNT(*) FROM __APP__.Stage s JOIN __APP__.StageDefinition d ON d.DefinitionId=s.SourceDefinition WHERE s.Caption=@template AND d.Active=0 AND s.Cycle=1 AND s.Status='Completed'" @{template=$sample.template}) 1
  Confirm-Check 'first cycle' (Read-TrialScalar 'SELECT COUNT(*) FROM __APP__.Stage WHERE Cycle=1') 6
  Confirm-Check 'next cycle' (Read-TrialScalar "SELECT COUNT(*) FROM __APP__.Stage WHERE Cycle=2 AND Status='Cancelled'") 3
  Confirm-Check 'working-day deadline' (Read-TrialScalar "SELECT COUNT(*) FROM __APP__.Stage WHERE SourceDefinition=1 AND Cycle=1 AND DueDate=__APP__.BusinessDue(ActivatedAt,DurationDays) AND DueDate>(SELECT MIN(BusinessDate) FROM __APP__.Holiday)") 1
  Confirm-Check 'independent work' (Read-TrialScalar "SELECT COUNT(*) FROM __APP__.Stage WHERE Independent=1 AND Status='Completed'") 1
  Confirm-Check 'reissue after direct Confirm' (Read-TrialScalar "SELECT COUNT(*) FROM __APP__.Work WHERE Outcome='Reissued'") 1
  Confirm-Check 'delegation, redirect and escalation with decisions' (Read-TrialScalar "SELECT COUNT(DISTINCT TransferMode) FROM __APP__.Work WHERE Outcome='Complete' AND DecidedBy=@user AND Assignee=@peer" $bind) 3
  Confirm-Check 'one reminder' (Read-TrialScalar "SELECT COUNT(*) FROM __APP__.Notice WHERE EventType='Reminder' AND Recipient=@peer" $bind) 1
  Confirm-Check 'manager escalation' (Read-TrialScalar "SELECT COUNT(*) FROM __APP__.Notice WHERE EventType='Escalate' AND Recipient=@user" $bind) 1
  Confirm-Check 'removed participant' $sizes.Participant 0
  Confirm-Check 'authorized comment only' (Read-TrialScalar "SELECT COUNT(*) FROM __APP__.History WHERE ActionName='Comment' AND ActorFqn=@peer" $bind) 1
  Confirm-Check 'lifecycle' (Read-TrialScalar "SELECT COUNT(DISTINCT ActionName) FROM __APP__.History WHERE ActionName IN ('Skip','MoveUp','Insert','AddWork','Reopen','Cancel','Invite','Revoke')") 8
  Confirm-Check 'workflow cycles' $sizes.DispatchRun 3
 }
 $evidence.revisions=@((Read-TrialTable 'SELECT Revision FROM __APP__.Record ORDER BY RecordId').Rows.Revision)
 $evidence.instances=@((Read-TrialTable 'SELECT InstanceNo FROM __APP__.DispatchRun ORDER BY InstanceNo').Rows.InstanceNo)
 $file="$Directory/state.json"
 if($Operation -eq 'Retire'){
  $prior=Get-Content -LiteralPath $file -Raw|ConvertFrom-Json
  if(($prior|ConvertTo-Json -Depth 16 -Compress) -cne ($evidence|ConvertTo-Json -Depth 16 -Compress)){throw 'Trial state differs from the last verified inventory. Inspect before cleanup.'}
 }else{$evidence|ConvertTo-Json -Depth 16|Out-File -LiteralPath $file -NoClobber -Encoding utf8}
 "PASS $($evidence.verified.Count) independent stored-state checks."
}finally{$db.Dispose()}
