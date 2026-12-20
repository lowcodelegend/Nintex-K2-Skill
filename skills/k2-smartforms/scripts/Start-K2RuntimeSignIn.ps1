[CmdletBinding()]
param(
  [Parameter(Mandatory)][uri]$RuntimeUrl,
  [ValidateSet('attended-dev','attended-peer')][string]$SessionName='attended-dev',
  [ValidateRange(1024,65535)][int]$Port=9346
)
$ErrorActionPreference='Stop'
if($args.Count){throw 'Unexpected launcher arguments.'}
if(!$RuntimeUrl.IsAbsoluteUri -or $RuntimeUrl.Scheme -ne 'https' -or
   $RuntimeUrl.UserInfo -or $RuntimeUrl.Fragment -or $RuntimeUrl.Query -or
   $RuntimeUrl.AbsolutePath -notmatch '/(Form|View)/[^/]+/?$'){
   throw 'Use an HTTPS Form or View landing URL without query parameters or credentials.'
}
if($SessionName -eq 'attended-peer' -and !$PSBoundParameters.ContainsKey('Port')){$Port=9347}
$session=Join-Path $env:LOCALAPPDATA "K2Skills\Sessions\$SessionName.json"
$profile=Join-Path $env:LOCALAPPDATA "K2Skills\BrowserProfiles\$SessionName"
& "$PSScriptRoot/k2forms-runtime-browser.ps1" Start -RuntimeUrl $RuntimeUrl.AbsoluteUri -AllowedAuthHost $RuntimeUrl.DnsSafeHost -Port $Port -SessionPath $session -ProfilePath $profile
