-- Empty application database only. Expose selected procedures, never these tables.
CREATE SCHEMA claims AUTHORIZATION dbo;
GO
SET QUOTED_IDENTIFIER ON;
GO
CREATE TABLE claims.Claim(
 Id int IDENTITY PRIMARY KEY, OwnerFqn nvarchar(200) NOT NULL,
 Revision int NOT NULL DEFAULT 1, Amount decimal(18,2) NOT NULL,
 Stage varchar(12) NOT NULL DEFAULT 'Draft' CHECK(Stage IN ('Draft','Review','Approved','Rejected')));
CREATE TABLE claims.Line(
 ClaimId int NOT NULL REFERENCES claims.Claim, Position int NOT NULL,
 Quantity int NOT NULL CHECK(Quantity BETWEEN 1 AND 10000),
 UnitPrice decimal(12,2) NOT NULL CHECK(UnitPrice>0),
 PRIMARY KEY(ClaimId,Position));
CREATE TABLE claims.Receipt(
 RequestId uniqueidentifier PRIMARY KEY, ClaimId int NOT NULL REFERENCES claims.Claim,
 Revision int NOT NULL, InputId int, InputRevision int, Payload nvarchar(max) NOT NULL, Submitted bit NOT NULL);
CREATE TABLE claims.Dispatch(
 ClaimId int PRIMARY KEY REFERENCES claims.Claim, Route varchar(10) NOT NULL,
 Status varchar(12) NOT NULL DEFAULT 'Pending' CHECK(Status IN ('Pending','Uncertain','Started')),
 ProcessId int NULL);
CREATE UNIQUE INDEX UX_Dispatch_Process ON claims.Dispatch(ProcessId) WHERE ProcessId IS NOT NULL;
CREATE TABLE claims.Reviewer(Fqn nvarchar(200) PRIMARY KEY, CanApproveHigh bit NOT NULL);
CREATE TABLE claims.Attachment(
 UploadId uniqueidentifier PRIMARY KEY, ClaimId int NOT NULL REFERENCES claims.Claim,
 FileName nvarchar(120) NOT NULL, Content varbinary(max) NOT NULL,
 UploadedUtc datetime2 NOT NULL DEFAULT SYSUTCDATETIME(),
 ScanState varchar(12) NOT NULL DEFAULT 'Pending' CHECK(ScanState IN ('Pending','Clean','Rejected')));
CREATE INDEX IX_Attachment_Claim ON claims.Attachment(ClaimId,ScanState);
GO
-- Owner must come from the authenticated server-side context.
CREATE PROCEDURE claims.WriteClaim @Caller nvarchar(200), @RequestId uniqueidentifier, @Lines nvarchar(max),
 @Submit bit, @Id int=NULL, @ExpectedRevision int=NULL, @OutId int=NULL OUTPUT, @OutRevision int=NULL OUTPUT AS
BEGIN
 SET NOCOUNT ON; SET XACT_ABORT ON;
 IF NULLIF(TRIM(@Caller),'') IS NULL OR @RequestId IS NULL OR @Submit IS NULL OR
    @Lines IS NULL OR ISJSON(@Lines)<>1 OR LEFT(LTRIM(@Lines),1)<>'[' OR DATALENGTH(@Lines)>200000
    THROW 51100,'Invalid request',1;
 -- K2 SQL can supply an ambient transaction. Throw with XACT_ABORT and let its owner roll back.
 DECLARE @local bit=IIF(@@TRANCOUNT=0,1,0);
 BEGIN TRY
  IF @local=1 BEGIN TRAN;
 DECLARE @prior int, @rev int, @amount decimal(18,2), @input int=@Id;
 SELECT @prior=ClaimId,@rev=Revision FROM claims.Receipt WITH(UPDLOCK,HOLDLOCK) WHERE RequestId=@RequestId;
 IF @prior IS NOT NULL
 BEGIN
   IF NOT EXISTS(SELECT 1 FROM claims.Receipt r JOIN claims.Claim c ON r.ClaimId=c.Id
     WHERE RequestId=@RequestId AND OwnerFqn=@Caller AND Submitted=@Submit
     AND CONVERT(varbinary(max),Payload)=CONVERT(varbinary(max),@Lines)
     AND (InputId=@Id OR (InputId IS NULL AND @Id IS NULL))
     AND (InputRevision=@ExpectedRevision OR (InputRevision IS NULL AND @ExpectedRevision IS NULL)))
      THROW 51101,'Conflicting replay',1;
   IF @local=1 COMMIT;
   SET @Id=@prior; GOTO SavedClaim;
 END;
 IF @Id IS NULL AND @ExpectedRevision IS NOT NULL THROW 51102,'Unexpected revision',1;
 IF @Id IS NULL
 BEGIN
   INSERT claims.Claim(OwnerFqn,Amount) VALUES(@Caller,0);
   SET @Id=SCOPE_IDENTITY();
 END
 ELSE
 BEGIN
   UPDATE claims.Claim SET Revision=Revision+1 WHERE Id=@Id AND OwnerFqn=@Caller AND Stage='Draft' AND Revision=@ExpectedRevision;
   IF @@ROWCOUNT<>1 THROW 51103,'Reload or request access',1;
   DELETE claims.Line WHERE ClaimId=@Id;
 END;
 -- Check the original numeric tokens before SQL can round or truncate them.
 IF EXISTS(SELECT 1 FROM OPENJSON(@Lines) WHERE type<>5)
    THROW 51104,'Supply one object per line',1;
 IF EXISTS(
   SELECT 1 FROM OPENJSON(@Lines) l OUTER APPLY OPENJSON(l.value) p
   GROUP BY l.[key]
   HAVING COUNT(*)<>2 OR
     SUM(CASE WHEN p.[key]='quantity' AND p.type=2 AND TRY_CONVERT(int,p.value) IS NOT NULL
              THEN 1 ELSE 0 END)<>1 OR
     SUM(CASE WHEN p.[key]='price' AND p.type=2 AND p.value NOT LIKE '%[eE]%'
              AND TRY_CONVERT(decimal(12,2),p.value) IS NOT NULL
              AND (CHARINDEX('.',p.value)=0 OR LEN(p.value)-CHARINDEX('.',p.value)<=2)
              THEN 1 ELSE 0 END)<>1)
    THROW 51104,'Use whole quantities and currency with at most two decimals',1;
 INSERT claims.Line
 SELECT @Id,CONVERT(int,[key]),CONVERT(int,JSON_VALUE(value,'$.quantity')),CONVERT(decimal(12,2),JSON_VALUE(value,'$.price'))
 FROM OPENJSON(@Lines);
 IF @@ROWCOUNT NOT BETWEEN 1 AND 100 THROW 51104,'Supply one to 100 lines',1;
 SELECT @amount=SUM(Quantity*UnitPrice) FROM claims.Line WHERE ClaimId=@Id;
 IF @Submit=1 AND EXISTS(SELECT 1 FROM claims.Attachment WHERE ClaimId=@Id AND ScanState<>'Clean')
    THROW 51105,'Uncleared attachments',1;
 UPDATE claims.Claim SET Amount=@amount,Stage=IIF(@Submit=1,'Review','Draft') WHERE Id=@Id;
 SELECT @rev=Revision FROM claims.Claim WHERE Id=@Id;
 INSERT claims.Receipt VALUES(@RequestId,@Id,@rev,@input,@ExpectedRevision,@Lines,@Submit);
 IF @Submit=1 INSERT claims.Dispatch(ClaimId,Route) VALUES(@Id,IIF(@amount>=1000,'Senior','Standard'));
 IF @local=1 COMMIT;
 SavedClaim:
 SELECT @OutId=@Id,@OutRevision=@rev;
 END TRY
 BEGIN CATCH
   IF @local=1 AND XACT_STATE()<>0 ROLLBACK;
   THROW;
 END CATCH;
END;
GO
CREATE PROCEDURE claims.SaveClaim @Caller nvarchar(200), @RequestId uniqueidentifier, @Lines nvarchar(max),
 @Submit bit, @Id int=NULL, @ExpectedRevision int=NULL AS
BEGIN
 SET NOCOUNT ON;
 DECLARE @i int,@r int;
 EXEC claims.WriteClaim @Caller,@RequestId,@Lines,@Submit,@Id,@ExpectedRevision,@i OUTPUT,@r OUTPUT;
 SELECT @i AS Id,@r AS Revision;
END;
GO
-- Dispatcher only. Claim once before StartProcess. Uncertain attempts require reconciliation.
CREATE PROCEDURE claims.ReserveStart @Id int AS
 UPDATE claims.Dispatch SET Status='Uncertain' OUTPUT inserted.ClaimId,inserted.Route
 WHERE ClaimId=@Id AND Status='Pending';
GO
CREATE PROCEDURE claims.ConfirmStart @Id int,@ProcessId int AS
BEGIN
 UPDATE claims.Dispatch SET Status='Started',ProcessId=@ProcessId
 WHERE ClaimId=@Id AND Status='Uncertain' AND @ProcessId>0;
 IF @@ROWCOUNT<>1 THROW 51106,'Review process binding',1;
END;
GO
-- Private dispatcher only. Never expose proof writes through the facade.
CREATE TABLE claims.Outcome(
 ClaimId int PRIMARY KEY REFERENCES claims.Dispatch, ProcessId int UNIQUE NOT NULL,
 Actor nvarchar(200) NOT NULL, Revision int NOT NULL, Accepted bit NOT NULL,
 RecordedUtc datetime2 NOT NULL DEFAULT SYSUTCDATETIME());
GO
CREATE PROCEDURE claims.RecordOutcome @Caller nvarchar(200),@Id int,@ProcessId int,@Revision int,@Approve bit AS
BEGIN
 SET NOCOUNT ON;
 INSERT claims.Outcome(ClaimId,ProcessId,Actor,Revision,Accepted)
 SELECT c.Id,d.ProcessId,@Caller,c.Revision,@Approve
 FROM claims.Claim c JOIN claims.Dispatch d ON c.Id=d.ClaimId JOIN claims.Reviewer r ON r.Fqn=@Caller
 WHERE c.Id=@Id AND c.Stage='Review' AND c.OwnerFqn<>@Caller AND c.Revision=@Revision
 AND d.Status='Started' AND d.ProcessId=@ProcessId AND (d.Route='Standard' OR r.CanApproveHigh=1)
 AND @Approve IS NOT NULL AND NOT EXISTS(SELECT 1 FROM claims.Outcome WITH(UPDLOCK,HOLDLOCK) WHERE ClaimId=@Id);
 IF NOT EXISTS(SELECT 1 FROM claims.Outcome WHERE ClaimId=@Id AND ProcessId=@ProcessId
   AND Actor=@Caller AND Revision=@Revision AND Accepted=@Approve) THROW 51112,'Outcome mismatch',1;
END;
GO
CREATE PROCEDURE claims.Decide @Caller nvarchar(200),@Id int,@Revision int,@Approve bit AS
BEGIN
 UPDATE c SET Stage=IIF(@Approve=1,'Approved','Rejected'), Revision=Revision+1
 FROM claims.Claim c JOIN claims.Dispatch d ON c.Id=d.ClaimId JOIN claims.Reviewer r ON r.Fqn=@Caller
 WHERE c.Id=@Id AND c.Stage='Review' AND c.OwnerFqn<>@Caller AND c.Revision=@Revision AND d.Status='Started'
 AND (d.Route='Standard' OR r.CanApproveHigh=1) AND @Approve IS NOT NULL
 AND EXISTS(SELECT 1 FROM claims.Outcome o WHERE o.ClaimId=c.Id AND o.ProcessId=d.ProcessId
   AND o.Actor=@Caller AND o.Revision=@Revision AND o.Accepted=@Approve);
 IF @@ROWCOUNT<>1 THROW 51107,'Review denied or stale',1;
END;
GO
CREATE PROCEDURE claims.Upload @Caller nvarchar(200),@Id int,@Upload uniqueidentifier,
 @FileName nvarchar(120),@Content varbinary(max) AS
BEGIN
 SET XACT_ABORT ON;
 IF @FileName IS NULL OR @FileName LIKE '%[^a-zA-Z0-9 ._-]%' COLLATE Latin1_General_100_BIN2
    OR RIGHT(@FileName,4)<>'.pdf' OR @Content IS NULL OR DATALENGTH(@Content) NOT BETWEEN 6 AND 5242880
    OR SUBSTRING(@Content,1,5)<>0x255044462D THROW 51108,'Invalid PDF',1;
 -- K2 SQL can supply an ambient transaction. Throw with XACT_ABORT and let its owner roll back.
 DECLARE @local bit=IIF(@@TRANCOUNT=0,1,0);
 BEGIN TRY
  IF @local=1 BEGIN TRAN;
 IF NOT EXISTS(SELECT 1 FROM claims.Claim WITH(UPDLOCK,HOLDLOCK) WHERE Id=@Id AND OwnerFqn=@Caller AND Stage='Draft')
    THROW 51109,'Upload denied',1;
 IF NOT EXISTS(SELECT 1 FROM claims.Attachment WHERE UploadId=@Upload)
    INSERT claims.Attachment(UploadId,ClaimId,FileName,Content) VALUES(@Upload,@Id,@FileName,@Content);
 ELSE IF NOT EXISTS(SELECT 1 FROM claims.Attachment WHERE UploadId=@Upload AND ClaimId=@Id AND FileName=@FileName AND Content=@Content)
    THROW 51110,'Upload conflict',1;
 IF @local=1 COMMIT;
 END TRY
 BEGIN CATCH
   IF @local=1 AND XACT_STATE()<>0 ROLLBACK;
   THROW;
 END CATCH;
END;
GO
CREATE PROCEDURE claims.Download @Caller nvarchar(200),@Upload uniqueidentifier AS
 SELECT a.FileName,a.Content FROM claims.Attachment a JOIN claims.Claim c ON c.Id=a.ClaimId
 WHERE UploadId=@Upload AND OwnerFqn=@Caller AND ScanState='Clean';
GO
CREATE PROCEDURE claims.RemoveUpload @Caller nvarchar(200),@Upload uniqueidentifier AS
BEGIN
 DELETE a FROM claims.Attachment a JOIN claims.Claim c ON a.ClaimId=c.Id
 WHERE a.UploadId=@Upload AND c.OwnerFqn=@Caller AND c.Stage='Draft';
 IF @@ROWCOUNT<>1 THROW 51111,'Delete denied',1;
END;
GO
-- Maintenance identity only, after the configured scan retry interval.
CREATE PROCEDURE claims.PurgeAbandoned AS
 DELETE a FROM claims.Attachment a JOIN claims.Claim c ON a.ClaimId=c.Id
 WHERE c.Stage='Draft' AND a.ScanState<>'Clean' AND UploadedUtc<DATEADD(day,-7,SYSUTCDATETIME());
GO
