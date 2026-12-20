CREATE SCHEMA QLX AUTHORIZATION dbo;
GO
CREATE VIEW QLX.Family AS SELECT FamilyCode,FamilyName FROM [QLX.QuoteStore].QLX.Family UNION ALL SELECT NULL,NULL WHERE 1=0;
GO
CREATE VIEW QLX.Item AS SELECT ItemCode,FamilyCode,ItemName FROM [QLX.QuoteStore].QLX.Item UNION ALL SELECT NULL,NULL,NULL WHERE 1=0;
GO
CREATE VIEW QLX.Variant AS SELECT VariantCode,ItemCode,VariantName FROM [QLX.QuoteStore].QLX.Variant UNION ALL SELECT NULL,NULL,NULL WHERE 1=0;
GO
CREATE VIEW QLX.EntryFields AS SELECT CAST(NULL AS nvarchar(20)) AS FamilyCode,CAST(NULL AS nvarchar(20)) AS ItemCode,
 CAST(NULL AS nvarchar(20)) AS VariantCode,CAST(NULL AS int) AS Units,CAST(NULL AS nvarchar(80)) AS DeliverySite,
 CAST(NULL AS nvarchar(200)) AS DeliveryNote,CAST(NULL AS nvarchar(200)) AS Justification WHERE 1=0;
GO
CREATE PROCEDURE QLX.QuoteLines @Caller nvarchar(200) AS
BEGIN
 SET NOCOUNT ON;
 SELECT i.ItemName,v.VariantName,l.Units,l.Price,CAST(l.Units*l.Price AS decimal(18,2)) AS LineTotal,l.DeliverySite
 FROM [QLX.QuoteStore].QLX.Quote q JOIN [QLX.QuoteStore].QLX.Line l ON l.QuoteId=q.QuoteId
 JOIN [QLX.QuoteStore].QLX.Variant v ON v.VariantCode=l.VariantCode JOIN [QLX.QuoteStore].QLX.Item i ON i.ItemCode=v.ItemCode
 WHERE q.OwnerFqn=@Caller ORDER BY i.ItemName,v.VariantName;
END;
GO
CREATE PROCEDURE QLX.EditQuote @Caller nvarchar(200),@Operation varchar(12)='Read',@Token uniqueidentifier=NULL,@Expected int=NULL,
 @Family nvarchar(20)=NULL,@Product nvarchar(20)=NULL,@Spec nvarchar(20)=NULL,@Quantity decimal(18,4)=NULL,
 @Site nvarchar(80)=NULL,@Instructions nvarchar(200)=NULL,@Reason nvarchar(200)=NULL AS
BEGIN
 SET NOCOUNT ON;
 SET XACT_ABORT ON;
 IF NULLIF(TRIM(@Caller),'') IS NULL OR @Operation IS NULL OR @Operation NOT IN ('Read','Set','Remove','Submit') THROW 51300,'Invalid operation',1;
 DECLARE @local bit=IIF(@@TRANCOUNT=0,1,0),@id int,@rev int=0,@stage varchar(12)='Draft',@total decimal(18,2)=0,
 @price decimal(12,2),@prior nvarchar(max),@message nvarchar(180)=N'Quote loaded',@payload nvarchar(max);
 IF @local=1 BEGIN TRAN;
 BEGIN TRY
 SELECT @id=QuoteId,@rev=Revision,@stage=Stage,@total=Total FROM [QLX.QuoteStore].QLX.Quote WITH(UPDLOCK,HOLDLOCK) WHERE OwnerFqn=@Caller;
 IF @Operation<>'Read'
 BEGIN
   IF @Token IS NULL OR @Expected IS NULL THROW 51301,'Reload the quote before saving',1;
   SET @payload=(SELECT @Operation op,@Expected rev,@Family family,@Product product,@Spec spec,@Quantity qty,@Site site,@Instructions note,@Reason reason FOR JSON PATH,INCLUDE_NULL_VALUES,WITHOUT_ARRAY_WRAPPER);
   SELECT @prior=Payload FROM [QLX.QuoteStore].QLX.Receipt WHERE QuoteId=@id AND RequestId=@Token;
   IF @prior IS NOT NULL
   BEGIN
     IF CONVERT(varbinary(max),@prior)<>CONVERT(varbinary(max),@payload) THROW 51302,'Conflicting request key',1;
     SET @message=N'Already saved. Showing current quote.';
   END
   ELSE
   BEGIN
     IF @rev<>@Expected THROW 51303,'Quote changed. Reload before editing.',1;
     IF @stage<>'Draft' THROW 51304,'Quote already submitted',1;
     IF @id IS NULL
     BEGIN
       INSERT [QLX.QuoteStore].QLX.Quote(OwnerFqn,Revision,Stage,Total) VALUES(@Caller,0,'Draft',0);
       SET @id=SCOPE_IDENTITY();
     END;
     IF @Operation='Set'
     BEGIN
       SELECT @price=v.Price FROM [QLX.QuoteStore].QLX.Variant v JOIN [QLX.QuoteStore].QLX.Item i ON i.ItemCode=v.ItemCode
        WHERE v.VariantCode=@Spec AND i.ItemCode=@Product AND i.FamilyCode=@Family;
       IF @price IS NULL THROW 51305,'Select a valid family, item and specification',1;
       IF @Quantity IS NULL OR @Quantity NOT BETWEEN 1 AND 10000 OR @Quantity<>FLOOR(@Quantity) THROW 51306,'Enter a whole number of units',1;
       IF @Family='Mobile' AND NULLIF(TRIM(@Site),'') IS NULL THROW 51307,'Enter a delivery site',1;
       IF @Family='Mobile' AND @Quantity>=5 AND LEN(TRIM(COALESCE(@Instructions,'')))<10 THROW 51308,'Provide delivery instructions for five or more mobile units',1;
       IF @Family<>'Mobile' SELECT @Site=NULL,@Instructions=NULL;
       UPDATE [QLX.QuoteStore].QLX.Line SET Units=@Quantity,Price=@price,DeliverySite=@Site,DeliveryNote=@Instructions WHERE QuoteId=@id AND VariantCode=@Spec;
       IF @@ROWCOUNT=0 INSERT [QLX.QuoteStore].QLX.Line VALUES(@id,@Spec,@Quantity,@price,@Site,@Instructions);
       SET @message=N'Line saved';
     END
     ELSE IF @Operation='Remove'
     BEGIN
       DELETE [QLX.QuoteStore].QLX.Line WHERE QuoteId=@id AND VariantCode=@Spec;
       IF @@ROWCOUNT<>1 THROW 51309,'Select a saved specification',1;
       SET @message=N'Line removed';
     END;
     SELECT @total=COALESCE(SUM(Units*Price),0) FROM [QLX.QuoteStore].QLX.Line WHERE QuoteId=@id;
     IF @Operation='Submit'
     BEGIN
       IF @total=0 THROW 51310,'Add a line before submitting',1;
       IF @total>=100 AND LEN(TRIM(COALESCE(@Reason,'')))<10 THROW 51311,'Enter a justification of at least ten characters',1;
       SET @stage='Submitted';SET @message=N'Quote submitted';
     END;
     SET @rev+=1;
     UPDATE [QLX.QuoteStore].QLX.Quote SET Revision=@rev,Stage=@stage,Total=@total,Justification=IIF(@stage='Submitted',@Reason,NULL) WHERE QuoteId=@id;
     INSERT [QLX.QuoteStore].QLX.Receipt VALUES(@id,@Token,@payload,@rev);
   END;
 END;
 IF @local=1 COMMIT;
 END TRY
 BEGIN CATCH
    IF @local=1 AND @@TRANCOUNT>0 ROLLBACK;
    THROW;
 END CATCH;
 SELECT @id AS QuoteId,@rev AS Revision,CONVERT(varchar(36),NEWID()) AS NextToken,@total AS Total,@stage AS Stage,
 @message AS Notice,IIF(@stage='Draft','true','false') AS Editable,IIF(@total>=100 AND @stage='Draft','true','false') AS NeedReason;
END;
GO
