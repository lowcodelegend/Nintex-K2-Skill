CREATE PROCEDURE XCL.Workspace @Caller nvarchar(200), @NewNote nvarchar(200)=NULL, @ExpectedRevision int=NULL, @DoSave int=0 AS
BEGIN
 SET NOCOUNT ON;
 SET XACT_ABORT ON;
 DECLARE @local bit=IIF(@@TRANCOUNT=0,1,0);
 IF @local=1 BEGIN TRAN;
 DECLARE @r int=0,@v int=0,@m int=0,@a int=0;
 SELECT @r=MAX(IIF(RoleName='Requester',1,0)),@v=MAX(IIF(RoleName='Reviewer',1,0)),
 @m=MAX(IIF(RoleName='Manager',1,0)),@a=MAX(IIF(RoleName='Administrator',1,0))
 FROM [XCL.ClaimStore].claims.Entitlement WITH(HOLDLOCK) WHERE Fqn=@Caller;
 DECLARE @text nvarchar(200)=N'',@revision int=0,@notice nvarchar(200)=N'Personal notes require Requester access.';
 IF @r=1
 BEGIN
   SELECT @text=NoteText,@revision=Revision FROM [XCL.ClaimStore].claims.PersonalNote WITH(UPDLOCK,HOLDLOCK) WHERE Fqn=@Caller;
   SET @notice=N'Personal note (only you can see it)';
   IF @DoSave=1
   BEGIN
     IF @ExpectedRevision IS NULL OR @revision<>@ExpectedRevision THROW 51205,'Reload your personal note',1;
     IF NULLIF(TRIM(@NewNote),N'') IS NULL THROW 51206,'Enter a note',1;
     IF @revision=0 INSERT [XCL.ClaimStore].claims.PersonalNote VALUES(@Caller,@NewNote,1);
     ELSE UPDATE [XCL.ClaimStore].claims.PersonalNote SET NoteText=@NewNote,Revision=Revision+1 WHERE Fqn=@Caller;
     SET @revision+=1;
     SET @text=@NewNote;
     SET @notice=N'Personal note saved.';
   END;
 END
 ELSE IF @DoSave=1 SET @notice=N'Access changed. Note not saved.';
 IF @local=1 COMMIT;
 SELECT IIF(@r=1,'true','false') AS CanRequester,IIF(@v=1,'true','false') AS CanReviewer,
 IIF(@m=1,'true','false') AS CanManager,IIF(@a=1,'true','false') AS CanAdministrator,
 @text AS NoteText,@revision AS Revision,@notice AS Notice;
END;
GO
