# Narrow SDK receipt for profiles in synthetic projects. Only reads K2.
param([ValidateSet('Before','Created','Attached','Detached','Removed')][string]$Mode,[string]$Manifest)
$ErrorActionPreference='Stop'
if($PSVersionTable.PSEdition -eq 'Core'){
 & powershell.exe -NoProfile -NonInteractive -File $PSCommandPath $Mode $Manifest
 if($LASTEXITCODE){throw 'Inspect the Style Profile identity and consumers.'}
 return
}
. "$PSScriptRoot/case-connection.ps1"
[void][Reflection.Assembly]::LoadFrom("$bin\SourceCode.Forms.Management.dll")
$dir=Split-Path $path
$receipt="$dir/style/live.json"
$style=Get-Content -LiteralPath "$dir/style/profile.json" -Raw -Encoding UTF8|ConvertFrom-Json
$name=$style.styleProfile.systemName
$code=$m.application.solutionCode
if($code -cnotmatch '^[A-Z]{3,4}$' -or $name -cne "$code.Workspace" -or $style.styleProfile.displayName -cne $name -or
  $style.k2.host -ne $m.k2.host -or $style.k2.port -ne $m.k2.port -or $style.styleProfile.categoryPath -cne $m.application.rootCategoryPath -or
  $style.styleProfile.replaceExisting -or $style.styleProfile.previewFormId){throw 'Expected a new project-specific Style Profile.'}
$s=New-Object SourceCode.Forms.Management.FormsManager
try{
 Open-K2Service $s
 $matching=@($s.GetStyleProfiles().StyleProfiles|Where-Object {$_.Name -eq $name -or $_.DisplayName -eq $name})
 if($Mode -eq 'Before' -or $Mode -eq 'Removed'){
  if($matching.Count){throw 'The project Style Profile already exists.'}
  "Verified absence of $name."
  return
 }
 $p=$matching[0]
 if($matching.Count -ne 1 -or $p.Name -cne $name -or $p.DisplayName -cne $name -or $p.CategoryPath -cne $m.application.rootCategoryPath -or $p.IsCheckedOut){throw 'Profile identity, category or checkout mismatch.'}
 $live=@($s.GetFormsForStyleProfiles([guid[]]@($p.Guid)).Forms|ForEach-Object {[string]$_.Guid}|Sort-Object)
 if($Mode -eq 'Created'){
  if($live.Count){throw 'Existing profile consumers.'}
  [ordered]@{name=$name;id=[string]$p.Guid;version=$p.Version}|ConvertTo-Json|Out-File -LiteralPath $receipt -Encoding utf8 -NoClobber
 }
 $before=Get-Content -LiteralPath $receipt -Raw -Encoding UTF8|ConvertFrom-Json
 if($p.Guid -ne [guid]$before.id -or $p.Version -ne $before.version -or $before.name -cne $name){throw 'Profile has changed since deployment.'}
 if($Mode -eq 'Attached'){
  $required=@($m.application.forms|ForEach-Object {[string]$s.GetForm($_.name).Guid}|Sort-Object)
  if(!$live.Count -or ($required -join ',') -ne ($live -join ',')){throw 'Check project and external profile consumers.'}
 }elseif($live.Count){throw 'Expected zero profile consumers.'}
 "Verified $name and $($live.Count) consuming Forms."
}finally{if($s.Connection){$s.Connection.Close()}}
