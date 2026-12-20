#requires -Version 7.2
[CmdletBinding()]
param(
    [Parameter(Mandatory)][ValidatePattern('^[A-Z]{3,4}$')][string]$Code,
    [Parameter(Mandatory)][string]$EnvironmentName,
    [Parameter(Mandatory)][string]$Directory,
    [guid]$Importer,
    [ValidatePattern('^[^:\s]+:[^:\r\n]+$')][string]$RuntimeStartUser,
    [string]$SqlServer='localhost',
    [string]$IisSite='K2',
    [ValidateSet('Generate','Deploy','Apply','Resume','Verify','Exercise')][string]$Mode='Generate',
    [switch]$NativeLayoutOnly,
    [switch]$WithoutSchedule,
    [switch]$ReviewCycle,
    [string]$FirstReviewer,
    [string]$FinalReviewer,
    [string]$CoordinatorUser,
    [switch]$Confirm
)
$ErrorActionPreference='Stop'
if($Mode -in 'Deploy','Apply','Resume','Exercise' -and !$Confirm){throw 'Use -Confirm for writes.'}
if($RuntimeStartUser -and $Mode -notin 'Deploy','Generate'){throw 'Set RuntimeStartUser on Generate or Deploy. Review the saved access manifest for later operations.'}
$Code=$Code.ToUpperInvariant()
if(($FirstReviewer -or $FinalReviewer) -and !$ReviewCycle){throw 'Reviewer options require -ReviewCycle.'}
if(($ReviewCycle -or $WithoutSchedule -or $CoordinatorUser) -and $Mode -notin 'Generate','Deploy'){throw 'Set generation options on Generate or Deploy.'}
if($CoordinatorUser -and $CoordinatorUser -notmatch '^[^:\s]+:[^:]+$'){throw 'Use a qualified coordinator identity.'}
foreach($reviewer in $FirstReviewer,$FinalReviewer){
    if($reviewer -like '$role:*' -and ($reviewer -cne ('$role:'+$Code+'.Case Coordinators') -or !$CoordinatorUser)){
        throw 'Use the exact project coordinator role and specify -CoordinatorUser.'
    }
}
$homeDir=$ExecutionContext.SessionState.Path.GetUnresolvedProviderPathFromPSPath($Directory)
$root=Split-Path (Split-Path $PSScriptRoot)
$envTool="$PSScriptRoot/k2env.ps1"
$profileData=& $envTool show --name $EnvironmentName --summary --output json|ConvertFrom-Json
if(!$profileData.lastValidatedUtc){throw 'Validate the K2 environment first.'}
$k=$profileData.k2
if(!$Importer -and $profileData.capabilities.workflowImporterSmartObjectId){$Importer=$profileData.capabilities.workflowImporterSmartObjectId}
if(!$Importer -or $Importer -eq [guid]::Empty){throw 'Specify -Importer with the dedicated Workflow Importer SmartObject GUID.'}
$base=$profileData.urls.Base.TrimEnd('/')
if($base -notmatch '^https://'){throw 'Use an HTTPS K2 profile.'}
$actor=if($k.IntegratedAuthentication){[Security.Principal.WindowsIdentity]::GetCurrent().Name}
       elseif($k.domain){"$($k.domain)\$($k.UserName)"}else{$k.UserName}
$user=$k.SecurityLabel+':'+$actor
$tag=$Code.ToLowerInvariant()+'-case-gantt'
$solution="$Code.ServiceCases"
$controls='k2-smartforms-web-components/scripts/k2controls.ps1'
$ctlArgs=@('--host',$k.host,'--port',[string]$k.ManagementPort,'--security-label',$k.SecurityLabel)
if($k.IntegratedAuthentication){$ctlArgs+='--integrated'}else{
    $ctlArgs+=@('--user',$k.UserName,'--password-env','K2_DEPLOYMENT_PASSWORD')
    if($k.domain){$ctlArgs+=@('--domain',$k.domain)}
}
function Invoke-ProfileTool([string]$Tool,[string[]]$Tokens){
    & $envTool invoke --name $EnvironmentName --command "$root/$Tool" @Tokens | ForEach-Object {
        if([string]$_ -match '^(K2 service instance:|SmartObject:|K2 Style Profile verification:|Registered modern|Verified modern|View verification:|Form verification:|Runtime route:|JSON process ID:|Published |Verified JSON workflow:|Verified role |Verified Start |PASS case |Started [0-9])'){
            Add-Content -LiteralPath $evidence -Value ([string]$_) -Encoding utf8
        }
        $_
    }
    if($LASTEXITCODE){throw "$Tool failed ($LASTEXITCODE)"}
}
function Expand-CaseFile($file){
    [IO.File]::ReadAllText($file).Replace('CSD',$Code).Replace('service-case-gantt',$tag).Replace('Service Case Gantt',"$Code Case Gantt")
}
function Write-CaseJson($name,$value){
    $value|ConvertTo-Json -Depth 80|Set-Content -LiteralPath "$homeDir/$name" -Encoding utf8
}
if($Mode -in 'Generate','Deploy'){
    if(Test-Path -LiteralPath $homeDir){throw 'Choose a fresh directory. Resume reuses generated manifests.'}
    [void](New-Item $homeDir -ItemType Directory)
    $template="$root/k2-builder/assets/service-case"
    Expand-CaseFile "$template/schema.sql"|Set-Content -LiteralPath "$homeDir/schema.sql"
    Expand-CaseFile "$template/test-schema.sql"|Set-Content -LiteralPath "$homeDir/test-schema.sql"
    if($ReviewCycle){
        $schema=Get-Content "$homeDir/schema.sql" -Raw
        $schema=$schema.Replace("('Review','In review',0),","('Review','In review',0),('Correction','Changes requested',0),('Final','Final approval',0),")
        $schema=$schema.Replace("(d.StageCode='Review' AND i.StageCode IN ('Resolved','Closed'))",
            "((d.StageCode='Review' AND i.StageCode IN ('Correction','Final')) OR (d.StageCode='Correction' AND i.StageCode IN ('Review','Closed')) OR (d.StageCode='Final' AND i.StageCode IN ('Resolved','Closed')))")
        if(!$schema.Contains("('Final','Final approval',0)") -or !$schema.Contains("d.StageCode='Correction'")){
            throw 'Review SQL template mismatch.'
        }
        $schema|Set-Content "$homeDir/schema.sql"
    }
    foreach($f in Get-ChildItem $template -Filter '*.json'){
        $m=Expand-CaseFile $f.FullName|ConvertFrom-Json
        $m.k2.host=$k.Host; $m.k2.port=$k.ManagementPort; $m.k2.integrated=$k.IntegratedAuthentication
        $m.k2.userName=$k.UserName; $m.k2.securityLabel=$k.SecurityLabel
        if($k.Domain){$m.k2|Add-Member domain $k.Domain}
        switch($f.Name){
            'case-sql.json' {$m.database.server=$SqlServer}
            'case-forms.json' {
                if($WithoutSchedule){
                    $a=$m.application
                    $a.views=@($a.views|Where-Object name -ne "$Code.Activity Schedule")
                    $mine=$a.forms|Where-Object name -eq "$Code.My Cases"
                    $mine.views=@($mine.views|Where-Object {$_ -ne "$Code.Activity Schedule"})
                    $mine.tabs=@($mine.tabs|Where-Object name -ne 'Schedule')
                    $mine.viewTitles.PSObject.Properties.Remove("$Code.Activity Schedule")
                }
                if($NativeLayoutOnly){
                    $m.application.PSObject.Properties.Remove('styleProfile')
                    foreach($form in $m.application.forms){$form.useStyleProfile=$false}
                }
                $m.verification.runtimeBaseUrl=$profileData.urls.Runtime
                if($profileData.commonHeaderSelection -eq 'selected'){
                    $m.application|Add-Member commonHeader ([pscustomobject]@{enabled=$true;environment=$EnvironmentName})
                }
                $m=& "$root/k2-smartforms/scripts/Add-K2FormDefaults.ps1" -Manifest $m -Code $Code -Title 'Service cases'
            }
            'case-workflow.json' {
                $m.k2.workflowPort=$k.WorkflowPort; $m.k2.designerHost=$k.DesignerHost
                if($ReviewCycle){
                    $w=$m.workflow
                    $w.userTask.instructions='Advance the case or send it back for changes.'
                    $w.userTask.actions=@('Advance','Return')
                    if($FirstReviewer){$w.userTask.assignees=@($FirstReviewer)}
                    if(!$FinalReviewer){$FinalReviewer='$originator'}
                    $w|Add-Member reviewCycle @{
                        correctionState="$Code.Correct";finalState="$Code.Final"
                        correctionStatus='Correction';finalStatus='Final'
                        correction=@{name='Correct case';assignees=@('$originator');actions=@('Resubmit','Withdraw')
                            instructions='Save changes in Case Desk before resubmitting here, or withdraw the case.'}
                        finalReview=@{name='Final approval';assignees=@($FinalReviewer);actions=@('Approve','Reject')
                            instructions='Approve or reject this case.'}
                    }
                }
                Write-CaseJson 'access.json' @{
                    k2=$m.k2;process="$solution WFs\$Code.Case Review";startUser=$user;runtimeStartUser=$RuntimeStartUser
                    role=@{name="$Code.Case Coordinators";description='Case coordination';Users=@(if($CoordinatorUser){$CoordinatorUser}else{$user})}
                }
            }
            'style-profile-manifest.json' {
                $m.hosting.siteName=$IisSite; $m.hosting.applicationPath="$IisSite/"
                $m.hosting.baseUrl=$base+$m.hosting.virtualPath
            }
        }
        Write-CaseJson $f.Name $m
    }
    foreach($file in 'style-profile.js','style-profile.css'){
        Copy-Item -LiteralPath "$root/k2-style-profiles/assets/template/$file" -Destination $homeDir
        $ext=[IO.Path]::GetExtension($file)
        Get-Content -LiteralPath "$root/k2-style-profiles/assets/template/project-header$ext" -Raw |
            Add-Content -LiteralPath "$homeDir/$file"
        Get-Content -LiteralPath "$root/k2-style-profiles/assets/template/case-accessibility$ext" -Raw |
            Add-Content -LiteralPath "$homeDir/$file"
    }
    Get-Content -LiteralPath "$root/k2-style-profiles/assets/template/case-validation.js" -Raw |
        Add-Content -LiteralPath "$homeDir/style-profile.js"
    Get-Content -LiteralPath "$root/k2-style-profiles/assets/template/case-edit-guard.js" -Raw |
        Add-Content -LiteralPath "$homeDir/style-profile.js"
    & "$root/k2-style-profiles/scripts/new-k2-color-scheme.ps1" -Output "$homeDir/k2-color-scheme.min.css" -Accent '#05766f' -AccentStrong '#094744' -AccentSoft '#caede7' -AccentSubtle '#effbf7' -Text '#15314c' -Page '#f3f7fa'
    # A new project must not reuse cached CSS or JS from an older deployment.
    $profileManifest=Get-Content -LiteralPath "$homeDir/style-profile-manifest.json" -Raw|ConvertFrom-Json
    foreach($asset in $profileManifest.styleProfile.files){
        $hash=(Get-FileHash -LiteralPath "$homeDir/$($asset.source)" -Algorithm SHA256).Hash.Substring(0,16).ToLowerInvariant()
        $asset.target=[IO.Path]::GetFileNameWithoutExtension($asset.source)+'.'+$hash+[IO.Path]::GetExtension($asset.source)
    }
    Write-CaseJson 'style-profile-manifest.json' $profileManifest
    if(!$WithoutSchedule){
    [void](New-Item "$homeDir/gantt" -ItemType Directory)
    foreach($file in Get-ChildItem "$root/k2-smartforms-web-components/assets/case-gantt" -File){
        $resourceName=$file.Name.Replace('service-case-gantt',$tag)
        Expand-CaseFile $file.FullName|Set-Content -LiteralPath "$homeDir/gantt/$resourceName"
    }
    & "$root/k2-smartforms-web-components/scripts/package-control.ps1" -Source "$homeDir/gantt" -Output "$homeDir/$tag.zip"
    }
    Write-CaseJson 'intake-validation.json' @{
        form="$Code.Report a Case"
        trigger='.runtime-form [name="Create Button"]'
        invalid='.runtime-form input.invalid,.runtime-form .invalid textarea,.runtime-form textarea.invalid,.runtime-form .invalid input:not([type=hidden])'
        liveRegion='.k2-case-error-count'
        corrections=@(
            @{field='[name="Subject Text Box"]';example='Synthetic keyboard example'}
            @{field='[name="Details Text Area"]';example='Synthetic details to check validation and focus.'}
        )
    }
    Write-CaseJson build.json @{withoutSchedule=[bool]$WithoutSchedule;reviewCycle=[bool]$ReviewCycle;name=$solution;environment=$EnvironmentName;host=$k.host;actor=$user;url=$base;importer=$Importer}
    if($Mode -eq 'Generate'){Write-Output "Generated $homeDir";return}
}
Push-Location -LiteralPath $homeDir
try {
    $evidence=Join-Path $homeDir ("evidence-{0}-{1}.txt" -f $Mode,[datetime]::UtcNow.ToString('yyyyMMddTHHmmssfffZ'))
    $build=Get-Content build.json -Raw|ConvertFrom-Json
    if($build.name -ne $solution -or $build.environment -ne $EnvironmentName -or $build.host -ne $k.Host -or
       $build.actor -ne $user -or $build.url -ne $base -or $build.importer -ne $Importer){throw 'Wrong directory or changed profile.'}
    if(!$build.withoutSchedule -and $Mode -in 'Deploy','Apply','Resume' -and !(Test-Path '.control.ok')){
        # Check the supplied control before reserving a code or writing SQL/K2 artifacts.
        $controlScripts="$root/k2-smartforms-web-components/scripts"
        & "$controlScripts/validate-control.ps1" -Package "$homeDir/$tag.zip" -Tag $tag -MatchSource "$homeDir/gantt" -Placement "$homeDir/case-forms.json"
        & "$controlScripts/Test-ControlBrowser.ps1" -Source "$homeDir/gantt"
    }
    $wf='k2-workflows/scripts/k2wf.ps1'
    $wfArgs=@("$homeDir/case-workflow.json",'--importer',"$Importer")
    $contract=(Get-Content case-workflow.json -Raw|ConvertFrom-Json).workflow
    if([bool]$build.reviewCycle -ne [bool]$contract.reviewCycle){throw 'Build and workflow review settings differ.'}
    if($contract.reviewCycle){
        $access=Get-Content access.json -Raw|ConvertFrom-Json
        foreach($task in $contract.userTask,$contract.reviewCycle.finalReview,$contract.reviewCycle.correction){
            foreach($recipient in $task.assignees){
                if($recipient -like '$role:*' -and $recipient -cne ('$role:'+$access.role.name)){throw 'Unexpected coordinator role.'}
                if($Mode -eq 'Exercise' -and $recipient -cne '$originator'){throw 'Use the two-account review journey for named or role recipients.'}
            }
        }
    }
    if($Mode -eq 'Exercise'){
        if(!(Test-Path .workflow.ok)){throw 'Exercise requires a deployed workflow.'}
        Invoke-ProfileTool $wf (@('verify')+$wfArgs)
        Invoke-ProfileTool 'k2-builder/scripts/k2access.ps1' @('verify',"$homeDir/access.json")
        $db=Get-Content case-sql.json -Raw|ConvertFrom-Json
        if($db.database.name -ne $solution){throw 'Expected the dedicated development database.'}
        if(Get-Command sqlcmd -ErrorAction SilentlyContinue){
            & sqlcmd -S $db.database.server -E -d $solution -b -i "$homeDir/test-schema.sql"
            if($LASTEXITCODE){throw 'SQL invariant tests failed'}
        }else{Write-Warning 'sqlcmd unavailable. SQL rollback tests skipped.'}
        Invoke-ProfileTool 'k2-builder/scripts/test-service-case.ps1'  @("$homeDir/access.json",'confirm')
        return
    }
    Invoke-ProfileTool $wf (@('doctor')+$wfArgs)
    if($Mode -in 'Deploy','Apply'){
        $db=Get-Content case-sql.json -Raw|ConvertFrom-Json
        $cs=[Data.SqlClient.SqlConnectionStringBuilder]::new()
        $cs['Integrated Security']=$true; $cs['Data Source']=$db.database.server; $cs['Initial Catalog']='master'
        $conn=[Data.SqlClient.SqlConnection]::new($cs.ConnectionString)
        try{
            $conn.Open();$query=$conn.CreateCommand()
            $query.CommandText="SELECT COUNT(*) FROM sys.databases WHERE name=N'$solution'"
            if($db.database.name -ne $solution -or $query.ExecuteScalar()){throw 'Wrong database name or database already exists.'}
        }finally{$conn.Dispose()}
        if(!$build.withoutSchedule -and (Invoke-ProfileTool $controls (@('list')+$ctlArgs)) -match "^$tag\s"){throw 'Control tag already registered.'}
        & $envTool reserve-short-code --name $EnvironmentName --code $Code --solution $solution --live
        if($LASTEXITCODE){throw 'Reservation failed'}
        New-Item -ItemType File -Path .reserved|Out-Null
    }
    if(!(Test-Path .reserved)){throw 'Deploy a fresh directory before resuming.'}
    function Invoke-Checkpoint($name,$tool,$tokens,$extra=@()){
        $receipt=".$name.ok"
        if($Mode -ne 'Verify' -and !(Test-Path $receipt)){
            Invoke-ProfileTool $tool (@('deploy')+$tokens+$extra+'--confirm')
            New-Item -ItemType File -Path $receipt|Out-Null
        }
        Invoke-ProfileTool $tool (@('verify')+$tokens)
    }
    Invoke-Checkpoint sql 'k2-sql-smartobjects/scripts/k2sql.ps1' @('--manifest',"$homeDir/case-sql.json")
    $design=Get-Content case-forms.json -Raw|ConvertFrom-Json
    if($design.application.styleProfile){Invoke-Checkpoint style 'k2-style-profiles/scripts/k2style.ps1' @('--manifest',"$homeDir/style-profile-manifest.json")}
    if(!$build.withoutSchedule){Invoke-Checkpoint control $controls ($ctlArgs+@('--tag',$tag,'--package',"$homeDir/$tag.zip"))}
    $formArgs=@('--manifest',"$homeDir/case-forms.json")
    $formTool='k2-smartforms/scripts/k2forms.ps1'
    Invoke-Checkpoint forms $formTool $formArgs @(if($Mode -eq 'Resume'){'--resume'})
    if(Get-Command python -ErrorAction SilentlyContinue){
        $scripts="$root/k2-workflows/scripts"
        Invoke-ProfileTool $wf (@('render')+$wfArgs+@('--output',"$homeDir/rendered.json"))
        & python "$scripts/validate-workflow-structure.py" --input rendered.json
        if($LASTEXITCODE){throw 'Workflow structure validation failed'}
        & python "$scripts/layout-native-workflow.py" --input rendered.json --validate-only
        if($LASTEXITCODE){throw 'Workflow layout validation failed'}
    }else{Write-Warning 'Python unavailable. Geometry audit skipped.'}
    if($build.reviewCycle -and $Mode -ne 'Verify'){
        Invoke-ProfileTool 'k2-builder/scripts/k2access.ps1' @('ensure-role',"$homeDir/access.json",'confirm')
    }
    Invoke-Checkpoint workflow $wf $wfArgs @('--activate')
    if(Get-Command python -ErrorAction SilentlyContinue){
        Invoke-ProfileTool $wf (@('export')+$wfArgs+@('--output',"$homeDir/saved.json"))
        & python "$scripts/validate-workflow-structure.py" --input saved.json
        if($LASTEXITCODE){throw 'Saved workflow structure failed'}
        & python "$scripts/layout-native-workflow.py" --input saved.json --validate-only
        if($LASTEXITCODE){throw 'Saved workflow layout failed'}
    }
    $operation=if($Mode -eq 'Verify'){'verify'}else{'deploy'}
    Invoke-ProfileTool 'k2-builder/scripts/k2access.ps1' @($operation,"$homeDir/access.json",'confirm')
    if($Mode -ne 'Verify'){Invoke-ProfileTool $formTool (@('verify')+$formArgs)}
    $forms=Get-Content case-forms.json -Raw|ConvertFrom-Json
    if(!((Get-Content access.json -Raw|ConvertFrom-Json).runtimeStartUser)){
        Write-Warning 'Start verified only for the deployment profile. Confirm the signed-in Runtime identity before submitting. A denied Start can leave a saved draft.'
    }
    $links=foreach($entry in $forms.application.forms){
        $forms.verification.runtimeBaseUrl.TrimEnd('/')+'/Form/'+[uri]::EscapeDataString($entry.name)+'/'
    }
    Add-Content -LiteralPath $evidence -Value $links
    $links
    Write-Output "Evidence file $evidence"
    Write-Output "Verified $solution. Use Exercise for self-assigned tasks. Test named reviewers in separate Runtime sessions."
}finally{Pop-Location}
