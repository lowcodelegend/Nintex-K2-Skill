CREATE PROCEDURE __APP__.ChangeRecord
 @Caller nvarchar(256), __ROLES__,
 @Verb nvarchar(40)=NULL, @KeyIn nvarchar(60)=NULL, @VersionIn nvarchar(60)=NULL, @RequestIn nvarchar(80)=NULL,
 @SubjectIn nvarchar(max)=NULL, @TeamIn nvarchar(max)=NULL, @DetailsIn nvarchar(max)=NULL,
 @PriorityIn nvarchar(40)=NULL, @ReasonIn nvarchar(max)=NULL, @ChildIn nvarchar(60)=NULL, @ValueIn nvarchar(max)=NULL,
 @DateIn nvarchar(80)=NULL,@TypeIn nvarchar(128)=NULL,@TextIn nvarchar(max)=NULL,@NoteIn nvarchar(max)=NULL,
 @FileIn nvarchar(max)=NULL,@SecondFileIn nvarchar(max)=NULL,@ThirdFileIn nvarchar(max)=NULL,@FileVersionIn nvarchar(60)=NULL,@WorkIn nvarchar(60)=NULL,@DefinitionIn nvarchar(60)=NULL
AS
BEGIN
 SET NOCOUNT ON;
 SET XACT_ABORT ON;
 __FLAGS__
 IF @own=0 AND @review=0 AND @manage=0 AND @finance=0 THROW 51000,'No application role.',1;
 SELECT @Verb=COALESCE(NULLIF(TRIM(@Verb),N''),N'New'),@KeyIn=NULLIF(TRIM(@KeyIn),''),
  @SubjectIn=NULLIF(TRIM(@SubjectIn),N''),@TeamIn=NULLIF(TRIM(@TeamIn),N''),@DetailsIn=NULLIF(TRIM(@DetailsIn),N''),
  @PriorityIn=COALESCE(NULLIF(TRIM(@PriorityIn),N''),N'Normal'),@ReasonIn=NULLIF(TRIM(@ReasonIn),N''),
  @TextIn=NULLIF(TRIM(@TextIn),N''),@NoteIn=NULLIF(TRIM(@NoteIn),N''),@ValueIn=NULLIF(TRIM(@ValueIn),N''),
  @TypeIn=NULLIF(TRIM(@TypeIn),N''),@ChildIn=NULLIF(TRIM(@ChildIn),N''),@DateIn=NULLIF(TRIM(@DateIn),N'');
 DECLARE @id int=TRY_CONVERT(int,@KeyIn),@expected int=TRY_CONVERT(int,@VersionIn),
  @nonce uniqueidentifier=TRY_CONVERT(uniqueidentifier,@RequestIn),@rev int,@draft bit=0,@read bit=0,@changed bit=0,
  @child int=TRY_CONVERT(int,@ChildIn),@val int=TRY_CONVERT(int,@ValueIn),@fileVersion int=TRY_CONVERT(int,@FileVersionIn),
  @work int=TRY_CONVERT(int,@WorkIn),@owner nvarchar(256),@status nvarchar(30),@cycle int,@total decimal(18,2),
  @kind varchar(15),@now datetime2(0),@currency char(3),@def int,@shift int,@demo bit,@receipt bit,@currentRole bit,
  @message nvarchar(250)=N'',@note nvarchar(650),@event nvarchar(50)=@Verb,@launch uniqueidentifier,
  @stage int,@cmd varchar(24),@open bit=0,@new bit=0,@isConfig bit=0,@data nvarchar(max),
  @isMyWork bit=0,@myRecord bit=0,@canPlan bit=0,@canAdd bit=0,@myJob nvarchar(70),@member nvarchar(256),
  @replayed bit=0,@digest binary(32),@seq int,@order int,@date date=TRY_CONVERT(date,@DateIn,23);
 -- The native K2 File mapping serializes an untouched FilePostBack as this exact envelope.
 IF @Verb IN ('Save','SendCase') AND @FileIn COLLATE Latin1_General_100_BIN2=N'<file><name>scnull</name><content>scnull</content></file>' SET @FileIn=NULL;
 IF @Verb IN ('Save','SendCase') AND @SecondFileIn COLLATE Latin1_General_100_BIN2=N'<file><name>scnull</name><content>scnull</content></file>' SET @SecondFileIn=NULL;
 IF @Verb IN ('Save','SendCase') AND @ThirdFileIn COLLATE Latin1_General_100_BIN2=N'<file><name>scnull</name><content>scnull</content></file>' SET @ThirdFileIn=NULL;
 IF @KeyIn IS NOT NULL AND (@id IS NULL OR @id<0) THROW 51001,'Invalid record number.',1;
 IF @ChildIn IS NOT NULL AND (@child IS NULL OR @child<0) THROW 51002,'Invalid related number.',1;
 IF @Verb IN ('New','Open','OpenWork','Fetch','Resume') SET @read=1;
 IF @Verb IN ('Define','RetireStep','Calendar','AdvanceDay','ResetDay') SET @isConfig=1;
 IF @Verb='New' BEGIN SET @id=NULL; SET @work=NULL; END
 IF @Verb='OpenWork' OR (@Verb='Fetch' AND @work IS NOT NULL) OR @Verb IN ('Approve','Return','Reject','Complete','GrantDelegate','GrantRedirect','Reconcile')
 BEGIN
  IF ISNULL(@work,0)<=0 THROW 51003,'Select a current task.',1;
  DECLARE @taskParent int;
  SELECT @taskParent=s.RecordId FROM __APP__.Work w JOIN __APP__.Stage s ON w.StageId=s.StageId WHERE w.WorkId=@work;
  IF @taskParent IS NULL OR (ISNULL(@id,0)>0 AND @taskParent<>@id) THROW 51004,'Task unavailable.',1;
  SET @id=@taskParent;
 END
 ELSE SET @work=NULL;
 IF @read=0 AND (@nonce IS NULL OR LEN(@RequestIn)<>36) THROW 51005,'Refresh before making this change.',1;
 IF @isConfig=1 AND (@manage=0 OR @DefinitionIn IS NULL) THROW 51006,'Manager and current configuration required.',1;
 BEGIN TRAN;
 IF @read=0
 BEGIN
  DECLARE @request nvarchar(max)=(SELECT @Verb v,@id i,@expected r,@SubjectIn s,@TeamIn t,@DetailsIn d,@PriorityIn p,
   @ReasonIn j,@child c,@ValueIn x,@DateIn dt,@TypeIn y,@TextIn txt,@NoteIn n,@FileIn f,@SecondFileIn f2,@ThirdFileIn f3,@fileVersion fv,@work w,@DefinitionIn df
   FOR JSON PATH,INCLUDE_NULL_VALUES,WITHOUT_ARRAY_WRAPPER);
  SET @digest=HASHBYTES('SHA2_256',@request);
  DECLARE @lock int,@lockname nvarchar(100)=CONCAT('__APP__/Operation/',@nonce);
  EXEC @lock=sys.sp_getapplock @Resource=@lockname,@LockMode='Exclusive',@LockOwner='Transaction',@LockTimeout=8000;
  IF @lock<0 THROW 51007,'The same change is still running. Reload.',1;
  IF EXISTS(SELECT 1 FROM __APP__.OperationReceipt WHERE Nonce=@nonce)
  BEGIN
   SELECT @replayed=1,@id=RecordId,@launch=LaunchRef,@message=Message
   FROM __APP__.OperationReceipt WHERE Nonce=@nonce AND Caller=@Caller AND RequestDigest=@digest AND Verb=@Verb;
   IF @replayed=0 THROW 51008,'That request was already used. Reload.',1;
  END
 END
 IF @isConfig=1 SELECT @def=DefinitionRevision FROM __APP__.Policy WITH(UPDLOCK,HOLDLOCK) WHERE PolicyId=1;
 SELECT @kind=Kind,@now=SYSUTCDATETIME(),@shift=DayShift,@demo=Sandbox,@def=DefinitionRevision,
  @currency=Currency,@receipt=Receipts FROM __APP__.Policy WHERE PolicyId=1;
 IF ISNULL(@id,0)>0
 BEGIN
  SELECT @owner=OwnerFqn,@rev=Revision,@status=Status,@cycle=Cycle,@total=Amount
    FROM __APP__.Record WITH(UPDLOCK,HOLDLOCK) WHERE RecordId=@id;
  IF @rev IS NULL OR NOT EXISTS(SELECT 1 FROM __APP__.Visible(@Caller,@own,@review,@manage,@finance) WHERE RecordId=@id)
   THROW 51009,'This record is unavailable.',1;
  SET @myRecord=IIF(@own=1 AND @owner=@Caller,1,0);
  SET @draft=IIF(@myRecord=1 AND @status IN ('Draft','Changes requested'),1,0);
  SET @canPlan=IIF(@manage=1 AND @kind='investigation',1,0);
  IF @replayed=0 AND @read=0 AND @isConfig=0 AND ISNULL(@expected,0)<>@rev
   THROW 51010,'Another user changed this record. Reopen the current version before saving.',1;
 END
 ELSE IF @Verb NOT IN ('New','Save','SendCase') AND @isConfig=0 THROW 51011,'Save or open a record first.',1;
 IF @replayed=1
 BEGIN
  SET @message=N'Already applied. Current record reloaded.';
  IF @launch IS NOT NULL AND NOT EXISTS(SELECT 1 FROM __APP__.DispatchRun WHERE LaunchRef=@launch AND State='Ready' AND LaunchedBy=@Caller) SET @launch=NULL;
  GOTO OutputRecord;
 END
 IF @work IS NOT NULL AND @Verb IN ('OpenWork','Fetch') AND __APP__.CanDecide(@work,@Caller,@review,@manage,@finance)=0
   THROW 51012,'This task is unavailable.',1;
 IF @Verb IN ('New','Open','OpenWork')
 BEGIN
  SET @message=IIF(@Verb='New',IIF(@own=1,N'',N'Select a record or open your tasks.'),N'Current version loaded.');
  GOTO OutputRecord;
 END
 IF @Verb='Resume'
 BEGIN
  IF @manage=0 AND @myRecord=0 THROW 51013,'Only the starter can resume.',1;
  SELECT TOP(1) @launch=LaunchRef FROM __APP__.DispatchRun WHERE RecordId=@id AND Cycle=@cycle AND LaunchedBy=@Caller AND State='Ready' ORDER BY CreatedAt;
  IF @launch IS NULL THROW 51014,'No unstarted submission. Refresh your worklist.',1;
  SET @message=N'Resuming the pending workflow.';
  GOTO OutputRecord;
 END
 IF @Verb IN ('Save','SendCase')
 BEGIN
  IF @Verb='SendCase' AND @kind<>'investigation' THROW 51040,'Enter claim lines before submission.',1;
  IF @own=0 OR (ISNULL(@id,0)<>0 AND @draft=0) THROW 51015,'Only your own editable draft can be saved.',1;
  IF @SubjectIn IS NULL OR @TeamIn IS NULL OR @DetailsIn IS NULL OR LEN(@SubjectIn)>125 OR LEN(@TeamIn)>90 OR LEN(@DetailsIn)>1800 OR LEN(@ReasonIn)>350
   THROW 51016,'Enter a subject, department and description within the field limits.',1;
  IF @PriorityIn NOT IN ('Normal','High','Critical') THROW 51017,'Priority must be Normal, High or Critical.',1;
  IF @PriorityIn IN ('High','Critical') AND @ReasonIn IS NULL THROW 51018,'Explain the impact of urgent work.',1;
  IF ISNULL(@id,0)=0
  BEGIN
   INSERT __APP__.Record(OwnerFqn,Subject,Department,Details,Priority,Justification,CreatedAt,UpdatedAt)
    VALUES(@Caller,@SubjectIn,@TeamIn,@DetailsIn,@PriorityIn,@ReasonIn,@now,@now);
   SET @id=SCOPE_IDENTITY(); SET @new=1; SET @event='Created';
  END
  ELSE UPDATE __APP__.Record SET Subject=@SubjectIn,Department=@TeamIn,Details=@DetailsIn,Priority=@PriorityIn,Justification=@ReasonIn WHERE RecordId=@id;
  SET @message=N'Draft saved.';
  SET @draft=1;
  SELECT @cycle=Cycle,@total=Amount,@owner=OwnerFqn FROM __APP__.Record WHERE RecordId=@id;
  IF @FileIn IS NULL BEGIN SET @FileIn=@SecondFileIn; SET @SecondFileIn=NULL; END
  IF @FileIn IS NULL BEGIN SET @FileIn=@ThirdFileIn; SET @ThirdFileIn=NULL; END
  IF NULLIF(TRIM(@FileIn),N'') IS NOT NULL
  BEGIN
   SET @TypeIn=COALESCE(@TypeIn,N'Supporting document');
   GOTO StoreFile;
  END
  IF @Verb='SendCase' GOTO SubmitRecord;
 END
 ELSE IF @Verb IN ('AddLine','EditLine','RemoveLine')
 BEGIN
  IF @draft=0 OR @kind<>'expense' THROW 51019,'This claim is not editable.',1;
  IF @Verb<>'AddLine' AND NOT EXISTS(SELECT 1 FROM __APP__.ExpenseLine WHERE LineId=@child AND RecordId=@id) THROW 51020,'Select a line on this claim.',1;
  IF @Verb='RemoveLine' DELETE __APP__.ExpenseLine WHERE LineId=@child AND RecordId=@id;
  ELSE
  BEGIN
   DECLARE @amount decimal(14,2)=TRY_CONVERT(decimal(14,2),@ValueIn);
   IF @ValueIn IS NULL OR LEN(@ValueIn)>16 OR @ValueIn LIKE '%[^0-9.]%' OR @ValueIn LIKE '%.%.__%' OR @ValueIn LIKE '%.___%'
      OR @ValueIn LIKE '.%' OR @ValueIn LIKE '%.' OR ISNULL(@amount,0)<=0 OR @amount>1000000 THROW 51021,'Enter a positive amount with up to two decimal places.',1;
   IF @date IS NULL OR LEN(@DateIn)<>10 OR CONVERT(nvarchar(10),@date,23)<>@DateIn OR @date>CONVERT(date,@now) OR @date<'2000-01-01'
    THROW 51022,'Enter a valid expense date in YYYY-MM-DD format, no later than today.',1;
   IF @TypeIn IS NULL OR @TextIn IS NULL OR LEN(@TypeIn)>60 OR LEN(@TextIn)>200 THROW 51023,'Enter an expense category and description.',1;
   IF @Verb='AddLine'
   BEGIN
    IF (SELECT COUNT(*) FROM __APP__.ExpenseLine WHERE RecordId=@id)>=100 THROW 51024,'Use a separate claim for more than 100 lines.',1;
    INSERT __APP__.ExpenseLine(RecordId,SpentOn,Category,Description,Amount) VALUES(@id,@date,@TypeIn,@TextIn,@amount);
   END
   ELSE UPDATE __APP__.ExpenseLine SET SpentOn=@date,Category=@TypeIn,Description=@TextIn,Amount=@amount WHERE LineId=@child AND RecordId=@id;
  END
  SELECT @total=ISNULL(SUM(Amount),0) FROM __APP__.ExpenseLine WHERE RecordId=@id;
  UPDATE __APP__.Record SET Amount=@total WHERE RecordId=@id;
  SET @message=CONCAT('Claim total ',@currency,' ',@total,N'.');
 END
__FILES__
__ACTIONS__
__END__
END
GO
