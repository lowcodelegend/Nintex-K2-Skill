#requires -Version 7.2
[CmdletBinding()]
param(
 [Parameter(Mandatory)][ValidatePattern('^[A-Z]{3,4}$')][string]$Code,
 [Parameter(Mandatory)][string]$Directory,
 [Parameter(Mandatory)][string]$EnvironmentName,
 [ValidateSet('Generate','Deploy','Verify')][string]$Mode='Generate',
 [switch]$ReviewTest,
 [string]$RoleAccessFile,
 [switch]$Adaptive,
 [switch]$DraftEditor,
 [string]$StyleProfile,
 [switch]$Confirm
)
$ErrorActionPreference='Stop'
if($Mode -eq 'Deploy' -and !$Confirm){throw 'Deploy creates two local development databases and one K2 SQL service. Supply -Confirm.'}
if($DraftEditor -and (!$Adaptive -or !$StyleProfile)){throw "Draft editor requires adaptive access and its managed profile."}
if($Adaptive -and !$RoleAccessFile){throw "Adaptive requires role access."}
if($RoleAccessFile -and ($ReviewTest -or $Mode -eq 'Verify')){throw 'Use role access at generation or deployment only. ReviewTest is a separate fixture.'}
$Code=$Code.ToUpperInvariant()
$dir=$ExecutionContext.SessionState.Path.GetUnresolvedProviderPathFromPSPath($Directory)
$envTool="$PSScriptRoot/k2env.ps1"
$tool=(Resolve-Path "$PSScriptRoot/../../k2-sql-smartobjects/scripts/k2sql.ps1").Path
$src="$PSScriptRoot/../assets/claims"
$p=& $envTool show --name $EnvironmentName --summary --output json|ConvertFrom-Json
if(!$p.lastValidatedUtc){throw 'Validate the local profile first.'}
$k=$p.k2
$store="$Code.ClaimStore"
$api="$Code.Claims"
$file="$dir/claim-sql.json"
if($Mode -ne 'Verify'){
    if(Test-Path -LiteralPath $dir){throw 'Use a new, private project folder.'}
    [void](New-Item -ItemType Directory -Path $dir)
    Copy-Item "$src/claims.sql" -Destination $dir
    [IO.File]::ReadAllText("$src/facade.sql").Replace('XCL',$Code)|Set-Content "$dir/facade.sql"
    $methods='SaveDraft','MyClaims','MyLines','ReviewQueue','Decision','MyFiles','Attach','RemoveFile','ReadFile'
    if($RoleAccessFile){$methods+=@('MyAccess','ManagerTotals','AccessCounts')}
    if($Adaptive){$methods+='Workspace'}
    if($DraftEditor){$methods=$methods -replace '^SaveDraft$','DraftEditor'}
    $cfg=@{
        name=$api;database=@{server='localhost';name=$api;integratedSecurity=$true;createIfMissing=$true;scripts=@('facade.sql')}
        application=@{rootCategoryPath="K2 Skills\$api"}
        k2=@{host=$k.host;port=$k.ManagementPort;securityLabel=$k.SecurityLabel;userName=$k.UserName
            domain=$k.Domain;integrated=$k.IntegratedAuthentication;passwordEnvironmentVariable='K2_DEPLOYMENT_PASSWORD'
            serviceInstance=@{systemName="$Code.ClaimSql";displayName="$Code Claim SQL";useNativeSqlExecution=$true;authenticationMode='service-account'}
            smartObjects=@{createNew=$true;updateExisting=$false;deleteRemoved=$false;systemValueMappings=@(
                foreach($method in $methods){@{smartObject=$Code+'_ClaimSql_'+$Code+'_'+$method;method='List';target='Caller';value='ConnectedUserFQN'}}
            )}}
        verification=@{minimumGeneratedSmartObjects=$methods.Count;smokeTestListMethods=$false;sqlObjects=@(
            foreach($method in $methods){@{schema=$Code;name=$method;type='procedure'}}
        )}
    }
    $cfg|ConvertTo-Json -Depth 15|Set-Content $file
    $prefix=$Code+'_ClaimSql_'+$Code+'_'
    $a=[pscustomobject]@{
        rootCategoryPath="K2 Skills\$api";theme='Lithium';checkIn=$true;replaceExisting=$false
        views=@(
         [pscustomobject]@{name="$Code.My claims";smartObject=$prefix+'MyClaims';type='list';properties=@('ClaimId','Stage','Amount','Revision');methods=@();options=@('toolbar');defaultListMethod='List'}
         [pscustomobject]@{name="$Code.Review queue";smartObject=$prefix+'ReviewQueue';type='list';properties=@('ClaimId','Route','Amount','Revision');methods=@();options=@('toolbar');defaultListMethod='List'}
         [pscustomobject]@{name="$Code.Application Header";type='capture';smartObject=$prefix+'MyClaims';properties=@('ClaimId');projectTitle='Expense claims';options=@();methods=@()}
        )
        forms=@(
          [pscustomobject]@{name="$Code.Claims desk";views=@("$Code.My claims","$Code.Review queue");options=@('no-tabs');useLegacyTheme=$false;useStyleProfile=$false;useCommonFooter=$false
           preFill=@{enabled=$false;disabledReason='Read-only personal work queues'}}
        )
    }
    $connection=$cfg.k2.Clone()
    $connection.Remove('serviceInstance');$connection.Remove('smartObjects')
    if($RoleAccessFile){
        & "$PSScriptRoot/New-K2ClaimPolicy.ps1" -Code $Code -Directory $dir -Connection $connection -Members $RoleAccessFile -Application $a -Adaptive:$Adaptive -DraftEditor:$DraftEditor
    }
    $form=[pscustomobject]@{name=$api;k2=$connection;application=$a;verification=@{smokeTestRuntime=$true;runtimeBaseUrl=$p.urls.Runtime}}
    $form=& "$PSScriptRoot/../../k2-smartforms/scripts/Add-K2FormDefaults.ps1" -Manifest $form -Code $Code -Title 'Expense claims'
    if($StyleProfile){
        $form.application|Add-Member styleProfile $StyleProfile -Force
        foreach($page in $form.application.forms){$page|Add-Member useStyleProfile $true -Force}
    }
    $form|ConvertTo-Json -Depth 25|Set-Content "$dir/claim-forms.json"
    if($ReviewTest){
        if(!$p.capabilities.workflowImporterSmartObjectId){throw 'The review fixture needs a validated Workflow Importer.'}
        $connection.workflowPort=$k.WorkflowPort
        $connection.designerHost=$k.DesignerHost
        $name="$Code.Claim assessment"
        $actor=if($k.IntegratedAuthentication){[Security.Principal.WindowsIdentity]::GetCurrent().Name}
            elseif($k.Domain){"$($k.Domain)\$($k.UserName)"}else{$k.UserName}
        @{k2=$connection;viewParticipate=$true;startUser=$k.SecurityLabel+':'+$actor;process="$api WFs\$name"}|ConvertTo-Json -Depth 15|Set-Content "$dir/access.json"
        @{schemaVersion=1;name=$name;k2=$connection
          application=@{rootCategoryPath=$a.rootCategoryPath;workflowCategoryName="$api WFs"}
          workflow=@{name=$name;kind='stage-task';publish=$true;replaceExisting=$false;comment='Synthetic review via SDK'
            stageTask=@{requestIdField='RequestId';outcomeField='StageOutcome'}
            userTask=@{name='Assess claim';assignees=@('$originator');instructions='Review synthetic claim in work queue.'
              actions=@('Approve','Reject');notification=@{enabled=$false}
              formUrl=$p.urls.Runtime.TrimEnd('/')+"/Form/$Code.Claims%20desk/"}}}|ConvertTo-Json -Depth 16|Set-Content "$dir/claim-wf.json"
    }
    if($Mode -eq 'Generate'){return}
    if($k.host -notin 'localhost',$env:COMPUTERNAME,'127.0.0.1'){throw 'Use only a local K2 and SQL development server.'}
    $db=[Data.SqlClient.SqlConnection]::new('Server=localhost;Database=master;Integrated Security=True;Pooling=False')
    try{
        $db.Open()
        $cmd=$db.CreateCommand()
        $cmd.CommandText="SELECT COUNT(*) FROM sys.databases WHERE name IN ('$api','$store')"
        if($cmd.ExecuteScalar()){throw 'Database collision.'}
        & $envTool reserve-short-code --name $EnvironmentName --code $Code --solution $api --live
        if($LASTEXITCODE){throw 'Reservation failed.'}
        $cmd.CommandText="CREATE DATABASE [$store]"
        [void]$cmd.ExecuteNonQuery()
        $db.ChangeDatabase($store)
        foreach($batch in ((Get-Content "$dir/claims.sql" -Raw) -split '(?im)^GO\s*$')){
            if($batch.Trim()){$cmd.CommandText=$batch;[void]$cmd.ExecuteNonQuery()}
        }
        $cmd.CommandText='SELECT CONVERT(varchar(36),service_broker_guid) FROM sys.databases WHERE name=DB_NAME()'
        $cmd.ExecuteScalar()|Set-Content "$dir/store-id.txt"
    }finally{$db.Dispose()}
    & $envTool invoke --name $EnvironmentName --command $tool deploy --manifest $file --confirm
    if($LASTEXITCODE){throw 'Check both databases and K2 registration before retrying.'}
}
$m=Get-Content -LiteralPath $file -Raw|ConvertFrom-Json
if($m.name -ne $api -or $m.k2.host -ne $k.host -or $m.database.name -ne $api){throw 'Wrong build.'}
& $envTool invoke --name $EnvironmentName --command $tool verify --manifest $file
if($LASTEXITCODE){throw 'Claims verification failed.'}
$forms=(Resolve-Path "$PSScriptRoot/../../k2-smartforms/scripts/k2forms.ps1").Path
if($Mode -eq 'Deploy'){
    & $envTool invoke --name $EnvironmentName --command $forms deploy --manifest "$dir/claim-forms.json" --confirm
    if($LASTEXITCODE){throw 'Queue deployment failed.'}
}
& $envTool invoke --name $EnvironmentName --command $forms verify --manifest "$dir/claim-forms.json"
if($LASTEXITCODE){throw 'Queue verification failed.'}
if(Test-Path -LiteralPath "$dir/policy.json"){
    $policy=Get-Content "$dir/policy.json" -Raw|ConvertFrom-Json
    if($policy.code -cne $Code -or $policy.k2.host -ne $k.host -or $policy.k2.port -ne $k.ManagementPort){throw 'Policy environment mismatch.'}
    if($Mode -eq 'Deploy'){
        foreach($role in 'Requester','Reviewer','Manager','Administrator'){
            & $envTool invoke --name $EnvironmentName --command "$PSScriptRoot/k2access.ps1" ensure-role "$dir/$Code.$role.json" confirm
            if($LASTEXITCODE){throw 'Project role failed.'}
        }
        foreach($step in 'Plan','Apply'){
            & $envTool invoke --name $EnvironmentName --command "$PSScriptRoot/Set-K2RolePolicy.ps1" $step "$dir/policy.json" confirm
            if($LASTEXITCODE){throw 'Policy application failed. Keep the store inactive.'}
        }
    }
    & $envTool invoke --name $EnvironmentName --command "$PSScriptRoot/Set-K2RolePolicy.ps1" Verify "$dir/policy.json"
    if($LASTEXITCODE){throw 'Policy verification failed.'}
    & "$PSScriptRoot/Test-K2ClaimEntitlements.ps1" -Directory $dir -Initialize:($Mode -eq 'Deploy')
}elseif($m.k2.smartObjects.systemValueMappings.smartObject -contains ($Code+'_ClaimSql_'+$Code+'_MyAccess')){
    throw 'Missing role policy.'
}
if(Test-Path -LiteralPath "$dir/claim-wf.json"){
    $wf=(Resolve-Path "$PSScriptRoot/../../k2-workflows/scripts/k2wf.ps1").Path
    $importer=$p.capabilities.workflowImporterSmartObjectId
    if($Mode -eq 'Deploy'){
        & $envTool invoke --name $EnvironmentName --command $wf deploy "$dir/claim-wf.json" --importer $importer --confirm --activate
        if($LASTEXITCODE){throw 'Claim stage deployment failed.'}
        & $envTool invoke --name $EnvironmentName --command "$PSScriptRoot/k2access.ps1" deploy "$dir/access.json" confirm
        if($LASTEXITCODE){throw 'Claim stage rights failed.'}
    }
    & $envTool invoke --name $EnvironmentName --command $wf verify "$dir/claim-wf.json" --importer $importer
    if($LASTEXITCODE){throw 'Claim stage verification failed.'}
    & $envTool invoke --name $EnvironmentName --command "$PSScriptRoot/k2access.ps1" verify "$dir/access.json" confirm
    if($LASTEXITCODE){throw 'Claim stage access verification failed.'}
}
