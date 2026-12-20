-- Executable ownership pattern. Session-local fixtures only. Run with sqlcmd -b -d tempdb.
-- Substitute a trusted system mapping for @Caller in each deployed operation.
-- Gate privileged operations separately before entering this boundary.
SET NOCOUNT ON;
CREATE TABLE #Request(
  Id int IDENTITY PRIMARY KEY,
  OwnerFqn nvarchar(256) COLLATE Latin1_General_100_BIN2 NOT NULL,
  Stage varchar(10) NOT NULL DEFAULT 'Draft',
  Revision int NOT NULL DEFAULT 1,
  Title nvarchar(120) NOT NULL
);
CREATE INDEX IX_Mine ON #Request(OwnerFqn,Id);
CREATE TABLE #Line(Id int PRIMARY KEY, RequestId int NOT NULL, Amount int NOT NULL);
GO
CREATE PROCEDURE #Mine @Caller nvarchar(max), @Id int=NULL AS
BEGIN
  IF @Caller IS NULL OR DATALENGTH(@Caller)>512 OR @Caller NOT LIKE N'_%:_%' OR DATALENGTH(@Caller)<>DATALENGTH(TRIM(@Caller))
    THROW 51001,'Invalid connected identity',1;
  SELECT Id,Title,Revision FROM #Request
  WHERE OwnerFqn=@Caller AND (@Id IS NULL OR Id=@Id);
END
GO
CREATE PROCEDURE #Save @Caller nvarchar(max), @Title nvarchar(120), @Id int=NULL, @Expected int=NULL AS
BEGIN
  IF @Caller IS NULL OR DATALENGTH(@Caller)>512 OR @Caller NOT LIKE N'_%:_%' OR DATALENGTH(@Caller)<>DATALENGTH(TRIM(@Caller))
    THROW 51001,'Invalid connected identity',1;
  IF @Id IS NULL
    INSERT #Request(OwnerFqn,Title) VALUES(@Caller,@Title);
  ELSE
  BEGIN
    UPDATE #Request SET Title=@Title,Revision=Revision+1
    WHERE Id=@Id AND OwnerFqn=@Caller AND Stage='Draft' AND Revision=@Expected;
    IF @@ROWCOUNT<>1 THROW 51002,'Unavailable or changed',1;
  END
END
GO
CREATE PROCEDURE #RemoveLine @Caller nvarchar(max), @Id int, @LineId int, @Expected int AS
BEGIN
  IF @Caller IS NULL OR DATALENGTH(@Caller)>512 OR @Caller NOT LIKE N'_%:_%' OR DATALENGTH(@Caller)<>DATALENGTH(TRIM(@Caller))
    THROW 51001,'Invalid connected identity',1;
  SET XACT_ABORT ON;
  BEGIN TRY
    BEGIN TRAN;
    UPDATE #Request SET Revision=Revision+1
    WHERE Id=@Id AND OwnerFqn=@Caller AND Stage='Draft' AND Revision=@Expected;
    IF @@ROWCOUNT<>1 THROW 51002,'Unavailable or changed',1;
    DELETE #Line WHERE Id=@LineId AND RequestId=@Id;
    IF @@ROWCOUNT<>1 THROW 51002,'Unavailable or changed',1;
    COMMIT;
  END TRY
  BEGIN CATCH
    IF XACT_STATE()<>0 ROLLBACK;
    THROW;
  END CATCH
END
GO
EXEC #Save N'A:user',N'One';
EXEC #Save N'B:user',N'Two';
INSERT #Line VALUES(1,1,10),(2,2,20);
CREATE TABLE #Seen(Id int, Title nvarchar(120),Revision int);
INSERT #Seen EXEC #Mine N'A:user';
IF (SELECT COUNT(*) FROM #Seen)<>1 OR NOT EXISTS(SELECT 1 FROM #Seen WHERE Id=1) THROW 51003,'List scope failed',1;
INSERT #Seen EXEC #Mine N'A:user',2;
IF (SELECT COUNT(*) FROM #Seen)<>1 THROW 51003,'Foreign read',1;
EXEC #Save N'A:user',N'Edited',1,1;
BEGIN TRY EXEC #Save N'B:user',N'Foreign',1,2; THROW 51003,'Foreign update',1; END TRY
BEGIN CATCH IF ERROR_NUMBER()<>51002 THROW; END CATCH;
BEGIN TRY EXEC #Save N'A:user',N'Stale',1,1; THROW 51003,'Stale update',1; END TRY
BEGIN CATCH IF ERROR_NUMBER()<>51002 THROW; END CATCH;
BEGIN TRY EXEC #RemoveLine N'A:user',1,2,2; THROW 51003,'Foreign child',1; END TRY
BEGIN CATCH IF ERROR_NUMBER()<>51002 THROW; END CATCH;
BEGIN TRY EXEC #RemoveLine N'B:user',1,1,2; THROW 51003,'Foreign parent',1; END TRY
BEGIN CATCH IF ERROR_NUMBER()<>51002 THROW; END CATCH;
EXEC #RemoveLine N'A:user',1,1,2;
UPDATE #Request SET Stage='Closed' WHERE Id=1;
BEGIN TRY EXEC #Save N'A:user',N'Closed',1,3; THROW 51003,'Closed update',1; END TRY
BEGIN CATCH IF ERROR_NUMBER()<>51002 THROW; END CATCH;
BEGIN TRY EXEC #Save NULL,N'Unknown'; THROW 51003,'Null caller',1; END TRY
BEGIN CATCH IF ERROR_NUMBER()<>51001 THROW; END CATCH;
IF NOT EXISTS(SELECT 1 FROM #Request WHERE Id=1 AND Revision=3 AND Title=N'Edited')
 OR (SELECT COUNT(*) FROM #Line)<>1 OR NOT EXISTS(SELECT 1 FROM #Line WHERE Id=2)
 THROW 51003,'Unexpected state',1;
PRINT 'PASS owner list, read, create, update, revision, stage, identity, child deletion and rollback';
