#requires -Version 7.2
[CmdletBinding()]
param(
 [Parameter(Mandatory)][ValidatePattern('^[A-Z]{2}$')][string]$Prefix,
 [Parameter(Mandatory)][string]$Directory,
 [Parameter(Mandatory)][string]$EnvironmentName,
 [ValidateSet('Generate','Deploy','Verify')][string]$Mode='Generate',
 [string]$Owner,[string]$Peer,[switch]$Confirm
)
$ErrorActionPreference='Stop'
$Prefix=$Prefix.ToUpperInvariant()
if($Prefix -cnotmatch '^[A-Z]{2}$'){throw 'Use two ASCII letters.'}
$dir=$ExecutionContext.SessionState.Path.GetUnresolvedProviderPathFromPSPath($Directory)
$c=$Prefix+'S';$q=$Prefix+'Q';$x=$Prefix+'X'
$base=@{EnvironmentName=$EnvironmentName;Mode=$Mode;Confirm=$Confirm}
if($Mode -eq 'Deploy' -and !$Confirm){throw 'Fresh synthetic dev app only. Specify -Confirm.'}
if($Mode -eq 'Verify'){
    foreach($entry in "service-case|$c","quotation|$q","claim-service|$x"){
        $name,$code=$entry.Split('|')
        & "$PSScriptRoot/new-$name.ps1" @base -Code $code -Directory "$dir/$code"
        if($LASTEXITCODE){throw "Verification failed for $code"}
        $f=Get-Content "$dir/$code/*-forms.json" -Raw|ConvertFrom-Json
        if($f.application.styleProfile -cne "$c.Case Desk" -or @($f.application.forms|Where-Object {$_.useStyleProfile -eq $false}).Count){throw 'Style profile mismatch'}
    }
    return
}
if(!$Owner -or !$Peer -or $Owner -eq $Peer -or @($Owner,$Peer|Where-Object {$_ -notmatch '^[^\s:]+:[^:\r\n]+$' -or $_ -ne $_.Trim()}).Count){throw 'Two distinct qualified test users required.'}
if(Test-Path -LiteralPath $dir){throw 'Choose a fresh private output folder. Inspect partial runs separately.'}
$profile=& "$PSScriptRoot/k2env.ps1" show --name $EnvironmentName --summary --output json|ConvertFrom-Json
if(!$profile.lastValidatedUtc -or $profile.k2.host -notin 'localhost','127.0.0.1',$env:COMPUTERNAME){throw 'Validate the local development profile first.'}
[void](New-Item -ItemType Directory -Path $dir)
@{Requester=@($Owner,$Peer);Reviewer=@($Peer);Manager=@($Owner);Administrator=@($Owner)}|ConvertTo-Json|Set-Content "$dir/members.json"
& "$PSScriptRoot/new-service-case.ps1" -EnvironmentName $EnvironmentName -Code $c -Directory "$dir/$c" -Mode Generate -RuntimeStartUser $Owner -ReviewCycle -CoordinatorUser $Peer -FinalReviewer ('$role:'+$c+'.Case Coordinators') -WithoutSchedule
if($LASTEXITCODE){throw 'Service generation failed'}
$style="$dir/$c/style-profile-manifest.json"
$m=Get-Content $style -Raw|ConvertFrom-Json
foreach($type in 'css','js'){
    (Get-Content "$PSScriptRoot/../assets/meridian/shell.$type" -Raw).Replace('XXS',$c).Replace('XXQ',$q).Replace('XXX',$x)|Add-Content "$dir/$c/style-profile.$type"
}
Get-Content "$PSScriptRoot/../assets/meridian/editor.js" -Raw|Add-Content "$dir/$c/style-profile.js"
foreach($asset in $m.styleProfile.files){
    $hash=(Get-FileHash -LiteralPath "$dir/$c/$($asset.source)" -Algorithm SHA256).Hash.Substring(0,16).ToLowerInvariant()
    $asset.target=[IO.Path]::GetFileNameWithoutExtension($asset.source)+'.'+$hash+[IO.Path]::GetExtension($asset.source)
}
$m|ConvertTo-Json -Depth 30|Set-Content $style
if($Mode -eq 'Deploy'){
    & "$PSScriptRoot/new-service-case.ps1" -EnvironmentName $EnvironmentName -Code $c -Directory "$dir/$c" -Mode Apply -Confirm
    if($LASTEXITCODE){throw 'Check service checkpoints'}
}
& "$PSScriptRoot/new-quotation.ps1" @base -Code $q -Directory "$dir/$q" -MultiLine -StyleProfile "$c.Case Desk"
if($LASTEXITCODE){throw 'Check quote artifacts'}
& "$PSScriptRoot/new-claim-service.ps1" @base -Code $x -Directory "$dir/$x" -Adaptive -DraftEditor -StyleProfile "$c.Case Desk" -RoleAccessFile "$dir/members.json"
if($LASTEXITCODE){throw 'Check claims and policy'}
Write-Output ($profile.urls.Runtime.TrimEnd('/')+"/Form/$c.Report%20a%20Case/")
