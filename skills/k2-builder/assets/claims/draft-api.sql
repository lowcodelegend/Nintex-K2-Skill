CREATE PROCEDURE XCL.DraftEditor @Caller nvarchar(200), @Command nvarchar(max)=NULL AS
BEGIN
 SET NOCOUNT ON;
 EXEC [XCL.ClaimStore].claims.EditDraft @Caller,@Command;
 DECLARE @ack nvarchar(36)=JSON_VALUE(NULLIF(@Command,''),'$.token');
 SELECT CAST((SELECT NEWID() AS stamp,@ack AS ack,
   (SELECT ClaimId FROM [XCL.ClaimStore].claims.DraftEvent WHERE EventId=TRY_CONVERT(uniqueidentifier,@ack)) AS saved,
   JSON_QUERY(COALESCE((SELECT c.Id AS id,c.Revision AS rev,c.Amount AS amount,
     JSON_QUERY(e.Body,'$.items') AS items,
     (SELECT COUNT(*) FROM [XCL.ClaimStore].claims.Attachment a WHERE a.ClaimId=c.Id AND ScanState='Pending') AS pending
    FROM [XCL.ClaimStore].claims.Claim c JOIN [XCL.ClaimStore].claims.DraftEvent e ON e.ClaimId=c.Id AND e.Revision=c.Revision
    WHERE c.OwnerFqn=@Caller AND c.Stage='Draft' ORDER BY c.Id DESC FOR JSON PATH),N'[]')) AS drafts
    FOR JSON PATH,WITHOUT_ARRAY_WRAPPER) AS nvarchar(max)) AS DraftState;
END;
GO
