SET NOCOUNT ON;
DECLARE @key uniqueidentifier=NEWID(),@upload uniqueidentifier=NEWID(),@k uniqueidentifier=NEWID(),
 @lines nvarchar(max)=N'[{"quantity":2,"price":499.99},{"quantity":1,"price":0.02}]';
EXEC claims.SaveClaim 'TEST:A',@key,@lines,0;
EXEC claims.SaveClaim 'TEST:A',@key,@lines,0;
IF (SELECT COUNT(*) FROM claims.Claim)<>1 OR (SELECT Amount FROM claims.Claim)<>1000 THROW 51999,'Replay or totals',1;
BEGIN TRY EXEC claims.SaveClaim 'TEST:B',@key,@lines,0; THROW 51999,'Foreign replay',1; END TRY
BEGIN CATCH IF ERROR_NUMBER()<>51101 THROW; END CATCH;
BEGIN TRY EXEC claims.SaveClaim 'TEST:B',@k,@lines,1,1,1; THROW 51999,'Foreign edit',1; END TRY
BEGIN CATCH IF ERROR_NUMBER()<>51103 THROW; END CATCH;
BEGIN TRY EXEC claims.SaveClaim 'TEST:A',@k,'[{"quantity":1,"price":-1}]',1,1,1; THROW 51999,'Negative line',1; END TRY
BEGIN CATCH IF ERROR_NUMBER()<>547 THROW; END CATCH;
IF (SELECT COUNT(*) FROM claims.Line)<>2 OR (SELECT Revision FROM claims.Claim)<>1 THROW 51999,'Rollback',1;
BEGIN TRY EXEC claims.Upload 'TEST:B',1,@upload,'test.pdf',0x255044462D31; THROW 51999,'Foreign upload',1; END TRY
BEGIN CATCH IF ERROR_NUMBER()<>51109 THROW; END CATCH;
BEGIN TRY EXEC claims.Upload 'TEST:A',1,@upload,'test.exe',0x255044462D31; THROW 51999,'Wrong type',1; END TRY
BEGIN CATCH IF ERROR_NUMBER()<>51108 THROW; END CATCH;
EXEC claims.Upload 'TEST:A',1,@upload,'test.pdf',0x255044462D31;
EXEC claims.Upload 'TEST:A',1,@upload,'test.pdf',0x255044462D31;
DECLARE @download TABLE(FileName nvarchar(120),Content varbinary(max));
INSERT @download EXEC claims.Download 'TEST:A',@upload;
IF EXISTS(SELECT * FROM @download) THROW 51999,'Quarantine bypass',1;
BEGIN TRY EXEC claims.SaveClaim 'TEST:A',@k,@lines,1,1,1; THROW 51999,'Unscanned upload',1; END TRY
BEGIN CATCH IF ERROR_NUMBER()<>51105 THROW; END CATCH;
BEGIN TRY EXEC claims.RemoveUpload 'TEST:B',@upload; THROW 51999,'Foreign removal',1; END TRY
BEGIN CATCH IF ERROR_NUMBER()<>51111 THROW; END CATCH;
-- Scanner verdict fixture only.
UPDATE claims.Attachment SET ScanState='Clean' WHERE UploadId=@upload;
INSERT @download EXEC claims.Download 'TEST:B',@upload;
IF EXISTS(SELECT * FROM @download) THROW 51999,'Foreign download',1;
INSERT @download EXEC claims.Download 'TEST:A',@upload;
IF (SELECT COUNT(*) FROM @download)<>1 THROW 51999,'Missing file',1;
EXEC claims.SaveClaim 'TEST:A',@k,@lines,1,1,1;
DECLARE @reserved TABLE(Id int,Route varchar(10));
INSERT @reserved EXEC claims.ReserveStart 1;
-- Lost response and retry.
EXEC claims.SaveClaim 'TEST:A',@k,@lines,1,1,1;
INSERT @reserved EXEC claims.ReserveStart 1;
IF (SELECT COUNT(*) FROM @reserved WHERE Route='Senior')<>1 OR (SELECT COUNT(*) FROM claims.Dispatch)<>1 THROW 51999,'Duplicate dispatch',1;
EXEC claims.ConfirmStart 1,351;
INSERT claims.Reviewer VALUES('TEST:B',0),('TEST:C',1),('TEST:A',1);
BEGIN TRY EXEC claims.RecordOutcome 'TEST:B',1,351,2,1; THROW 51999,'Threshold proof bypass',1; END TRY
BEGIN CATCH IF ERROR_NUMBER()<>51112 THROW; END CATCH;
BEGIN TRY EXEC claims.RecordOutcome 'TEST:A',1,351,2,1; THROW 51999,'Self proof',1; END TRY
BEGIN CATCH IF ERROR_NUMBER()<>51112 THROW; END CATCH;
BEGIN TRY EXEC claims.Decide 'TEST:B',1,2,1; THROW 51999,'Threshold bypass',1; END TRY
BEGIN CATCH IF ERROR_NUMBER()<>51107 THROW; END CATCH;
BEGIN TRY EXEC claims.Decide 'TEST:A',1,2,1; THROW 51999,'Self approval',1; END TRY
BEGIN CATCH IF ERROR_NUMBER()<>51107 THROW; END CATCH;
BEGIN TRY EXEC claims.Decide 'TEST:C',1,2,1; THROW 51999,'No task proof',1; END TRY
BEGIN CATCH IF ERROR_NUMBER()<>51107 THROW; END CATCH;
BEGIN TRY EXEC claims.RecordOutcome 'TEST:C',1,352,2,1; THROW 51999,'Wrong process',1; END TRY
BEGIN CATCH IF ERROR_NUMBER()<>51112 THROW; END CATCH;
EXEC claims.RecordOutcome 'TEST:C',1,351,2,1;
EXEC claims.RecordOutcome 'TEST:C',1,351,2,1;
BEGIN TRY EXEC claims.RecordOutcome 'TEST:C',1,351,2,0; THROW 51999,'Changed proof',1; END TRY
BEGIN CATCH IF ERROR_NUMBER()<>51112 THROW; END CATCH;
BEGIN TRY EXEC claims.Decide 'TEST:C',1,2,0; THROW 51999,'Opposite action',1; END TRY
BEGIN CATCH IF ERROR_NUMBER()<>51107 THROW; END CATCH;
EXEC claims.Decide 'TEST:C',1,2,1;
IF (SELECT Stage FROM claims.Claim WHERE Id=1)<>'Approved' THROW 51999,'Approval',1;
SET @k=NEWID();
EXEC claims.SaveClaim 'TEST:A',@k,@lines,0;
PRINT 'PASS atomic save, replay, quarantine, wrong user, totals, threshold, recovery and decision';
GO
-- Purge stale quarantine only. A clean file and a new pending upload must survive.
DECLARE @old uniqueidentifier=NEWID(), @fresh uniqueidentifier=NEWID(), @clean uniqueidentifier=NEWID();
EXEC claims.Upload 'TEST:A',2,@old,'old.pdf',0x255044462D31;
EXEC claims.Upload 'TEST:A',2,@fresh,'new.pdf',0x255044462D32;
EXEC claims.Upload 'TEST:A',2,@clean,'clean.pdf',0x255044462D33;
UPDATE claims.Attachment SET UploadedUtc=DATEADD(day,-8,SYSUTCDATETIME()) WHERE UploadId IN (@old,@clean);
UPDATE claims.Attachment SET ScanState='Clean' WHERE UploadId=@clean;
EXEC claims.PurgeAbandoned;
EXEC claims.PurgeAbandoned;
IF EXISTS(SELECT 1 FROM claims.Attachment WHERE UploadId=@old)
 OR (SELECT COUNT(*) FROM claims.Attachment WHERE UploadId IN (@fresh,@clean))<>2
 THROW 51999,'Quarantine cleanup scope',1;
GO

-- Replace multiple lines, roll back a rejected edit, replay and route on the final total.
DECLARE @draft uniqueidentifier=NEWID(), @edit uniqueidentifier=NEWID(), @send uniqueidentifier=NEWID(),
 @payload nvarchar(max)='[{"quantity":3,"price":333.33},{"quantity":1,"price":0.01}]';
EXEC claims.SaveClaim 'TEST:Lines',@draft,'[{"quantity":1,"price":20}]',0;
DECLARE @id int=(SELECT ClaimId FROM claims.Receipt WHERE RequestId=@draft);
EXEC claims.SaveClaim 'TEST:Lines',@edit,@payload,0,@id,1;
EXEC claims.SaveClaim 'TEST:Lines',@edit,@payload,0,@id,1;
BEGIN TRY EXEC claims.SaveClaim 'TEST:Lines',@send,'[{"quantity":1,"price":999.9900000001}]',1,@id,2;
 THROW 51999,'Silent rounding',1; END TRY
BEGIN CATCH IF ERROR_NUMBER()<>51104 THROW; END CATCH;
BEGIN TRY EXEC claims.SaveClaim 'TEST:Lines',@send,'[{"quantity":2,"price":5,"price":500}]',1,@id,2;
 THROW 51999,'Duplicate price',1; END TRY
BEGIN CATCH IF ERROR_NUMBER()<>51104 THROW; END CATCH;
BEGIN TRY EXEC claims.SaveClaim 'TEST:Lines',@send,'[]',1,@id,2;
 THROW 51999,'Empty lines',1; END TRY
BEGIN CATCH IF ERROR_NUMBER()<>51104 THROW; END CATCH;
IF NOT EXISTS(SELECT 1 FROM claims.Claim WHERE Id=@id AND Revision=2 AND Stage='Draft' AND Amount=1000)
 OR (SELECT COUNT(*) FROM claims.Line WHERE ClaimId=@id)<>2
 OR EXISTS(SELECT 1 FROM claims.Dispatch WHERE ClaimId=@id) THROW 51999,'Failed aggregate rollback',1;
EXEC claims.SaveClaim 'TEST:Lines',@send,'[{"quantity":3,"price":333.33}]',1,@id,2;
IF NOT EXISTS(SELECT 1 FROM claims.Claim c JOIN claims.Dispatch d ON d.ClaimId=c.Id
 WHERE c.Id=@id AND Revision=3 AND Stage='Review' AND Amount=999.99 AND Route='Standard')
 OR (SELECT COUNT(*) FROM claims.Line WHERE ClaimId=@id)<>1 THROW 51999,'Final routing or deletion',1;
GO
