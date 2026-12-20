# Synthetic session-local fixture. Measures SQL client traffic, separate from K2 Runtime.
$ErrorActionPreference='Stop'
$db=[System.Data.SqlClient.SqlConnection]::new('Server=localhost;Database=tempdb;Integrated Security=true;Pooling=false')
$db.Open()
try {
    $cmd=$db.CreateCommand()
    $cmd.CommandText=@"
SELECT TOP (200) ROW_NUMBER() OVER(ORDER BY (SELECT NULL)) CaseId, N'Example' Subject,
N'New' StageCode, SYSUTCDATETIME() CreatedUtc,DATEADD(day,2,SYSUTCDATETIME()) DueUtc,
REPLICATE(N'x',1000) Details,N'TEST:Owner' Reporter,N'Service' CategoryCode
INTO #caseFixture FROM sys.all_objects;
"@
    [void]$cmd.ExecuteNonQuery()
    $db.StatisticsEnabled=$true
    $samples=foreach($round in 0..10){
        foreach($fields in '*','CaseId,Subject,StageCode,CreatedUtc,DueUtc'){
            $cmd.CommandText="SELECT TOP (200) $fields FROM #caseFixture WHERE Reporter=N'TEST:Owner' ORDER BY CaseId DESC"
            $db.ResetStatistics()
            $sw=[Diagnostics.Stopwatch]::StartNew()
            $reader=$cmd.ExecuteReader()
            $rows=0
            while($reader.Read()){$rows++}
            $reader.Close()
            $sw.Stop()
            if($rows -ne 200){throw 'Unexpected fixture count'}
            if($round){[pscustomobject]@{Projection=$fields;Bytes=$db.RetrieveStatistics()['BytesReceived'];ms=$sw.Elapsed.TotalMilliseconds}}
        }
    }
    $samples|Group-Object Projection|ForEach-Object {
        [pscustomobject]@{Projection=$_.Name;Bytes=($_.Group.Bytes|Measure-Object -Average).Average;MedianMs=($_.Group.ms|Sort-Object)[5]}
    }
}finally{$db.Dispose()}
