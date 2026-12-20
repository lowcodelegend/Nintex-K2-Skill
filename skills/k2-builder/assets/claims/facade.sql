-- Publish only this facade database through the K2 SQL service.
-- The private store holds all tables, role membership and dispatch methods.
CREATE SCHEMA XCL AUTHORIZATION dbo;
GO
CREATE PROCEDURE XCL.SaveDraft @Caller nvarchar(200), @Request uniqueidentifier,
 @Items nvarchar(max), @RecordId int, @Version int, @ForReview bit AS
BEGIN
 SET NOCOUNT ON;
 DECLARE @i int=NULLIF(@RecordId,0), @r int=NULLIF(@Version,0);
 IF @RecordId IS NULL OR @Version IS NULL OR (@RecordId=0 AND @Version<>0)
    THROW 51120,'Pass zero for both new record keys or supply a revision',1;
 DECLARE @oi int,@orv int;
 EXEC [XCL.ClaimStore].claims.WriteClaim @Caller,@Request,@Items,@ForReview,@i,@r,@oi OUTPUT,@orv OUTPUT;
 SELECT @oi AS ClaimId,@orv AS Revision;
END;
GO
CREATE PROCEDURE XCL.MyClaims @Caller nvarchar(200) AS
BEGIN
 SET NOCOUNT ON;
 SELECT TOP(200) Id AS ClaimId, Revision, Stage, Amount FROM [XCL.ClaimStore].claims.Claim
 WHERE OwnerFqn=@Caller ORDER BY Id DESC;
END;
GO
CREATE PROCEDURE XCL.MyLines @Caller nvarchar(200), @RecordId int AS
BEGIN
 SET NOCOUNT ON;
 SELECT l.Position,l.Quantity,l.UnitPrice,CAST(l.Quantity*l.UnitPrice AS decimal(18,2)) AS LineTotal
 FROM [XCL.ClaimStore].claims.Line l JOIN [XCL.ClaimStore].claims.Claim c ON c.Id=l.ClaimId
 WHERE c.Id=@RecordId AND c.OwnerFqn=@Caller ORDER BY l.Position;
END;
GO
CREATE PROCEDURE XCL.ReviewQueue @Caller nvarchar(200) AS
BEGIN
 SET NOCOUNT ON;
 SELECT TOP(200) c.Id AS ClaimId,c.Revision,c.Amount,d.Route
 FROM [XCL.ClaimStore].claims.Claim c JOIN [XCL.ClaimStore].claims.Dispatch d ON d.ClaimId=c.Id
 JOIN [XCL.ClaimStore].claims.Reviewer r ON r.Fqn=@Caller
 WHERE c.OwnerFqn<>@Caller AND c.Stage='Review' AND d.Status='Started'
 AND (d.Route='Standard' OR r.CanApproveHigh=1) ORDER BY c.Id;
END;
GO
CREATE PROCEDURE XCL.Decision @Caller nvarchar(200), @RecordId int, @Version int, @Accept bit AS
BEGIN
 SET NOCOUNT ON;
 EXEC [XCL.ClaimStore].claims.Decide @Caller,@RecordId,@Version,@Accept;
 SELECT @RecordId AS ClaimId, @Version+1 AS Revision;
END;
GO
CREATE PROCEDURE XCL.MyFiles @Caller nvarchar(200), @RecordId int AS
BEGIN
 SET NOCOUNT ON;
 SELECT a.UploadId,a.FileName,a.ScanState,a.UploadedUtc FROM [XCL.ClaimStore].claims.Attachment a
 JOIN [XCL.ClaimStore].claims.Claim c ON c.Id=a.ClaimId WHERE c.Id=@RecordId AND c.OwnerFqn=@Caller;
END;
GO
CREATE PROCEDURE XCL.Attach @Caller nvarchar(200),@RecordId int,@FileId uniqueidentifier,
 @DocumentName nvarchar(120),@Encoded nvarchar(max) AS
BEGIN
 SET NOCOUNT ON;
 IF @Encoded IS NULL OR LEN(@Encoded)>6990508 THROW 51108,'Invalid file length',1;
 DECLARE @Payload varbinary(max)=CAST('' AS xml).value('xs:base64Binary(sql:variable("@Encoded"))','varbinary(max)');
 EXEC [XCL.ClaimStore].claims.Upload @Caller,@RecordId,@FileId,@DocumentName,@Payload;
 SELECT @FileId AS UploadId;
END;
GO
CREATE PROCEDURE XCL.RemoveFile @Caller nvarchar(200), @FileId uniqueidentifier AS
BEGIN
 SET NOCOUNT ON;
 EXEC [XCL.ClaimStore].claims.RemoveUpload @Caller,@FileId;
 SELECT @FileId AS UploadId;
END;
GO
CREATE PROCEDURE XCL.ReadFile @Caller nvarchar(200), @FileId uniqueidentifier AS
BEGIN
 SET NOCOUNT ON;
 SELECT a.FileName,CAST('' AS xml).value('xs:base64Binary(sql:column("a.Content"))','varchar(max)') AS Encoded
 FROM [XCL.ClaimStore].claims.Attachment a JOIN [XCL.ClaimStore].claims.Claim c ON c.Id=a.ClaimId
 WHERE c.OwnerFqn=@Caller AND a.UploadId=@FileId AND a.ScanState='Clean';
END;
GO
