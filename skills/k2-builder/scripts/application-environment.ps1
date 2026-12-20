# k2env reports native failures through LASTEXITCODE, even when PowerShell continues.
function Invoke-TrialEnvironment {
 $global:LASTEXITCODE=0
 $result=@(& $e @args)
 if($LASTEXITCODE -ne 0){throw "Environment operation $($args[0]) failed. Check partial progress before continuing."}
 $result
}
function Release-TrialNamespace {
 Invoke-TrialEnvironment release-short-code --name $EnvironmentName --code $code --solution $summary.name --confirm
 $status=@(Invoke-TrialEnvironment check-short-code --name $EnvironmentName --code $code --live)
 if($status -cnotcontains "Short code $code is available in environment '$EnvironmentName'."){
  throw 'Live availability was not confirmed. Inspect remaining project artifacts.'
 }
 $status
}
