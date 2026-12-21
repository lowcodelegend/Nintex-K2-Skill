 ELSE IF @Verb='Submit'
 BEGIN
  SubmitRecord:
  IF @draft=0 THROW 51040,'Only a saved draft can be submitted.',1;
  IF @kind='expense' AND (@total<=0 OR @total<>(SELECT SUM(Amount) FROM __APP__.ExpenseLine WHERE RecordId=@id))
   THROW 51041,'Add a valid expense line before submitting.',1;
  IF @receipt=1 AND NOT EXISTS(SELECT 1 FROM __APP__.Document WHERE RecordId=@id AND Withdrawn=0)
   THROW 51042,'Add the required supporting document.',1;
  IF NOT EXISTS(SELECT 1 FROM __APP__.StageDefinition WHERE Active=1 AND MinimumTotal<=@total AND Skippable=0)
   THROW 51043,'Configure at least one mandatory stage.',1;
  SET @event='Submit';
  SET @cycle+=1;
  INSERT __APP__.Stage(RecordId,Cycle,SourceDefinition,DefinitionRevision,Caption,Routing,SortOrder,DurationDays,Skippable)
   SELECT @id,@cycle,DefinitionId,@def,Caption,Routing,SortOrder,DurationDays,Skippable
    FROM __APP__.StageDefinition WHERE Active=1 AND MinimumTotal<=@total;
  IF EXISTS(SELECT 1 FROM __APP__.Stage WHERE RecordId=@id AND Cycle=@cycle AND
    __APP__.Recipient(CASE Routing WHEN 'Review' THEN @AccessReview WHEN 'Finance' THEN __FINANCE__ WHEN 'Manage' THEN @AccessManage END,
     CASE WHEN @kind='expense' OR Routing='Review' THEN @owner END) IS NULL)
    THROW 51044,'No eligible user for a required stage. Check K2 roles.',1;
  SET @launch=NEWID();
  INSERT __APP__.DispatchRun(LaunchRef,RecordId,Cycle,LaunchedBy) VALUES(@launch,@id,@cycle,@Caller);
  UPDATE __APP__.Record SET Cycle=@cycle,Status='Submitted' WHERE RecordId=@id;
  SET @message=N'Submission saved. Refresh to see the assigned work.';
 END
 ELSE IF @Verb='Comment'
 BEGIN
  IF @NoteIn IS NULL OR LEN(@NoteIn)>500 THROW 51045,'Enter a comment up to 500 characters.',1;
  IF @status IN ('Cancelled','Closed','Approved','Rejected') THROW 51046,'This record is closed.',1;
  SET @message=N'Comment recorded.';SET @note=@NoteIn;
  IF @owner<>@Caller
   INSERT __APP__.Notice(RecordId,Recipient,EventType,Message,DistinctKey)
    VALUES(@id,@owner,'Comment',CONCAT('New comment on ',@id),CONCAT('Note/',@nonce));
 END
 ELSE IF @Verb IN ('Invite','Revoke')
 BEGIN
  IF @canPlan=0 OR @TextIn IS NULL OR LEN(@TextIn)>256 OR @TextIn=@owner
   THROW 51047,'Choose an eligible participant other than the owner.',1;
  IF @Verb='Invite'
  BEGIN
   IF (__APP__.InRole(@TextIn,@AccessReview)=0 AND __APP__.InRole(@TextIn,@AccessOwn)=0) OR
    EXISTS(SELECT 1 FROM __APP__.Participant WHERE RecordId=@id AND MemberFqn=@TextIn)
    THROW 51048,'Select a new participant in a current project role.',1;
   INSERT __APP__.Participant(RecordId,MemberFqn,AddedBy,AddedAt) VALUES(@id,@TextIn,@Caller,@now);
   INSERT __APP__.Notice(RecordId,Recipient,EventType,Message,DistinctKey)
    VALUES(@id,@TextIn,'Access',CONCAT('Invited to ',@id),CONCAT('Invite/',@nonce));
   SET @message=N'Participant added.';
  END
  ELSE
  BEGIN
   DELETE __APP__.Participant WHERE RecordId=@id AND MemberFqn=@TextIn;
   IF @@ROWCOUNT<>1 THROW 51049,'Select an existing participant.',1;
   SET @message=N'Participant removed. Separate task grants still apply.';
  END
  SET @note=CONCAT(@message,N' ',@TextIn);
 END
 ELSE IF @isConfig=1
 BEGIN
  IF @kind<>'investigation' OR ISNULL(TRY_CONVERT(int,@DefinitionIn),0)<>@def THROW 51050,'Reopen the current stage configuration.',1;
  IF @Verb='Define'
  BEGIN
   IF @TextIn IS NULL OR LEN(@TextIn)>70 OR ISNULL(@val,0) NOT BETWEEN 1 AND 30 OR
     ISNULL(@TypeIn,'') NOT IN ('Required','Optional') THROW 51051,'Enter a stage, 1 to 30 business days and a valid type.',1;
   IF EXISTS(SELECT 1 FROM __APP__.StageDefinition WHERE Caption=@TextIn AND DefinitionId<>ISNULL(@child,0))
    THROW 51160,'Choose a unique stage name. Retired definitions retain their names.',1;
   IF ISNULL(@child,0)>0
   BEGIN
    UPDATE __APP__.StageDefinition SET Caption=@TextIn,DurationDays=@val,Skippable=IIF(@TypeIn='Optional',1,0)
     WHERE DefinitionId=@child AND Active=1 AND Routing='Review';
    IF @@ROWCOUNT<>1 THROW 51052,'Select a review stage.',1;
   END
   ELSE
   BEGIN
    SELECT @order=MAX(SortOrder)+100 FROM __APP__.StageDefinition WHERE Routing='Review';
    IF ISNULL(@order,0)>=90000 THROW 51053,'Review stage capacity reached.',1;
    INSERT __APP__.StageDefinition(Caption,Routing,SortOrder,DurationDays,Skippable)
     VALUES(@TextIn,'Review',ISNULL(@order,100),@val,IIF(@TypeIn='Optional',1,0));
   END
   SET @message=N'Stage template saved. Active cases retain their snapshot.';
  END
  ELSE IF @Verb='RetireStep'
  BEGIN
   UPDATE __APP__.StageDefinition SET Active=0 WHERE DefinitionId=@child AND Active=1 AND Routing='Review' AND Skippable=1;
   IF @@ROWCOUNT<>1 THROW 51054,'Only optional review definitions can be retired.',1;
   SET @message=N'Optional template stage retired.';
  END
  ELSE IF @Verb='Calendar'
  BEGIN
   IF @date IS NULL OR @TextIn IS NULL OR LEN(@TextIn)>80 OR @date<CONVERT(date,@now) THROW 51055,'Enter a current or future holiday and a label.',1;
   IF EXISTS(SELECT 1 FROM __APP__.Holiday WHERE BusinessDate=@date) THROW 51161,'A closure already exists on this date.',1;
   INSERT __APP__.Holiday(BusinessDate,Caption) VALUES(@date,@TextIn);
   SET @message=N'Holiday saved for future due dates.';
  END
  ELSE IF @Verb='ResetDay'
  BEGIN
   IF @demo=0 OR @shift=0 THROW 51162,'No simulated business date to reset.',1;
   IF EXISTS(SELECT 1 FROM __APP__.Work WHERE TransferMode='Escalate' AND ClosedAt IS NULL)
    THROW 51164,'Complete the escalated work before restoring the calendar.',1;
   UPDATE __APP__.Policy SET DayShift=0 WHERE PolicyId=1;
   SET @shift=0;
   SET @message=N'Test calendar restored to today.';
  END
  ELSE
  BEGIN
   IF @demo=0 OR ISNULL(@val,0) NOT BETWEEN 1 AND 30 OR @shift+@val>45 THROW 51056,'This date change is available only in a bounded test workspace.',1;
   UPDATE __APP__.Policy SET DayShift+=@val WHERE PolicyId=1;
   SET @shift+=@val;
   SET @message=N'Test calendar advanced within this workspace.';
  END
  UPDATE __APP__.Policy SET DefinitionRevision+=1 WHERE PolicyId=1;
  SET @def+=1;
  INSERT __APP__.ConfigurationLog(DefinitionRevision,ChangedBy,Operation,Details)
   VALUES(@def,@Caller,@Verb,CONCAT(@child,N' ',@TextIn,N' ',@ValueIn,N' ',@TypeIn,N' ',@DateIn));
 END
 ELSE IF @Verb IN ('Insert','AddWork','MoveUp','Skip')
 BEGIN
  IF @canPlan=0 OR @status<>'In progress' THROW 51057,'Only a manager can plan an active case.',1;
  IF EXISTS(SELECT 1 FROM __APP__.Work w JOIN __APP__.Stage s ON w.StageId=s.StageId
    WHERE s.RecordId=@id AND w.Decision IS NOT NULL AND w.ClosedAt IS NULL) THROW 51058,'A decision is in progress. Refresh the record.',1;
  SELECT @seq=SortOrder FROM __APP__.Stage WHERE RecordId=@id AND Cycle=@cycle AND Independent=0 AND Status='Active';
  IF @seq IS NULL OR @seq>=90000 THROW 51059,'A review stage must be active.',1;
  IF @Verb IN ('Insert','AddWork','MoveUp') AND (@NoteIn IS NULL OR LEN(@NoteIn)>500)
   THROW 51163,'Give a reason for changing the work plan.',1;
  IF @Verb IN ('Insert','AddWork')
  BEGIN
   IF @TextIn IS NULL OR LEN(@TextIn)>70 OR ISNULL(@val,0) NOT BETWEEN 1 AND 30 OR
    EXISTS(SELECT 1 FROM __APP__.Stage WHERE RecordId=@id AND Cycle=@cycle AND Caption=@TextIn)
    THROW 51060,'Give the work a unique name and duration in business days.',1;
   IF __APP__.Recipient(@AccessReview,@owner) IS NULL THROW 51061,'No eligible reviewer.',1;
   IF @Verb='AddWork'
    SELECT @order=ISNULL(MAX(SortOrder),100000)+1 FROM __APP__.Stage WHERE RecordId=@id AND Cycle=@cycle AND Independent=1;
   ELSE
   BEGIN
    SELECT @order=ISNULL(MAX(SortOrder),@seq)+1 FROM __APP__.Stage WHERE RecordId=@id AND Cycle=@cycle AND Independent=0 AND SortOrder>=@seq AND SortOrder<@seq+100;
    IF @order>=@seq+100 THROW 51062,'No stage positions left at this point.',1;
   END
   INSERT __APP__.Stage(RecordId,Cycle,DefinitionRevision,Caption,Routing,SortOrder,DurationDays,Skippable,Independent)
    VALUES(@id,@cycle,@def,@TextIn,'Review',@order,@val,IIF(@Verb='Insert',1,0),IIF(@Verb='AddWork',1,0));
   SET @stage=SCOPE_IDENTITY();
   IF @Verb='AddWork'
   BEGIN
    SET @launch=NEWID();
    INSERT __APP__.DispatchRun(LaunchRef,RecordId,Cycle,IndependentStage,LaunchedBy) VALUES(@launch,@id,@cycle,@stage,@Caller);
    SET @message=N'Independent work saved. Refresh to verify its assignment.';
   END
   ELSE SET @message=N'Optional review inserted after the active stage.';
   SET @note=CONCAT(@TextIn,N' · ',@NoteIn);
  END
  ELSE
  BEGIN
   SELECT @order=SortOrder FROM __APP__.Stage WHERE RecordId=@id AND StageId=@child AND Cycle=@cycle AND Status='Pending' AND Independent=0 AND Routing='Review';
   IF @order IS NULL THROW 51063,'Select a pending review stage.',1;
   IF @Verb='Skip'
   BEGIN
    IF @NoteIn IS NULL OR LEN(@NoteIn)>500 THROW 51064,'Record why this stage can be skipped.',1;
    UPDATE __APP__.Stage SET Status='Skipped',EndedAt=@now WHERE StageId=@child AND Skippable=1;
    IF @@ROWCOUNT<>1 THROW 51065,'A mandatory stage cannot be skipped.',1;
    SET @message=N'Optional stage skipped.';SET @note=CONCAT(@child,N' · ',@NoteIn);
   END
   ELSE
   BEGIN
    SELECT TOP(1) @stage=StageId,@seq=SortOrder FROM __APP__.Stage WHERE RecordId=@id AND Cycle=@cycle AND Independent=0
      AND SortOrder<@order AND Status='Pending' ORDER BY SortOrder DESC;
    IF @stage IS NULL THROW 51066,'No earlier pending stage.',1;
    UPDATE __APP__.Stage SET SortOrder=-1 WHERE StageId=@child;
    UPDATE __APP__.Stage SET SortOrder=@order WHERE StageId=@stage;
    UPDATE __APP__.Stage SET SortOrder=@seq WHERE StageId=@child;
    SET @message=N'Pending stages reordered.';SET @note=CONCAT(@child,N' before ',@stage,N' · ',@NoteIn);
   END
  END
 END
 ELSE IF @Verb IN ('Reminder','Escalate')
 BEGIN
  IF @canPlan=0 OR @status<>'In progress' THROW 51067,'Manager access to an active case required.',1;
  -- A sandbox shift affects deadline checks only. No fabricated audit or assignment times.
  DECLARE @due date,@assigned nvarchar(256),@asOf date=CONVERT(date,DATEADD(day,@shift,@now));
  SELECT @work=w.WorkId,@due=s.DueDate,@assigned=w.Assignee FROM __APP__.Stage s JOIN __APP__.Work w ON w.StageId=s.StageId
    WHERE s.RecordId=@id AND s.StageId=@child AND s.Cycle=@cycle AND s.Status='Active' AND w.ClosedAt IS NULL AND w.Decision IS NULL;
  IF @work IS NULL OR @due IS NULL OR @due>@asOf THROW 51068,'Select work that is due or overdue.',1;
  IF @Verb='Escalate'
  BEGIN
   IF @due>=@asOf OR @Caller=@assigned THROW 51069,'Escalation requires overdue work for another person.',1;
   UPDATE __APP__.Stage SET Escalated=1 WHERE StageId=@child AND Escalated=0;
   IF @@ROWCOUNT<>1 THROW 51070,'This stage is already escalated.',1;
   UPDATE __APP__.Work SET Alternate=@Caller,TransferMode='Escalate' WHERE WorkId=@work AND Alternate IS NULL;
   IF @@ROWCOUNT<>1 THROW 51071,'Resolve existing transfers first.',1;
   SET @assigned=@Caller;
   SET @message=N'Overdue work escalated to the manager.';
  END
  ELSE SET @message=N'Reminder recorded in the assigned user inbox.';
  IF EXISTS(SELECT 1 FROM __APP__.Notice WHERE DistinctKey=CONCAT(@Verb,N'/',@work)) THROW 51072,'This alert has already been sent to the inbox.',1;
  INSERT __APP__.Notice(RecordId,Recipient,EventType,Message,DistinctKey)
   VALUES(@id,@assigned,@Verb,CONCAT(@Verb,N' · ',@id,N' · due ',CONVERT(nvarchar(10),@due,23)),CONCAT(@Verb,N'/',@work));
 END
 ELSE IF @Verb IN ('GrantDelegate','GrantRedirect')
 BEGIN
  IF @canPlan=0 OR @status<>'In progress' OR @NoteIn IS NULL OR LEN(@NoteIn)>500 THROW 51073,'Manager approval and a reason are required.',1;
  UPDATE w SET Alternate=@Caller,TransferMode=IIF(@Verb='GrantDelegate','Delegate','Redirect')
    FROM __APP__.Work w JOIN __APP__.Stage s ON s.StageId=w.StageId
    WHERE w.WorkId=@work AND s.RecordId=@id AND s.StageId=@child AND s.Status='Active' AND s.Cycle=@cycle AND w.ClosedAt IS NULL AND w.Assignee<>@Caller AND w.Decision IS NULL
     AND (w.Alternate IS NULL OR (w.Alternate=@Caller AND w.TransferMode='Delegate' AND @Verb='GrantRedirect'));
  IF @@ROWCOUNT<>1 THROW 51074,'Use an available active task for another reviewer.',1;
  SET @message=N'Alternate decision authority recorded. Verify the corresponding K2 worklist transfer.';
  SET @note=CONCAT(@work,N' · ',@NoteIn);
 END
 ELSE IF @Verb IN ('Approve','Return','Reject','Complete')
 BEGIN
  IF __APP__.CanDecide(@work,@Caller,@review,@manage,@finance)=0 THROW 51075,'Not authorized for this assignment.',1;
  IF (@kind='expense' AND @Verb='Complete') OR (@kind='investigation' AND @Verb<>'Complete') THROW 51076,'Invalid outcome for this work.',1;
  IF (@Verb IN ('Return','Reject') AND @NoteIn IS NULL) OR LEN(@NoteIn)>500 THROW 51077,'Give a reason within 500 characters.',1;
  IF EXISTS(SELECT 1 FROM __APP__.Work w JOIN __APP__.Stage s ON s.StageId=w.StageId WHERE w.WorkId=@work AND s.Independent=0 AND s.Routing='Manage')
    AND EXISTS(SELECT 1 FROM __APP__.Stage WHERE RecordId=@id AND Cycle=@cycle AND Independent=1 AND Status IN ('Pending','Active'))
    THROW 51078,'Complete independent work before closing this case.',1;
  UPDATE __APP__.Work SET Decision=@Verb,DecisionNote=@NoteIn,DecidedBy=@Caller,DecidedAt=@now WHERE WorkId=@work AND ClosedAt IS NULL AND Decision IS NULL;
  IF @@ROWCOUNT<>1 THROW 51079,'A decision was already recorded. Reconcile the task.',1;
  SET @event='Decision recorded';
  SET @note=CONCAT(@Verb,N' · ',@NoteIn);
  SET @message=N'Decision recorded. Confirm the task to apply it.';
 END
 ELSE IF @Verb='Cancel'
 BEGIN
  IF NOT EXISTS(SELECT 1 FROM __APP__.CaseActions(@id,@myRecord,@canPlan) WHERE Verb='Cancel') OR @NoteIn IS NULL OR LEN(@NoteIn)>500
   THROW 51080,'Owner or manager and a reason required to cancel an open record.',1;
  UPDATE __APP__.Record SET Status='Cancelled' WHERE RecordId=@id;
  UPDATE __APP__.DispatchRun SET State='Cancelled' WHERE RecordId=@id AND Cycle=@cycle AND State IN ('Running','Ready');
  UPDATE __APP__.Stage SET Status='Cancelled',EndedAt=@now WHERE RecordId=@id AND Cycle=@cycle AND Status IN ('Active','Pending');
  UPDATE w SET ClosedAt=@now,Outcome='Cancelled' FROM __APP__.Work w JOIN __APP__.Stage s ON s.StageId=w.StageId
   WHERE s.RecordId=@id AND s.Cycle=@cycle AND w.ClosedAt IS NULL;
  SET @message=N'Record cancelled. Close outstanding tasks in K2.'; SET @note=@NoteIn;
 END
 ELSE IF @Verb='Reopen'
 BEGIN
  IF NOT EXISTS(SELECT 1 FROM __APP__.CaseActions(@id,@myRecord,@canPlan) WHERE Verb='Reopen') OR @NoteIn IS NULL OR LEN(@NoteIn)>500
   THROW 51081,'A manager must give a reason to reopen a closed case.',1;
  UPDATE __APP__.Record SET Status='Draft' WHERE RecordId=@id;
  SET @message=N'Reopened for revision. Existing history retained.'; SET @note=@NoteIn;
 END
 ELSE THROW 51082,'Unsupported command.',1;
