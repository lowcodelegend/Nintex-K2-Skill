# Use through k2env invoke. The local change file contains no credentials.
param([ValidateSet('Plan','Apply')][string]$Mode,[string]$Manifest,[string]$Change,[string]$Confirmation)
$ErrorActionPreference='Stop'
if($PSVersionTable.PSEdition -eq 'Core'){
    & powershell.exe -NonInteractive -NoProfile -File $PSCommandPath @PSBoundParameters
    if($LASTEXITCODE){throw 'Role transition failed. Inspect membership and worklist before resuming.'}
    return
}
if(!$Mode -or ($Mode -eq 'Apply' -and $Confirmation -cne 'confirm')){throw 'Require Plan or confirmed Apply.'}
. "$PSScriptRoot/case-connection.ps1"
$j=Get-Content -LiteralPath $Change -Raw -Encoding UTF8|ConvertFrom-Json
$from=$j.from;$to=$j.to
if($m.role.name -cnotmatch '^[A-Z]{3,4}\.[A-Za-z][A-Za-z0-9 -]+$' -or $j.name -cne $m.role.name -or
   $from -eq $to -or $j.hostName -ne $k.host -or $j.port -ne $k.port -or $m.role.Groups -or
   $m.role.Users.Count -ne 1 -or $m.role.Users[0] -notin $from,$to){throw 'Expected a matching single-user role.'}
foreach($u in $from,$to){
    if($u -notmatch '^[^\s:]+:[^\r\n:]+$' -or $u.Length -gt 200 -or $u.Trim() -cne $u){throw 'Use qualified users.'}
}
$receipt=[guid][IO.File]::ReadAllText($path+'.role-id')
if($receipt -ne [guid]$j.roleId){throw 'Role receipt changed.'}
$ns='SourceCode.Security.UserRoleManager.Management'
[void][Reflection.Assembly]::LoadFrom("$bin\$ns.dll")
$s=New-Object "$ns.UserRoleManager"
function Get-OwnedRole {
    $current=$s.GetRole($j.name)
    if($current.Guid -ne $receipt -or $current.Description -cne $m.role.description -or $current.RoleItems.Count -ne 1 -or
        $current.RoleItems[0].GetType().Name -ne 'UserItem' -or $current.RoleItems[0].Name -notin $from,$to){throw 'Unexpected live role or member drift.'}
    return $current
}
function Get-Review {
    $rows=@($manager.GetWorklistItems('',$m.process,'','','','','')|Where-Object {
        $_.ProcName -ceq $m.process -and $_.ProcessInstanceStatus -eq 'Active' -and $_.ActivityName -ceq 'Task'
    })
    if($rows.Count -ne 1 -or $rows[0].ProcInstID -ne $j.instance -or $rows[0].Status -ne 'Available' -or
       $rows[0].Destination -notin $from,$to){throw 'Require one exact unallocated first review. Inspect completed or claimed work.'}
    $row=$rows[0]
    if($row.Destination -eq $from -and ($row.ActInstDestID -ne $j.destination -or $row.ID -ne $j.item)){throw 'Stale task IDs.'}
    return $row
}
try{
    Open-K2Service $s
    $live=Get-OwnedRole
    if($m.process){
        $code=$j.name.Split('.')[0]
        if($j.name -cne "$code.Case Coordinators" -or $m.process -cne "$code.ServiceCases WFs\$code.Case Review" -or
           $j.process -cne $m.process -or $j.instance -le 0 -or $j.item -le 0 -or $j.destination -le 0){throw 'Require exact process and worklist identity.'}
        $w=(Get-Content (Join-Path (Split-Path $path) 'case-workflow.json') -Raw -Encoding UTF8|ConvertFrom-Json).workflow
        if(!$w.reviewCycle -or $w.userTask.assignees.Count -ne 1 -or $w.userTask.assignees[0] -cne ('$role:'+$j.name) -or
            $w.reviewCycle.finalReview.assignees -contains ('$role:'+$j.name)){throw 'Use a dedicated first-review role.'}
        [void][Reflection.Assembly]::LoadFrom("$bin/SourceCode.Workflow.Management.dll")
        $manager=New-Object SourceCode.Workflow.Management.WorkflowManagementServer
        Open-K2Service $manager
        $row=Get-Review
        if($Mode -eq 'Plan' -and $row.Destination -ne $from){throw 'Source no longer owns this review.'}
    }elseif($j.process){throw 'Unexpected task request.'}
    if($Mode -eq 'Plan'){
        if($live.RoleItems[0].Name -ne $from){throw 'Source membership changed.'}
        Write-Output 'Verified current member and handoff scope.'
        return
    }
    if($live.RoleItems[0].Name -eq $from){
        $live.RoleItems.Clear()
        [void]$live.RoleItems.Add((New-Object "$ns.UserItem" $to))
        $s.UpdateRole($live)
        if((Get-OwnedRole).RoleItems[0].Name -ne $to){throw 'Member update uncertain.'}
    }
    if($m.process){
        $row=Get-Review
        if($row.Destination -eq $from){
            if(!$manager.RedirectWorklistItem($from,$to,$row.ProcInstID,$row.ActInstDestID,$row.ID)){throw 'Redirect declined.'}
        }
        if((Get-Review).Destination -ne $to){throw 'Handoff uncertain. Inspect before continuing.'}
        Write-Output 'Verified one available task for successor.'
    }
    Write-Output 'Verified successor membership.'
}finally{
    if($manager -and $manager.Connection){$manager.Connection.Close()}
    if($s.Connection){$s.Connection.Close()}
}
