# Read only. K2 placement dependencies do not include links stored inside Style Profiles.
param([ValidateSet('Free','Linked','Hosted','HostedFree')][string]$Mode,[string]$Manifest)
$ErrorActionPreference='Stop'
if($PSVersionTable.PSEdition -eq 'Core'){
 & powershell.exe -NoProfile -NonInteractive -File $PSCommandPath $Mode $Manifest
 if($LASTEXITCODE){throw 'Inspect the existing Style Profile links.'}
 return
}
. "$PSScriptRoot/case-connection.ps1"
[void][Reflection.Assembly]::LoadFrom("$bin\SourceCode.Forms.Management.dll")
[void][Reflection.Assembly]::LoadFrom("$bin\SourceCode.Forms.Authoring.dll")
$code=$m.application.solutionCode
if($code -cnotmatch '^[A-Z]{3,4}$'){throw 'Check project code.'}
$tag=$code.ToLowerInvariant()+'-profile-assets'
$manager=New-Object SourceCode.Forms.Management.FormsManager
try{
 Open-K2Service $manager
 $all=$manager.GetStyleProfiles().StyleProfiles
 $hits=0
 foreach($item in $all){
  $definition=$manager.GetStyleProfileDefinition($item.Guid)
  if([string]::IsNullOrWhiteSpace($definition)){throw 'Could not read the full Style Profile inventory.'}
  $style=[SourceCode.Forms.Authoring.StyleProfile]::new($definition,$true)
  foreach($file in $style.Files){
   $url=[Uri]::UnescapeDataString([string]$file.Url)
   if($Mode -in 'Hosted','HostedFree'){$used=$url -imatch ('/'+$code+'Workspace(?:/|$)')}
   else{$used=$url -imatch ('(?:[?&]|&amp;)controlName='+[regex]::Escape($tag)+'(?:[&#]|$)')}
   if(!$used){continue}
   if($item.IsCheckedOut -or $item.Name -cne "$code.Workspace" -or $item.CategoryPath -cne $m.application.rootCategoryPath){
    throw 'Another profile or pending edit references the assets. Inspect consumers.'
   }
   $hits++
  }
 }
 $expected=if($Mode -in 'Linked','Hosted'){3}else{0}
 if($hits -ne $expected){throw "Expected $expected links for this project. Found $hits."}
 "Verified $hits $Mode links in $($all.Count) accessible Style Profiles."
}finally{if($manager.Connection){$manager.Connection.Close()}}
