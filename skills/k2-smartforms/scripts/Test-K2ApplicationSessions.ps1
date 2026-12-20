#requires -Version 7.2
# Read-only readiness gate for generated two-user applications. Call once before starting writes.
[CmdletBinding()]
param([Parameter(Mandatory)][string]$Manifest,[Parameter(Mandatory)][string]$Accounts,
 [ValidateSet('Both','Owner','Peer')][string]$Which='Both',[switch]$UseSavedSignIn)
$ErrorActionPreference='Stop'
$Manifest=(Resolve-Path -LiteralPath $Manifest).Path
$Accounts=(Resolve-Path -LiteralPath $Accounts).Path
$spec=Get-Content -LiteralPath $Manifest -Raw -Encoding utf8|ConvertFrom-Json
$root=[uri]$spec.verification.runtimeBaseUrl
$origin=$root.GetLeftPart('Authority')
if($root.Scheme -ne 'https' -or $root.UserInfo -or $root.Query -or $root.Fragment -or $root.AbsolutePath -cnotmatch '^/Runtime/?$'){throw 'Expected an absolute Runtime base URL.'}
if($UseSavedSignIn){
 $trusted=Get-Content -LiteralPath "$env:LOCALAPPDATA/K2Skills/Keycloak.json" -Raw -Encoding utf8|ConvertFrom-Json
 if(([uri]$trusted.landing).GetLeftPart('Authority') -cne $origin){throw 'Sign-in and application origins differ.'}
}
if(!$env:NODE_PATH -and (Test-Path "$HOME/.cache/k2-runtime/node_modules/playwright-core")){$env:NODE_PATH="$HOME/.cache/k2-runtime/node_modules"}
function Get-Readiness($edge,$key,$mode){
 if(!$edge){return 'closed'}
 $result=& node "$PSScriptRoot/application-session.cjs" $edge.Port $Manifest $Accounts $key $mode
 if($LASTEXITCODE -or $result -notin 'ready','expired','attend','wrong-account','unavailable'){throw 'Session readiness is unknown.'}
 return $result
}
foreach($key in 'owner','peer'){
 if($Which -ne 'Both' -and $Which -ne $key){continue}
 $session=if($key -eq 'owner'){'attended-dev'}else{'attended-peer'}
 $mode=if($UseSavedSignIn){'saved'}else{'manual'}
 $edge=& "$PSScriptRoot/Get-K2DedicatedEdge.ps1" $session $origin
 $result=Get-Readiness $edge $key $mode
 if($UseSavedSignIn -and $result -in 'expired','closed'){
  $entry=& "$PSScriptRoot/Start-K2SavedSignIn.ps1" -Which $key -UseSavedSignIn
  if(!$entry.ready){throw "$session returned $($entry.status). Hand off in Edge. Never retry a rejected login."}
  $edge=& "$PSScriptRoot/Get-K2DedicatedEdge.ps1" $session $origin
  $result=Get-Readiness $edge $key manual
 }
 if($result -cne 'ready'){throw "$session returned $result. Check Runtime and the expected user in Edge. No writes attempted."}
 "PASS $key fresh Runtime identity."
}
