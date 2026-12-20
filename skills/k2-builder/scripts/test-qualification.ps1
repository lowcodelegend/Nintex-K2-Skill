#requires -Version 7.2
# Exercise the evidence gate on private throwaway copies. Does not invoke K2.
[CmdletBinding()]
param([Parameter(Mandatory)][string]$Directory)
$ErrorActionPreference='Stop'
$source=Get-Item -LiteralPath $Directory
if(!$source.PSIsContainer -or !$source.Parent -or $source.Attributes -band [IO.FileAttributes]::ReparsePoint){throw 'Choose an ordinary private run directory.'}
$read="$PSScriptRoot/Test-K2ApplicationEvidence.ps1"
$null=& $read -Directory $source.FullName
$parent=$source.Parent.FullName
$name='proof-check-'+[guid]::NewGuid().ToString('N')
$target=Join-Path $parent $name
$root=New-Item -ItemType Directory -Path $target
function Test-Mutation([string]$relative,[string]$reason,[scriptblock]$change){
 $file=Join-Path $target $relative
 $old=[IO.File]::ReadAllBytes($file)
 try{
  $item=Get-Content -LiteralPath $file -Raw -Encoding utf8|ConvertFrom-Json
  & $change $item
  $item|ConvertTo-Json -Depth 95|Set-Content -LiteralPath $file -Encoding utf8
  try{
   $null=& $read -Directory $target
  }catch{
   if(!$_.Exception.Message.Contains($reason)){throw}
   "PASS rejected $reason"
   return
  }
  throw "Accepted a changed $relative. Check $reason."
 }finally{[IO.File]::WriteAllBytes($file,$old)}
}
try{
 foreach($file in Get-ChildItem -LiteralPath $source.FullName -Recurse -File){
  $relative=[IO.Path]::GetRelativePath($source.FullName,$file.FullName).Replace('\','/')
  if($relative -notmatch '^(?:[^/]+[.](?:json|sql)|evidence/(?:paging-[a-f0-9]{32}/)?(?:[^/]+[.]json|transactions[.]log)|plan-(?:native|style|control)/(?:inventory[.]json|plan[.]log)|(?:style|control)/[^/]+[.](?:css|js|zip|json))$' -or $relative -match '^role-'){continue}
  if($file.Attributes -band [IO.FileAttributes]::ReparsePoint){throw 'Unexpected link.'}
  $copy=Join-Path $target $relative
  [void][IO.Directory]::CreateDirectory([IO.Path]::GetDirectoryName($copy))
  [IO.File]::Copy($file.FullName,$copy)
 }
 $null=& $read -Directory $target
 Test-Mutation run-result.json 'Missing or reordered run step' {param($x) $x.operations[1],$x.operations[2]=$x.operations[2],$x.operations[1]}
 Test-Mutation native-Test.done.json 'Step timing or receipt' {param($x) $x.phase='style'}
 Test-Mutation discovery.json 'Changed discovery answer storage' {param($x) $x.storage='altered'}
 Test-Mutation plan-native/inventory.json 'Package scope at native' {param($x) $x.datasets=@('Private')}
 Test-Mutation plan-native/inventory.json 'Unexpected artifact dependency' {param($x) $x.definitions+=@('Form/Unrelated.Home')}
 Test-Mutation evidence/native-designer.json 'Designer isolation' {param($x) $x.diff=1}
 Test-Mutation evidence/native-proof.json 'Incomplete native-proof' {param($x) $x.complete=$false}
 Test-Mutation evidence/native-proof.json 'Missing or duplicate browser check peer identity' {param($x) $x.passed=@($x.passed|Where-Object event -ne 'peer identity')}
 Test-Mutation evidence/native-verify.json 'native source differs' {param($x) $x.sha256.'forms.json'='0'*64}
 $type=(Get-Content "$target/run.json" -Raw|ConvertFrom-Json).kind
 if($type -eq 'register'){
  Test-Mutation evidence/register-created.json 'Register created readback' {param($x) $x.one+=1}
  Test-Mutation evidence/test.json 'Missing or duplicate browser check empty state' {param($x) $x.passed=@($x.passed|Where-Object event -notlike 'empty state*')}
 }else{
  Test-Mutation evidence/deny-after.json 'Direct denials after' {param($x) $x.methods=@()}
  Test-Mutation evidence/workflows.json 'SQL and K2 process reconciliation' {param($x) $x.active=1}
  Test-Mutation evidence/state.json 'Missing state check' {param($x) $x.verified=@($x.verified|Where-Object {$_ -ne 'no unfinished work'})}
  if($type -eq 'investigation'){
   Test-Mutation evidence/workflows.json 'Transferred task outcomes' {param($x) ($x.instances.decisions|Where-Object transfer -eq 'Redirect').transfer='Delegate'}
  }
  if(Test-Path -LiteralPath "$target/evidence/providers.json"){
   Test-Mutation evidence/providers.json 'Simulated providers' {param($x) $x.externalRequests=1}
  }
 }
 $null=& $read -Directory $target
 'PASS restored copies. Original evidence untouched.'
}finally{
 $check=Get-Item -LiteralPath $target
 if($check.FullName -cne $root.FullName -or $check.Parent.FullName -cne $parent -or $check.Name -cne $name -or
    $check.Attributes -band [IO.FileAttributes]::ReparsePoint){throw 'Check the private copy location.'}
 Remove-Item -LiteralPath $check.FullName -Recurse -Force
}
