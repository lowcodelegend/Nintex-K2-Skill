#requires -Version 7.2
# Bind the project's new screens to existing K2 role IDs after publication.
[CmdletBinding()]
param([Parameter(Mandatory)][string]$Directory)
$ErrorActionPreference='Stop'
Set-StrictMode -Off
$dir=(Resolve-Path -LiteralPath $Directory).Path
function Read-ProjectFile([string]$key){Get-Content -LiteralPath "$dir/$key.json" -Raw -Encoding utf8|ConvertFrom-Json}
$trial=Read-ProjectFile trial
$code=$trial.code
$access=Read-ProjectFile 'k2-data-access'
$ui=Read-ProjectFile forms
$expense=$trial.kind -ceq 'expense'
if($trial.kind -cnotin 'expense','investigation' -or $trial.synthetic -ne $true -or
 $code -cnotmatch '^[A-Z]{3,4}$' -or $access.code -cne $code -or $ui.application.solutionCode -cne $code){throw 'Expected one scoped role-based trial.'}
$roles=@()
$audience=@()
$peer=@()
foreach($role in $access.roles){
 if($role -cnotin 'Engine','Submitters','Managers','Reviewers','Finance','Superusers'){throw 'Unexpected role.'}
 $binding=Read-ProjectFile "role-$role"
 $id=[guid](Get-Content -LiteralPath "$dir/role-$role.json.role-id" -Raw)
 if($binding.role.name -cne "$code.$role"){throw 'Unexpected role binding.'}
 $roles+=@{name=$binding.role.name;id=$id.ToString()}
 if($role -cnotin 'Engine','Superusers'){$audience+=$role}
 if($role -ceq 'Reviewers'){$peer=@($binding.role.Users)}
}
if($peer.Count -ne 1){throw 'Supply a separate ordinary reviewer for the development trial.'}
$reviewRoles=@('Reviewers')
if($expense){$reviewRoles+='Finance'}
$decisionRoles=if($expense){$reviewRoles}else{@('Reviewers','Managers')}
$restricted=@(& "$PSScriptRoot/Get-K2RecordSettingsViews.ps1" -Application $ui.application -Kind $trial.kind)
$targets=@()
foreach($kind in 'Form','View'){
 foreach($item in $ui.application.($kind+'s')){
  if(!$item.name.StartsWith("$code.")){throw 'Unowned screen.'}
  $suffix=$item.name.Substring($code.Length+1)
  $allowed=$audience
  if($suffix -cin 'Task','Decision','Outcome','Evidence'){$allowed=@($decisionRoles)}
  if($suffix -ceq 'Setup' -or $item.name -cin $restricted){$allowed=@('Managers')}
  $targets+=@{name=$item.name;kind=$kind;roles=@($allowed)}
 }
}
foreach($item in $access.objects){
 $bindings=@()
 foreach($op in $item.operations){$bindings+=@{method=$op.method;target=$op.caller}}
 $allowed=@($item.operations.allow|ForEach-Object {if($_ -ceq 'Workflow'){'Engine'}else{$_}}|Sort-Object -Unique)
 $targets+=@{name=$item.name;kind='SmartObject';roles=$allowed;store='SQL';rows='caller';enforcement='ProtectedService';bindings=$bindings}
}
$policy=@{k2=$ui.k2;code=$code;roleSource='K2';navigation='FormOnly';roles=$roles;targets=$targets
 dataAccessManifest='k2-data-access.json';sqlManifest='data.json';probes=@(@{user=$peer[0];roles=$reviewRoles})}
$file="$dir/policy.json"
$policy|ConvertTo-Json -Depth 30|Out-File -LiteralPath $file -NoClobber -Encoding utf8
. "$PSScriptRoot/Test-K2NativePolicy.ps1"
Assert-K2NativePolicy (Read-ProjectFile policy) $dir
& "$PSScriptRoot/Test-K2DataAccess.ps1" -Path "$dir/k2-data-access.json" -Stage Policy -Manifest $file -RequireResolved
