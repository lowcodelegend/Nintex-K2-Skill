# Dot-source from workspace-presentation.ps1 after the modern control helpers.
function Get-ProfileCarrier([switch]$ReadHttp){
 $path="$dir/style/profile.json"
 $m=Read-Artifact $path
 if($code -cnotmatch '^[A-Z]{3,4}$' -or $m.name -cne $summary.name -or $m.styleProfile.categoryPath -cne $root -or
    $m.styleProfile.replaceExisting -or $m.styleProfile.previewFormId -or $m.k2.host -cne $spec.k2.host -or
    $m.k2.port -ne $spec.k2.port -or $m.k2.securityLabel -cne $spec.k2.securityLabel -or $m.k2.integrated -ne $spec.k2.integrated -or
    $m.k2.userName -cne $spec.k2.userName){throw 'Check the generated Style Profile identity and deployment target.'}
 $opts=@{Profile=$path;Code=$code}
 if($ReadHttp){$opts.RuntimeBaseUrl=$spec.verification.runtimeBaseUrl}
 & "$styleScripts/Test-K2PackagedAssets.ps1" @opts
}
function Assert-CarrierAbsent([string]$name){
 $listing=@(Invoke-ControlCli list)
 if(!($listing -match '^Registered modern controls: \d+$') -or ($listing -match ('^'+[regex]::Escape($name)+'\s'))){
  throw 'Profile control already exists or inventory is unknown. Never replace a registration automatically.'
 }
 Invoke-Bound "$b/Test-K2ProfileAssetUse.ps1" @('Free',$forms)
}
function Test-CarrierDesigner([switch]$Absent){
 $name=$code.ToLowerInvariant()+'-profile-assets'
 $target=[uri]$spec.verification.runtimeBaseUrl
 $opts=@{DesignerUrl=($target.GetLeftPart('Authority')+'/Designer/')}
 if($Absent){$opts.AbsentTag=$name}else{$opts.Tag=@($name)}
 & "$controlScripts/Test-ControlBrowser.ps1" @opts
}
function Get-CarrierIdentity($meta){
 $owned=Read-Artifact "$dir/style/carrier-live.json"
 if($owned.tag -cne $meta.tag -or !$owned.id -or ([guid]$owned.id) -eq [guid]::Empty -or $owned.sha256 -cne $meta.sha256){
  throw 'The local carrier receipt and ZIP must match the original registration.'
 }
 $owned
}
function Confirm-CarrierRegistration($meta){
 $owned=Get-CarrierIdentity $meta
 $target=@('--tag',$owned.tag,'--expected-id',$owned.id)
 Invoke-ControlCli verify ($target+@('--package',"$dir/style/$($owned.tag).zip"))
 $use=@(Invoke-ControlCli inspect $target)
 if(@($use -match ('^'+[regex]::Escape($owned.tag)+' \['+[regex]::Escape($owned.id)+'\] direct dependencies=0$')).Count -ne 1 -or
    @($use -match '^(View|Form) ').Count){throw 'Expected a registered resource control with no placements.'}
}
function Test-ProfileCarrier {
 $meta=Get-ProfileCarrier -ReadHttp
 Confirm-CarrierRegistration $meta
 Invoke-Bound "$b/Test-K2ProfileAssetUse.ps1" @('Linked',$forms)
 "PASS $($meta.tag) registration, profile references and three same-origin HTTPS responses."
}
function Install-ProfileCarrier {
 $meta=Get-ProfileCarrier
 $name=$meta.tag
 $zip="$dir/style/$name.zip"
 if(Test-Path -LiteralPath "$dir/style/carrier-live.json"){throw 'Inspect the previous registration before retrying.'}
 Assert-CarrierAbsent $name
 & "$controlScripts/Test-ControlBrowser.ps1" -Source "$dir/style/carrier"
 Test-CarrierDesigner -Absent
 $registration=@(Invoke-ControlCli deploy @('--tag',$name,'--package',$zip,'--confirm'))
 $registration
 $match=[regex]::Match(($registration -join [Environment]::NewLine),'Registered modern K2 Web Component: '+[regex]::Escape($name)+' \[([a-fA-F0-9-]{36})\]')
 if(!$match.Success){throw 'Inspect Management before any retry of the profile control.'}
 Save-Artifact "$dir/style/carrier-live.json" @{tag=$name;id=$match.Groups[1].Value;sha256=$meta.sha256}
 Confirm-CarrierRegistration $meta
 Test-CarrierDesigner
 $responses=(Get-ProfileCarrier -ReadHttp).responses
 Save-Artifact "$dir/style/resources.json" $responses
 "PASS packaged assets with zero placements and three verified content revisions."
}
function Remove-ProfileCarrier {
 $meta=Get-ProfileCarrier
 $owned=Get-CarrierIdentity $meta
 Confirm-CarrierRegistration $meta
 Invoke-Bound "$b/Test-K2ProfileAssetUse.ps1" @('Free',$forms)
 Invoke-ControlCli cleanup @('--tag',$owned.tag,'--expected-id',$owned.id,'--backup',"$dir/style/carrier-before-removal.zip",'--confirm')
 Assert-CarrierAbsent $owned.tag
 Test-CarrierDesigner -Absent
}
