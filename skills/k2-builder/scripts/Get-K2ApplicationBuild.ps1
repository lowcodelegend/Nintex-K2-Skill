#requires -Version 7.2
# Tie a qualification run to one installed build. A local hash comparison is not publisher authentication.
[CmdletBinding()]
param([switch]$RequireRelease)
$ErrorActionPreference='Stop'
$root=(Resolve-Path "$PSScriptRoot/../..").Path
$selected='k2-builder','k2-smartforms','k2-smartbox-smartobjects','k2-sql-smartobjects','k2-workflows','k2-style-profiles','k2-smartforms-web-components','k2-package-deployment'
$result=[ordered]@{mode='release';revision=$null;suite=$null;versions=[ordered]@{};manifests=[ordered]@{}}
$devPath=Join-Path (Split-Path $root) 'release/skills.json'
if(!(Test-Path -LiteralPath "$PSScriptRoot/../release-info.json")){
 if($RequireRelease -or !(Test-Path -LiteralPath $devPath)){throw 'Use an installed suite with build receipts.'}
 $source=Get-Content -LiteralPath $devPath -Raw -Encoding utf8|ConvertFrom-Json
 $result.mode='source'
 $result.suite=$source.suiteVersion
 # During development a helper can change between stages without a version bump.
 foreach($skill in $selected){
  $result.versions[$skill]=($source.skills|Where-Object name -ceq $skill).version
  $base=Join-Path $root $skill
  $inventory=foreach($part in Get-ChildItem -LiteralPath $base -File -Recurse -Force|Sort-Object FullName){
   $relative=[IO.Path]::GetRelativePath($base,$part.FullName).Replace('\','/')
   if($relative -match '^(scripts|assets)/|/bin/Release/[^/]+[.](?:exe|dll|config)$' -and $relative -notmatch '(^|/)(__pycache__|node_modules)/'){
    "$relative $((Get-FileHash -LiteralPath $part.FullName).Hash)"
   }
  }
  $bytes=[Text.Encoding]::UTF8.GetBytes(($inventory -join [char]10))
  $result.manifests[$skill]=[Convert]::ToHexString([Security.Cryptography.SHA256]::HashData($bytes))
 }
 return [pscustomobject]$result
}
foreach($skill in $selected){
 $base=(Resolve-Path -LiteralPath "$root/$skill").Path
 $file="$base/release-info.json"
 $stamp=Get-Content -LiteralPath $file -Raw -Encoding utf8|ConvertFrom-Json -AsHashtable
 if($stamp.schema -ne 1 -or $stamp.skill -cne $skill -or $stamp.revision -cnotmatch '^[a-f0-9]{40}$' -or $stamp.development -isnot [bool] -or
   $stamp.version -cnotmatch '^\d+\.\d+\.\d+([-][a-zA-Z0-9.-]+)?$' -or !$stamp.suite -or !$stamp.files['SKILL.md']){throw "Missing release stamp for $skill."}
 if($stamp.development){$result.mode='development'}
 if(!$result.suite){$result.suite=$stamp.suite;$result.revision=$stamp.revision}
 if($result.suite -cne $stamp.suite -or $result.revision -cne $stamp.revision){throw 'Mixed releases. Check suite installation.'}
 $checked=0
 foreach($part in Get-ChildItem -LiteralPath $base -File -Recurse -Force){
  $relative=[IO.Path]::GetRelativePath($base,$part.FullName).Replace('\','/')
  if($relative -ceq 'release-info.json' -or $relative -cmatch '(^|/)__pycache__/[^/]+\.py[co]$'){continue}
  if(($part.Attributes -band [IO.FileAttributes]::ReparsePoint) -or !$stamp.files[$relative] -or
     (Get-FileHash -LiteralPath $part.FullName -Algorithm SHA256).Hash -cne $stamp.files[$relative]){throw "Changed or extra installed file $skill/$relative."}
  $checked++
 }
 if($checked -ne $stamp.files.Count){throw "File count mismatch in $skill."}
 $result.versions[$skill]=$stamp.version
 $result.manifests[$skill]=(Get-FileHash -LiteralPath $file -Algorithm SHA256).Hash
}
if($RequireRelease -and $result.mode -cne 'release'){throw 'Use a clean packaged release.'}
[pscustomobject]$result
