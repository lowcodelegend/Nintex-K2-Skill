-- Generated from k2-data-access.json by New-K2ParticipationSql.ps1. Do not grant direct table access.
-- Callers pass @Person from a trusted system mapping or a server-resolved task recipient, never from a Form.
CREATE TABLE {{p}}ParticipationStep(
  Subject nvarchar(128) NOT NULL, Step nvarchar(60) NOT NULL, PRIMARY KEY(Subject,Step));
CREATE TABLE {{p}}ParticipationSubject(
  Subject nvarchar(128) NOT NULL PRIMARY KEY, WhenNone varchar(8) NOT NULL CHECK(WhenNone IN('Hold','Fallback')),
  FallbackRole nvarchar(128) NULL, CHECK((WhenNone='Fallback' AND FallbackRole IS NOT NULL) OR (WhenNone='Hold' AND FallbackRole IS NULL)));
CREATE TABLE {{p}}ParticipationRule(
  RuleId int NOT NULL PRIMARY KEY, Subject nvarchar(128) NOT NULL, Name nvarchar(60) NOT NULL,
  Kind varchar(9) NOT NULL CHECK(Kind IN('different','same','exclude')), WithinRound bit NOT NULL, BlockRepeat bit NOT NULL,
  OnView bit NOT NULL, OnAssign bit NOT NULL, OnAct bit NOT NULL);
CREATE TABLE {{p}}ParticipationRuleStep(RuleId int NOT NULL, Step nvarchar(60) NOT NULL, PRIMARY KEY(RuleId,Step));
CREATE TABLE {{p}}ParticipationRuleRelation(RuleId int NOT NULL, Relation nvarchar(60) NOT NULL, PRIMARY KEY(RuleId,Relation));
-- The application maintains relations on the server in the same transaction as their source fields.
CREATE TABLE {{p}}RecordRelation(
  Subject nvarchar(128) NOT NULL, RecordId bigint NOT NULL, Relation nvarchar(60) NOT NULL,
  Person nvarchar(256) COLLATE Latin1_General_100_CI_AS NOT NULL, PRIMARY KEY(Subject,RecordId,Relation,Person));
CREATE TABLE {{p}}RecordWork(
  WorkId bigint IDENTITY PRIMARY KEY, Subject nvarchar(128) NOT NULL, RecordId bigint NOT NULL, Round int NOT NULL,
  Step nvarchar(60) NOT NULL, Person nvarchar(256) COLLATE Latin1_General_100_CI_AS NOT NULL,
  Status varchar(8) NOT NULL CHECK(Status IN('Assigned','Acted','Released')), ChangedUtc datetime2 NOT NULL DEFAULT SYSUTCDATETIME(),
  INDEX IX_Record(Subject,RecordId,Step));
GO
-- Returns the first broken rule. Uses are view, assign and act. Use inside the caller's transaction for assign and act.
CREATE PROCEDURE {{p}}CheckParticipation @Subject nvarchar(128), @RecordId bigint, @Round int, @Step nvarchar(60),
  @Person nvarchar(max), @Use varchar(6), @BrokenRule nvarchar(60) OUTPUT AS
BEGIN
  SET NOCOUNT ON;
  SET @BrokenRule=NULL;
  IF @Person IS NULL OR DATALENGTH(@Person)>512 OR @Person NOT LIKE N'_%:_%' OR DATALENGTH(@Person)<>DATALENGTH(TRIM(@Person))
    THROW 51010,'Expected a labelled K2 user',1;
  IF @Use IS NULL OR @Use NOT IN('view','assign','act') OR @RecordId IS NULL
    OR NOT EXISTS(SELECT 1 FROM {{p}}ParticipationSubject WHERE Subject=@Subject)
    THROW 51011,'Unknown participation check',1;
  IF @Use<>'view' AND (@Round IS NULL OR NOT EXISTS(SELECT 1 FROM {{p}}ParticipationStep WHERE Subject=@Subject AND Step=@Step))
    THROW 51011,'Unknown participation step or round',1;
  SELECT TOP(1) @BrokenRule=r.Name FROM {{p}}ParticipationRule r
  WHERE r.Subject=@Subject
    AND ((@Use='view' AND r.OnView=1) OR (((@Use='assign' AND r.OnAssign=1) OR (@Use='act' AND r.OnAct=1))
      AND EXISTS(SELECT 1 FROM {{p}}ParticipationRuleStep s WHERE s.RuleId=r.RuleId AND s.Step=@Step)))
    AND ((r.Kind='exclude' AND EXISTS(
        SELECT 1 FROM {{p}}ParticipationRuleRelation x JOIN {{p}}RecordRelation p ON p.Relation=x.Relation
        WHERE x.RuleId=r.RuleId AND p.Subject=@Subject AND p.RecordId=@RecordId AND p.Person=@Person))
      OR (r.Kind='different' AND EXISTS(
        SELECT 1 FROM {{p}}RecordWork w JOIN {{p}}ParticipationRuleStep s ON s.RuleId=r.RuleId AND s.Step=w.Step
        WHERE w.Subject=@Subject AND w.RecordId=@RecordId AND w.Person=@Person AND w.Status<>'Released'
          AND ((w.Step<>@Step AND (r.WithinRound=0 OR w.Round=@Round)) OR (r.BlockRepeat=1 AND w.Step=@Step AND w.Round<>@Round))))
      OR (r.Kind='same' AND EXISTS(
        SELECT 1 FROM {{p}}RecordWork w JOIN {{p}}ParticipationRuleStep s ON s.RuleId=r.RuleId AND s.Step=w.Step
        WHERE w.Subject=@Subject AND w.RecordId=@RecordId AND w.Status<>'Released' AND w.Step<>@Step AND (r.WithinRound=0 OR w.Round=@Round))
        AND NOT EXISTS(
        SELECT 1 FROM {{p}}RecordWork w JOIN {{p}}ParticipationRuleStep s ON s.RuleId=r.RuleId AND s.Step=w.Step
        WHERE w.Subject=@Subject AND w.RecordId=@RecordId AND w.Status<>'Released' AND w.Step<>@Step AND (r.WithinRound=0 OR w.Round=@Round)
          AND w.Person=@Person)))
  ORDER BY r.RuleId;
END
GO
-- One writer per record. Two assignments cannot both pass before either is visible.
CREATE PROCEDURE {{p}}LockParticipation @Subject nvarchar(128), @RecordId bigint AS
BEGIN
  SET NOCOUNT ON;
  IF @@TRANCOUNT=0 THROW 51012,'Lock participation inside a transaction',1;
  DECLARE @Key nvarchar(255)=CONVERT(nvarchar(64),HASHBYTES('SHA2_256',CONCAT(@Subject,N'|',@RecordId)),2), @Got int;
  EXEC @Got=sp_getapplock @Resource=@Key,@LockMode='Exclusive',@LockOwner='Transaction',@LockTimeout=10000;
  IF @Got<0 THROW 51012,'Participation is busy. Reload before retrying',1;
END
GO
-- @Candidates is an ordered JSON array of individual users resolved on the server. Expand groups first.
-- Pass @Replaces for reassignment and delegation. The earlier assignee is released only if someone else is eligible.
CREATE PROCEDURE {{p}}AssignParticipant @Subject nvarchar(128), @RecordId bigint, @Round int, @Step nvarchar(60),
  @Candidates nvarchar(max), @Replaces bigint=NULL, @IsFallback bit=0,
  @WorkId bigint OUTPUT, @Outcome varchar(8) OUTPUT, @Person nvarchar(256) OUTPUT, @BrokenRule nvarchar(60) OUTPUT, @FallbackRole nvarchar(128) OUTPUT AS
BEGIN
  SET NOCOUNT ON;
  SET XACT_ABORT ON;
  SELECT @WorkId=NULL,@Outcome=NULL,@Person=NULL,@BrokenRule=NULL,@FallbackRole=NULL;
  IF ISJSON(@Candidates) IS NULL OR ISJSON(@Candidates)=0 OR LEFT(LTRIM(@Candidates),1)<>N'[' THROW 51013,'Expected an array of users',1;
  IF EXISTS(SELECT 1 FROM OPENJSON(@Candidates) WHERE [type]<>1 OR DATALENGTH([value])>512) THROW 51013,'Expected an array of users',1;
  BEGIN TRY
    BEGIN TRAN;
    EXEC {{p}}LockParticipation @Subject,@RecordId;
    DECLARE @Old nvarchar(256);
    IF @Replaces IS NOT NULL
    BEGIN
      SELECT @Old=Person FROM {{p}}RecordWork
      WHERE WorkId=@Replaces AND Subject=@Subject AND RecordId=@RecordId AND Round=@Round AND Step=@Step AND Status='Assigned';
      IF @Old IS NULL THROW 51014,'That assignment has changed',1;
      UPDATE {{p}}RecordWork SET Status='Released',ChangedUtc=SYSUTCDATETIME() WHERE WorkId=@Replaces;
    END
    DECLARE @Order int=-1, @Try nvarchar(256), @Rule nvarchar(60);
    WHILE @Outcome IS NULL
    BEGIN
      SET @Try=NULL;
      SELECT TOP(1) @Order=CONVERT(int,[key]),@Try=CONVERT(nvarchar(256),[value]) FROM OPENJSON(@Candidates)
      WHERE CONVERT(int,[key])>@Order AND [type]=1 ORDER BY CONVERT(int,[key]);
      IF @Try IS NULL BREAK;
      IF @Old IS NOT NULL AND @Try COLLATE Latin1_General_100_CI_AS=@Old COLLATE Latin1_General_100_CI_AS CONTINUE;
      EXEC {{p}}CheckParticipation @Subject,@RecordId,@Round,@Step,@Try,'assign',@Rule OUTPUT;
      IF @Rule IS NULL
      BEGIN
        INSERT {{p}}RecordWork(Subject,RecordId,Round,Step,Person,Status) VALUES(@Subject,@RecordId,@Round,@Step,@Try,'Assigned');
        SELECT @WorkId=SCOPE_IDENTITY(),@Person=@Try,@Outcome='Assigned',@BrokenRule=NULL;
      END
      ELSE IF @BrokenRule IS NULL SET @BrokenRule=@Rule;
    END
    IF @Outcome IS NULL
    BEGIN
      IF @Replaces IS NOT NULL UPDATE {{p}}RecordWork SET Status='Assigned' WHERE WorkId=@Replaces;
      SELECT @Outcome=CASE WHEN @IsFallback=0 THEN WhenNone ELSE 'Hold' END,
        @FallbackRole=CASE WHEN @IsFallback=0 THEN FallbackRole END FROM {{p}}ParticipationSubject WHERE Subject=@Subject;
      IF @Outcome IS NULL THROW 51011,'Unknown participation check',1;
    END
    COMMIT;
  END TRY
  BEGIN CATCH
    IF XACT_STATE()<>0 ROLLBACK;
    THROW;
  END CATCH
END
GO
-- Call within the transaction that saves the business decision. Rules are checked again because relations can change.
CREATE PROCEDURE {{p}}RecordParticipantAction @WorkId bigint, @Person nvarchar(max) AS
BEGIN
  SET NOCOUNT ON;
  IF @@TRANCOUNT=0 THROW 51012,'Record the action inside a transaction',1;
  DECLARE @Subject nvarchar(128),@RecordId bigint,@Round int,@Step nvarchar(60),@Rule nvarchar(60),@Error nvarchar(200);
  SELECT @Subject=Subject,@RecordId=RecordId,@Round=Round,@Step=Step FROM {{p}}RecordWork WHERE WorkId=@WorkId;
  IF @Subject IS NULL THROW 51014,'That assignment has changed',1;
  EXEC {{p}}LockParticipation @Subject,@RecordId;
  EXEC {{p}}CheckParticipation @Subject,@RecordId,@Round,@Step,@Person,'act',@Rule OUTPUT;
  IF @Rule IS NOT NULL
  BEGIN
    SET @Error=CONCAT(N'Blocked by participation rule ',@Rule);
    THROW 51015,@Error,1;
  END
  UPDATE {{p}}RecordWork SET Status='Acted',ChangedUtc=SYSUTCDATETIME() WHERE WorkId=@WorkId AND Status='Assigned' AND Person=@Person;
  IF @@ROWCOUNT<>1 THROW 51014,'That assignment has changed',1;
END
GO
