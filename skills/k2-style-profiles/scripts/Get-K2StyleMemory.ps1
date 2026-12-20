#requires -Version 7.2
# Manual local sample. No settings, IIS, browser, worker or SQL state changes.
[CmdletBinding()]
param([ValidatePattern('^[A-Za-z0-9_ .-]+$')][string]$Pool='K2_net4',[switch]$LocalSql)
$ErrorActionPreference='Stop'
if(!$IsWindows){throw 'Run locally on Windows IIS.'}
$appcmd="$env:windir/System32/inetsrv/appcmd.exe"
$ids=@(& $appcmd list wp "/apppool.name:$Pool" /text:WP.NAME)
if($LASTEXITCODE -or !$ids.Count -or @($ids|Where-Object {$_ -notmatch '^\d+$'}).Count){
 throw 'Cannot identify an active pool. Check IIS and permissions.'
}
$system=Get-CimInstance Win32_OperatingSystem
$rows=Get-CimInstance Win32_Process -Filter "Name='node.exe' OR Name='esbuild.exe' OR Name='w3wp.exe'"
$workers=@($rows|Where-Object {$_.Name -eq 'w3wp.exe' -and [string]$_.ProcessId -in $ids})
if($workers.Count -ne $ids.Count){throw 'Pool changed during sampling. Try a new sample.'}
function Measure-Private($processes){
 [int]((($processes|Measure-Object -Property PrivatePageCount -Sum).Sum)/1MB)
}
$summary=foreach($worker in $workers){
 $node=@($rows|Where-Object {$_.Name -eq 'node.exe' -and $_.ParentProcessId -eq $worker.ProcessId -and $_.CreationDate -ge $worker.CreationDate})
 if(@($node|Where-Object {!$_.CommandLine}).Count){throw 'Cannot classify Node children with the current permissions.'}
 $less=@($node|Where-Object {$_.CommandLine -match '(?i)(?:^|[\\/\s"])less_minify\.js(?=$|[\s"])'})
 $build=@($rows|Where-Object {$_.Name -eq 'esbuild.exe' -and $_.ParentProcessId -in $less.ProcessId})
 [pscustomobject]@{pid=$worker.ProcessId;startedUtc=$worker.CreationDate.ToUniversalTime().ToString('o')
  workerResidentMiB=[int]($worker.WorkingSetSize/1MB);workerPrivateMiB=[int]($worker.PrivatePageCount/1MB)
  less=$less.Count;esbuild=$build.Count;otherNode=($node.Count-$less.Count)
  compilerPrivateMiB=(Measure-Private ($less+$build))}
}
$after=@(& $appcmd list wp "/apppool.name:$Pool" /text:WP.NAME)
if($LASTEXITCODE -or (($ids|Sort-Object) -join ',') -ne (($after|Sort-Object) -join ',')){throw 'IIS worker turnover during sample.'}
$report=[ordered]@{utc=[datetime]::UtcNow.ToString('o');pool=$Pool;workers=@($summary)
 freePhysicalMiB=[int]($system.FreePhysicalMemory/1024);freeVirtualMiB=[int]($system.FreeVirtualMemory/1024)}
if($LocalSql){
 $c=[Data.SqlClient.SqlConnection]::new('Server=localhost;Integrated Security=SSPI;Initial Catalog=master;Connect Timeout=5')
 try{
  $c.Open()
  $q=$c.CreateCommand()
  $q.CommandTimeout=5
  $q.CommandText='SELECT process_physical_memory_low AS physicalLow,process_virtual_memory_low AS virtualLow,
 (SELECT COUNT(*) FROM sys.dm_exec_query_memory_grants WHERE grant_time IS NULL) AS waitingGrants,
 (SELECT ISNULL(MAX(wait_time_ms),0) FROM sys.dm_exec_query_memory_grants WHERE grant_time IS NULL) AS longestWaitMs
 FROM sys.dm_os_process_memory'
  $table=[Data.DataTable]::new()
  $table.Load($q.ExecuteReader())
  $report.localSql=$table.Rows[0]|Select-Object physicalLow,virtualLow,waitingGrants,longestWaitMs
 }finally{$c.Dispose()}
}
[pscustomobject]$report
