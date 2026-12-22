#requires -Version 7.2
# Role-based Form/View access. Whole-object method permissions are checked separately.
[CmdletBinding()]
param([Parameter(Mandatory)][string]$Directory)
$ErrorActionPreference='Stop'
$dir=(Resolve-Path -LiteralPath $Directory).Path
function Read-Project([string]$key){Get-Content -LiteralPath "$dir/$key.json" -Raw -Encoding utf8|ConvertFrom-Json}
$trial=Read-Project trial
$code=$trial.code
$access=Read-Project 'k2-data-access'
$ui=Read-Project forms
$screens=Read-Project screens
if($trial.kind -cnotin 'smartbox-expenses','smartbox-project' -or $trial.synthetic -ne $true -or $screens.code -cne $code -or
 $code -cnotmatch '^[A-Z]{3,4}$' -or $access.code -cne $code -or $ui.application.solutionCode -cne $code){throw 'Expected a scoped SmartBox pilot.'}
$roles=@()
foreach($role in $access.roles){
 if($role -cnotin 'Engine','Claimants','Managers','Finance','PolicyAdmins'){throw 'Unexpected role.'}
 $binding=Read-Project "role-$role"
 $id=[guid](Get-Content -LiteralPath "$dir/role-$role.json.role-id" -Raw)
 if($binding.role.name -cne "$code.$role" -or $binding.role.Users.Count -ne 1){throw 'Unexpected role binding.'}
 $roles+=@{name=$binding.role.name;id=$id.ToString()}
}
$peer=(Read-Project role-Managers).role.Users[0]
$targets=@()
foreach($kind in 'Form','View'){
 foreach($item in $ui.application.($kind+'s')){
  $allow=@($screens.grants.($item.name))
  if(!$item.name.StartsWith("$code.") -or !$allow.Count){throw 'Unknown screen.'}
  if($trial.kind -ceq 'smartbox-expenses' -and $item.name -cin @("$code.Setup","$code.Matrix","$code.Limits","$code.Changes","$code.Rationale") -and ($allow -join ',') -cne 'PolicyAdmins'){throw 'Approval administration must be separate.'}
  $targets+=@{name=$item.name;kind=$kind;roles=$allow}
 }
}
foreach($item in $access.objects){
 $allow=@($item.operations.allow|Sort-Object -Unique)
 $targets+=@{name=$item.name;kind='SmartObject';roles=$allow;store='SmartBox';rows='all';enforcement='SmartBoxMethods'}
}
foreach($report in $access.reports){
 $source=$access.objects|Where-Object name -ceq $report.source
 $allow=@(($source.operations|Where-Object method -ceq 'GetList').allow)
 $targets+=@{name=$report.name;kind='SmartObject';roles=$allow;store='SmartBox';rows='all';enforcement='SmartBoxQuery';source=$source.name}
}
$policy=@{k2=$ui.k2;code=$code;roleSource='K2';navigation='FormOnly';roles=$roles;targets=$targets
 dataAccessManifest='k2-data-access.json';probes=@(@{user=$peer;roles=@('Managers','Finance')})}
$file="$dir/policy.json"
$policy|ConvertTo-Json -Depth 30|Out-File -LiteralPath $file -NoClobber -Encoding utf8
. "$PSScriptRoot/Test-K2NativePolicy.ps1"
Assert-K2NativePolicy (Read-Project policy) $dir
& "$PSScriptRoot/Test-K2DataAccess.ps1" -Path "$dir/k2-data-access.json" -Stage Policy -Manifest $file -RequireResolved
