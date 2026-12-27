#requires -Version 7.2
#requires -RunAsAdministrator
# Give a run a fresh server: stop the K2 website pool, restart the K2 Server service, start the pool, wait until both answer.
# A recycle is not enough. A busy K2 worker process can stay for hours with several GB of memory.
param([Parameter(Mandatory)][uri]$Runtime,[Parameter(Mandatory)][int]$Port,[string]$Pool='K2_net4',[string]$Service='K2 Server',
 [Parameter(Mandatory)][ValidateSet('confirm')][string]$Confirmation)
$ErrorActionPreference='Stop'
$appcmd="$env:windir/system32/inetsrv/appcmd.exe"
if(!(& $appcmd list apppool /name:$Pool)){throw "No website pool named $Pool."}
$svc=Get-Service -Name $Service
if(@($svc.DependentServices|Where-Object Status -eq Running).Count){throw "$Service has running dependent services."}
function Get-Size{[math]::Round((@(Get-Process K2HostServer -ErrorAction Ignore)+@(& $appcmd list wp /apppool.name:$Pool /text:WP.NAME|ForEach-Object {Get-Process -Id $_ -ErrorAction Ignore})|Measure-Object PrivateMemorySize64 -Sum).Sum/1GB,1)}
function Wait-For([string]$What,[int]$Seconds,[scriptblock]$Test){
 $end=(Get-Date).AddSeconds($Seconds)
 while(!(& $Test)){if((Get-Date) -gt $end){throw "$What after $Seconds seconds."};Start-Sleep -Milliseconds 700}
}
$before=Get-Size
[void](& $appcmd stop apppool /apppool.name:$Pool)
try{
 Wait-For "The $Pool worker did not stop" 100 {!(& $appcmd list wp /apppool.name:$Pool)}
 Restart-Service -Name $Service -WarningAction SilentlyContinue
 Wait-For "$Service did not open port $Port" 240 {$c=[Net.Sockets.TcpClient]::new();try{$c.ConnectAsync('localhost',$Port).Wait(1500) -and $c.Connected}catch{$false}finally{$c.Dispose()}}
}finally{[void](& $appcmd start apppool /apppool.name:$Pool)}
Wait-For 'The Runtime site did not answer' 240 {try{(Invoke-WebRequest $Runtime -MaximumRedirection 0 -SkipHttpErrorCheck -ErrorAction Ignore -TimeoutSec 60).StatusCode -in 200,301,302,401}catch{$false}}
@{beforeGb=$before;afterGb=Get-Size}|ConvertTo-Json -Compress
