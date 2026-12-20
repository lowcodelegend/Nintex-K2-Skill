#requires -Version 7.2
# The trusted registry is local to the operator. Never accept an endpoint from the application.
[CmdletBinding()]
param([Parameter(Mandatory)][ValidateSet('attended-dev','attended-peer')][string]$SessionName,
 [Parameter(Mandatory)][string]$Origin)
$ErrorActionPreference='Stop'
if(([uri]$Origin).Scheme -ne 'https' -or ([uri]$Origin).GetLeftPart('Authority') -cne $Origin){throw 'Expected the exact approved Runtime origin.'}
$port=if($SessionName -eq 'attended-peer'){9347}else{9346}
$session=Join-Path $env:LOCALAPPDATA "K2Skills/Sessions/$SessionName.json"
$profile=[IO.Path]::GetFullPath((Join-Path $env:LOCALAPPDATA "K2Skills/BrowserProfiles/$SessionName"))
if(!(Get-NetTCPConnection -LocalPort $port -State Listen -ErrorAction SilentlyContinue)){return}
$s=Get-Content -LiteralPath $session -Raw|ConvertFrom-Json
$listeners=@(Get-NetTCPConnection -LocalPort $port -State Listen)
if($s.runtimeOrigin -cne $origin -or $s.port -ne $port -or $s.profilePath -ne $profile -or
   $listeners.Count -ne 1 -or $listeners[0].LocalAddress -ne '127.0.0.1' -or
   $listeners[0].OwningProcess -ne $s.edgeProcessId){throw 'Unexpected Edge session. No sign-in attempted.'}
$edge=Get-CimInstance Win32_Process -Filter "ProcessId=$([int]$s.edgeProcessId)"
$allowed=@("${env:ProgramFiles(x86)}\Microsoft\Edge\Application\msedge.exe","$env:ProgramFiles\Microsoft\Edge\Application\msedge.exe")
if($edge.ExecutablePath -notin $allowed -or
   $edge.CommandLine -notmatch ('(?:^|\s)--user-data-dir="?'+[regex]::Escape($profile)+'"?(?:\s|$)')){
   throw 'Unexpected Edge profile. No sign-in attempted.'
}
[pscustomobject]@{Session=$SessionName;Port=$port;ProcessId=$s.edgeProcessId}
