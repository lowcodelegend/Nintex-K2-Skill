 IF @isConfig=0
 BEGIN
  IF @new=0 UPDATE __APP__.Record SET Revision+=1,UpdatedAt=@now WHERE RecordId=@id;
  INSERT __APP__.History(RecordId,Cycle,Revision,ActionName,ActorFqn,Note)
   SELECT @id,Cycle,Revision,@event,@Caller,COALESCE(@note,@message) FROM __APP__.Record WHERE RecordId=@id;
 END
 INSERT __APP__.OperationReceipt(Nonce,Caller,Verb,RequestDigest,RecordId,LaunchRef,Message)
  VALUES(@nonce,@Caller,@Verb,@digest,@id,@launch,@message);
 OutputRecord:
 DECLARE @nameOut nvarchar(125)=N'',@unitOut nvarchar(90)=N'',@descOut nvarchar(1800)=N'',@priorityOut nvarchar(15)=N'Normal',
  @reasonOut nvarchar(350)=N'',@showFile bit=0,@canClose bit=0,@resume bit=0,@pending bit=0;
 SELECT @rev=Revision,@status=Status,@total=Amount,@cycle=Cycle,@owner=OwnerFqn,@nameOut=Subject,@unitOut=Department,
  @descOut=Details,@priorityOut=Priority,@reasonOut=ISNULL(Justification,'') FROM __APP__.Record WHERE RecordId=@id;
 SET @myRecord=IIF(@own=1 AND @owner=@Caller,1,0);
 SET @draft=IIF(@myRecord=1 AND @status IN ('Draft','Changes requested'),1,0);
 SET @canPlan=IIF(@manage=1 AND @kind='investigation',1,0);
 SET @showFile=IIF(@draft=1 OR (@canPlan=1 AND @status='In progress'),1,0);
 SET @canClose=IIF(EXISTS(SELECT 1 FROM __APP__.CaseActions(@id,@myRecord,@canPlan) WHERE Verb='Cancel'),1,0);
 DECLARE @mayReopen bit=IIF(EXISTS(SELECT 1 FROM __APP__.CaseActions(@id,@myRecord,@canPlan) WHERE Verb='Reopen'),1,0);
 SET @isMyWork=__APP__.CanDecide(@work,@Caller,@review,@manage,@finance);
 IF @isMyWork=1
  SELECT @myJob=s.Caption,@pending=IIF(w.Decision IS NULL,0,1) FROM __APP__.Stage s JOIN __APP__.Work w ON w.StageId=s.StageId WHERE w.WorkId=@work;
 IF EXISTS(SELECT 1 FROM __APP__.DispatchRun WHERE RecordId=@id AND Cycle=@cycle AND State='Ready' AND LaunchedBy=@Caller) SET @resume=1;
 COMMIT;
 SELECT __MASKS__,
  ISNULL(CONVERT(nvarchar(20),@id),N'') AS RecordKey,ISNULL(CONVERT(nvarchar(20),@rev),N'') AS VersionKey,
  CONVERT(nvarchar(36),NEWID()) AS RequestToken,ISNULL(CONVERT(nvarchar(36),@launch),N'') AS LaunchTicket,
  ISNULL(CONVERT(nvarchar(20),@work),N'') AS WorkKey,CONVERT(nvarchar(20),@def) AS DefinitionKey,
  CONVERT(nvarchar(380),CONCAT(@Caller,N'  ·  ',CONCAT_WS(N', ',IIF(@own=1,N'Submitter',NULL),IIF(@review=1,N'Reviewer',NULL),IIF(@manage=1,N'Manager',NULL),IIF(@finance=1,N'Finance',NULL)))) AS SessionLabel,
  CONVERT(nvarchar(240),CASE WHEN @id IS NULL THEN N'Open a record on Home to see its details.'
   ELSE CONCAT('__APP__-',RIGHT('000000'+CONVERT(varchar(10),@id),IIF(@id<1000000,6,LEN(@id))),N'  ·  ',@nameOut,N'  ·  ',@status,
    IIF(@cycle>0,CONCAT(N'  ·  Round ',@cycle),N'')) END) AS RecordSummary,
  CONVERT(bit,IIF(@canPlan=1 AND @status='In progress' AND EXISTS(SELECT 1 FROM __APP__.Stage WHERE RecordId=@id AND Cycle=@cycle AND Independent=0 AND Status='Active' AND SortOrder<90000) AND NOT EXISTS(SELECT 1 FROM __APP__.Work w JOIN __APP__.Stage s ON w.StageId=s.StageId WHERE s.RecordId=@id AND w.Decision IS NOT NULL AND w.ClosedAt IS NULL),1,0)) AS CanInsert,
  @showFile AS CanAddFile,
  CONVERT(bit,0) AS FileSelected,CONVERT(bit,0) AS EditFile,CONVERT(bit,0) AS ReasonMode,
  CONVERT(bit,IIF(@kind='investigation' AND (@draft=1 OR (@own=1 AND @id IS NULL)),1,0)) AS CanSend,
  CONVERT(bit,IIF(@id IS NOT NULL AND @draft=0,1,0)) AS ReadMode,
  @nameOut AS DisplaySubject,@unitOut AS DisplayTeam,CONVERT(nvarchar(2200),CONCAT(@descOut,IIF(@reasonOut=N'',N'',CONCAT(N' · Impact: ',@reasonOut)))) AS DisplayDetails,@priorityOut AS DisplayPriority,@owner AS SubmittedBy,
  @nameOut AS FormTitle,@unitOut AS DepartmentName,@descOut AS DetailText,CONVERT(nvarchar(15),IIF(@id IS NOT NULL AND @draft=0,N'Normal',@priorityOut)) AS Urgency,@reasonOut AS Impact,
  CONVERT(nvarchar(50),CONCAT(@currency,N' ',ISNULL(@total,0))) AS TotalDisplay,ISNULL(@status,N'New') AS RecordState,
  ISNULL(@myJob,N'') AS CurrentTask, @own AS CanOwn,
  CONVERT(bit,IIF(@draft=1 OR (@own=1 AND @id IS NULL),1,0)) AS CanEdit,
  CONVERT(bit,IIF(@status IN ('Draft','Submitted','In progress','Changes requested'),1,0)) AS CanComment,
  CONVERT(bit,IIF(@id IS NULL,0,1)) AS HasRecord,@canPlan AS CanManage,@showFile AS CanFile,@draft AS CanSubmit,
  CONVERT(bit,IIF(@isMyWork=1 AND @pending=0,1,0)) AS CanReview,@pending AS CanConfirm,
  CONVERT(bit,IIF(@canPlan=1 AND @status='In progress',1,0)) AS CanSchedule,
  CONVERT(bit,IIF(@canPlan=1 AND @id IS NOT NULL,1,0)) AS CanInvite,
  @canClose AS CanCancel,@mayReopen AS CanReopen,
  CONVERT(nvarchar(80),CONCAT('__APP__ #',@id,' / ',@cycle,CASE WHEN @Verb='AddWork' OR EXISTS(
    SELECT 1 FROM __APP__.DispatchRun WHERE LaunchRef=@launch AND IndependentStage IS NOT NULL) THEN ' / Additional work' ELSE '' END)) AS FolioText,
  CONVERT(bit,IIF(@Verb IN ('Open','Resume') AND @resume=1,1,0)) AS CanResume,CONVERT(nvarchar(10),DATEADD(day,@shift,SYSUTCDATETIME()),23) AS CalendarDate,
  CONVERT(bit,IIF(@data IS NULL,0,1)) AS FileReady,
  CONVERT(bit,IIF(@canClose=1 OR @mayReopen=1,1,0)) AS CanExplain,
  @message AS MessageText,@data AS DownloadFile;
