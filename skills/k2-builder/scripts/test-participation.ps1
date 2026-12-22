# Contract checks run offline. Add -SqlServer to run the generated rules in session-local objects in tempdb.
param([string]$SqlServer)
$ErrorActionPreference='Stop'
Set-StrictMode -Off
$check="$PSScriptRoot/Test-K2DataAccess.ps1"
$render="$PSScriptRoot/New-K2ParticipationSql.ps1"
$dir=Join-Path ([IO.Path]::GetTempPath()) ('k2-participation-'+[guid]::NewGuid())
[void][IO.Directory]::CreateDirectory($dir)
$path=Join-Path $dir 'k2-data-access.json'
$sqlFile=Join-Path $dir 'test.sql'
function Save($doc){$doc|ConvertTo-Json -Depth 30|Set-Content -LiteralPath $path -Encoding UTF8}
function Reject([scriptblock]$Run,[string]$Reason){
 try{& $Run|Out-Null}catch{if($_.Exception.Message -notlike "*$Reason*"){throw};return}
 throw "Accepted invalid participation. Expected $Reason"
}
# Two unrelated processes. Permits exercise exclusion and different people, batches the other options.
$source=@'
{"schemaVersion":1,"code":"DEMO","roles":["Officers","Leads"],"objects":[
 {"name":"DEMO_Permit","store":"SQL","serviceObject":"Permit","key":"Id","scope":"all","boundary":"ProtectedService",
  "operations":[{"method":"List","action":"read","allow":["Officers"],"caller":"Caller"}]},
 {"name":"DEMO_Batch","store":"SQL","serviceObject":"Batch","key":"Id","scope":"all","boundary":"ProtectedService",
  "operations":[{"method":"List","action":"read","allow":["Officers"],"caller":"Caller"}]},
 {"name":"DEMO_Site","store":"SmartBox","key":"Id","scope":"all","boundary":"Shared",
  "operations":[{"method":"GetList","action":"read","allow":["Authenticated"]}]}],
 "participation":[
 {"object":"DEMO_Permit","steps":["Survey","Decide"],"relations":{"applicant":"DEMO_Permit.ApplicantFqn"},
  "whenNoneEligible":"fallback","fallback":"Leads","rules":[
  {"name":"survey-not-decide","kind":"different","steps":["Survey","Decide"]},
  {"name":"no-own-permit","kind":"exclude","relations":["applicant"],"steps":["Survey","Decide"],"applies":["view","assign","act"]}]},
 {"object":"DEMO_Batch","steps":["Mix","Test","Release"],"rules":[
  {"name":"mixer-tests","kind":"same","steps":["Mix","Test"],"span":"round"},
  {"name":"fresh-release","kind":"different","steps":["Release"],"repeat":"block"}]}]}
'@
try{
 $valid=$source|ConvertFrom-Json
 Save $valid
 & $check $path -Quiet
 foreach($case in @(
  @({param($x) $x.participation[0].object='DEMO_Site'},'ProtectedService'),
  @({param($x) $x.participation[0].object='DEMO_Missing'},'Unclassified'),
  @({param($x) $x.participation[1].object='DEMO_Permit'},'duplicate'),
  @({param($x) $x.participation[0].steps=@('Survey','survey')},'unique business steps'),
  @({param($x) $x.participation[0].fallback='Nobody'},'declared role'),
  @({param($x) $x.participation[0].whenNoneEligible='hold'},'Choose hold'),
  @({param($x) $x.participation[0].relations.applicant='DEMO_Site.Owner'},'server-maintained'),
  @({param($x) $x.participation[0].relations|Add-Member agent 'DEMO_Permit.AgentFqn'},'unused relations'),
  @({param($x) $x.participation[0].rules[0].kind='other'},'different, same or exclude'),
  @({param($x) $x.participation[0].rules[0].steps=@('Survey','Close')},'Undeclared step'),
  @({param($x) $x.participation[0].rules[0].steps=@('Survey')},'at least two steps'),
  @({param($x) $x.participation[0].rules[0]|Add-Member applies @('assign')},'outlive'),
  @({param($x) $x.participation[0].rules[0]|Add-Member applies @('view')},'restrict viewing'),
  @({param($x) $x.participation[0].rules[0]|Add-Member span 'week'},'span or repeat'),
  @({param($x) $x.participation[0].rules[1].relations=@('agent')},'declared relations'),
  @({param($x) $x.participation[0].rules[1].applies=@('view')},'whole record'),
  @({param($x) $x.participation[0].rules[1]|Add-Member span 'round'},'Omit span'),
  @({param($x) $x.participation[1].rules[1].steps=@('Mix','Test')},'Contradictory'),
  @({param($x) $x.participation[1].rules[1]|Add-Member span 'round'},'across the record')
 )){
  $x=$source|ConvertFrom-Json
  & $case[0] $x
  Save $x
  Reject {& $check $path -Quiet} $case[1]
 }
 $x=$source|ConvertFrom-Json
 $x.PSObject.Properties.Remove('participation')
 Save $x
 & $check $path -Quiet
 Reject {& $render $path} 'no participation'
 Save $valid
 if((& $render $path) -notmatch 'CREATE PROCEDURE \[DEMO\]\.AssignParticipant'){throw 'Expected project schema.'}
 $live='SQL not run'
 if($SqlServer){
  $sql=(& $render $path -Prefix '#')+@'
CREATE PROCEDURE #Expect @Sql nvarchar(max), @Number int AS
BEGIN
  DECLARE @Seen int=0;
  BEGIN TRY EXEC(@Sql); END TRY BEGIN CATCH SET @Seen=ERROR_NUMBER(); IF @@TRANCOUNT>0 ROLLBACK; END CATCH
  IF @Seen<>@Number BEGIN DECLARE @M nvarchar(400)=CONCAT('Expected ',@Number,' got ',@Seen,' for ',LEFT(@Sql,200)); THROW 51999,@M,1; END
END
GO
CREATE PROCEDURE #Assign @S nvarchar(128),@Id bigint,@R int,@Step nvarchar(60),@C nvarchar(max),@Want nvarchar(256),@WantOutcome varchar(8)='Assigned',@Replaces bigint=NULL,@Fallback bit=0,@Work bigint=NULL OUTPUT AS
BEGIN
  DECLARE @O varchar(8),@P nvarchar(256),@B nvarchar(60),@F nvarchar(128);
  EXEC #AssignParticipant @S,@Id,@R,@Step,@C,@Replaces,@Fallback,@Work OUTPUT,@O OUTPUT,@P OUTPUT,@B OUTPUT,@F OUTPUT;
  IF @O<>@WantOutcome OR ISNULL(@P,'')<>ISNULL(@Want,'') OR (@O='Fallback' AND @F<>'DEMO.Leads') OR (@O='Hold' AND @F IS NOT NULL)
  BEGIN DECLARE @M nvarchar(400)=CONCAT(@S,' ',@Step,' round ',@R,' gave ',@O,' ',@P,' ',@B); THROW 51999,@M,1; END
END
GO
SET NOCOUNT ON;
DECLARE @W bigint,@W2 bigint,@Rule nvarchar(60);
INSERT #RecordRelation VALUES('DEMO_Permit',1,'applicant','K2:Ann');
-- Exclusion ignores case. The next eligible candidate is chosen.
EXEC #Assign 'DEMO_Permit',1,1,'Survey','["K2:ANN","K2:Bob"]','K2:Bob',@Work=@W OUTPUT;
EXEC #CheckParticipation 'DEMO_Permit',1,NULL,NULL,'K2:ann','view',@Rule OUTPUT;
IF ISNULL(@Rule,'')<>'no-own-permit' THROW 51999,'Excluded viewer allowed',1;
EXEC #CheckParticipation 'DEMO_Permit',2,NULL,NULL,'K2:Ann','view',@Rule OUTPUT;
IF @Rule IS NOT NULL THROW 51999,'Exclusion leaked to another record',1;
EXEC #CheckParticipation 'DEMO_Permit',1,NULL,NULL,'K2:Bob','view',@Rule OUTPUT;
IF @Rule IS NOT NULL THROW 51999,'Different people rule restricted viewing',1;
BEGIN TRAN; EXEC #RecordParticipantAction @W,'K2:Bob'; COMMIT;
EXEC #Assign 'DEMO_Permit',1,2,'Decide','["K2:Bob"]',NULL,'Fallback';
EXEC #Assign 'DEMO_Permit',1,2,'Decide','["K2:Bob"]',NULL,'Hold',@Fallback=1;
EXEC #Assign 'DEMO_Permit',1,1,'Decide','["K2:Bob","K2:Cat"]','K2:Cat',@Work=@W OUTPUT;
-- A failed reassignment keeps the current assignee. A successful one frees them.
EXEC #Assign 'DEMO_Permit',1,1,'Decide','["K2:Bob","K2:cat"]',NULL,'Fallback',@Replaces=@W;
IF NOT EXISTS(SELECT 1 FROM #RecordWork WHERE WorkId=@W AND Status='Assigned') THROW 51999,'Lost assignee',1;
EXEC #Assign 'DEMO_Permit',1,1,'Decide','["K2:Dan"]','K2:Dan',@Replaces=@W,@Work=@W2 OUTPUT;
DECLARE @Q nvarchar(max)=CONCAT('BEGIN TRAN; EXEC #RecordParticipantAction ',@W,',''K2:Cat''; COMMIT;');
EXEC #Expect @Q,51014;
-- Someone else cannot act, and a relation added after assignment still blocks action.
SET @Q=CONCAT('BEGIN TRAN; EXEC #RecordParticipantAction ',@W2,',''K2:Eve''; COMMIT;'); EXEC #Expect @Q,51014;
INSERT #RecordRelation VALUES('DEMO_Permit',1,'applicant','K2:Dan');
SET @Q=CONCAT('BEGIN TRAN; EXEC #RecordParticipantAction ',@W2,',''K2:Dan''; COMMIT;'); EXEC #Expect @Q,51015;
SET @Q=CONCAT('EXEC #RecordParticipantAction ',@W2,',''K2:Dan'';'); EXEC #Expect @Q,51012;
-- Same person within a round, a fresh person for a repeated step, and hold by default.
EXEC #Assign 'DEMO_Batch',1,1,'Mix','["K2:Ann"]','K2:Ann';
EXEC #Assign 'DEMO_Batch',1,1,'Test','["K2:Bob","K2:Ann"]','K2:Ann';
EXEC #Assign 'DEMO_Batch',1,2,'Test','["K2:Bob"]','K2:Bob';
EXEC #Assign 'DEMO_Batch',1,1,'Release','["K2:Ann"]','K2:Ann';
EXEC #Assign 'DEMO_Batch',1,2,'Release','["K2:Ann"]',NULL,'Hold';
EXEC #Assign 'DEMO_Batch',1,2,'Release','["K2:Ann","K2:Cat"]','K2:Cat';
EXEC #Assign 'DEMO_Batch',2,2,'Release','[]',NULL,'Hold';
DECLARE @Long nvarchar(max)=CONCAT('EXEC #Assign ''DEMO_Batch'',3,1,''Mix'',''["K2:',REPLICATE('x',300),'"]'',NULL'); EXEC #Expect @Long,51013;
EXEC #Expect 'EXEC #Assign ''DEMO_Batch'',3,1,''Mix'',''{}'',NULL',51013;
EXEC #Expect 'EXEC #Assign ''DEMO_Batch'',3,1,''Mix'',''["Ann"]'',NULL',51010;
EXEC #Expect 'EXEC #Assign ''DEMO_Batch'',3,1,''Pack'',''["K2:Ann"]'',NULL',51011;
EXEC #Expect 'EXEC #Assign ''DEMO_Other'',3,1,''Mix'',''[]'',NULL',51011;
IF @@TRANCOUNT<>0 THROW 51999,'Open transaction',1;
PRINT 'SQL PASS';
'@
  [IO.File]::WriteAllText($sqlFile,$sql)
  $out=& sqlcmd -E -C -S $SqlServer -d tempdb -b -I -i $sqlFile 2>&1
  if($LASTEXITCODE -or "$out" -notlike '*SQL PASS*'){throw "SQL participation checks failed. $out"}
  $live='SQL rules passed'
 }
 "PASS participation options, defaults, 19 invalid contracts and rendering. $live"
}finally{Remove-Item -LiteralPath $dir -Recurse}
