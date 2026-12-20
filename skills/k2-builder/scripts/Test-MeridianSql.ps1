[CmdletBinding()]
param([Parameter(Mandatory)][ValidatePattern('^[A-Z]{2}$')][string]$Prefix,[Parameter(Mandatory)][string]$Directory,[switch]$Confirm)
$ErrorActionPreference='Stop'
if(!$Confirm){throw 'Allow rollback-only SQL integration tests on a dedicated local dev deployment with -Confirm.'}
$Prefix=$Prefix.ToUpperInvariant()
if($Prefix -cnotmatch '^[A-Z]{2}$'){throw 'Use a two-letter prefix.'}
$q=$Prefix+'Q';$x=$Prefix+'X'
$members=Get-Content -LiteralPath "$Directory/members.json" -Raw|ConvertFrom-Json
$owner=$members.Requester[0];$peer=$members.Requester[1]
if(!$owner -or !$peer -or $owner -eq $peer){throw 'Expected two test members.'}
$db=[Data.SqlClient.SqlConnection]::new('Server=localhost;Database=master;Integrated Security=True;Pooling=False')
try{
 $db.Open()
 foreach($entry in "$q|QuoteStore|private-id","$x|ClaimStore|store-id"){
    $code,$suffix,$file=$entry.Split('|')
    $cmd=$db.CreateCommand()
    $cmd.CommandText="SELECT CONVERT(varchar(36),service_broker_guid) FROM sys.databases WHERE name='$code.$suffix'"
    if($cmd.ExecuteScalar() -ne (Get-Content -LiteralPath "$Directory/$code/$file.txt" -Raw).Trim()){throw 'Store identity mismatch.'}
 }
 $tx=$db.BeginTransaction()
 try{
    $cmd=$db.CreateCommand();$cmd.Transaction=$tx
    $cmd.CommandText="
    SET XACT_ABORT ON;
    DECLARE @actor nvarchar(200)=CONCAT('TEST:',NEWID()), @a uniqueidentifier=NEWID(), @b uniqueidentifier=NEWID(), @c uniqueidentifier=NEWID();
    EXEC [$q.Quotations].[$q].EditQuote @actor,'Set',@a,0,'Mobile','Tablet','Wifi',4,'Test site';
    EXEC [$q.Quotations].[$q].EditQuote @actor,'Set',@b,1,'Desk','Chair','Mesh',2,'discard';
    EXEC [$q.Quotations].[$q].EditQuote @actor,'Submit',@c,2,@Reason='Synthetic approval';
    EXEC [$q.Quotations].[$q].EditQuote @actor,'Submit',@c,2,@Reason='Synthetic approval';
    IF NOT EXISTS(SELECT 1 FROM [$q.QuoteStore].[$q].Quote h WHERE OwnerFqn=@actor AND Total=139.80 AND Revision=3 AND Stage='Submitted'
       AND (SELECT COUNT(*) FROM [$q.QuoteStore].[$q].Receipt r WHERE r.QuoteId=h.QuoteId)=3) THROW 51900,'Quotation mismatch',1;
    IF @@TRANCOUNT<>1 THROW 51901,'Lost SQL transaction',1;"
    [void]$cmd.ExecuteNonQuery()
    $cmd.CommandText="EXEC [$x.Claims].[$x].DraftEditor @Caller,@Body"
    [void]$cmd.Parameters.AddWithValue('@Caller',$owner)
    [void]$cmd.Parameters.Add('@Body',[Data.SqlDbType]::NVarChar,-1)
    $body=@{id=0;rev=0;token=[guid]::NewGuid();items=@(1..25|ForEach-Object {
        @{uid=[guid]::NewGuid();quantity=2;price=1.23;splits=@(@{centre='Studio';share=60},@{centre='Support';share=40})}
    })}
    $cmd.Parameters['@Body'].Value=($body|ConvertTo-Json -Depth 8 -Compress)
    $r=$cmd.ExecuteScalar()|ConvertFrom-Json
    $draft=$r.drafts|Where-Object id -eq $r.saved
    if(!$r.saved -or $draft.items.Count -ne 25 -or $draft.amount -ne 61.50){throw 'Draft batch mismatch.'}
    $count=$db.CreateCommand();$count.Transaction=$tx
    $count.CommandText="SELECT COUNT(*) FROM [$x.ClaimStore].claims.Allocation WHERE ClaimId=@id"
    [void]$count.Parameters.AddWithValue('@id',[int]$r.saved)
    if($count.ExecuteScalar() -ne 50){throw 'Allocation mismatch'}
    $cmd.Parameters['@Caller'].Value=$peer
    $cmd.Parameters['@Body'].Value=[DBNull]::Value
    $seen=$cmd.ExecuteScalar()|ConvertFrom-Json
    if($seen.drafts -isnot [array] -or $seen.drafts.id -contains $draft.id){throw 'Peer projection mismatch.'}
 }finally{$tx.Rollback()}
 $cmd=$db.CreateCommand()
 $cmd.CommandText="SELECT COUNT(*) FROM [$x.ClaimStore].claims.DraftEvent WHERE EventId=@id"
 [void]$cmd.Parameters.AddWithValue('@id',$body.token)
 if($cmd.ExecuteScalar()){throw 'Uncommitted test data remained.'}
 'PASS deployed SQL facades, submitted replay, 25 lines, 50 allocations, peer isolation and rollback'
}finally{$db.Dispose()}
