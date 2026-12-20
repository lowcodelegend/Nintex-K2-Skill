# Offline policy tests. All identities and GUIDs are examples.
$ErrorActionPreference='Stop'
. "$PSScriptRoot/Test-K2NativePolicy.ps1"
$example=Get-Content "$PSScriptRoot/../assets/native-access.json" -Raw
$dir=Join-Path ([IO.Path]::GetTempPath()) ("k2-rbac-"+[guid]::NewGuid())
[void][IO.Directory]::CreateDirectory($dir)
function Assert-PolicyRejected([scriptblock]$Change){
    $policy=$example|ConvertFrom-Json
    & $Change $policy
    try{Assert-K2NativePolicy $policy $dir}catch{return}
    throw "Accepted invalid policy: $Change"
}
try{
    $data='{"k2":{"host":"localhost","port":5555,"smartObjects":{"systemValueMappings":[{"smartObject":"EXP_Requests","method":"List","target":"Caller","value":"ConnectedUserFQN"}]}}}'
    $data|Set-Content "$dir/data.json"
    Assert-K2NativePolicy ($example|ConvertFrom-Json) $dir
    Assert-PolicyRejected {param($p) $p.roles[0]|Add-Member users @('K2:fake')}
    Assert-PolicyRejected {param($p) $p.targets[0].roles=@('Missing')}
    Assert-PolicyRejected {param($p) $p.targets[4].rows='caller'}
    Assert-PolicyRejected {param($p) $p.targets[4].enforcement='FormFilter'}
    Assert-PolicyRejected {param($p) $p.menu.Requester='EXP.Header'}
    Assert-PolicyRejected {param($p) $p.targets[6].bindings[0].target='InputUser'}
    Assert-PolicyRejected {param($p) $p.navigation='FormOnly'}
    Assert-PolicyRejected {param($p) $p.PSObject.Properties.Remove('menu')}
    $sample=$example|ConvertFrom-Json
    $flags=Get-K2NavigationFlags $sample @('EXP.Requesters','OTHER.Reviewers')
    if(!$flags.CanRequester -or $flags.CanReviewer){throw 'Incorrect menu projection'}
    $both=Get-K2NavigationFlags $sample @('EXP.Requesters','EXP.Reviewers')
    if(!$both.CanRequester -or !$both.CanReviewer){throw 'Multi-role projection failed'}
    $none=Get-K2NavigationFlags $sample @()
    if($none.CanRequester -or $none.CanReviewer){throw 'Unexpected menu access'}
    $plan=@(Get-K2SmartBoxPlan $sample $dir)
    if($plan.Count -ne 2 -or $plan[0].values[0] -cne 'West' -or $plan[1].access -cne 'Full'){throw 'SmartBox projection failed'}
    Assert-PolicyRejected {param($p) $p.targets[4].grants[0].values=@('*')}
    Assert-PolicyRejected {param($p) $p.targets[4].grants[0].role='Reviewers'}
    Assert-PolicyRejected {param($p) $p.targets[5].enforcement='FormUser'}
    Assert-PolicyRejected {param($p) $p.targets[6].bindings+=$p.targets[6].bindings[0]}
    $sample.targets=@($sample.targets|Where-Object {$_.kind -ne "SmartObject" -or $_.store -ne "URM"})
    $sample.navigation='FormOnly'
    $sample.PSObject.Properties.Remove('menu')
    Assert-K2NativePolicy $sample $dir
    $data.Replace('ConnectedUserFQN','FormUser')|Set-Content "$dir/data.json"
    Assert-PolicyRejected {}
    'PASS mixed SQL and SmartBox policy and both navigation modes and thirteen negative checks'
}finally{
    if(Test-Path -LiteralPath "$dir/data.json"){Remove-Item -LiteralPath "$dir/data.json"}
    [IO.Directory]::Delete($dir)
}

