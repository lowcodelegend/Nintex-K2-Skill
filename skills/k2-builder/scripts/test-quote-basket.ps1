#requires -Version 7.2
param([switch]$Confirm)
$ErrorActionPreference='Stop'
if(!$Confirm){throw 'Confirm the creation and removal of an isolated SQL test fixture.'}
$base='QuoteTest_'+[guid]::NewGuid().ToString('N')
$store=$base+'_Store'
$src="$PSScriptRoot/../../k2-smartforms/assets/quotation"
function Open-QuoteDb($name){
    $conn=[Data.SqlClient.SqlConnection]::new("Server=localhost;Database=$name;Integrated Security=True;Pooling=False")
    $conn.Open()
    return $conn
}
function Invoke-QuoteBatch($connection,$text){
    $cmd=$connection.CreateCommand()
    try{$cmd.CommandText=$text;[void]$cmd.ExecuteNonQuery()}finally{$cmd.Dispose()}
}
function Assert-QuoteRejection($sql,$number){
    try{Invoke-QuoteBatch $a $sql;throw "Expected rejection $number"}
    catch{if($_.Exception.GetBaseException().Number -ne $number){throw}}
}
$master=Open-QuoteDb master
$created=@()
try{
    foreach($name in $store,$base){
        Invoke-QuoteBatch $master "CREATE DATABASE [$name]"
        $created+=$name
        $conn=Open-QuoteDb $name
        try{
            $file=if($name -eq $store){'store.sql'}else{'basket.sql'}
            foreach($batch in ((Get-Content "$src/$file" -Raw).Replace('QLX.QuoteStore',$store) -split '(?im)^GO\s*$')){
                if($batch.Trim()){Invoke-QuoteBatch $conn $batch}
            }
        }finally{$conn.Dispose()}
    }
    $a=Open-QuoteDb $base;$b=Open-QuoteDb $base
    $id=[guid]::NewGuid()
    $line="EXEC QLX.EditQuote 'TEST:A','Set','$id',0,'Mobile','Tablet','Wifi',3,'Sample site'"
    Assert-QuoteRejection ($line.Replace("'Tablet'","'Phone'")) 51305
    Assert-QuoteRejection ($line.Replace(',3,',',2.5,')) 51306
    Assert-QuoteRejection ($line.Replace('Sample site','  ')) 51307
    Assert-QuoteRejection ($line.Replace(',3,',',5,')) 51308
    Invoke-QuoteBatch $a "IF EXISTS(SELECT 1 FROM [$store].QLX.Quote) THROW 51999,'Rejected header survived',1;"
    # Force a late failure after both header and child writes.
    $c=Open-QuoteDb $store
    try{
        Invoke-QuoteBatch $c "CREATE TRIGGER QLX.FailReceipt ON QLX.Receipt AFTER INSERT AS THROW 51888,'Synthetic commit failure',1;"
        Assert-QuoteRejection $line 51888
        Invoke-QuoteBatch $c 'DROP TRIGGER QLX.FailReceipt'
        Invoke-QuoteBatch $c "IF EXISTS(SELECT 1 FROM QLX.Quote) OR EXISTS(SELECT 1 FROM QLX.Line) THROW 51999,'Partial write',1;"
    }finally{$c.Dispose()}
    Invoke-QuoteBatch $a $line
    Invoke-QuoteBatch $b $line
    Assert-QuoteRejection ($line.Replace(',3,',',4,')) 51302
    Invoke-QuoteBatch $b "IF (SELECT COUNT(*) FROM [$store].QLX.Receipt)<>1 OR NOT EXISTS(SELECT 1 FROM [$store].QLX.Quote WHERE Total=37.05 AND Revision=1) THROW 51999,'Duplicate or bad price',1;"
    Write-Output 'PASS invalid combinations, conditional delivery, late rollback, exact replay and conflicting key'
    # Keep the winning transaction open while a different connection attempts the same revision.
    $winner=$line.Replace($id,[guid]::NewGuid()).Replace("',0,","',1,").Replace(',3,',',4,')
    $loser=$winner.Replace(',4,',',1,')
    $loser=$loser -replace '[a-f0-9-]{36}',[guid]::NewGuid().ToString()
    Invoke-QuoteBatch $a "BEGIN TRAN; $winner"
    $other=$b.CreateCommand();$other.CommandText=$loser
    $pending=$other.ExecuteNonQueryAsync()
    Start-Sleep -Milliseconds 200
    if($pending.IsCompleted){throw 'Concurrent writer did not wait'}
    Invoke-QuoteBatch $a 'COMMIT'
    try{[void]$pending.GetAwaiter().GetResult();throw 'Stale update committed'}
    catch{if($_.Exception.GetBaseException().Number -ne 51303){throw}}
    $other.Dispose()
    Invoke-QuoteBatch $b "IF NOT EXISTS(SELECT 1 FROM [$store].QLX.Quote WHERE Total=49.40 AND Revision=2) THROW 51999,'Lost update',1;"
    Invoke-QuoteBatch $a "EXEC QLX.EditQuote 'TEST:A','Set','$([guid]::NewGuid())',2,'Desk','Chair','Mesh',2,'discard'"
    Assert-QuoteRejection "EXEC QLX.EditQuote 'TEST:A','Submit','$([guid]::NewGuid())',3" 51311
    $submit="EXEC QLX.EditQuote 'TEST:A','Submit','$([guid]::NewGuid())',3,@Reason='Synthetic approval'"
    Invoke-QuoteBatch $a $submit
    Invoke-QuoteBatch $b $submit
    Assert-QuoteRejection "EXEC QLX.EditQuote 'TEST:A','Remove','$([guid]::NewGuid())',4,@Spec='Mesh'" 51304
    Invoke-QuoteBatch $a "DECLARE @q TABLE(i nvarchar(60),v nvarchar(60),u int,p decimal(12,2),t decimal(18,2),s nvarchar(80));
    INSERT @q EXEC QLX.QuoteLines 'TEST:B';
    IF EXISTS(SELECT 1 FROM @q) OR EXISTS(SELECT 1 FROM [$store].QLX.Line WHERE VariantCode='Mesh' AND DeliverySite IS NOT NULL)
       OR (SELECT COUNT(*) FROM [$store].QLX.Receipt)<>4 OR NOT EXISTS(SELECT 1 FROM [$store].QLX.Quote WHERE Stage='Submitted' AND Revision=4 AND Total=139.80)
       THROW 51999,'Isolation or final state failure',1;"
    Write-Output 'PASS competing writers, hidden field discard, owner scope, submission threshold, final replay and lock'
}finally{
    if($a){$a.Dispose()}
    if($b){$b.Dispose()}
    foreach($name in $created){if($name -cmatch '^QuoteTest_[a-f0-9]{32}(_Store)?$'){Invoke-QuoteBatch $master "DROP DATABASE [$name]"}}
    $master.Dispose()
}
