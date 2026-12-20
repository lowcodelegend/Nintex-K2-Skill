#requires -Version 7.2
[CmdletBinding()]
param([ValidateSet('Owner','Peer','Both')][string]$Which='Owner',[switch]$UseSavedSignIn)
$ErrorActionPreference='Stop'
$settings=Join-Path $env:LOCALAPPDATA 'K2Skills/Keycloak.json'
$config=Get-Content -LiteralPath $settings -Raw -Encoding UTF8|ConvertFrom-Json
$url=[string]$config.landing
$node=Join-Path $env:ProgramFiles 'nodejs/node.exe'
if(!(Test-Path -LiteralPath $node)){throw 'Install Node.js 22+ under Program Files.'}
& $node -e "const f=require('fs');const c=JSON.parse(f.readFileSync(process.argv[2],'utf8').replace(/^\uFEFF/,''));require(process.argv[1]).bind(c);if(typeof WebSocket!=='function')process.exit(1)" "$PSScriptRoot/K2EdgeAutofill.cjs" $settings 2>$null
if($LASTEXITCODE){throw 'Check Node.js 22+ and the trusted Keycloak configuration.'}
$origin=([uri]$url).GetLeftPart('Authority')
function Start-DedicatedSession([string]$SessionName){
$port=if($SessionName -eq 'attended-peer'){9347}else{9346}
$mode='reuse'
if(!(Get-NetTCPConnection -LocalPort $port -State Listen -ErrorAction SilentlyContinue)){
    $mode='fresh'
    & "$PSScriptRoot/Start-K2RuntimeSignIn.ps1" -RuntimeUrl $url -SessionName $SessionName |Out-Null
}
$handle=& "$PSScriptRoot/Get-K2DedicatedEdge.ps1" -SessionName $SessionName -Origin $origin
if(!$handle -or $handle.Port -ne $port){throw 'Expected the dedicated Edge session.'}
$style=if($UseSavedSignIn){'auto'}else{'manual'}
$result=& $node "$PSScriptRoot/K2EdgeAutofill.cjs" $port $mode $style
if($LASTEXITCODE -or $result -notin 'ready','submitted-ready','attend','mfa','rejected'){$result='attend'}
[pscustomobject]@{session=$SessionName;status=$result;ready=($result -in 'ready','submitted-ready')}
}
if($Which -ne 'Peer'){Start-DedicatedSession 'attended-dev'}
if($Which -ne 'Owner'){Start-DedicatedSession 'attended-peer'}
