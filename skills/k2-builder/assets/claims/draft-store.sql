CREATE TABLE claims.Allocation(
 ClaimId int NOT NULL REFERENCES claims.Claim, LineId uniqueidentifier NOT NULL,
 Position int NOT NULL, Centre varchar(10) NOT NULL, Share int NOT NULL CHECK(Share BETWEEN 1 AND 100),
 PRIMARY KEY(LineId,Centre), UNIQUE(ClaimId,Position,Centre));
CREATE TABLE claims.DraftEvent(
 EventId uniqueidentifier PRIMARY KEY REFERENCES claims.Receipt(RequestId),
 ClaimId int NOT NULL REFERENCES claims.Claim, Revision int NOT NULL, Body nvarchar(max) NOT NULL,
 UNIQUE(ClaimId,Revision));
GO
CREATE PROCEDURE claims.EditDraft @Caller nvarchar(200), @Command nvarchar(max)=NULL AS
BEGIN
 SET NOCOUNT ON; SET XACT_ABORT ON;
 DECLARE @local bit=IIF(@@TRANCOUNT=0,1,0);
 BEGIN TRY
 IF @local=1 BEGIN TRAN;
 IF NOT EXISTS(SELECT 1 FROM claims.Entitlement WITH(HOLDLOCK) WHERE Fqn=@Caller AND RoleName='Requester')
    THROW 51201,'Role required',1;
 IF NULLIF(@Command,'') IS NOT NULL
 BEGIN
  IF ISJSON(@Command)<>1 OR DATALENGTH(@Command)>200000 THROW 51210,'Invalid batch',1;
  DECLARE @token uniqueidentifier=TRY_CONVERT(uniqueidentifier,JSON_VALUE(@Command,'$.token')),
    @id int=JSON_VALUE(@Command,'$.id'), @rev int=JSON_VALUE(@Command,'$.rev'),
    @out int,@next int,@lines nvarchar(max),@body nvarchar(max)=JSON_QUERY(@Command,'$.items');
  IF @token IS NULL OR LEN(JSON_VALUE(@Command,'$.token'))<>36 OR @id IS NULL OR @rev IS NULL OR
     @id<0 OR @rev<0 OR (@id=0 AND @rev<>0) OR (@id>0 AND @rev=0) THROW 51211,'Invalid draft key',1;
  -- The receipt must not retain a second copy of a quarantined file.
  DECLARE @event nvarchar(max)=(SELECT CONVERT(varchar(64),HASHBYTES('SHA2_256',@Command),2) AS digest,
       JSON_QUERY(@body) AS items FOR JSON PATH,WITHOUT_ARRAY_WRAPPER);
  IF EXISTS(SELECT 1 FROM claims.DraftEvent WITH(UPDLOCK,HOLDLOCK) WHERE EventId=@token)
  BEGIN
   IF NOT EXISTS(SELECT 1 FROM claims.DraftEvent e JOIN claims.Claim c ON c.Id=e.ClaimId
     WHERE e.EventId=@token AND c.OwnerFqn=@Caller AND CONVERT(varbinary(max),e.Body)=CONVERT(varbinary(max),@event))
     THROW 51212,'Conflicting draft replay',1;
  END
  ELSE
  BEGIN
   IF LEFT(ISNULL(@body,''),1)<>'[' OR (SELECT COUNT(*) FROM OPENJSON(@body)) NOT BETWEEN 1 AND 25
      THROW 51213,'Use 1 to 25 lines',1;
   DECLARE @t table(pos int PRIMARY KEY, uid uniqueidentifier UNIQUE NOT NULL, q int NOT NULL, price decimal(12,2) NOT NULL, splits nvarchar(max) NOT NULL);
   IF EXISTS(SELECT 1 FROM OPENJSON(@body) j OUTER APPLY OPENJSON(j.value) p
     GROUP BY j.[key] HAVING COUNT(*)<>4 OR
     SUM(IIF(p.[key]='uid' AND p.type=1 AND LEN(p.value)=36 AND TRY_CONVERT(uniqueidentifier,p.value) IS NOT NULL,1,0))<>1 OR
     SUM(IIF(p.[key]='quantity' AND p.type=2 AND TRY_CONVERT(int,p.value) BETWEEN 1 AND 10000,1,0))<>1 OR
     SUM(IIF(p.[key]='price' AND p.type=2 AND TRY_CONVERT(decimal(12,2),p.value)>0 AND p.value NOT LIKE '%[Ee]%'
      AND (CHARINDEX('.',p.value)=0 OR LEN(p.value)-CHARINDEX('.',p.value)<=2),1,0))<>1 OR
     SUM(IIF(p.[key]='splits' AND p.type=4,1,0))<>1) THROW 51214,'Invalid line or currency',1;
   INSERT @t SELECT [key],JSON_VALUE(value,'$.uid'),JSON_VALUE(value,'$.quantity'),JSON_VALUE(value,'$.price'),JSON_QUERY(value,'$.splits') FROM OPENJSON(@body);
   IF EXISTS(SELECT 1 FROM @t t OUTER APPLY OPENJSON(t.splits) j
      GROUP BY t.pos HAVING COUNT(j.value) NOT BETWEEN 1 AND 3 OR SUM(TRY_CONVERT(int,JSON_VALUE(j.value,'$.share')))<>100)
      THROW 51215,'Split each line to 100 percent',1;
   IF EXISTS(SELECT 1 FROM @t t CROSS APPLY OPENJSON(t.splits) j OUTER APPLY OPENJSON(j.value) p
     GROUP BY t.pos,j.[key] HAVING COUNT(*)<>2 OR
     SUM(IIF(p.[key]='centre' AND p.type=1 AND p.value COLLATE Latin1_General_100_BIN2 IN ('Field','Studio','Support') AND DATALENGTH(p.value)=2*LEN(p.value),1,0))<>1 OR
     SUM(IIF(p.[key]='share' AND p.type=2 AND TRY_CONVERT(int,p.value) BETWEEN 1 AND 100,1,0))<>1)
      THROW 51216,'Invalid allocation',1;
   SET @lines=(SELECT q quantity,price FROM @t ORDER BY pos FOR JSON PATH);
   SET @id=NULLIF(@id,0); SET @rev=NULLIF(@rev,0);
   IF @id IS NULL AND (SELECT COUNT(*) FROM claims.Claim WITH(UPDLOCK,HOLDLOCK) WHERE OwnerFqn=@Caller AND Stage='Draft')>=50
      THROW 51217,'Draft limit reached',1;
   EXEC claims.WriteClaim @Caller,@token,@lines,0,@id,@rev,@out OUTPUT,@next OUTPUT;
   DELETE claims.Allocation WHERE ClaimId=@out;
   INSERT claims.Allocation SELECT @out,t.uid,t.pos,JSON_VALUE(j.value,'$.centre'),JSON_VALUE(j.value,'$.share')
    FROM @t t CROSS APPLY OPENJSON(t.splits) j;
   INSERT claims.DraftEvent VALUES(@token,@out,@next,@event);
   DECLARE @file nvarchar(max),@name nvarchar(max);
   SELECT @file=encoded,@name=filename FROM OPENJSON(@Command) WITH(encoded nvarchar(max),filename nvarchar(max));
   IF @file IS NOT NULL OR @name IS NOT NULL
   BEGIN
    IF @file IS NULL OR @name IS NULL OR LEN(@name)>100 THROW 51218,'Invalid attachment',1;
    DECLARE @bytes varbinary(max)=CAST('' AS xml).value('xs:base64Binary(sql:variable("@file"))','varbinary(max)');
    IF DATALENGTH(@bytes)>32768 THROW 51218,'Limit PDF to 32 KiB',1;
    EXEC claims.Upload @Caller,@out,@token,@name,@bytes;
   END
  END
 END
 IF @local=1 COMMIT;
 END TRY
 BEGIN CATCH
   IF @local=1 AND XACT_STATE()<>0 ROLLBACK;
   THROW;
 END CATCH;
END;
GO
