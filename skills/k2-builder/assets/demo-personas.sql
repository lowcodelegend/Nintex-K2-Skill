-- Generated from k2-data-access.json by New-K2PersonaSql.ps1. Demonstrations with synthetic data only.
-- Personas start disabled. Deny every procedure here to ordinary SQL users and publish only guarded wrappers.
CREATE TABLE {{p}}DemoSetting(
  Id int NOT NULL PRIMARY KEY CHECK(Id=1), Enabled bit NOT NULL, TaskOperator nvarchar(256) NULL, DefaultPersona nvarchar(40) NOT NULL, AllowSelf bit NOT NULL,
  CHECK(Enabled=0 OR TaskOperator IS NOT NULL));
CREATE TABLE {{p}}DemoPersona(
  Persona nvarchar(40) NOT NULL PRIMARY KEY, Position int NOT NULL, Name nvarchar(80) NOT NULL, Title nvarchar(80) NOT NULL);
CREATE TABLE {{p}}DemoPersonaRole(Persona nvarchar(40) NOT NULL, Role nvarchar(100) NOT NULL, PRIMARY KEY(Persona,Role));
-- One choice per signed-in operator. A blank persona means the operator's own identity.
CREATE TABLE {{p}}DemoChoice(
  Operator nvarchar(256) COLLATE Latin1_General_100_CI_AS NOT NULL PRIMARY KEY, Persona nvarchar(40) NULL, ChangedUtc datetime2 NOT NULL);
GO
-- Installation step only. Never publish as a SmartObject.
CREATE PROCEDURE {{p}}SetDemoPersonas @Enabled bit, @TaskOperator nvarchar(max)=NULL AS
BEGIN
  SET NOCOUNT ON;
  IF @Enabled IS NULL OR (@Enabled=1 AND (@TaskOperator IS NULL OR DATALENGTH(@TaskOperator)>512 OR @TaskOperator NOT LIKE N'_%:_%'
    OR @TaskOperator LIKE N'DEMO:%' OR DATALENGTH(@TaskOperator)<>DATALENGTH(TRIM(@TaskOperator))))
    THROW 51020,'Expected a real labelled K2 user to receive tasks',1;
  UPDATE {{p}}DemoSetting SET Enabled=@Enabled,TaskOperator=CASE WHEN @Enabled=1 THEN @TaskOperator END WHERE Id=1;
  DELETE {{p}}DemoChoice;
END
GO
-- Call first in every protected operation. @Caller is ConnectedUserFQN. @Operators is the native K2 role result.
-- @Expected is the actor shown when the page loaded. Pass it on every write so another tab cannot change who acts.
CREATE PROCEDURE {{p}}ResolveActor @Caller nvarchar(max), @Operators nvarchar(max), @Expected nvarchar(256)=NULL,
  @Actor nvarchar(256) OUTPUT, @Persona nvarchar(40) OUTPUT, @IsOperator bit OUTPUT AS
BEGIN
  SET NOCOUNT ON;
  SELECT @Actor=NULL,@Persona=NULL,@IsOperator=0;
  IF @Caller IS NULL OR DATALENGTH(@Caller)>512 OR @Caller NOT LIKE N'_%:_%' OR @Caller LIKE N'DEMO:%'
    OR DATALENGTH(@Caller)<>DATALENGTH(TRIM(@Caller)) THROW 51021,'Invalid connected identity',1;
  DECLARE @Fqn nvarchar(256)=@Caller,@People xml=TRY_CONVERT(xml,@Operators),@Found bit=0;
  IF EXISTS(SELECT 1 FROM {{p}}DemoSetting WHERE Id=1 AND Enabled=1)
    AND @People.exist('/values/value[text()=sql:variable("@Fqn")]')=1
  BEGIN
    SET @IsOperator=1;
    SELECT @Persona=Persona,@Found=1 FROM {{p}}DemoChoice WHERE Operator=@Fqn;
    IF @Found=0 SELECT @Persona=DefaultPersona FROM {{p}}DemoSetting WHERE Id=1;
    IF @Persona IS NOT NULL AND NOT EXISTS(SELECT 1 FROM {{p}}DemoPersona WHERE Persona=@Persona) THROW 51022,'Unknown demo persona',1;
  END
  SET @Actor=ISNULL(N'DEMO:'+@Persona,@Fqn);
  IF @Expected IS NOT NULL AND @Expected COLLATE Latin1_General_100_CI_AS<>@Actor COLLATE Latin1_General_100_CI_AS
    THROW 51023,'The selected person changed. Reload this page',1;
END
GO
-- A persona never inherits the operator's roles. Real users keep the native roster.
CREATE PROCEDURE {{p}}EffectiveRoster @Persona nvarchar(40), @Role nvarchar(100), @Native nvarchar(max), @Roster nvarchar(max) OUTPUT AS
BEGIN
  SET NOCOUNT ON;
  SET @Roster=@Native;
  IF @Persona IS NOT NULL
    SET @Roster=N'<values>'+ISNULL((SELECT N'DEMO:'+r.Persona AS [value] FROM {{p}}DemoPersonaRole r
      JOIN {{p}}DemoPersona p ON p.Persona=r.Persona WHERE r.Role=@Role ORDER BY p.Position FOR XML PATH('')),N'')+N'</values>';
END
GO
-- @Persona blank returns to the operator's own identity where the contract allows it.
CREATE PROCEDURE {{p}}SelectPersona @Caller nvarchar(max), @Operators nvarchar(max), @Persona nvarchar(max)=NULL AS
BEGIN
  SET NOCOUNT ON;
  DECLARE @Actor nvarchar(256),@Old nvarchar(40),@IsOperator bit;
  EXEC {{p}}ResolveActor @Caller,@Operators,NULL,@Actor OUTPUT,@Old OUTPUT,@IsOperator OUTPUT;
  IF @IsOperator=0 THROW 51024,'Demo personas are not available to this user',1;
  SET @Persona=NULLIF(@Persona,N'');
  IF @Persona IS NULL AND NOT EXISTS(SELECT 1 FROM {{p}}DemoSetting WHERE Id=1 AND AllowSelf=1) THROW 51022,'Choose a demo role',1;
  IF @Persona IS NOT NULL AND NOT EXISTS(SELECT 1 FROM {{p}}DemoPersona WHERE Persona=@Persona) THROW 51022,'Unknown demo persona',1;
  UPDATE {{p}}DemoChoice WITH(UPDLOCK,SERIALIZABLE) SET Persona=@Persona,ChangedUtc=SYSUTCDATETIME() WHERE Operator=@Caller;
  IF @@ROWCOUNT=0 INSERT {{p}}DemoChoice VALUES(@Caller,@Persona,SYSUTCDATETIME());
END
GO
-- Header choices. Returns no rows to anyone else or while disabled.
CREATE PROCEDURE {{p}}ListPersonas @Caller nvarchar(max), @Operators nvarchar(max) AS
BEGIN
  SET NOCOUNT ON;
  DECLARE @Actor nvarchar(256),@Chosen nvarchar(40),@IsOperator bit;
  EXEC {{p}}ResolveActor @Caller,@Operators,NULL,@Actor OUTPUT,@Chosen OUTPUT,@IsOperator OUTPUT;
  SELECT Persona,Name,Title,Actor,CONVERT(bit,CASE WHEN Actor=@Actor THEN 1 ELSE 0 END) AS Selected FROM(
    SELECT N'' AS Persona,N'Myself' AS Name,N'Signed-in user' AS Title,CONVERT(nvarchar(256),@Caller) AS Actor,-1 AS Position FROM {{p}}DemoSetting WHERE Id=1 AND AllowSelf=1
    UNION ALL SELECT Persona,Name,Title,N'DEMO:'+Persona,Position FROM {{p}}DemoPersona) p
  WHERE @IsOperator=1 ORDER BY Position;
END
GO
-- Turns the business assignee into the real K2 task destination.
CREATE PROCEDURE {{p}}ResolveTaskUser @Person nvarchar(256), @K2User nvarchar(256) OUTPUT AS
BEGIN
  SET NOCOUNT ON;
  SET @K2User=NULL;
  IF @Person IS NULL OR @Person NOT LIKE N'_%:_%' THROW 51021,'Expected a labelled user',1;
  IF @Person NOT LIKE N'DEMO:%' BEGIN SET @K2User=@Person; RETURN; END
  IF NOT EXISTS(SELECT 1 FROM {{p}}DemoPersona WHERE N'DEMO:'+Persona=@Person) THROW 51022,'Unknown demo persona',1;
  SELECT @K2User=TaskOperator FROM {{p}}DemoSetting WHERE Id=1 AND Enabled=1;
  IF @K2User IS NULL THROW 51024,'Demo personas are disabled',1;
END
GO
