#requires -Version 7.2
[CmdletBinding()]
param(
 [Parameter(Mandatory)][string]$Manifest,
 [ValidateSet('Auto','Integrated','Attended')][string]$Authentication='Auto',
 [ValidateSet('inspect','accessibility','interaction','quotation','basket','drafts','draft-isolation','case','schedule','measure','edit-detail','submit-resolve','resume-resolve','review-start','review-task','role-access','workspace-check','workspace-stage','workspace-revoke')][string]$Journey='inspect',
 [ValidatePattern('^[A-Z]{3,4}$')][string]$Code,
 [ValidateSet('attended-dev','attended-peer')][string]$SessionName='attended-dev',
 [string]$EvidenceDirectory,
 [string]$InteractionFile,
 [string]$PreviewAssets,
 [int]$CaseId,
 [ValidateSet('Requester','Reviewer','Manager','Administrator')][string[]]$ExpectedRoles,
 [ValidateSet('Requester','Reviewer','Manager','Administrator')][string]$Role,
 [switch]$UnrestrictedAccount,
 [switch]$RoleSamples,
 [ValidateSet('Advance','Return','Resubmit','Withdraw','Approve','Reject')][string]$Decision,
 [ValidatePattern('^Runtime test [0-9]+$')][string]$TestSubject,
 [switch]$Launch,
 [switch]$UseSavedSignIn,
 [switch]$Confirm
)
$ErrorActionPreference='Stop'
if($Journey -notin 'inspect','accessibility','interaction' -and !$Code){throw 'Supply the disposable service-case code.'}
if(($Journey -like '*-resolve' -or $Journey -in 'edit-detail','quotation','basket','drafts','review-start','review-task') -and !$Confirm){throw 'Submit or action a task only with -Confirm.'}
if($Journey -eq 'review-task' -and !$Decision){throw 'Specify a single review decision.'}
if($Journey -in 'resume-resolve','review-task' -and ($CaseId -lt 1 -or !$TestSubject)){throw 'Reconcile first, then supply CaseId and TestSubject.'}
if($PreviewAssets -and ($Journey -ne 'interaction' -or !$Confirm)){throw 'Local asset previews require interaction and explicit confirmation.'}
if($Journey -eq 'interaction' -and (!$Confirm -or !$InteractionFile)){throw 'Review the client-only action and supply -InteractionFile and -Confirm.'}
$file=(Resolve-Path -LiteralPath $Manifest).Path
$m=Get-Content -LiteralPath $file -Raw|ConvertFrom-Json
$root=[uri]$m.verification.runtimeBaseUrl
if($root.Scheme -ne 'https' -or $root.UserInfo -or $root.Query -or $root.Fragment){throw 'Use the verified HTTPS Runtime base URL.'}
$origin=$root.GetLeftPart([UriPartial]::Authority)
$base=$root.AbsoluteUri.TrimEnd('/')
if($base -eq $origin){$base+='/Runtime'}
$entry=$m.application.forms[0].name
if(!$entry){throw 'No landing Form in the manifest'}
$url=$base+'/Form/'+[uri]::EscapeDataString($entry)+'/'
$session="$env:LOCALAPPDATA/K2Skills/Sessions/$SessionName.json"
$helper="$PSScriptRoot/k2forms-runtime-browser.ps1"
$launcher="$PSScriptRoot/Start-K2RuntimeSignIn.ps1"
$ready=$false
if($UseSavedSignIn){
    if($Authentication -eq 'Integrated' -or $Journey -notin 'inspect','accessibility' -or $Launch){
        throw 'Use saved sign-in separately for a read-only inspection. Verify the principal before a write journey.'
    }
    $settings=Get-Content -LiteralPath "$env:LOCALAPPDATA/K2Skills/Keycloak.json" -Raw|ConvertFrom-Json
    $landing=[uri]$settings.landing
    if($landing.GetLeftPart('Authority') -cne $origin -or !$landing.AbsoluteUri.StartsWith($base+'/Form/',[StringComparison]::OrdinalIgnoreCase)){
        throw 'Saved sign-in is not configured for this Runtime.'
    }
    $which=if($SessionName -eq 'attended-peer'){'Peer'}else{'Owner'}
    $signIn=& "$PSScriptRoot/Start-K2SavedSignIn.ps1" -Which $which -UseSavedSignIn
    if($signIn.session -cne $SessionName -or !$signIn.ready){
        throw "Edge sign-in status $($signIn.status). Complete sign-in manually. Resume without -UseSavedSignIn. Do not retry rejected logins."
    }
    $Authentication='Attended'
}
if($SessionName -eq 'attended-peer'){$Authentication='Attended'}
if($Authentication -ne 'Integrated' -and (Test-Path -LiteralPath $session)){
    $s=Get-Content -LiteralPath $session -Raw|ConvertFrom-Json
    if($s.runtimeOrigin -ne $origin){throw 'Separate the attended browser sessions for these environments.'}
    $status=& $helper Status -SessionPath $session|ConvertFrom-Json
    $ready=$status.endpointAvailable
    if($ready -and !($status.pages|Where-Object atRuntime)){
        Write-Host 'Complete authentication in the existing Edge window. Waiting for the recorded landing page.'
        & $helper Wait -SessionPath $session -TimeoutSeconds 600 |Out-Null
    }
}
$mode=if($Authentication -eq 'Integrated' -or (!$ready -and $Authentication -eq 'Auto' -and $m.verification.runtimeAuthentication -eq 'Integrated')){'integrated'}else{'session'}
if(!$ready -and $mode -eq 'session'){
    $command="& '"+$launcher.Replace("'","''")+"' -RuntimeUrl '"+$url.Replace("'","''")+"'"
    $command+=" -SessionName $SessionName"
    if(!$Launch){throw "Sign in directly in Edge, then repeat this check. Run $command"}
    try{& $launcher -SessionName $SessionName -RuntimeUrl $url | Out-Host}
    catch{throw "Launch failed. Run this in the attended Windows session. $command"}
    & $helper Wait -SessionPath $session -TimeoutSeconds 600 |Out-Null
}
if(!$env:NODE_PATH -and (Test-Path "$HOME/.cache/k2-runtime/node_modules/playwright-core/package.json")){
    $env:NODE_PATH="$HOME/.cache/k2-runtime/node_modules"
}
if(!(Get-Command node -ErrorAction SilentlyContinue)){throw 'Install Node.js and playwright-core in the approved tool environment.'}
& node -e "require.resolve('playwright-core')" 2>$null
if($LASTEXITCODE){throw 'Make playwright-core available using NODE_PATH in the approved tool environment.'}
if($Journey -eq 'accessibility'){
    & node -e "require.resolve('axe-core')" 2>$null
    if($LASTEXITCODE){throw 'Make axe-core available on NODE_PATH for accessibility checks.'}
}
$tokens=@("$PSScriptRoot/verify-runtime.cjs",$file,$mode,$(if($Code){$Code}else{'APP'}),$Journey)
if($Journey -like 'workspace-*'){
    if(!$ExpectedRoles -or ($Journey -ne 'workspace-check' -and (!$Confirm -or $mode -ne 'session'))){throw 'Supply -ExpectedRoles. Staging and stale writes require an attended session and -Confirm.'}
    $tokens+=$ExpectedRoles
}
elseif($Journey -eq 'role-access'){
    if(!$Role){throw 'Supply the expected single role.'}
    $tokens+=@($Role,[string][int][bool]$UnrestrictedAccount,[string][int][bool]$RoleSamples)
}
elseif($Journey -in 'resume-resolve','review-task'){
    $tokens+=@([string]$CaseId,$TestSubject)
    if($Journey -eq 'review-task'){$tokens+=$Decision}
}
elseif($Journey -eq 'interaction'){
    $tokens+=(Resolve-Path -LiteralPath $InteractionFile).Path
    if($PreviewAssets){$tokens+=(Resolve-Path -LiteralPath $PreviewAssets).Path}
}
elseif($EvidenceDirectory){$tokens+=$ExecutionContext.SessionState.Path.GetUnresolvedProviderPathFromPSPath($EvidenceDirectory)}
$previousSession=$env:K2_TEST_SESSION
try{$env:K2_TEST_SESSION=$SessionName; & node @tokens}finally{$env:K2_TEST_SESSION=$previousSession}
if($Journey -in 'accessibility','interaction' -and $LASTEXITCODE -eq 2){throw 'Accessibility findings need review. See the per-Form checks above.'}
if($LASTEXITCODE){throw 'Runtime verification failed. Inspect the last checkpoint. Never repeat a mutation until reconciled.'}
