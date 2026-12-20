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

    foreach($file in 'claims.sql','draft-store.sql'){
        foreach($batch in ((Get-Content "$root/$file" -Raw) -split '(?im)^GO\s*$')){
            if($batch.Trim()){Invoke-FixtureBatch $a $batch}
        }
    }
    Invoke-FixtureBatch $a "CREATE TABLE claims.Entitlement(Fqn nvarchar(200),RoleName varchar(32)); INSERT claims.Entitlement VALUES('TEST:A','Requester'),('TEST:B','Requester');"
    function Test-Command($caller,$item,$expected=0){
        $cmd=$a.CreateCommand()
        $cmd.CommandText="EXEC claims.EditDraft @actor,@json"
        [void]$cmd.Parameters.AddWithValue('@actor',$caller)
        [void]$cmd.Parameters.AddWithValue('@json',($item|ConvertTo-Json -Depth 8 -Compress))
        try{[void]$cmd.ExecuteNonQuery();if($expected){throw "Expected failure $expected"}}
        catch{if(!$expected -or $_.Exception.GetBaseException().Number -ne $expected){throw}}
        finally{$cmd.Dispose()}
    }
    $line=@{uid=[guid]::NewGuid();quantity=2;price=11.25;splits=@(@{centre='Studio';share=70},@{centre='Field';share=30})}
    $batch=@{id=0;rev=0;token=[guid]::NewGuid();items=@($line)}
    Test-Command TEST:C $batch 51201
    Test-Command TEST:A $batch
    Test-Command TEST:A $batch
    $batch.id=1;$batch.rev=1
    Test-Command TEST:A $batch 51212
    $batch.token=[guid]::NewGuid()
    Test-Command TEST:B $batch 51103
    $line.splits[0].share=71
    Test-Command TEST:A $batch 51215
    $line.splits[0].share=70
    $line.price=20.999
    Test-Command TEST:A $batch 51214
    $line.price=20
    $batch.filename='expense.pdf';$batch.encoded='YWJjZGVm'
    Test-Command TEST:A $batch 51108
    Invoke-FixtureBatch $a "IF NOT EXISTS(SELECT 1 FROM claims.Claim WHERE Revision=1 AND Amount=22.50) OR (SELECT COUNT(*) FROM claims.Allocation)<>2 THROW 51300,'Failed rollback',1;"
    $batch.encoded='JVBERi0xLjQK'
    Test-Command TEST:A $batch
    Test-Command TEST:A $batch
    $batch.token=[guid]::NewGuid()
    Test-Command TEST:A $batch 51103
    Invoke-FixtureBatch $a "IF EXISTS(SELECT 1 FROM claims.DraftEvent WHERE Body LIKE '%encoded%' OR Body LIKE '%JVBERi%') OR (SELECT COUNT(*) FROM claims.DraftEvent)<>2 OR (SELECT COUNT(*) FROM claims.Attachment WHERE ScanState='Pending')<>1 OR NOT EXISTS(SELECT 1 FROM claims.Claim WHERE Revision=2 AND Amount=40) THROW 51301,'Failed replay',1;"
    'PASS draft authorization, revisions, nested allocation, currency, attachment rollback, replay and quarantine'
}finally{
    if($a){$a.Dispose()}
    if($b){$b.Dispose()}
    if($created -and $name -cmatch '^ClaimTest_[a-f0-9]{32}$'){Invoke-FixtureBatch $master "DROP DATABASE [$name]"}
    $master.Dispose()
}
