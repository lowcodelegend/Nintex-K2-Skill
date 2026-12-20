# Asset ownership and cleanup for managed Windows trials only. Leave pre-existing mappings untouched.
function Get-WorkspaceHosting {
 $m=Read-Artifact "$dir/style/profile.json"
 $settings=$m.hosting
 $runtime=[uri]$spec.verification.runtimeBaseUrl
 $mapping="$($code)Workspace"
 $physical=Join-Path 'C:\inetpub' $mapping
 if($settings.siteName -cne 'K2' -or $settings.applicationPath -cne 'K2/' -or
    $settings.virtualPath -cne "/$mapping" -or $settings.physicalPath -ne $physical -or
    $settings.baseUrl -cne ($runtime.GetLeftPart('Authority')+"/$mapping") -or !$settings.enabled -or !$settings.configureIis -or
    $m.name -cne $summary.name -or $m.styleProfile.systemName -cne "$code.Workspace" -or $m.styleProfile.categoryPath -cne $root -or
    $m.styleProfile.replaceExisting -or $settings.additionalFiles.Count -or $m.styleProfile.files.Count -ne 3 -or
    !$m.verification.requireHttps -or !$m.verification.requireDesignerIsolation -or !$m.verification.verifyHttp){throw 'Unexpected project hosting contract.'}
 $leafs=@()
 foreach($file in $m.styleProfile.files){
  if($file.source -cnotin 'colours.min.css','workspace.css','workspace.js' -or $file.url){throw 'Unreviewed asset source.'}
  $hash=(Get-FileHash -LiteralPath "$dir/style/$($file.source)" -Algorithm SHA256).Hash.ToLowerInvariant().Substring(0,14)
  $expected=[IO.Path]::GetFileNameWithoutExtension($file.source)+'.'+$hash+[IO.Path]::GetExtension($file.source)
  if($file.target -cne $expected -or $file.type -cne [IO.Path]::GetExtension($file.source).TrimStart('.')){throw 'Asset contract or source changed.'}
  $leafs+=$expected
 }
 if((($m.styleProfile.files.source) -join ',') -cne 'colours.min.css,workspace.css,workspace.js'){throw 'Expected adapter, layout, then script.'}
 $appcmd="$env:windir/System32/inetsrv/appcmd.exe"
 $dirs=@(& $appcmd list vdir /app.name:K2/ /text:vdir.name)
 if($LASTEXITCODE -or 'K2/' -cnotin $dirs){throw 'Cannot enumerate the target IIS application.'}
 $path=$null
 if("K2/$mapping" -in $dirs){
  $path=& $appcmd list vdir /app.name:K2/ "/path:/$mapping" /text:physicalPath
  if($LASTEXITCODE -or !$path){throw 'IIS mapping lookup failed.'}
 }
 if($path -and ($path -ne $physical -or @($path).Count -ne 1)){throw 'Mapping collision.'}
 if(Test-Path -LiteralPath $physical){
  $item=Get-Item -LiteralPath $physical -Force
  if(!$item.PSIsContainer -or ($item.Attributes -band [IO.FileAttributes]::ReparsePoint)){throw 'Inspect hosted directory.'}
  foreach($asset in Get-ChildItem -LiteralPath $physical -Force){
   if($asset.Name -cnotin $leafs -or $asset.PSIsContainer -or $asset.LinkType -or ($asset.Attributes -band [IO.FileAttributes]::ReparsePoint)){throw 'Unmanaged contents in asset directory.'}
   $original=($m.styleProfile.files|Where-Object target -ceq $asset.Name).source
   if((Get-FileHash -LiteralPath $asset.FullName).Hash -cne (Get-FileHash -LiteralPath "$dir/style/$original").Hash){throw 'Hosted file contents changed.'}
  }
 }
 return [pscustomobject]@{path=$physical;virtual="K2/$mapping";exists=[bool]$path;appcmd=$appcmd}
}
function Test-WorkspaceAssets {
 if($spec.application.styleProfile){
  if(!(Test-Path "$dir/style/owned.json") -or $spec.application.styleProfile -cne "$code.Workspace"){throw 'Check the Style Profile link and delivery receipt.'}
  $owned=Read-Artifact "$dir/style/owned.json"
  $delivery=Read-Artifact "$dir/style/profile.json"
  if($delivery.packaged){
   if($owned.delivery -cne 'package' -or $owned.tag -cne $delivery.packaged.tag -or $owned.sha256 -cne $delivery.packaged.sha256){
    throw 'Unexpected profile carrier ownership.'
   }
   Test-ProfileCarrier
  }elseif($owned.delivery -or !(Get-WorkspaceHosting).exists){throw 'Check the existing hosted mapping.'}
  Invoke-Bound $styleCli @('verify','--manifest',"$dir/style/profile.json")
  Invoke-Bound "$b/Test-K2WorkspaceIdentity.ps1" @('Attached',$forms)
 }elseif(Test-Path "$dir/style/owned.json"){throw 'Inspect the interrupted style wave before further changes.'}
 if($summary.applicationDesign.wave -eq 'control'){Test-CalendarComponent}
}
function Remove-WorkspaceAssets {
 if($summary.applicationDesign.wave -eq 'control'){Remove-CalendarComponent}
 if(!$spec.application.styleProfile){return}
 $owned=Read-Artifact "$dir/style/owned.json"
 $delivery=Read-Artifact "$dir/style/profile.json"
 if($delivery.packaged){
  $meta=Get-ProfileCarrier
  if($owned.delivery -cne 'package' -or $owned.tag -cne $meta.tag -or $owned.sha256 -cne $meta.sha256){throw 'Profile carrier ownership changed.'}
  Invoke-Bound "$b/Test-K2WorkspaceIdentity.ps1" @('Detached',$forms)
  Invoke-Bound "$b/Test-K2ProfileAssetUse.ps1" @('Linked',$forms)
  Invoke-Bound $styleCli @('cleanup','--manifest',"$dir/style/profile.json",'--confirm')
  Invoke-Bound "$b/Test-K2WorkspaceIdentity.ps1" @('Removed',$forms)
  Remove-ProfileCarrier
  return
 }
 $map=Get-WorkspaceHosting
 if(!$map.exists -or $map.path -ne $owned.path -or $map.virtual -cne $owned.virtual -or $owned.exists -ne $false){throw 'Mapping ownership changed.'}
 Invoke-Bound "$b/Test-K2WorkspaceIdentity.ps1" @('Detached',$forms)
 Invoke-Bound "$b/Test-K2ProfileAssetUse.ps1" @('Hosted',$forms)
 Invoke-Bound $styleCli @('cleanup','--manifest',"$dir/style/profile.json",'--assets','--confirm')
 Invoke-Bound "$b/Test-K2WorkspaceIdentity.ps1" @('Removed',$forms)
 $map=Get-WorkspaceHosting
 if(!$map.exists -or @(Get-ChildItem -LiteralPath $map.path -Force).Count){throw 'Inspect remaining hosted assets.'}
 & $map.appcmd delete vdir $map.virtual
 if($LASTEXITCODE -or (Get-WorkspaceHosting).exists){throw 'Failed to retire the exact IIS mapping.'}
 [IO.Directory]::Delete($map.path,$false)
 "PASS retired the owned Style Profile and hosted assets."
}
