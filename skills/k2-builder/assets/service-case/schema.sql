-- Run only in the dedicated application database. Every timestamp is UTC.
SET XACT_ABORT ON;
IF DB_NAME() <> N'CSD.ServiceCases' THROW 51000, 'Wrong database', 1;
IF SCHEMA_ID('CSD') IS NULL EXEC('CREATE SCHEMA CSD AUTHORIZATION dbo');
GO
IF OBJECT_ID('CSD.Category') IS NULL
 CREATE TABLE CSD.Category (
  CategoryCode nvarchar(24) PRIMARY KEY,
  CategoryName nvarchar(80) NOT NULL UNIQUE,
  TargetHours int NOT NULL CONSTRAINT CK_Category_Target CHECK(TargetHours BETWEEN 1 AND 8760)
 );
IF OBJECT_ID('CSD.Stage') IS NULL
 CREATE TABLE CSD.Stage(StageCode nvarchar(20) PRIMARY KEY,StageName nvarchar(60) NOT NULL UNIQUE, Terminal bit NOT NULL);
INSERT CSD.Category SELECT * FROM (VALUES
 ('Service','Service request',72),('Incident','Incident',8),('Complaint','Complaint',48)) s(k,n,h)
 WHERE NOT EXISTS(SELECT 1 FROM CSD.Category WHERE CategoryCode=s.k);
INSERT CSD.Stage SELECT * FROM (VALUES
 ('New','New',0),('Review','In review',0),('Resolved','Resolved',1),('Closed','Closed without action',1)) s(k,n,terminal)
 WHERE NOT EXISTS(SELECT 1 FROM CSD.Stage WHERE StageCode=s.k);
IF OBJECT_ID('CSD.CaseRecord') IS NULL
BEGIN
 CREATE TABLE CSD.CaseRecord(
  CaseId int IDENTITY PRIMARY KEY,
  Subject nvarchar(160) NOT NULL CONSTRAINT CK_Case_Subject CHECK(LEN(TRIM(Subject))>=3),
  Details nvarchar(2000) NOT NULL CONSTRAINT CK_Case_Details CHECK(LEN(TRIM(Details))>=10),
  CategoryCode nvarchar(24) NOT NULL REFERENCES CSD.Category,
  Remedy nvarchar(400) NULL,
  CONSTRAINT CK_Complaint_Remedy CHECK(CategoryCode <> 'Complaint' OR NULLIF(TRIM(Remedy),'') IS NOT NULL),
  Reporter nvarchar(254) NOT NULL,
  StageCode nvarchar(20) NULL REFERENCES CSD.Stage,
  CreatedUtc datetime2(3) NULL,
  DueUtc datetime2(3) NULL,
  ClosedUtc datetime2(3) NULL
 );
 CREATE INDEX IX_Case_StageDue ON CSD.CaseRecord(StageCode, DueUtc);
 CREATE INDEX IX_Case_Reporter ON CSD.CaseRecord(Reporter, CaseId);
END;
IF OBJECT_ID('CSD.Activity') IS NULL
BEGIN
 CREATE TABLE CSD.Activity(
  ActivityId int IDENTITY PRIMARY KEY,
  CaseId int NOT NULL REFERENCES CSD.CaseRecord,
  TaskName nvarchar(120) NOT NULL CONSTRAINT CK_Activity_Name CHECK(LEN(TRIM(TaskName))>=3),
  StartDate date NOT NULL, EndDate date NOT NULL,
  Progress int NOT NULL CONSTRAINT CK_Activity_Progress CHECK(Progress BETWEEN 0 AND 100),
  CONSTRAINT CK_Activity_Dates CHECK(EndDate>=StartDate)
 );
 CREATE INDEX IX_Activity_Case ON CSD.Activity(CaseId, StartDate);
END;
IF OBJECT_ID('CSD.Contact') IS NULL
BEGIN
 CREATE TABLE CSD.Contact(
  ContactId int IDENTITY PRIMARY KEY,
  CaseId int NOT NULL REFERENCES CSD.CaseRecord,
  ContactName nvarchar(120) NOT NULL CONSTRAINT CK_Contact_Name CHECK(LEN(TRIM(ContactName))>=2),
  Email nvarchar(254) NOT NULL,
  UNIQUE (CaseId, Email)
 );
END;
IF OBJECT_ID('CSD.StageHistory') IS NULL
BEGIN
 CREATE TABLE CSD.StageHistory(
  EntryId bigint IDENTITY PRIMARY KEY, CaseId int NOT NULL REFERENCES CSD.CaseRecord,
  StageCode nvarchar(20) NOT NULL REFERENCES CSD.Stage, ChangedUtc datetime2(3) NOT NULL DEFAULT SYSUTCDATETIME()
 );
 CREATE INDEX IX_StageHistory_Case ON CSD.StageHistory(CaseId, EntryId);
END;
GO
CREATE OR ALTER TRIGGER CSD.CaseLifecycle ON CSD.CaseRecord AFTER INSERT,UPDATE AS
BEGIN
 SET NOCOUNT ON;
 IF TRIGGER_NESTLEVEL(@@PROCID)>1 RETURN;
 DECLARE @now datetime2(3)=SYSUTCDATETIME();
 IF EXISTS(SELECT 1 FROM inserted i JOIN deleted d ON i.CaseId=d.CaseId
  WHERE i.StageCode<>d.StageCode AND NOT ((d.StageCode='New' AND i.StageCode='Review')
   OR (d.StageCode='Review' AND i.StageCode IN ('Resolved','Closed'))))
 THROW 51001,'Invalid case transition',1;
 -- Freeze the original service target and reporter. Ignore caller-supplied creation metadata.
 UPDATE c SET CreatedUtc=COALESCE(d.CreatedUtc,@now),Reporter=COALESCE(d.Reporter,i.Reporter),
  StageCode=CASE WHEN d.CaseId IS NULL THEN 'New' ELSE COALESCE(i.StageCode,d.StageCode) END,
  DueUtc=COALESCE(d.DueUtc,DATEADD(hour,k.TargetHours,@now)),
  ClosedUtc=CASE WHEN d.CaseId IS NOT NULL AND i.StageCode IN ('Resolved','Closed') THEN COALESCE(d.ClosedUtc,@now) ELSE d.ClosedUtc END
 FROM CSD.CaseRecord c JOIN inserted i ON i.CaseId=c.CaseId LEFT JOIN deleted d ON d.CaseId=c.CaseId
 JOIN CSD.Category k ON k.CategoryCode=i.CategoryCode;
 INSERT CSD.StageHistory(CaseId,StageCode)
 SELECT c.CaseId,c.StageCode FROM CSD.CaseRecord c JOIN inserted i ON i.CaseId=c.CaseId
 LEFT JOIN deleted d ON d.CaseId=c.CaseId WHERE d.CaseId IS NULL OR c.StageCode<>d.StageCode;
END;
GO
CREATE OR ALTER VIEW CSD.DeskSummary AS
SELECT COUNT(*) TotalCases, COUNT(CASE WHEN s.Terminal=0 THEN 1 END) OpenCases,
 COUNT(CASE WHEN s.Terminal=0 AND c.DueUtc<SYSUTCDATETIME() THEN 1 END) Overdue,
 COUNT(CASE WHEN s.Terminal=1 AND c.ClosedUtc<=c.DueUtc THEN 1 END) ClosedOnTime
 FROM CSD.CaseRecord c JOIN CSD.Stage s ON c.StageCode=s.StageCode;
GO
CREATE OR ALTER PROCEDURE CSD.MyTimeline @Actor nvarchar(254) AS
SET NOCOUNT ON;
SELECT TOP (200) a.ActivityId, a.CaseId, a.TaskName, CONVERT(char(10),a.StartDate,23) StartDate,
 CONVERT(char(10),a.EndDate,23) EndDate, a.Progress
 FROM CSD.Activity a JOIN CSD.CaseRecord c ON c.CaseId=a.CaseId
 JOIN CSD.Stage s ON s.StageCode=c.StageCode WHERE s.Terminal=0 AND c.Reporter=@Actor ORDER BY a.StartDate,a.ActivityId;
GO
CREATE OR ALTER PROCEDURE CSD.MyCases @Actor nvarchar(254) AS
BEGIN
 SET NOCOUNT ON;
 SELECT TOP (200) CaseId,Subject,StageCode,CreatedUtc,DueUtc FROM CSD.CaseRecord
 WHERE Reporter=@Actor ORDER BY CaseId DESC;
END;
GO
