param([Parameter(Mandatory)][string]$Directory,[switch]$Confirm)
$ErrorActionPreference='Stop'
if(!$Confirm){throw 'Use -Confirm for an empty disposable store only.'}
& "$PSScriptRoot/Test-K2ClaimEntitlements.ps1" $Directory
$p=Get-Content "$Directory/policy.json" -Raw|ConvertFrom-Json
$code=$p.code
$db=[Data.SqlClient.SqlConnection]::new("Server=localhost;Database=$code.ClaimStore;Integrated Security=True;Pooling=False")
try{
    $db.Open()
    $cmd=$db.CreateCommand()
    $cmd.CommandText="SELECT CONVERT(varchar(36),service_broker_guid) FROM sys.databases WHERE name=DB_NAME()"
    if($cmd.ExecuteScalar() -ne (Get-Content "$Directory/store-id.txt" -Raw).Trim()){throw 'Private store identity mismatch.'}
    $cmd.CommandText=@"
SET XACT_ABORT ON;
BEGIN TRANSACTION;
IF EXISTS (SELECT 1 FROM claims.Claim WITH(TABLOCKX,HOLDLOCK)) OR
   (SELECT COUNT(*) FROM claims.Entitlement WHERE RoleName='Requester')<>1 THROW 51204,'Need an empty fixture with one requester',1;
DECLARE @owner nvarchar(200)=(SELECT Fqn FROM claims.Entitlement WHERE RoleName='Requester');
DECLARE @a uniqueidentifier=NEWID(),@b uniqueidentifier=NEWID();
EXEC claims.WriteClaim @owner,@a,N'[{"quantity":1,"price":71}]',0;
EXEC claims.WriteClaim N'TEST:OtherOwner',@b,N'[{"quantity":1,"price":93}]',0;
DECLARE @visible TABLE(ClaimId int,Revision int,Stage varchar(12),Amount decimal(18,2));
INSERT @visible EXEC [$code.Claims].[$code].MyClaims @owner;
IF (SELECT COUNT(*) FROM @visible)<>1 OR NOT EXISTS(SELECT 1 FROM @visible WHERE Amount=71)
 THROW 51205,'Personal row scope mismatch',1;
DECLARE @other int=(SELECT Id FROM claims.Claim WHERE Amount=93);
DECLARE @lines TABLE(Position int,Quantity int,UnitPrice decimal(12,2),LineTotal decimal(18,2));
INSERT @lines EXEC [$code.Claims].[$code].MyLines @owner,@other;
IF EXISTS(SELECT 1 FROM @lines) THROW 51206,'Cross-owner lines visible',1;
COMMIT;
"@
    [void]$cmd.ExecuteNonQuery()
    Write-Output 'Verified personal draft and denied cross-owner detail. Two synthetic rows retained.'
}finally{$db.Dispose()}
