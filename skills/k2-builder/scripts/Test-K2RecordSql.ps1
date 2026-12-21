#requires -Version 7.2
# Exercises generated procedures with artificial identity envelopes in a new, self-retiring database only.
[CmdletBinding()]
param([Parameter(Mandatory)][string]$Directory,[switch]$Confirm)
$ErrorActionPreference='Stop'
Set-StrictMode -Off
$dir=(Resolve-Path -LiteralPath $Directory).Path
$m=Get-Content -LiteralPath "$dir/data.json" -Raw|ConvertFrom-Json
$trial=Get-Content -LiteralPath "$dir/trial.json" -Raw|ConvertFrom-Json
$code=$trial.code
$slots=@(& "$PSScriptRoot/Get-K2StagePlan.ps1" -Brief "$dir/brief.json")
$expense=$trial.kind -ceq 'expense'
if(!$Confirm -or $code -cnotmatch '^[A-Z]{3,4}$' -or $trial.synthetic -ne $true -or !$m.k2.smartObjects.protectedService -or
 $m.database.server -ne 'localhost' -or $trial.kind -cnotin 'expense','investigation'){throw 'Confirm a generated local disposable SQL trial.'}
$sql=Get-Content -LiteralPath "$dir/application.sql" -Raw -Encoding utf8
if($sql -match '(?im)^\s*(USE\s|ALTER\s+DATABASE|DROP\s|CREATE\s+DATABASE|EXEC\s*\()'){throw 'Unexpected database command in local trial.'}
$catalog='K2Check_'+$code+'_'+[guid]::NewGuid().ToString('N')
if($catalog -cnotmatch '^K2Check_[A-Z]{3,4}_[a-f0-9]{32}$'){throw 'Invalid scratch database.'}
function Connect-Test([string]$database){
 $con=[System.Data.SqlClient.SqlConnection]::new("Server=localhost;Initial Catalog=$database;Integrated Security=True;Pooling=False;Application Name=K2 Qualification")
 $con.Open();return $con
}
function Run-Sql([string]$query,$db=$cn){
 $cmd=$db.CreateCommand()
 try{$cmd.CommandText=$query;$cmd.ExecuteScalar()}finally{$cmd.Dispose()}
}
function Check($success,$label){if(!$success){throw "Failed $label"}}
function Reject([scriptblock]$call,[string]$text){
 try{$null=& $call}catch{if($_.Exception.Message -match $text){return};throw}
 throw "Expected rejection $text"
}
function Role-Xml([string]$principal){
 if(!$principal){return '<values/>'}
 '<values><value>LAB:'+$principal+'</value></values>'
}
$rights=@{AccessOwn=(Role-Xml Alice);AccessReview=(Role-Xml Bob);AccessManage=(Role-Xml Alice)}
if($expense){$rights.AccessFinance=Role-Xml Bob}
function New-Call($db,[string]$name,[hashtable]$values,[string]$who='Alice'){
 $cmd=$db.CreateCommand();$cmd.CommandType='StoredProcedure';$cmd.CommandText="[$code].[$name]"
 $argsMap=$rights+@{Caller="LAB:$who"}+$values
 if($name -eq 'ChangeRecord' -and 'Superusers' -in $trial.roles){$argsMap.AccessPreview=Role-Xml Alice}
 if($name -eq 'Dispatch'){$argsMap.AccessEngine=Role-Xml Engine}
 foreach($key in $argsMap.Keys){
  if($null -ne $argsMap[$key]){[void]$cmd.Parameters.AddWithValue('@'+$key,[string]$argsMap[$key])}
 }
 return $cmd
}
function Invoke-Method([string]$name,[hashtable]$parameters,[string]$who='Alice'){
 $cmd=New-Call $cn $name $parameters $who
 try{
  $data=[System.Data.DataTable]::new()
  $reader=$cmd.ExecuteReader()
  try{$data.Load($reader)}finally{$reader.Dispose()}
  foreach($row in $data.Rows){foreach($mask in $data.Columns|Where-Object ColumnName -like 'Mask*'){
   Check ($row[$mask.ColumnName] -ceq '<values/>') 'roster mask'
  }}
  return ,$data
 }finally{$cmd.Dispose()}
}
function Change([string]$verb,[hashtable]$parameters=@{},[string]$who='Alice',[string]$request=[guid]::NewGuid().ToString()){
 $inputMap=$parameters.Clone()
 $inputMap.Verb=$verb
 $inputMap.RequestIn=$request
 if(!$inputMap.ContainsKey('KeyIn') -and $script:key -and $verb -notin 'New','OpenWork'){$inputMap.KeyIn=$script:key}
 if(!$inputMap.ContainsKey('VersionIn') -and $script:version){$inputMap.VersionIn=$script:version}
 $t=Invoke-Method ChangeRecord $inputMap $who
 Check ($t.Rows.Count -eq 1) "$verb scalar"
 $row=$t.Rows[0]
 $script:key=$row.RecordKey;$script:version=$row.VersionKey
 return $row
}
function Route($instance,[string]$launch,$prior=0,[string]$actor='Engine'){
 $t=Invoke-Method Dispatch @{LaunchRef=$launch;Signal=if($prior){'Confirm'}else{'Start'};InstanceNo=$instance;Origin='LAB:Alice';PriorWork=$prior} $actor
 Check ($t.Rows.Count -eq 1) 'dispatch result count'
 $row=$t.Rows[0]
 $null=Change Open
 return $row
}
function Count-Items([string]$table){Run-Sql "SELECT COUNT(*) FROM [$code].[$table]"}
$master=Connect-Test master
$created=$null;$cn=$null
try{
 $null=Run-Sql "CREATE DATABASE [$catalog]" $master
 $created=Run-Sql "SELECT service_broker_guid FROM sys.databases WHERE name=N'$catalog'" $master
 $cn=Connect-Test $catalog
 foreach($batch in [regex]::Split($sql,'(?im)^\s*GO\s*$')){if($batch.Trim()){$null=Run-Sql $batch}}
 $record=@{SubjectIn='Journey';TeamIn='Operations';DetailsIn='Synthetic review';PriorityIn='High';ReasonIn='Service impact'}
 $nonce=[guid]::NewGuid().ToString()
 Reject {Change Save @{SubjectIn='No details'}} 'field limits'
 Reject {Change Save @{SubjectIn='Incomplete';TeamIn='A';DetailsIn='B';PriorityIn='High'}} 'impact'
 Reject {Change Save $record Bob} 'own editable'
 $v=Change Save $record Alice $nonce
 $initial=$v.RecordKey
 $replay=Change Save ($record+@{KeyIn=$null;VersionIn=$null}) Alice $nonce
 Check ($replay.RecordKey -eq $initial -and (Count-Items Record) -eq 1) 'request replay'
 Reject {Change Save $record Alice $nonce} 'already used'
 Reject {Change Open @{} Bob} 'unavailable'
 Reject {Change Open @{} Chris} 'No application role'
 Check ((Invoke-Method Board @{} Bob).Rows.Count -eq 0 -and (Invoke-Method ByState @{} Bob).Rows.Count -eq 0) 'empty personalized totals'
 'PASS required and conditional intake, same and changed request, owner, unrelated user, dashboard'
 if($expense -and (Get-Content "$dir/brief.json" -Raw|ConvertFrom-Json).spendingReport){
  $mine=Invoke-Method Indicators @{} Alice
  $other=Invoke-Method Indicators @{} Bob
  Check ($mine.Rows.Count -eq 1 -and $mine.Rows[0].ClaimCount -eq 1 -and $mine.Rows[0].TotalAmount -ceq '0.00') 'owner-only summary'
  Check ($other.Rows.Count -eq 1 -and $other.Rows[0].ClaimCount -eq 0 -and $other.Rows[0].ApprovedAmount -ceq '0.00') 'empty authorized summary'
  Check ((Invoke-Method Indicators @{} Chris).Rows.Count -eq 0) 'no metrics without an application role'
  'PASS protected spending metrics, empty authorized and no-role results'
 }
 $versionBefore=$script:version
 $null=Change Comment @{NoteIn='Initial note'}
 Reject {Change Comment @{NoteIn='Stale note';VersionIn=$versionBefore}} 'Another user'
 $call=@{Verb='Comment';KeyIn=$script:key;VersionIn=$script:version;RequestIn=[guid]::NewGuid().ToString();NoteIn='Concurrent note'}
 $cn2=Connect-Test $catalog
 $a=New-Call $cn ChangeRecord $call
 $call.RequestIn=[guid]::NewGuid().ToString()
 $z=New-Call $cn2 ChangeRecord $call
 $wins=0;$conflicts=0
 try{
  $left=$a.ExecuteNonQueryAsync();$right=$z.ExecuteNonQueryAsync()
  foreach($pending in $left,$right){try{$null=$pending.GetAwaiter().GetResult();$wins++}catch{if($_.Exception.Message -notmatch 'Another user'){throw};$conflicts++}}
 }finally{$cn2.Dispose();$a.Dispose();$z.Dispose()}
 Check ($wins -eq 1 -and $conflicts -eq 1 -and (Run-Sql "SELECT COUNT(*) FROM [$code].History WHERE Note='Concurrent note'") -eq 1) 'competing writes'
 $null=Change Open
 'PASS concurrent writers, lost-response replay and stale revision'
 if($expense){
  Reject {Change Submit} 'expense line'
  $line=@{TypeIn='Train';TextIn='Journey';ValueIn='600.01';DateIn='2025-06-01'}
  foreach($amount in '0','1.001','-12','1e5','xyz'){
    $bad=$line.Clone();$bad.ValueIn=$amount
    Reject {Change AddLine $bad} 'positive amount'
  }
  $null=Change AddLine $line
  $line.ValueIn='101.22'
  $x=Change AddLine $line
  Check ($x.TotalDisplay -match '701.23$') 'exact decimal addition'
  $line.ValueIn='60.33'
  $null=Change EditLine ($line+@{ChildIn=2})
  $null=Change RemoveLine @{ChildIn=2}
  Reject {Change EditLine ($line+@{ChildIn=900})} 'Select a line'
  Check ((Run-Sql "SELECT Amount FROM [$code].Record WHERE RecordId=$script:key") -eq [decimal]::Parse('600.01',[Globalization.CultureInfo]::InvariantCulture)) 'line total'
  if(Run-Sql "SELECT Receipts FROM [$code].Policy"){Reject {Change Submit} 'supporting document'}
  'PASS exact line totals and dates, invalid amounts, parent binding and missing receipts'
 }else{
  $null=Change Invite @{TextIn='LAB:Bob'}
  Check ((Invoke-Method Board @{} Bob).Rows.Count -eq 1) 'participant grant'
  $member=(Invoke-Method People @{Parent=$script:key} Bob).Rows
  Check ($member.Count -eq 1 -and $member[0].Principal -eq 'LAB:Bob' -and !$member[0].RevokeSelection -and !$member[0].InviteSelection) 'participant sees self only without management actions'
  $manager=(Invoke-Method People @{Parent=$script:key}).Rows
  Check ($manager.Count -eq 1 -and $manager[0].RevokeSelection -and !$manager[0].InviteSelection) 'manager may remove only a current participant'
  $null=Change Revoke @{TextIn='LAB:Bob'}
  Check ((Invoke-Method Board @{} Bob).Rows.Count -eq 0) 'participant revoke'
  $x=Change Open
  $tomorrow=([datetime]$x.CalendarDate).AddDays(1).ToString('yyyy-MM-dd')
  $null=Change Calendar @{DateIn=$tomorrow;TextIn='Holiday';DefinitionIn=$x.DefinitionKey}
  'PASS participation and revocation, calendar'
 }
 $file='<file><name>report.txt</name><content>U3ludGhldGlj</content></file>'
 Reject {Change Attach @{TypeIn='Evidence';FileIn=$file.Replace('.txt','.exe')}} 'safe TXT'
 Reject {Change Attach @{TypeIn='Evidence';FileIn=$file.Replace('.txt','.pdf')}} 'type or size'
 Reject {Change Attach @{TypeIn='Evidence';FileIn=$file.Replace('U3ludGhldGlj','!')}} 'encoding'
 $null=Change Attach @{TypeIn='Evidence';FileIn=$file}
 $newFile=$file.Replace('U3ludGhldGlj','VXBkYXRlZA==')
 $null=Change ReviseFile @{ChildIn=1;FileIn=$newFile}
 Check ((Change Fetch @{ChildIn=1;FileVersionIn=1}).DownloadFile -ceq $file -and (Change Fetch @{ChildIn=1}).DownloadFile -ceq $newFile) 'versioned download'
 Reject {Change Fetch @{ChildIn=1} Bob} 'unavailable'
 $null=Change Attach @{TypeIn='Withdrawn';FileIn=$file.Replace('report','old')}
 $null=Change Withdraw @{ChildIn=2}
 Reject {Change Fetch @{ChildIn=2}} 'available document'
 'PASS two document versions, invalid type and content, withdrawal and unauthorized direct fetch'
 $rights.AccessReview=Role-Xml ''
 Reject {Change Submit} 'No eligible'
 Check ((Count-Items Stage) -eq 0 -and (Count-Items DispatchRun) -eq 0) 'stage rollback'
 $rights.AccessReview=Role-Xml Bob
 $x=Change Submit
 $launch=$x.LaunchTicket
 Check ((Change Resume).LaunchTicket -eq $launch) 'resume missing process'
 Reject {Route 10 $launch 0 Bob} 'service only'
 $first=Route 10 $launch
 $retry=Route 10 $launch
 $duplicate=Route 11 $launch
 Check ($first.WorkId -eq $retry.WorkId -and $duplicate.Finished -and (Count-Items Work) -eq 1) 'duplicate instance and retry'
 Reject {Change Resume} 'No unstarted'
 $next=Route 10 $launch $first.WorkId
 Check (!$next.Finished -and $next.WorkId -ne $first.WorkId) 'unprepared confirm'
 Reject {Change OpenWork @{WorkIn=$first.WorkId} Bob} 'unavailable'
 Reject {Change OpenWork @{WorkIn=$next.WorkId} Alice} 'unavailable'
 $null=Change OpenWork @{WorkIn=$next.WorkId} Bob
 $action=if($expense){'Approve'}else{'Complete'}
 $null=Change $action @{WorkIn=$next.WorkId} Bob
 $rights.AccessReview=Role-Xml Charlie
 $revoked=Route 10 $launch $next.WorkId
 Check (!$revoked.Finished -and $revoked.Assignee -eq 'LAB:Charlie') 'revocation at execution'
 $rights.AccessReview=Role-Xml Bob
 $current=Route 10 $launch $revoked.WorkId
 Check ($current.Assignee -eq 'LAB:Bob') 'reissue'
 'PASS transaction rollback, workflow identity, recovery, retry, duplicate process, direct Confirm and live role recheck'
 if($expense){
  Reject {Change Return @{WorkIn=$current.WorkId} Bob} 'reason'
  $null=Change Return @{WorkIn=$current.WorkId;NoteIn='Correct the amount'} Bob
  $returned=Route 10 $launch $current.WorkId
  Check ($returned.Finished -and (Change Open).RecordState -eq 'Changes requested') 'return'
  $record.SubjectIn='Corrected claim'
  $null=Change Save $record
  $x=Change Submit
  $launch=$x.LaunchTicket
  $job=Route 20 $launch
  $null=Change Approve @{WorkIn=$job.WorkId} Bob
  $next=Route 20 $launch $job.WorkId
  Check ((Run-Sql "SELECT TOP (1) Note FROM [$code].History WHERE ActionName='Approve' ORDER BY EventId DESC") -ceq $slots[0].caption) 'correct approval history'
  if(!$next.Finished){
   Check ((Change OpenWork @{WorkIn=$next.WorkId} Bob).CurrentTask -ceq $slots[1].caption) 'second approval'
   $null=Change Approve @{WorkIn=$next.WorkId} Bob
   $next=Route 20 $launch $next.WorkId
  }
  Check ($next.Finished -and (Change Open).RecordState -eq 'Approved') 'final approval'
  Reject {Change AddLine $line} 'not editable'
  'PASS return and resubmission, threshold routing, final approval and immutable claim'
 }else{
  $sample=& "$PSScriptRoot/Get-K2StageSamples.ps1" -Stages $slots
  $x=Change Open
  Reject {Change Define @{DefinitionIn=$x.DefinitionKey;TypeIn='Optional';TextIn=$slots[0].caption;ValueIn=1}} 'unique stage name'
  Reject {Change ResetDay @{DefinitionIn=$x.DefinitionKey}} 'No simulated'
  $null=Change Define @{DefinitionIn=$x.DefinitionKey;TypeIn='Required';TextIn=$sample.newReview;ValueIn=2}
  Reject {Change Define @{DefinitionIn=$x.DefinitionKey;TypeIn='Required';TextIn='Stale';ValueIn=2}} 'Reopen'
  Check ((Count-Items Stage) -eq 3 -and (Count-Items StageDefinition) -eq 4) 'snapshot'
  Reject {Change Insert @{TextIn=$sample.interview;ValueIn=1}} 'reason for changing'
  $null=Change Insert @{TextIn=$sample.interview;ValueIn=1;NoteIn='Speak to witnesses'}
  Reject {Change Insert @{TextIn=$sample.interview;ValueIn=2;NoteIn='Follow up'}} 'unique name'
  $null=Change Insert @{TextIn=$sample.visit;ValueIn=2;NoteIn='Inspect premises'}
  $null=Change MoveUp @{NoteIn='Visit before interview';ChildIn=(Run-Sql "SELECT StageId FROM [$code].Stage WHERE Caption=N'$($sample.visit)'")}
  Reject {Change AddWork @{TextIn=$sample.advice;ValueIn=1}} 'reason for changing'
  $extra=Change AddWork @{TextIn=$sample.advice;ValueIn=1;NoteIn='Obtain advice'}
  $other=Route 31 $extra.LaunchTicket
  $activeId=Run-Sql "SELECT StageId FROM [$code].Stage WHERE SourceDefinition=1 AND Cycle=1"
  Reject {Change Reminder @{ChildIn=$activeId}} 'due or overdue'
  $days=1+[int](Run-Sql "SELECT DATEDIFF(day,ActivatedAt,DueDate) FROM [$code].Stage WHERE StageId=$activeId")
  Check ($days -gt 1 -and $days -le 45) 'simulated deadline'
  $script:defVersion=$extra.DefinitionKey
  while($days -gt 0){
   $n=[math]::Min(30,$days)
   $shifted=Change AdvanceDay @{DefinitionIn=$script:defVersion;ValueIn=$n}
   $script:defVersion=$shifted.DefinitionKey
   $days-=$n
  }
  $null=Change Reminder @{ChildIn=$activeId}
  Reject {Change Reminder @{ChildIn=$activeId}} 'already been'
  $null=Change Escalate @{ChildIn=$activeId}
  Reject {Change ResetDay @{DefinitionIn=$script:defVersion} Bob} 'Manager'
  Reject {Change ResetDay @{DefinitionIn=$script:defVersion}} 'Complete the escalated work'
  $null=Change Complete @{WorkIn=$current.WorkId} Alice
  $next=Route 10 $launch $current.WorkId
  Check ((Run-Sql "SELECT TOP (1) Note FROM [$code].History WHERE ActionName='Complete' ORDER BY EventId DESC") -ceq $slots[0].caption) 'completed stage before transition'
  $null=Change ResetDay @{DefinitionIn=$script:defVersion}
  Check ((Run-Sql "SELECT DayShift FROM [$code].Policy") -eq 0) 'restored real date'
  Check ((Run-Sql "SELECT COUNT(*) FROM [$code].Record WHERE UpdatedAt>DATEADD(second,2,SYSUTCDATETIME())") -eq 0) 'no synthetic modification times'
  'PASS unique stages, plan reasons, deadline simulation and authorized reset'
  Check ((Change OpenWork @{WorkIn=$next.WorkId} Bob).CurrentTask -eq $sample.visit) 'reorder'
  foreach($label in $sample.interview,$slots[1].caption){
   $id0=Run-Sql "SELECT StageId FROM [$code].Stage WHERE Caption=N'$label'"
   $null=Change Skip @{ChildIn=$id0;NoteIn='Not required'}
  }
  $null=Change Complete @{WorkIn=$next.WorkId} Bob
  $close=Route 10 $launch $next.WorkId
  Reject {Change Complete @{WorkIn=$close.WorkId}} 'independent work'
  $null=Change Complete @{WorkIn=$other.WorkId} Bob
  $finish=Route 31 $extra.LaunchTicket $other.WorkId
  Check ($finish.Finished -and (Change Open).RecordState -eq 'In progress') 'ad hoc completion'
  Check ((Run-Sql "SELECT COUNT(*) FROM [$code].CaseActions($script:key,1,0) WHERE Verb='Cancel'") -eq 0) 'owner cannot cancel during manager closure'
  Check ((Run-Sql "SELECT COUNT(*) FROM [$code].CaseActions($script:key,0,1) WHERE Verb='Cancel'") -eq 1) 'manager can cancel during closure'
  $null=Change Complete @{WorkIn=$close.WorkId} Alice
  $end=Route 10 $launch $close.WorkId
  Check ($end.Finished -and (Change Open).RecordState -eq 'Closed') 'close'
  $null=Change Reopen @{NoteIn='Further evidence'}
  $x=Change Submit
  $repeat=Route 50 $x.LaunchTicket
  Check ((Run-Sql "SELECT COUNT(*) FROM [$code].Stage WHERE Cycle=2") -eq 4) 'next cycle snapshot'
  $null=Change Cancel @{NoteIn='Withdrawn'}
  Check ((Route 50 $x.LaunchTicket $repeat.WorkId).Finished -and (Change Open).RecordState -eq 'Cancelled') 'cancel'
  'PASS snapshot, insertion and ordering, due dates, reminders, escalation, optional and ad hoc work, closure, reopening and cancellation'
 }
 Check ((Run-Sql "SELECT COUNT(*) FROM [$code].Work WHERE ClosedAt IS NULL") -eq 0) 'open jobs'
 # Cross the previous silent 100-row boundary. This database is private to the generated procedure test.
 $null=Run-Sql @"
 ;WITH n AS (SELECT 1 AS i UNION ALL SELECT i+1 FROM n WHERE i<105)
 INSERT [$code].Record(OwnerFqn,Subject,Department,Details,Priority)
 SELECT N'LAB:Alice',CONCAT(N'Window ',RIGHT(CONCAT('000',i),3)),N'Loan inventory',N'Synthetic only',N'Normal' FROM n ORDER BY i
 OPTION(MAXRECURSION 105);
"@
 $all=(Invoke-Method Board @{SearchIn=' Loan inven '}).Rows
 Check ($all.Count -eq 105 -and $all[104].Subject -ceq 'Window 001') 'list beyond one hundred'
 $early=[int]$all[104].RecordId
 Check ((Invoke-Method Board @{SearchIn="$early"}).Rows.RecordId -contains $early) 'read oldest by key'
 Check ((Invoke-Method Board @{SearchIn='Window 103';StateIn='Draft'}).Rows.Count -eq 1 -and
    (Invoke-Method Board @{SearchIn='Window 103';StateIn='Approved'}).Rows.Count -eq 0) 'matching status and term'
 Check ((Invoke-Method Board @{SearchIn='Window 103'} Bob).Rows.Count -eq 0 -and
    (Invoke-Method Board @{SearchIn="$early"} Bob).Rows.Count -eq 0) 'unauthorized search'
 Check ((Invoke-Method Board @{SearchIn='%[_]'}).Rows.Count -eq 0) 'literal wildcard input'
 # Compare every displayed bucket with its caller-scoped detail read. Include
 # old records outside the first page and a second, restricted caller.
 foreach($dim in (& "$PSScriptRoot/../assets/records/dashboard.ps1")){
  foreach($who in 'Alice','Bob'){
   $rows=(Invoke-Method Board @{} $who).Rows
   $totals=(Invoke-Method $dim.report @{} $who).Rows
   $seen=0
   foreach($bucket in $totals){
    $choice=$bucket.($dim.field)
    $wanted=@($rows|Where-Object { $_.($dim.field) -ceq $choice }|ForEach-Object RecordId)
    $actual=(Invoke-Method Board @{($dim.input)=$choice} $who).Rows
    Check ($actual.Count -eq $bucket.Total -and $wanted.Count -gt 0 -and
      ($actual.RecordId -join ',') -ceq ($wanted -join ',')) "Drill mismatch on $($dim.field) for $who"
    $seen+=$actual.Count
   }
   Check ($seen -eq $rows.Count) "Unreachable $($dim.field) bucket"
  }
  Check ((Invoke-Method Board @{($dim.input)='__NoBucket__'}).Rows.Count -eq 0) "Unrecognized $($dim.input) expanded results"
 }
 Check ((Invoke-Method Board @{PriorityIn='Normal';SearchIn='Window 001'}).Rows.Count -eq 1 -and
        (Invoke-Method Board @{PriorityIn='Critical';SearchIn='Window 001'}).Rows.Count -eq 0 -and
        (Invoke-Method Board @{PriorityIn='Normal';SearchIn='Window 001'} Bob).Rows.Count -eq 0) 'priority, search and caller scope'
 'PASS every chart bucket matched visible record keys for two callers'
 'PASS 105 visible rows, oldest item by ID, subject, department, literal input, status and denial'
 if(!$expense){
  $fresh=$record+@{KeyIn=$null;VersionIn=$null}
  $before=Count-Items Record
  if((Get-Content "$dir/brief.json" -Raw|ConvertFrom-Json).requireDocument){
   Reject {Change SendCase $fresh} 'required supporting document'
   Reject {Change SendCase ($fresh+@{FileIn='<file><name>scnull</name><content>scnull</content></file>'})} 'required supporting document'
  }
  Reject {Change SendCase ($fresh+@{FileIn=$file.Replace('.txt','.exe')})} 'safe TXT'
  Check ((Count-Items Record) -eq $before) 'atomic rollback of incomplete intake'
  $fresh.FileIn=$file
  $fresh.SecondFileIn=$file.Replace('report.txt','invoice.txt')
  Reject {Change SendCase ($fresh+@{ThirdFileIn=$file.Replace('report.txt','bad.exe')})} 'safe TXT'
  Check ((Count-Items Record) -eq $before) 'failed third document rolled back the whole intake'
  $fresh.ThirdFileIn=$file.Replace('report.txt','notes.txt')
  $token=[guid]::NewGuid().ToString()
  $sent=Change SendCase $fresh Alice $token
  $again=Change SendCase $fresh Alice $token
  Check ($sent.RecordState -eq 'Submitted' -and $sent.LaunchTicket -and $sent.LaunchTicket -eq $again.LaunchTicket -and (Count-Items Record) -eq ($before+1)) 'one direct submission'
  Check ($sent.SessionLabel -like '*Submitter*Manager*' -and $sent.RecordSummary -like "$code-*Journey*") 'identity and case summary'
  Check ((Invoke-Method People @{Parent=$sent.RecordKey}).Rows.Count -eq 1 -and (Invoke-Method People @{Parent=$sent.RecordKey} Bob).Rows.Count -eq 0) 'scoped people lookup'
  Check ((Invoke-Method Files @{Parent=$sent.RecordKey}).Rows.Count -eq 3) 'all intake files persisted once'
  'PASS direct intake rollback, replay, file, caller context and manager lookup'
 }
 'PASS local database checks complete'
}finally{
 if($cn){$cn.Dispose()}
 try{
  if($created){
   $live=Run-Sql "SELECT service_broker_guid FROM sys.databases WHERE name=N'$catalog'" $master
   if($live -ne $created){throw 'Scratch database identity changed. Do not remove.'}
   $null=Run-Sql "DROP DATABASE [$catalog]" $master
   if((Run-Sql "SELECT COUNT(*) FROM sys.databases WHERE name=N'$catalog'" $master) -ne 0){throw 'Scratch database remains.'}
  }
 }finally{$master.Dispose()}
}
