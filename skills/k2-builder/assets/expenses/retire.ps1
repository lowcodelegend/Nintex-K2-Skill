# Called after the original release and scoring evidence have been checked.
# Every named command refuses unrelated objects or changed grant sets.
if(!$Confirm -or !$Retire -or $design.kind -cne 'smartbox-expenses' -or $code -cne (Split-Path -Leaf $dir) -or
   (Test-Path -LiteralPath "$ev/retired.json")){throw 'Expected a fresh confirmed removal.'}
$trial=Read-Artifact "$dir/trial.json"
$summary=Read-Artifact $solution
$root=$summary.application.rootCategoryPath
$people=Read-Artifact $identity
$bound=Read-Artifact $data
$history=Read-Artifact "$ev/history.json"
$matrix=Read-Artifact "$dir/k2-data-access.json"
if($trial.code -cne $code -or $trial.kind -cne $design.kind -or $trial.synthetic -ne $true -or $summary.shortCode -cne $code -or
 $summary.name -cne "$code.$($design.spec.title)" -or $root -cne "K2 Skills\$($summary.name)" -or $bound.k2.host -ne $settings.k2.host -or
 $bound.application.rootCategoryPath -cne $root -or $matrix.code -cne $code -or $bound.smartObjects.Count -ne 12 -or
 $history.process -cne $trial.process -or $trial.process -cne "$($summary.name) WFs\$code.Review expenses" -or
 $history.code -cne $code -or $trial.roles.Count -ne 5){throw 'Wrong project or namespace.'}
foreach($role in $trial.roles){
 $key=@{Engine='engine';Claimants='owner';PolicyAdmins='owner';Finance='peer';Managers='peer'}[$role]
 if(!$key -or !$people.$key -or (Read-Artifact "$dir/role-$role.json").role.Users[0] -ne $people.$key){throw 'Different account or role.'}
 Invoke-Bound $access @('verify',"$dir/role-$role.json")
}
$state=Read-Artifact "$ev/state.json"
$current=Invoke-Bound $records @('Inspect',$data)|ConvertFrom-Json
function Get-CanonicalRows($items){
 foreach($r in $items){
  $row=[ordered]@{}
  foreach($n in $r.PSObject.Properties.Name|Sort-Object){
   $row[$n]=if($n -eq 'Receipt' -and $r.$n){$r.$n|Select-Object name,bytes,sha256}else{$r.$n}
  }
  $row|ConvertTo-Json -Depth 5 -Compress
 }
}
foreach($obj in $bound.smartObjects){
 $n=$obj.systemName.Substring($code.Length+1)
 if($obj.systemName -cnotin $matrix.objects.name -or $obj.systemName -cnotmatch "^$($code)_[A-Za-z]+$" -or
   $null -eq $state.tables.$n -or $null -eq $current.tables.$n -or
   (Compare-Object @(Get-CanonicalRows $current.tables.$n) @(Get-CanonicalRows $state.tables.$n))){
  throw "Data changed in $n. Review new user activity before cleanup."
 }
}
$running=Invoke-Bound $records @('Tasks',$data)|ConvertFrom-Json
if($running.processSet -ne $history.processSet -or $running.tasks.Count -or $running.states.Count){throw 'Changed workflow or active work.'}
$inventory="$ev/before-removal.json"
Test-ExpenseAssets $inventory
# Preserve the original permission receipt for regrading. Only the cleanup copy is consumed.
$undo="$dir/retire-policy.json"
Copy-Item -LiteralPath $report -Destination $undo
Copy-Item -LiteralPath "$report.acl.json" -Destination "$undo.acl.json"
Invoke-Bound $acl @('Undo',$undo,'confirm')
Invoke-Bound $wf @('cleanup',$flow,'--delete-deployed','--confirm')
Invoke-Bound $forms @('cleanup','--manifest',$ui,'--manifest-only','--confirm')
Invoke-Bound $queries @('Cleanup',$data,'confirm')
Invoke-Bound $methods @('Undo',$data,'confirm')
Invoke-Bound $box @('cleanup','--manifest',$data,'--delete-root-category','--confirm')
foreach($role in $trial.roles){Invoke-Bound $access @('remove-role',"$dir/role-$role.json",'confirm')}
Release-TrialNamespace
Save-Artifact "$ev/retired.json" @{code=$code;removed=$true;utc=[datetime]::UtcNow.ToString('o')}
"Verified retirement of $code."
