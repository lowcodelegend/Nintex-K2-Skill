-- A K2 task action by itself cannot approve anything. The Task form must first
-- record an authorized intent. A direct Confirm without one reissues the task.
CREATE PROCEDURE __APP__.Dispatch
 @Caller nvarchar(256), __ROLES__, @AccessEngine nvarchar(max),
 @LaunchRef nvarchar(80), @Signal nvarchar(20), @InstanceNo nvarchar(40), @Origin nvarchar(256), @PriorWork nvarchar(40)
AS
BEGIN
 SET NOCOUNT ON;
 SET XACT_ABORT ON;
 IF __APP__.InRole(@Caller,@AccessEngine)=0 THROW 52000,'Workflow service only.',1;
 DECLARE @run uniqueidentifier=TRY_CONVERT(uniqueidentifier,@LaunchRef),@pi int=TRY_CONVERT(int,@InstanceNo),
  @prior int=TRY_CONVERT(int,@PriorWork),@id int,@instance int,@cycle int,@independent int,@state varchar(14),
  @kind varchar(15),@now datetime2(0),@current int,@owner nvarchar(256),@reviewer nvarchar(256),@next int=0,
  @recipient nvarchar(256)=N'',@done bit=0,@stage int,@choice varchar(14),@why nvarchar(500),
  @caption nvarchar(70),@completedCaption nvarchar(70),@routing varchar(16),@duration int,@terminal nvarchar(30),
  @message nvarchar(250),@event nvarchar(50),@actor nvarchar(256),@step int,@prepared bit=0;
 IF @run IS NULL OR LEN(@LaunchRef)<>36 OR ISNULL(@pi,0)<=0 OR @prior IS NULL OR @prior<0
 OR @Origin IS NULL OR @Signal IS NULL OR @Signal<>IIF(@prior=0,'Start','Confirm')
 THROW 52001,'Invalid process correlation.',1;
 SELECT @kind=Kind,@now=SYSUTCDATETIME() FROM __APP__.Policy;
 SELECT @id=RecordId FROM __APP__.DispatchRun WHERE LaunchRef=@run AND LaunchedBy=@Origin;
 IF @id IS NULL THROW 52002,'No authorized launch.',1;
 BEGIN TRAN;
 SELECT @current=Cycle,@owner=OwnerFqn FROM __APP__.Record WITH(UPDLOCK,HOLDLOCK) WHERE RecordId=@id;
 SELECT @instance=InstanceNo,@cycle=Cycle,@independent=IndependentStage,@state=State
 FROM __APP__.DispatchRun WITH(UPDLOCK,HOLDLOCK) WHERE LaunchRef=@run AND LaunchedBy=@Origin;
 IF EXISTS(SELECT 1 FROM __APP__.DispatchReceipt WHERE InstanceNo=@pi AND PriorWork=@prior AND LaunchRef=@run)
 BEGIN
  SELECT @next=NextWork,@recipient=NextAssignee,@done=Finished
   FROM __APP__.DispatchReceipt WHERE InstanceNo=@pi AND PriorWork=@prior AND LaunchRef=@run;
  GOTO Emit;
 END
 -- A second engine instance must never share an assignment.
 IF @prior=0 AND (@instance IS NOT NULL OR @state<>'Ready' OR @cycle<>@current)
 BEGIN
  SET @done=1;
  GOTO Emit;
 END
 IF @prior=0
 BEGIN
  IF __APP__.InRole(@Origin,@AccessOwn)=0 AND __APP__.InRole(@Origin,@AccessManage)=0
   THROW 52003,'Launch permission changed.',1;
  UPDATE __APP__.DispatchRun SET InstanceNo=@pi,State='Running' WHERE LaunchRef=@run;
 END
 ELSE
 BEGIN
  IF @instance IS NULL OR @instance<>@pi THROW 52004,'Wrong process instance.',1;
  IF @state='Cancelled' OR @cycle<>@current
  BEGIN
   SET @done=1;
   GOTO RecordResult;
  END
  IF @state<>'Running' THROW 52005,'Inactive assignment.',1;
  SELECT @stage=w.StageId,@choice=w.Decision,@actor=w.DecidedBy,@why=w.DecisionNote,@completedCaption=s.Caption
   FROM __APP__.Work w JOIN __APP__.Stage s ON s.StageId=w.StageId
   WHERE w.WorkId=@prior AND w.LaunchRef=@run AND w.ClosedAt IS NULL AND s.Status='Active';
  IF @stage IS NULL THROW 52006,'Stale assignment.',1;
  IF @choice IS NOT NULL AND __APP__.CanDecide(@prior,@actor,__APP__.InRole(@actor,@AccessReview),
     __APP__.InRole(@actor,@AccessManage),__APP__.InRole(@actor,__FINANCE__))=1
   SET @prepared=1;
  UPDATE __APP__.Work SET Outcome=IIF(@prepared=1,@choice,'Reissued'),ClosedAt=@now WHERE WorkId=@prior;
  IF @prepared=0
  BEGIN
   SET @event='Reissued';
   SET @message=N'No current authorized decision. Review the task again.';
   SET @actor=@Caller;
  END
  ELSE
  BEGIN
   SET @event=@choice;
   SET @message=CONCAT(@completedCaption,N' (',@choice,N')',CASE WHEN @why IS NOT NULL THEN N'. '+LEFT(@why,120) ELSE N'' END);
   UPDATE __APP__.Stage SET Status=CASE @choice WHEN 'Return' THEN 'Returned' WHEN 'Reject' THEN 'Rejected' ELSE 'Completed' END,
     EndedAt=@now WHERE StageId=@stage;
   IF @choice IN ('Return','Reject')
   BEGIN
    SET @terminal=IIF(@choice='Return',N'Changes requested',N'Rejected');
    UPDATE __APP__.Stage SET Status='Cancelled',EndedAt=@now WHERE RecordId=@id AND Cycle=@cycle AND Status='Pending';
   END
   SET @stage=NULL;
  END
 END
 IF @stage IS NULL AND @terminal IS NULL
  SELECT TOP(1) @stage=StageId FROM __APP__.Stage
   WHERE RecordId=@id AND Cycle=@cycle AND Status='Pending'
     AND ((@independent IS NULL AND Independent=0) OR StageId=@independent)
   ORDER BY SortOrder,StageId;
 IF @stage IS NULL
 BEGIN
  SET @done=1;
  IF @independent IS NULL
  BEGIN
   IF EXISTS(SELECT 1 FROM __APP__.Stage WHERE RecordId=@id AND Cycle=@cycle AND Independent=1 AND Status IN ('Pending','Active'))
    THROW 52007,'Complete the independent work first.',1;
   SET @terminal=ISNULL(@terminal,IIF(@kind='expense',N'Approved',N'Closed'));
   UPDATE __APP__.Record SET Status=@terminal WHERE RecordId=@id;
  END
  UPDATE __APP__.DispatchRun SET State='Finished' WHERE LaunchRef=@run;
 END
 ELSE
 BEGIN
  SELECT @caption=Caption,@routing=Routing,@duration=DurationDays FROM __APP__.Stage WHERE StageId=@stage;
  SET @recipient=__APP__.Recipient(CASE @routing WHEN 'Review' THEN @AccessReview WHEN 'Finance' THEN __FINANCE__
    WHEN 'Manage' THEN @AccessManage END,CASE WHEN @kind='expense' OR @routing='Review' THEN @owner END);
  IF @recipient IS NULL THROW 52008,'No eligible recipient. Resolve K2 role membership before retry.',1;
  UPDATE __APP__.Stage SET Assignee=@recipient,Status='Active',ActivatedAt=ISNULL(ActivatedAt,@now),
   DueDate=ISNULL(DueDate,__APP__.BusinessDue(@now,@duration)) WHERE StageId=@stage;
  INSERT __APP__.Work(LaunchRef,StageId,Assignee) VALUES(@run,@stage,@recipient);
  SET @next=SCOPE_IDENTITY();
  UPDATE __APP__.Record SET Status='In progress' WHERE RecordId=@id;
  INSERT __APP__.Notice(RecordId,Recipient,EventType,Message,DistinctKey)
   VALUES(@id,@recipient,'Assignment',CONCAT(N'Review requested for ',@caption),CONCAT('Work/',@next));
 END
 UPDATE __APP__.Record SET Revision+=1,UpdatedAt=@now WHERE RecordId=@id;
 IF @event IS NOT NULL
  INSERT __APP__.History(RecordId,Cycle,Revision,ActionName,ActorFqn,Note)
   SELECT @id,@cycle,Revision,@event,@actor,IIF(@prepared=1,CONCAT(@completedCaption,CASE WHEN NULLIF(@why,N'') IS NOT NULL THEN N'. '+@why ELSE N'' END),@message)
    FROM __APP__.Record WHERE RecordId=@id;
 IF @stage IS NOT NULL
  INSERT __APP__.History(RecordId,Cycle,Revision,ActionName,ActorFqn,Note)
   SELECT @id,@cycle,Revision,N'Assigned',@Caller,CONCAT(@caption,N' assigned to ',@recipient) FROM __APP__.Record WHERE RecordId=@id;
 IF @terminal IS NOT NULL
  INSERT __APP__.Notice(RecordId,Recipient,EventType,Message,DistinctKey)
   VALUES(@id,@owner,@terminal,@terminal,CONCAT('Outcome/',@pi));
 RecordResult:
 INSERT __APP__.DispatchReceipt(InstanceNo,PriorWork,LaunchRef,NextWork,NextAssignee,Finished)
  VALUES(@pi,@prior,@run,@next,ISNULL(@recipient,N''),@done);
 Emit:
 COMMIT;
 SELECT __MASKS__,CAST(N'<values/>' AS nvarchar(16)) AS MaskAccessEngine,
  CAST(@next AS nvarchar(40)) AS WorkId,ISNULL(@recipient,N'') AS Assignee,@done AS Finished;
END
GO
