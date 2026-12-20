#requires -Version 7.2
# One role, one direct member, one transition. Keep the journal private.
param([Parameter(Mandatory)][string]$Directory,[Parameter(Mandatory)][string]$EnvironmentName,
    [Parameter(Mandatory)][ValidateSet('Requester','Reviewer','Manager','Administrator','Case Coordinators')][string]$Role,
    [Parameter(Mandatory)][string]$From,[Parameter(Mandatory)][string]$To,
    [int]$Instance,[int]$Destination,[int]$Item,
    [ValidateSet('Plan','Apply','Resume')][string]$Mode='Plan',[switch]$Confirm,[switch]$PauseAfterRevoke)
$ErrorActionPreference='Stop'
$Directory=(Resolve-Path -LiteralPath $Directory).Path
$workflow=$Role -eq 'Case Coordinators'
if(!$workflow -and ($Instance -or $Destination -or $Item)){throw 'Task IDs require the Case Coordinators role.'}
if($From -eq $To){throw 'Require distinct source and successor.'}
if($Mode -ne 'Plan' -and !$Confirm){throw 'Changes require -Confirm.'}
if($PauseAfterRevoke -and ($workflow -or $Mode -ne 'Apply')){throw 'Pause only at the private store revocation step.'}
$envTool="$PSScriptRoot/k2env.ps1"
$profile=& $envTool show --name $EnvironmentName --summary --output json|ConvertFrom-Json
$main=if($workflow){"$Directory/access.json"}else{"$Directory/policy.json"}
$m=Get-Content -LiteralPath $main -Raw|ConvertFrom-Json
$code=if($workflow){$m.process.Split('.')[0]}else{$m.code}
if(!$profile.lastValidatedUtc -or $code -cnotmatch '^[A-Z]{3,4}$' -or $m.k2.host -ne $profile.k2.host -or $m.k2.port -ne $profile.k2.managementPort){throw 'Wrong profile.'}
$roleFile=if($workflow){$main}else{"$Directory/$code.$Role.json"}
$roleData=Get-Content -LiteralPath $roleFile -Raw|ConvertFrom-Json
if($roleData.k2.host -ne $m.k2.host -or $roleData.k2.port -ne $m.k2.port -or
    $roleData.role.name -cne "$code.$Role" -or $roleData.role.Users.Count -ne 1 -or
    ($Mode -ne 'Resume' -and $roleData.role.Users[0] -cne $From)){throw 'Unexpected role identity or current member.'}
$receipt="$main.acl.json"
$journal="$Directory/member-change.json"
$change=[ordered]@{name="$code.$Role";from=$From;to=$To;roleId=(Get-Content "$roleFile.role-id" -Raw).Trim()
    hostName=$m.k2.host;port=$m.k2.port;process=$m.process;instance=$Instance;destination=$Destination;item=$Item}
function Invoke-MemberTool($name,[string[]]$tokens){
    & $envTool invoke --name $EnvironmentName --command "$PSScriptRoot/$name.ps1" @tokens
    if($LASTEXITCODE){throw "Inspect $name before resuming."}
}
function Set-Document($file,$obj){
    $tmp=$file+'.'+[guid]::NewGuid().ToString('N')
    $obj|ConvertTo-Json -Depth 30|Set-Content -LiteralPath $tmp -Encoding utf8
    [IO.File]::Move($tmp,$file,$true)
}
function Set-StoreMember([bool]$activate){
    $db=[Data.SqlClient.SqlConnection]::new("Server=localhost;Database=$code.ClaimStore;Integrated Security=True;Pooling=False")
    try{
        $db.Open()
        $cmd=$db.CreateCommand()
        $cmd.CommandText="SELECT CONVERT(varchar(36),service_broker_guid) FROM sys.databases WHERE name=DB_NAME()"
        if($cmd.ExecuteScalar() -ne (Get-Content "$Directory/store-id.txt" -Raw).Trim()){throw 'Wrong private store.'}
        $cmd.CommandText="SET XACT_ABORT ON; BEGIN TRAN;
        IF EXISTS(SELECT 1 FROM claims.Entitlement WITH(UPDLOCK,HOLDLOCK) WHERE RoleName=@r AND Fqn NOT IN (@a,@b))
          THROW 51207,'Unexpected membership',1;
        DELETE claims.Entitlement WHERE RoleName=@r AND Fqn=@a;
        IF @r='Reviewer' DELETE claims.Reviewer WHERE Fqn=@a;
        IF @enable=1 AND NOT EXISTS(SELECT 1 FROM claims.Entitlement WHERE RoleName=@r AND Fqn=@b)
        BEGIN
          INSERT claims.Entitlement VALUES(@b,@r);
          IF @r='Reviewer' INSERT claims.Reviewer VALUES(@b,0);
        END;
        COMMIT;"
        [void]$cmd.Parameters.AddWithValue('@a',$From)
        [void]$cmd.Parameters.AddWithValue('@b',$To)
        [void]$cmd.Parameters.AddWithValue('@r',$Role)
        [void]$cmd.Parameters.AddWithValue('@enable',$activate)
        [void]$cmd.ExecuteNonQuery()
    }finally{$db.Dispose()}
}
$lock=[IO.File]::Open("$Directory/member.lock",'OpenOrCreate','ReadWrite','None')
try{
    if($Mode -eq 'Resume'){
        $prior=Get-Content -LiteralPath $journal -Raw|ConvertFrom-Json
        foreach($key in $change.Keys){if([string]$change[$key] -cne [string]$prior.$key){throw 'Journal scope mismatch.'}}
        if((Get-FileHash $main).Hash -notin $prior.original,$prior.next){throw 'Manifest drift. Reconcile manually.'}
    }else{
        if(Test-Path $journal){throw 'Unfinished change. Inspect and use Resume.'}
        if(!$workflow){
            Invoke-MemberTool Set-K2RolePolicy @('Verify',$main)
            & "$PSScriptRoot/Test-K2ClaimEntitlements.ps1" $Directory
        }
        $change.original=(Get-FileHash $main).Hash
        if($workflow){$m.role.Users=@($To)}else{
            $entry=$m.roles|Where-Object name -ceq $change.name
            if($entry.Users.Count -ne 1 -or $entry.Users[0] -cne $From){throw 'Role source mismatch.'}
            $entry.Users=@($To)
        }
        $draft="$Directory/member-next.json"
        Set-Document $draft $m
        $change.next=(Get-FileHash $draft).Hash
        $plan="$Directory/member-plan.json"
        Set-Document $plan $change
        Invoke-MemberTool Set-K2OwnedMember @('Plan',$roleFile,$plan)
        if($Mode -eq 'Plan'){Write-Output 'Plan complete. No server changes.';return}
        [IO.File]::Move($plan,$journal)
        $prior=$change
    }
    if((Get-FileHash "$Directory/member-next.json").Hash -ne $prior.next){throw 'Staged manifest changed.'}
    if(!$workflow){
        $proof=Get-Content $receipt -Raw|ConvertFrom-Json
        if($proof.hash -notin $prior.original,$prior.next){throw 'ACL receipt drift.'}
        Set-StoreMember $false
        if($PauseAfterRevoke){Write-Output 'Revoked SQL access. Resume this exact change to finish.';return}
    }
    Invoke-MemberTool Set-K2OwnedMember @('Apply',$roleFile,$journal,'confirm')
    if(!$workflow){
        $roleData.role.Users=@($To)
        Set-Document $roleFile $roleData
    }
    if((Get-FileHash $main).Hash -ne $prior.next){
        $tmp=$main+'.'+[guid]::NewGuid().ToString('N')
        [IO.File]::Copy("$Directory/member-next.json",$tmp)
        [IO.File]::Move($tmp,$main,$true)
    }
    if(!$workflow){
        $proof.hash=$prior.next
        Set-Document $receipt $proof
        Invoke-MemberTool Set-K2RolePolicy @('Verify',$main)
        Set-StoreMember $true
        & "$PSScriptRoot/Test-K2ClaimEntitlements.ps1" $Directory
    }else{Invoke-MemberTool k2access @('verify',$main)}
    [IO.File]::Move($journal,"$Directory/member-completed-$([guid]::NewGuid()).json")
    Write-Output "Verified $code.$Role transition."
}finally{$lock.Dispose()}
