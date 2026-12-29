# Dot-source only from the Windows PowerShell SDK bridge. Never serialize the connection.
$path=(Resolve-Path -LiteralPath $Manifest).Path
$m=Get-Content -LiteralPath $path -Raw -Encoding UTF8|ConvertFrom-Json
$k=$m.k2
if(!$k.host -or !$k.port){throw "Add the k2 block to $(Split-Path $path -Leaf). Copy host, port, integrated, securityLabel, userName and passwordEnvironmentVariable from another manifest of this application."}
$bin=Join-Path $env:ProgramFiles 'K2\Bin'
[void][Reflection.Assembly]::LoadFrom("$bin\SourceCode.HostClientAPI.dll")
$c=New-Object SourceCode.Hosting.Client.BaseAPI.SCConnectionStringBuilder
$c.Host=$k.host; $c.Port=$k.port; $c.Integrated=$k.integrated
$c.IsPrimaryLogin=$true; $c.SecurityLabelName=$k.securityLabel
if(!$k.integrated){
    $c.UserID=$k.userName
    if($k.domain){$c.Domain=$k.domain}
    $c.Password=$env:K2_DEPLOYMENT_PASSWORD
    if(!$env:K2_DEPLOYMENT_PASSWORD){throw 'Use the validated environment wrapper.'}
}
function Open-K2Service($service){
    [void]$service.CreateConnection()
    [void]$service.Connection.Open($c.ToString())
    if(!$service.Connection.IsAuthenticated -or $service.Connection.Integrated -ne $k.integrated -or
       $service.Connection.SecurityLabelName -ne $k.securityLabel){throw 'Unexpected authentication mode or label'}
}
