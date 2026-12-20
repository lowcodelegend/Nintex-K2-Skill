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
 "PASS installed release $($before.suite) from $($before.revision)."
}finally{
 $target=Get-Item -LiteralPath $root
 if($target.Parent.FullName.TrimEnd('\','/') -ne $base -or $target.Name -cne $name -or
    $target.Attributes -band [IO.FileAttributes]::ReparsePoint -or
    @(Get-ChildItem -LiteralPath $target.FullName -Recurse -Force -Attributes ReparsePoint).Count){throw 'Check temporary release directory.'}
 Remove-Item -LiteralPath $target.FullName -Recurse -Force
}
