#requires -Version 7.2
# Contract checks run offline. Add -SqlServer to run the generated procedures in session-local objects in tempdb.
param([string]$SqlServer)
$ErrorActionPreference='Stop'
Set-StrictMode -Off
$check="$PSScriptRoot/Test-K2DataAccess.ps1"
$render="$PSScriptRoot/New-K2PersonaSql.ps1"
$resolve="$PSScriptRoot/Resolve-K2Application.ps1"
$dir=Join-Path ([IO.Path]::GetTempPath()) ('k2-personas-'+[guid]::NewGuid())
[void][IO.Directory]::CreateDirectory($dir)
$path=Join-Path $dir 'k2-data-access.json'
$sqlFile=Join-Path $dir 'test.sql'
function Save($doc){$doc|ConvertTo-Json -Depth 30|Set-Content -LiteralPath $path -Encoding UTF8}
function Reject([scriptblock]$Run,[string]$Reason){
 try{& $Run|Out-Null}catch{if($_.Exception.Message -notlike "*$Reason*"){throw};return}
 throw "Accepted invalid personas. Expected $Reason"
}
$source=@'
{"schemaVersion":1,"code":"DEMO","roles":["Officers","Leads","Presenters","Engine"],"objects":[
 {"name":"DEMO_Permit","store":"SQL","serviceObject":"Permit","key":"Id","scope":"all","boundary":"ProtectedService",
  "operations":[{"method":"List","action":"read","allow":["Officers"],"caller":"Caller"}]}],
 "participation":[{"object":"DEMO_Permit","steps":["Survey","Decide"],"rules":[
  {"name":"survey-not-decide","kind":"different","steps":["Survey","Decide"]}]}],
 "demoPersonas":{"operators":"Presenters","everyone":false,"startAs":"ann","includeSelf":true,"people":[
  {"key":"ann","name":"Ann O'Dell","title":"Officer","roles":["Officers"]},
  {"key":"bo","name":"Bo Lind","title":"Lead","roles":["Leads","Officers"]},
  {"key":"cy","name":"Cy Moss","title":"Applicant","roles":[]}]}}
'@
try{
 $valid=$source|ConvertFrom-Json
 Save $valid
 & $check $path -Quiet
 $cases=@(
  @({param($x) $x.demoPersonas.operators='Nobody'},'operators role'),
  @({param($x) $x.demoPersonas.operators='Engine'},'operators role'),
  @({param($x) $x.demoPersonas.people=@()},'Add people'),
  @({param($x) $x.demoPersonas|Add-Member second @('Leads')},'only when switching by role'),
  @({param($x) $x.demoPersonas.includeSelf='yes'},'includeSelf'),
  @({param($x) $x.demoPersonas.everyone='yes'},'for everyone'),
  @({param($x) $x.demoPersonas.people[1].key='ann'},'unique lowercase'),
  @({param($x) $x.demoPersonas.people[1].key='B:o'},'unique lowercase'),
  @({param($x) $x.demoPersonas.people[1].title=' '},'name and title'),
  @({param($x) $x.demoPersonas.people[1].roles=@('Unknown')},'business roles only'),
  @({param($x) $x.demoPersonas.people[1].roles=@('Presenters')},'business roles only'),
  @({param($x) $x.demoPersonas.people[1].roles=@('Engine')},'business roles only'),
  @({param($x) $x.demoPersonas.startAs='zed'},'startAs'),
  @({param($x) $x.demoPersonas.people[1].name=$x.demoPersonas.people[0].name},'different names'),
  @({param($x) $x.demoPersonas|Add-Member filterBy ([pscustomobject]@{DEMO_Permit='Owner'})},'Protected services use'),
  @({param($x) $x.demoPersonas|Add-Member filterBy ([pscustomobject]@{DEMO_Missing='Owner'})},'native SmartBox object')
 )
 foreach($case in $cases){
  $x=$source|ConvertFrom-Json
  & $case[0] $x
  Save $x
  Reject {& $check $path -Quiet} $case[1]
 }
 $x=$source|ConvertFrom-Json
 $x.PSObject.Properties.Remove('demoPersonas')
 Save $x
 & $check $path -Quiet
 Reject {& $render $path} 'no demoPersonas'
 $design=@{scope='application';purpose='demo';access='roles';storage='sql';roleSwitcher='roles'}
 $r=& $resolve $design
 if($r.roleSwitcher -cne 'roles' -or @($r.pending|Where-Object {$_ -match 'role switching|profile scripts'}).Count){throw 'Personas should need no profile script.'}
 foreach($change in @{purpose='production'},@{access='shared'},@{storage='existing'}){
  $bad=$design.Clone()
  foreach($key in $change.Keys){$bad[$key]=$change[$key]}
  if(!@((& $resolve $bad).pending|Where-Object {$_ -match 'Demo role switching'}).Count){throw "Accepted personas with $($change.Values)"}
 }
 # Native SmartBox is allowed. It reports filtered and open objects and checks the field.
 if(@((& $resolve (@{scope='application';purpose='demo';access='roles';storage='smartbox';roleSwitcher='roles'})).pending|Where-Object {$_ -match 'role switching'}).Count){throw 'SmartBox personas should be allowed.'}
 $box=$source|ConvertFrom-Json
 $box.PSObject.Properties.Remove('participation')
 $box|Add-Member singleClaimantPilot $true
 $box.objects=@('Job','Topic'|ForEach-Object {[pscustomobject]@{name="DEMO_$_";store='SmartBox';key='Id';scope='all';boundary='SmartBoxMethods';operations=@([pscustomobject]@{method='GetList';action='read';allow=@('Officers')})}})
 $box.demoPersonas|Add-Member filterBy ([pscustomobject]@{DEMO_Job='AssignedTo'})
 Save $box
 $note=& $check $path -Quiet 3>&1|Out-String
 if($note -notmatch 'filters screens' -or $note -notmatch 'all rows of DEMO_Topic\.'){throw "Expected a SmartBox notice. $note"}
 Reject {& $render $path 3>$null} 'needs no persona SQL'
 $boxFile=Join-Path $dir 'box.json'
 $model=@{smartObjects=@('Job','Topic'|ForEach-Object {@{systemName="DEMO_$_";properties=@(@{name='Id';key=$true},@{name='AssignedTo'})}})}
 $model|ConvertTo-Json -Depth 9|Set-Content $boxFile
 & $check $path -Stage SmartBox -Manifest $boxFile -Quiet 3>$null
 $model.smartObjects[0].properties[1].name='Other'
 $model|ConvertTo-Json -Depth 9|Set-Content $boxFile
 Reject {& $check $path -Stage SmartBox -Manifest $boxFile -Quiet 3>$null} 'Missing SmartBox field AssignedTo'
 # Roles are the default. Stand-ins follow the contract order and never include operator or engine rights.
 $byRole=$source|ConvertFrom-Json
 $byRole.demoPersonas=[pscustomobject]@{operators='Presenters';everyone=$false;second=@('Officers');labels=[pscustomobject]@{Officers='Site officer'}}
 Save $byRole
 & $check $path -Quiet
 if((@(& $check $path 3>&1) -join ' ') -notmatch 'second person for Officers'){throw 'Expected advice against a second person.'}
 $many=$source|ConvertFrom-Json
 $many.roles=@($many.roles)+@('RoleA','RoleB','RoleC','RoleD')
 $many.demoPersonas=[pscustomobject]@{operators='Presenters'}
 Save $many
 $advice=@(& $check $path 3>&1) -join ' '
 if((& $render $path) -notmatch 'DemoSetting VALUES\(1,0,1,'){throw 'Everyone should be able to present by default.'}
 if($advice -notmatch 'offers 6 choices' -or $advice -match 'second person'){throw "Expected advice about too many roles. $advice"}
 Save $byRole
 $roleSql=& $render $path -Prefix '#'
 $names=[regex]::Matches($roleSql,"DemoPersona VALUES\(N'([^']+)',\d+,N'([^']+)'")|ForEach-Object {$_.Groups[1].Value+'='+$_.Groups[2].Value}
 if(($names -join ',') -cne 'officers=Site officer,officers-2=Site officer 2,leads=Leads' -or $roleSql -notmatch "VALUES\(1,0,0,N'officers',0\)"){throw "Unexpected role choices $names"}
 $roleCases=@(
  @({param($d) $d.second=@('Engine')},'second stand-in'),
  @({param($d) $d.labels=[pscustomobject]@{Nobody='X'}},'labels'),
  @({param($d) $d.labels=[pscustomobject]@{Officers='Leads'}},'different names'),
  @({param($d) $d|Add-Member startAs 'Presenters'},'startAs')
 )
 foreach($case in $roleCases){
  $x=$byRole|ConvertTo-Json -Depth 30|ConvertFrom-Json
  & $case[0] $x.demoPersonas
  Save $x
  Reject {& $check $path -Quiet} $case[1]
 }
 $x=$byRole|ConvertTo-Json -Depth 30|ConvertFrom-Json
 $x.demoPersonas|Add-Member startAs 'Site officer 2'
 Save $x
 if((& $render $path) -notmatch "1,0,0,N'officers-2',0"){throw 'Expected the chosen starting role.'}
 # A solution must state personas in both its design and its contract. Uses the shipped SQL example, data only.
 $app=Join-Path $dir 'app'
 Copy-Item "$PSScriptRoot/../assets/examples/expense-claim" $app -Recurse
 $data=Get-Content "$app/manifest.json" -Raw|ConvertFrom-Json
 $services=@($data.verification.smartObjectServiceObjects)
 $objects=@($services|ForEach-Object {$n++;[ordered]@{name="EXP_Item$n";store='SQL';serviceObject=$_;key='Id';scope='all';boundary='ProtectedService'
  operations=@(@{method='List';action='read';allow=@('Officers');caller='Caller'})}})
 $data|Add-Member dataAccessManifest 'k2-data-access.json' -Force
 $data.masterDetails=@()
 $data.k2.smartObjects|Add-Member systemValueMappings @($objects|ForEach-Object {@{smartObject=$_.name;method='List';target='Caller';value='ConnectedUserFQN'}}) -Force
 $data|ConvertTo-Json -Depth 30|Set-Content "$app/manifest.json" -Encoding UTF8
 $solution=Get-Content "$app/solution-manifest.json" -Raw|ConvertFrom-Json
 $solution.components.PSObject.Properties.Remove('forms')
 $solution.policies.masterDetails=@()
 foreach($mode in 'both','neither','design','contract'){
  $contract=[ordered]@{schemaVersion=1;code='EXP';roles=@('Officers','Presenters');objects=$objects}
  if($mode -in 'both','contract'){$contract.demoPersonas=@{operators='Presenters';people=@(@{key='ann';name='Ann';title='Officer';roles=@('Officers')})}}
  $contract|ConvertTo-Json -Depth 30|Set-Content "$app/k2-data-access.json" -Encoding UTF8
  $solution|Add-Member applicationDesign @{scope='data';futureApp='no';purpose='demo';access='roles';storage='sql';roleSwitcher=$(if($mode -in 'both','design'){'roles'}else{'off'})} -Force
  $solution|ConvertTo-Json -Depth 30|Set-Content "$app/solution-manifest.json" -Encoding UTF8
  $lines=[Collections.Generic.List[string]]::new()
  $ok=$true
  try{& "$PSScriptRoot/k2build.ps1" validate -Manifest "$app/solution-manifest.json" *>&1|ForEach-Object {$lines.Add([string]$_)}}catch{$ok=$false;$lines.Add($_.Exception.Message)}
  $flagged=($lines -join ' ') -match 'Demo role switching needs both'
  if($ok -ne ($mode -in 'both','neither') -or $flagged -eq $ok){throw "Unexpected solution result for $mode. $($lines -join ' ')"}
 }
 Save $valid
 $text=& $render $path
 if($text -notmatch 'CREATE PROCEDURE \[DEMO\]\.ResolveActor' -or $text -notmatch 'DemoSetting VALUES\(1,0,0,N''ann'',1\)'){throw 'Expected a disabled project module.'}
 $live='SQL not run'
 if($SqlServer){
  $sql=$text.Replace('[DEMO].','#')+(& "$PSScriptRoot/New-K2ParticipationSql.ps1" $path -Prefix '#')+@'
CREATE PROCEDURE #Expect @Sql nvarchar(max), @Number int AS
BEGIN
  DECLARE @Seen int=0;
  BEGIN TRY EXEC(@Sql); END TRY BEGIN CATCH SET @Seen=ERROR_NUMBER(); IF @@TRANCOUNT>0 ROLLBACK; END CATCH
  IF @Seen<>@Number BEGIN DECLARE @M nvarchar(400)=CONCAT('Expected ',@Number,' got ',@Seen,' for ',LEFT(@Sql,200)); THROW 51999,@M,1; END
END
GO
CREATE PROCEDURE #Who @Caller nvarchar(256),@Want nvarchar(256),@Role nvarchar(100)='Officers',@InRole bit=0,@Expected nvarchar(256)=NULL AS
BEGIN
  -- The native roster gives the real operator every role. No persona may inherit that.
  DECLARE @Ops nvarchar(max)=N'<values><value>K2:Pat</value></values>',@A nvarchar(256),@P nvarchar(40),@I bit,@R nvarchar(max);
  EXEC #ResolveActor @Caller,@Ops,@Expected,@A OUTPUT,@P OUTPUT,@I OUTPUT;
  EXEC #EffectiveRoster @P,@Role,N'<values><value>K2:Pat</value></values>',@R OUTPUT;
  DECLARE @X xml=@R,@Has bit; SET @Has=@X.exist('/values/value[text()=sql:variable("@A")]');
  IF @A<>@Want OR ISNULL(@Has,0)<>@InRole BEGIN DECLARE @M nvarchar(400)=CONCAT(@Caller,' became ',@A,' role ',@Role,' ',@Has); THROW 51999,@M,1; END
END
GO
SET NOCOUNT ON;
DECLARE @Ops nvarchar(100)=N'<values><value>K2:Pat</value></values>',@U nvarchar(256);
CREATE TABLE #Header(Persona nvarchar(40),Name nvarchar(80),Title nvarchar(80),Actor nvarchar(256),Selected bit);
-- Disabled means everyone is themselves.
EXEC #Who 'K2:Pat','K2:Pat','Officers',1;
INSERT #Header EXEC #ListPersonas 'K2:Pat',@Ops;
IF EXISTS(SELECT 1 FROM #Header) THROW 51999,'Choices while disabled',1;
EXEC #Expect 'EXEC #SelectPersona ''K2:Pat'',N''<values><value>K2:Pat</value></values>'',''bo''',51024;
EXEC #Expect 'DECLARE @U nvarchar(256); EXEC #ResolveTaskUser ''DEMO:ann'',''K2:Pat'',@U OUTPUT',51024;
EXEC #Expect 'EXEC #SetDemoPersonas NULL',51020;
EXEC #SetDemoPersonas 1;
EXEC #Expect 'DECLARE @U nvarchar(256); EXEC #ResolveTaskUser ''DEMO:ann'',NULL,@U OUTPUT',51021;
EXEC #Expect 'DECLARE @U nvarchar(256); EXEC #ResolveTaskUser ''DEMO:ann'',''DEMO:bo'',@U OUTPUT',51021;
-- Start persona, isolation from the operator's roles, and other users unaffected.
EXEC #Who 'K2:Pat','DEMO:ann','Officers',1;
EXEC #Who 'K2:Pat','DEMO:ann','Leads',0;
EXEC #Who 'K2:Sam','K2:Sam','Officers',0;
INSERT #Header EXEC #ListPersonas 'K2:Sam',@Ops;
IF EXISTS(SELECT 1 FROM #Header) THROW 51999,'Choices for another user',1;
INSERT #Header EXEC #ListPersonas 'K2:Pat',@Ops;
IF (SELECT COUNT(*) FROM #Header)<>4 OR (SELECT Persona FROM #Header WHERE Selected=1)<>'ann' THROW 51999,'Header choices',1;
EXEC #Expect 'EXEC #SelectPersona ''K2:Sam'',N''<values><value>K2:Pat</value></values>'',''bo''',51024;
EXEC #Expect 'EXEC #SelectPersona ''K2:Pat'',N''<values><value>K2:Pat</value></values>'',''zed''',51022;
EXEC #Expect 'EXEC #Who ''DEMO:ann'',''DEMO:ann''',51021;
EXEC #Expect 'EXEC #Who NULL,NULL',51021;
EXEC #SelectPersona 'K2:Pat',@Ops,'bo';
EXEC #Who 'K2:Pat','DEMO:bo','Leads',1,'DEMO:bo';
EXEC #Expect 'EXEC #Who ''K2:Pat'',''DEMO:bo'',''Leads'',1,''DEMO:ann''',51023;
EXEC #SelectPersona 'K2:Pat',@Ops,'cy';
EXEC #Who 'K2:Pat','DEMO:cy','Officers',0;
EXEC #SelectPersona 'K2:Pat',@Ops,'';
EXEC #Who 'K2:Pat','K2:Pat','Officers',1;
-- Two personas satisfy separation while both K2 tasks go to one account.
DECLARE @W bigint,@O varchar(8),@Person nvarchar(256),@B nvarchar(60),@F nvarchar(128),@C nvarchar(max)=N'["DEMO:ann","DEMO:bo"]';
EXEC #AssignParticipant 'DEMO_Permit',1,1,'Survey',@C,NULL,0,@W OUTPUT,@O OUTPUT,@Person OUTPUT,@B OUTPUT,@F OUTPUT;
IF @Person<>'DEMO:ann' THROW 51999,'First persona',1;
EXEC #ResolveTaskUser @Person,'K2:Pat',@U OUTPUT; IF @U<>'K2:Pat' THROW 51999,'Task user',1;
EXEC #AssignParticipant 'DEMO_Permit',1,1,'Decide',@C,NULL,0,@W OUTPUT,@O OUTPUT,@Person OUTPUT,@B OUTPUT,@F OUTPUT;
IF @Person<>'DEMO:bo' THROW 51999,'Separate persona',1;
DECLARE @Q nvarchar(max)=CONCAT('BEGIN TRAN; EXEC #RecordParticipantAction ',@W,',''DEMO:ann''; COMMIT;'); EXEC #Expect @Q,51015;
BEGIN TRAN; EXEC #RecordParticipantAction @W,'DEMO:bo'; COMMIT;
EXEC #ResolveTaskUser 'K2:Sam','K2:Pat',@U OUTPUT; IF @U<>'K2:Sam' THROW 51999,'Real task user',1;
EXEC #SelectPersona 'K2:Pat',@Ops,'bo';
-- Open to everyone: any signed-in user starts in the first role, keeps an own choice and receives own tasks.
UPDATE #DemoSetting SET Everyone=1;
EXEC #Who 'K2:Sam','DEMO:ann','Officers',1;
EXEC #SelectPersona 'K2:Sam',NULL,'cy';
EXEC #Who 'K2:Sam','DEMO:cy','Officers',0;
EXEC #Who 'K2:Pat','DEMO:bo','Leads',1;
EXEC #ResolveTaskUser 'DEMO:bo','K2:Sam',@U OUTPUT; IF @U<>'K2:Sam' THROW 51999,'Originator task user',1;
EXEC #Expect 'EXEC #Who NULL,NULL',51021;
EXEC #Expect 'EXEC #Who ''DEMO:ann'',''DEMO:ann''',51021;
EXEC #SetDemoPersonas 0;
EXEC #Who 'K2:Pat','K2:Pat','Officers',1;
IF EXISTS(SELECT 1 FROM #DemoChoice) THROW 51999,'Choice survived',1;
IF @@TRANCOUNT<>0 THROW 51999,'Open transaction',1;
PRINT 'SQL PASS';
'@
  [IO.File]::WriteAllText($sqlFile,$sql)
  $out=& sqlcmd -E -C -S $SqlServer -d tempdb -b -I -i $sqlFile 2>&1
  if($LASTEXITCODE -or "$out" -notlike '*SQL PASS*'){throw "SQL persona checks failed. $out"}
  $roleTest=$roleSql+@'
SET NOCOUNT ON;
DECLARE @Ops nvarchar(100)=N'<values><value>K2:Pat</value></values>',@A nvarchar(256),@P nvarchar(40),@I bit,@R nvarchar(max),@Seen int=0;
EXEC #SetDemoPersonas 1;
CREATE TABLE #Header(Persona nvarchar(40),Name nvarchar(80),Title nvarchar(80),Actor nvarchar(256),Selected bit);
INSERT #Header EXEC #ListPersonas 'K2:Pat',@Ops;
IF (SELECT COUNT(*) FROM #Header)<>3 OR EXISTS(SELECT 1 FROM #Header WHERE Persona='') OR (SELECT Name FROM #Header WHERE Selected=1)<>'Site officer' THROW 51999,'Role choices',1;
BEGIN TRY EXEC #SelectPersona 'K2:Pat',@Ops,''; END TRY BEGIN CATCH SET @Seen=ERROR_NUMBER(); END CATCH
IF @Seen<>51022 THROW 51999,'All roles view was offered',1;
EXEC #SelectPersona 'K2:Pat',@Ops,'leads';
EXEC #ResolveActor 'K2:Pat',@Ops,NULL,@A OUTPUT,@P OUTPUT,@I OUTPUT;
EXEC #EffectiveRoster @P,'Officers',@Ops,@R OUTPUT;
IF @A<>'DEMO:leads' OR @R LIKE '%leads%' OR @R NOT LIKE '%DEMO:officers</value><value>DEMO:officers-2%' THROW 51999,'Role rights',1;
CREATE TABLE #Roles(Name nvarchar(100),M0 nvarchar(16),M1 nvarchar(16),M2 nvarchar(16),M3 nvarchar(16));
DECLARE @Pat nvarchar(100)=N'<values><value>K2:Pat</value></values>',@Kim nvarchar(100)=N'<values><value>K2:Kim</value></values>',@None nvarchar(20)=N'<values/>';
-- Pat holds every native role but is switched to Leads.
INSERT #Roles EXEC #EffectiveRoles 'K2:Pat',@Ops,@AccessOfficers=@Pat,@AccessLeads=@Pat,@AccessEngine=@Pat;
IF (SELECT COUNT(*) FROM #Roles)<>1 OR (SELECT Name FROM #Roles)<>'DEMO.Leads' OR EXISTS(SELECT 1 FROM #Roles WHERE M0<>'<values/>' OR M2<>'<values/>') THROW 51999,'Switched role lookup',1;
DELETE #Roles;
-- Kim is an ordinary user and keeps native membership.
INSERT #Roles EXEC #EffectiveRoles 'K2:Kim',@Ops,@AccessOfficers=@Kim,@AccessLeads=@Pat,@AccessEngine=@None;
IF (SELECT COUNT(*) FROM #Roles)<>1 OR (SELECT Name FROM #Roles)<>'DEMO.Officers' THROW 51999,'Native role lookup',1;
DELETE #Roles;
EXEC #SetDemoPersonas 0;
INSERT #Roles EXEC #EffectiveRoles 'K2:Pat',@Ops,@AccessOfficers=@Pat,@AccessLeads=@Pat,@AccessEngine=NULL;
IF (SELECT COUNT(*) FROM #Roles)<>2 THROW 51999,'Disabled switch must return native roles',1;
PRINT 'ROLE PASS';
'@
  [IO.File]::WriteAllText($sqlFile,$roleTest)
  $out=& sqlcmd -E -C -S $SqlServer -d tempdb -b -I -i $sqlFile 2>&1
  if($LASTEXITCODE -or "$out" -notlike '*ROLE PASS*'){throw "SQL role checks failed. $out"}
  $live='SQL rules passed'
 }
 "PASS role switching, named personas, design limits, SmartBox filters, solution agreement, $($cases.Count+$roleCases.Count) invalid contracts and rendering. $live"
}finally{Remove-Item -LiteralPath $dir -Recurse}
