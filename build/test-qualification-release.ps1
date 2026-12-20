#requires -Version 7.2
# Install the trusted local suite in a private temporary directory and exercise its build receipts.
[CmdletBinding()]
param([Parameter(Mandatory)][string]$PackagePath)
$ErrorActionPreference='Stop'
$base=(Resolve-Path -LiteralPath ([IO.Path]::GetTempPath())).Path.TrimEnd('\','/')
$name='k2-proof-release-'+[guid]::NewGuid().ToString('N')
$dir=Join-Path $base $name
if(Test-Path -LiteralPath $dir){throw 'Expected a fresh test directory.'}
$root=(New-Item -Path $dir -ItemType Directory).FullName
$verify="$root/skills/k2-builder/scripts/Get-K2ApplicationBuild.ps1"
function Assert-Rejected([string]$part,[scriptblock]$edit,[string]$failure){
 $file=Join-Path "$root/skills" $part
 $previous=$null
 if(Test-Path -LiteralPath $file){$previous=[IO.File]::ReadAllBytes($file)}
 try{
  & $edit $file
  try{$null=& $verify -RequireRelease}
  catch{
   if($_.Exception.Message -notmatch $failure){throw}
   "PASS rejected $failure"
   return
  }
  throw "An altered release passed. Check $part."
 }finally{
  if($null -ne $previous){[IO.File]::WriteAllBytes($file,$previous)}
  elseif(Test-Path -LiteralPath $file){Remove-Item -LiteralPath $file}
 }
}
try{
 & "$PSScriptRoot/install-skills.ps1" -PackagePath $PackagePath -InstallRoot "$root/skills" -BackupRoot "$root/backup" | Out-Null
 $before=& $verify -RequireRelease
 if($before.mode -cne 'release' -or $before.versions.Count -ne 8){throw 'Expected a clean application release.'}
 Assert-Rejected 'k2-builder/SKILL.md' {param($file) Add-Content -LiteralPath $file -Value 'changed'} 'Changed or extra'
 Assert-Rejected 'k2-workflows/scripts/extra.txt' {param($file) Set-Content -LiteralPath $file -Value 'extra'} 'Changed or extra'
 Assert-Rejected 'k2-smartforms/scripts/RuntimeHome.cjs' {param($file) Remove-Item -LiteralPath $file} 'File count mismatch'
 Assert-Rejected 'k2-smartbox-smartobjects/release-info.json' {
  param($file)
  $copy=Get-Content -LiteralPath $file -Raw|ConvertFrom-Json
  $copy.revision='0'*40
  $copy|ConvertTo-Json -Depth 15|Set-Content -LiteralPath $file
 } 'Mixed releases'
 Assert-Rejected 'k2-smartforms/release-info.json' {
  param($file)
  $copy=Get-Content -LiteralPath $file -Raw|ConvertFrom-Json
  $copy.development=$true
  $copy|ConvertTo-Json -Depth 15|Set-Content -LiteralPath $file
 } 'clean packaged release'
 $after=& $verify -RequireRelease
 if(($before|ConvertTo-Json -Compress) -cne ($after|ConvertTo-Json -Compress)){throw 'Temporary files were not restored.'}
 # Check packaged generation on an installed Windows K2 development host.
 # No K2 connection, app deployment, IIS calls or browser profile is required.
 if([version]$before.suite -ge [version]'1.4.0'){
  $styles="$root/skills/k2-style-profiles/scripts"
  $control="$root/skills/k2-smartforms-web-components/scripts"
  foreach($required in "$styles/New-K2ProfileCarrier.ps1","$control/profile_assets.py",
    "$root/skills/k2-package-deployment/scripts/inspect_profile_archive.py","$root/skills/k2-builder/scripts/workspace-carrier.ps1"){
   if(!(Test-Path -LiteralPath $required -PathType Leaf)){throw 'Missing packaged asset helper.'}
  }
  $fixture=[ordered]@{name='TST.Assets';k2=@{host='localhost';port=5555;integrated=$true}
   application=@{solutionCode='TST';rootCategoryPath='K2 Skills\TST.Assets';forms=@(@{name='TST.Home'})}
   verification=@{runtimeBaseUrl='https://example.invalid/Runtime/'}}
  $fixture|ConvertTo-Json -Depth 12|Out-File -LiteralPath "$root/form.json" -NoClobber -Encoding utf8
  & "$styles/New-K2WorkspaceProfile.ps1" -Forms "$root/form.json" -Output "$root/style"
  $contract="$root/style/profile.json"
  $meta=& "$styles/Test-K2PackagedAssets.ps1" -Profile $contract -Code TST
  if($meta.tag -cne 'tst-profile-assets' -or $meta.files.Count -ne 3 -or $meta.responses.Count){throw 'Expected three offline packaged resources.'}
  & "$control/k2controls.ps1" check-package --tag $meta.tag --package "$root/style/tst-profile-assets.zip"
  if($LASTEXITCODE){throw 'Packaged CLI did not validate its own generated archive.'}
  foreach($case in 'mapping','path','hash','other control'){
   $m=Get-Content -LiteralPath $contract -Raw|ConvertFrom-Json
   switch($case){
    'mapping' {$m.hosting.configureIis=$true}
    'path' {$m.styleProfile.files[0].source='../bad.css'}
    'hash' {$m.styleProfile.files[2].url=$m.styleProfile.files[2].url.Replace('fileName','fileHash')}
    'other control' {$m.packaged.tag='bad-profile-assets'}
   }
   $m|ConvertTo-Json -Depth 20|Set-Content -LiteralPath "$root/style/altered.json" -Encoding utf8
   try{
    $null=& "$styles/Test-K2PackagedAssets.ps1" -Profile "$root/style/altered.json" -Code TST
    throw "Accepted a changed profile $case"
   }catch{if($_.Exception.Message -notmatch '^Unexpected packaged Style Profile contract|^Check the (source|url) of profile file'){throw}}
  }
  'PASS refused IIS settings, traversal, hash URLs and mismatched tag.'
 }
 "PASS installed release $($before.suite) from $($before.revision)."
}finally{
 $target=Get-Item -LiteralPath $root
 if($target.Parent.FullName.TrimEnd('\','/') -ne $base -or $target.Name -cne $name -or
    $target.Attributes -band [IO.FileAttributes]::ReparsePoint -or
    @(Get-ChildItem -LiteralPath $target.FullName -Recurse -Force -Attributes ReparsePoint).Count){throw 'Check temporary release directory.'}
 Remove-Item -LiteralPath $target.FullName -Recurse -Force
}
