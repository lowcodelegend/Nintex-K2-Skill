-- Development regression. Rollback leaves identity gaps, never business rows.
SET NOCOUNT ON;
IF DB_NAME() <> N'CSD.ServiceCases' THROW 51000,'Wrong database',1;
BEGIN TRY
 BEGIN TRAN;
 INSERT CSD.CaseRecord(Subject,Details,CategoryCode,Reporter,CreatedUtc,StageCode)
 VALUES('Integrity check','Attempt to change server fields','Incident','TEST:Alice','20010101','Closed'),
       ('Scope check','A second requester','Service','TEST:Bob',NULL,NULL);
 DECLARE @other int=SCOPE_IDENTITY(), @id int;
 SELECT @id=MAX(CaseId) FROM CSD.CaseRecord WHERE CaseId<@other AND Reporter='TEST:Alice';
 IF NOT EXISTS(SELECT 1 FROM CSD.CaseRecord WHERE CaseId=@id AND StageCode='New'
   AND CreatedUtc>'20010101' AND DATEADD(hour,8,CreatedUtc)=DueUtc) THROW 51002,'Server metadata not protected',1;
 UPDATE CSD.CaseRecord SET Reporter='TEST:Bob', DueUtc='20010101', CategoryCode='Service' WHERE CaseId=@id;
 IF NOT EXISTS(SELECT 1 FROM CSD.CaseRecord WHERE CaseId=@id AND Reporter='TEST:Alice'
   AND DATEADD(hour,8,CreatedUtc)=DueUtc) THROW 51003,'Original target or owner changed',1;
 DECLARE @mine TABLE(CaseId int, Subject nvarchar(160), StageCode nvarchar(20), CreatedUtc datetime2, DueUtc datetime2);
 INSERT @mine EXEC CSD.MyCases 'TEST:Alice';
 IF NOT EXISTS(SELECT 1 FROM @mine WHERE CaseId=@id) OR EXISTS(SELECT 1 FROM @mine WHERE CaseId=@other)
   THROW 51004,'Reporter scope mismatch',1;
 INSERT CSD.Activity(CaseId,TaskName,Progress,StartDate,EndDate)
 VALUES(@id,'Check scope',20,'20270101','20270102'),(@other,'Other scope',90,'20270101','20270103');
 DECLARE @timeline TABLE(ActivityId int, CaseId int, TaskName nvarchar(120), StartDate char(10), EndDate char(10), Progress int);
 INSERT @timeline EXEC CSD.MyTimeline 'TEST:Alice';
 IF NOT EXISTS(SELECT 1 FROM @timeline WHERE CaseId=@id) OR EXISTS(SELECT 1 FROM @timeline WHERE CaseId=@other)
   THROW 51005,'Timeline scope mismatch',1;
 UPDATE CSD.CaseRecord SET StageCode='Resolved' WHERE CaseId=@id;
 THROW 51006,'Illegal stage transition accepted',1;
END TRY
BEGIN CATCH
 IF @@TRANCOUNT>0 ROLLBACK;
 IF ERROR_NUMBER()<>51001 THROW;
END CATCH;
PRINT 'PASS server fields, service target, two-user case and schedule filters, illegal transition';
GO
DECLARE @checks TABLE (n int identity, expected sysname, statement nvarchar(500));
INSERT @checks VALUES
 ('CK_Activity_Dates',N'INSERT CSD.Activity(CaseId,TaskName,StartDate,EndDate,Progress) VALUES(@id,''Test'',''20270102'',''20270101'',50)'),
 ('CK_Activity_Progress',N'INSERT CSD.Activity(CaseId,TaskName,StartDate,EndDate,Progress) VALUES(@id,''Test'',''20270101'',''20270101'',101)'),
 ('FOREIGN KEY',N'INSERT CSD.Contact(CaseId,ContactName,Email) VALUES(-1,''Example'',''test@example.org'')'),
 ('CK_Complaint_Remedy',N'UPDATE CSD.CaseRecord SET CategoryCode=''Complaint'',Remedy=''  '' WHERE CaseId=@id'),
 ('CK_Case_Subject',N'UPDATE CSD.CaseRecord SET Subject=''  '' WHERE CaseId=@id');
DECLARE @i int=1,@id int,@expected sysname,@statement nvarchar(500);
WHILE @i <= (SELECT COUNT(*) FROM @checks)
BEGIN
 SELECT @expected=expected,@statement=statement FROM @checks WHERE n=@i;
 BEGIN TRY
  BEGIN TRAN;
  INSERT CSD.CaseRecord(Subject,Details,CategoryCode,Reporter) VALUES('Integrity check','Invalid data test','Service','TEST:Alice');
  SET @id=SCOPE_IDENTITY();
  EXEC sys.sp_executesql @statement,N'@id int',@id;
  THROW 51007,'Invalid input accepted',1;
 END TRY
 BEGIN CATCH
  IF @@TRANCOUNT>0 ROLLBACK;
  IF ERROR_NUMBER()<>547 OR CHARINDEX(@expected,ERROR_MESSAGE())=0 THROW;
  PRINT 'PASS '+@expected;
 END CATCH;
 SET @i+=1;
END;
GO
