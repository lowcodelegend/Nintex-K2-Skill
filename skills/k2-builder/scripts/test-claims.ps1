#requires -Version 7.2
[CmdletBinding()]
param([switch]$Confirm)
$ErrorActionPreference='Stop'
if(!$Confirm){throw 'Use -Confirm to create, test and drop a new local SQL fixture.'}
$name='ClaimTest_'+[guid]::NewGuid().ToString('N')
$root="$PSScriptRoot/../assets/claims"
function Open-TestConnection([string]$db) {
    $dbConn=[System.Data.SqlClient.SqlConnection]::new("Server=localhost;Database=$db;Integrated Security=true;Pooling=false;TrustServerCertificate=true")
    $dbConn.Open()
    return $dbConn
}
function Invoke-FixtureBatch($conn,[string]$sql) {
    $cmd=$conn.CreateCommand()
    try {$cmd.CommandText=$sql;[void]$cmd.ExecuteNonQuery()}finally{$cmd.Dispose()}
}
$master=Open-TestConnection master
$created=$false
$a=$b=$null
try{
    Invoke-FixtureBatch $master "CREATE DATABASE [$name]"
    $created=$true
    $a=Open-TestConnection $name
    $b=Open-TestConnection $name
    foreach($file in 'claims.sql','test.sql'){
        foreach($batch in ((Get-Content "$root/$file" -Raw) -split '(?im)^GO\s*$')){
            if($batch.Trim()){Invoke-FixtureBatch $a $batch}
        }
    }
    $sql=@'
DECLARE @k uniqueidentifier=NEWID();
EXEC claims.SaveClaim 'TEST:A',@k,'[{"quantity":1,"price":17.50}]',0,2,1;
'@
    Invoke-FixtureBatch $a "CREATE TRIGGER claims.TestWait ON claims.Claim AFTER UPDATE AS BEGIN WAITFOR DELAY '00:00:00.500'; END"
    $first=$a.CreateCommand()
    $first.CommandText=$sql
    $leading=$first.ExecuteNonQueryAsync()
    Start-Sleep -Milliseconds 100
    $writer=$b.CreateCommand()
    $writer.CommandText=$sql
    $pending=$writer.ExecuteNonQueryAsync()
    Start-Sleep -Milliseconds 150
    if($pending.IsCompleted){throw 'Second session did not wait for the first writer.'}
    [void]$leading.GetAwaiter().GetResult()
    try { [void]$pending.GetAwaiter().GetResult();throw 'Stale write accepted.' }
    catch {if($_.Exception.GetBaseException().Number -ne 51103){throw}}
    Invoke-FixtureBatch $b "IF NOT EXISTS(SELECT 1 FROM claims.Claim WHERE Id=2 AND Revision=2 AND Amount=17.50) THROW 51999,'Wrong winner',1;"
    'PASS claims, attachments, idempotency, rollback, role and concurrent editor tests'
}finally{
    if($a){$a.Dispose()}
    if($b){$b.Dispose()}
    if($created -and $name -cmatch '^ClaimTest_[a-f0-9]{32}$'){Invoke-FixtureBatch $master "DROP DATABASE [$name]"}
    $master.Dispose()
}
