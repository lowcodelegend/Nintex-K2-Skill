# Run through k2env invoke. Use positional parameters for cross-edition calls.
param([ValidateSet('verify','deploy','ensure-role','remove-role')][string]$Operation,
      [string]$Manifest,[string]$Confirmation)
$ErrorActionPreference='Stop'
if($PSVersionTable.PSEdition -eq 'Core'){
    & powershell.exe -NonInteractive -NoProfile -File $PSCommandPath @PSBoundParameters
    if($LASTEXITCODE){throw 'K2 access operation failed.'}
    return
}
if($Operation -ne 'verify' -and $Confirmation -cne 'confirm'){throw 'Mutation requires confirm'}
$known='k2','role','process','startUser','runtimeStartUser','viewParticipate','schemaVersion','$schema'
$read=Get-Content -LiteralPath $Manifest -Raw -Encoding UTF8|ConvertFrom-Json
foreach($key in $read.PSObject.Properties.Name){
    if($key -notin $known){throw "The access file has an unknown setting '$key'. Use $($known[0..5] -join ', ')."}
}
if($null -ne $read.viewParticipate -and $read.viewParticipate -isnot [bool]){throw 'viewParticipate must be true or false.'}
. "$PSScriptRoot/case-connection.ps1"
function Get-Membership($role){
    @($role.RoleItems | ForEach-Object { $_.GetType().Name+'='+$_.Name } | Sort-Object)
}
if($m.role){
    $ns='SourceCode.Security.UserRoleManager.Management'
    [void][Reflection.Assembly]::LoadFrom("$bin\$ns.dll")
    $s=New-Object "$ns.UserRoleManager"
    $name=$m.role.name
    if($name -notmatch '^[A-Z]{3,4}\.[A-Za-z][A-Za-z0-9 .-]+$'){throw "Use an application-qualified role name such as ABC.Managers, not '$name'."}
    $receipt=$path+'.role-id'
    try {
        Open-K2Service $s
        $desired=New-Object "$ns.Role" $name
        $desired.Description=$m.role.description
        foreach($type in 'User','Group'){
            foreach($member in $m.role.($type+'s')){
                if($member -notmatch '^[^:\s]+:[^:]+$'){throw "Expected a qualified $type"}
                [void]$desired.RoleItems.Add((New-Object "$ns.$($type)Item" $member))
            }
        }
        if(!$desired.RoleItems.Count){throw 'At least one role member is required.'}
        if($name -notin $s.GetRoleNameList()){
            if($Operation -notin 'deploy','ensure-role' -or (Test-Path -LiteralPath $receipt)){throw "Role missing or receipt stale: $name"}
            $s.CreateRole($desired)
            [IO.File]::WriteAllText($receipt,$s.GetRole($name).Guid.ToString())
        }
        $actual=$s.GetRole($name)
        if(!(Test-Path -LiteralPath $receipt) -or $actual.Guid -ne [guid][IO.File]::ReadAllText($receipt) -or
           $actual.Description -ne $desired.Description -or
           (Compare-Object @(Get-Membership $desired) @(Get-Membership $actual))){throw 'Role ownership or membership differs. Will not overwrite.'}
        if($Operation -eq 'remove-role'){
            $s.DeleteRole($actual.Guid,$name)
            if($name -in $s.GetRoleNameList()){throw 'Role still present'}
            Write-Output "Removed role $name"
        }else{Write-Output "Verified role $name [$($actual.Guid)]"}
    }finally{if($s.Connection){$s.Connection.Close()}}
}
if($Operation -in 'remove-role','ensure-role'){return}
$principals=@($m.startUser,$m.runtimeStartUser)|Where-Object {$_}|Sort-Object -Unique
foreach($user in $principals){
    if(!$m.process){throw 'A workflow name is required for Start rights.'}
    if($user -cne 'Everyone' -and $user -notmatch '^[^:\s]+:[^:]+$'){throw 'Start user must be a qualified user, or Everyone.'}
    [void][Reflection.Assembly]::LoadFrom("$bin\SourceCode.Workflow.Management.dll")
    $s=New-Object SourceCode.Workflow.Management.WorkflowManagementServer
    try{
        Open-K2Service $s
        $set=$s.GetProcSet([string]$m.process)
        if(!$set.ProcSetID -or $set.FullName -ne $m.process){throw 'Process name mismatch'}
        $id=$set.ProcSetID
        if($user -ceq 'Everyone'){
            # K2 stores this as an unlabelled group. The per-process group call adds a security label, which then matches nobody.
            if(@($s.GetProcessUserPermissions($id)|Where-Object UserName -eq 'Everyone').Count){throw 'Remove the user entry named Everyone first. It blocks the group.'}
            $open={@($s.GetProcessGroupPermissions($id)|Where-Object {$_.GroupName -ceq 'Everyone' -and $_.Start})}
            if(!(& $open).Count -and $Operation -eq 'deploy'){
                $rights=New-Object SourceCode.Workflow.Management.Permissions
                $row=New-Object SourceCode.Workflow.Management.ProcSetPermissions
                $row.ProcSetID=$id; $row.GroupName='Everyone'; $row.Start=$true
                if($m.viewParticipate -is [bool] -and $m.viewParticipate){$row.ViewPart=$true}
                $rights.Add($row)
                if(!$s.UpdateGroupPermissions('Everyone',$rights)){throw 'Start assignment failed'}
            }
            if((& $open).Count -ne 1){throw 'Missing Start right for Everyone'}
            Write-Output "Verified Start for Everyone on $($m.process)"
            continue
        }
        $rows=@($s.GetProcessUserPermissions($id)|Where-Object UserName -eq $user)
        $participate=($m.viewParticipate -is [bool] -and $m.viewParticipate -and $user -eq $m.startUser)
        if((!$rows.Start -or ($participate -and !$rows.ViewPart)) -and $Operation -eq 'deploy'){
            if($rows.Count -gt 1){throw 'Ambiguous process permission'}
            $rights=New-Object SourceCode.Workflow.Management.Permissions
            $row=if($rows.Count -eq 1){$rows[0]}else{New-Object SourceCode.Workflow.Management.ProcSetPermissions}
            $row.ProcSetID=$id; $row.UserName=$user; $row.Start=$true
            if($participate){$row.ViewPart=$true}
            $rights.Add($row)
            if(!$s.UpdateOrAddProcUserPermissions($id,$rights)){throw 'Start assignment failed'}
            $rows=@($s.GetProcessUserPermissions($id)|Where-Object UserName -eq $user)
        }
        if($rows.Count -ne 1 -or !$rows[0].Start){throw "Missing Start right for $user"}
        if($participate -and !$rows.ViewPart){throw "Missing View Participate right"}
        Write-Output "Verified Start for configured principal on $($m.process)"
    }finally{if($s.Connection){$s.Connection.Close()}}
}
