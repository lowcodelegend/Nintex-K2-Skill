# Exact-instance escalation on the local K2 host. Pass positional arguments via k2env invoke.
param([string]$Manifest,[int]$Instance,[int]$DestinationId,[int]$ItemId,
      [ValidateRange(1,525600)][int]$AfterMinutes,[ValidateSet('plan','confirm')][string]$Operation='plan')
$ErrorActionPreference='Stop'
if($Instance -le 0 -or $DestinationId -le 0 -or $ItemId -le 0 -or $AfterMinutes -lt 1){throw 'Require positive process, destination, item and SLA values.'}
if($PSVersionTable.PSEdition -eq 'Core'){
    & powershell.exe -NonInteractive -NoProfile -File $PSCommandPath @PSBoundParameters
    if($LASTEXITCODE){throw 'Escalation failed. Inspect the task before any further action.'}
    return
}
. "$PSScriptRoot/case-connection.ps1"
$from=$m.runtimeStartUser
$to=@($m.role.Users)
$code=$m.process.Split('.')[0]
if($code -cnotmatch '^[A-Z]{3,4}$' -or $m.process -ne "$code.ServiceCases WFs\$code.Case Review" -or
   $m.role.name -ne "$code.Case Coordinators" -or $to.Count -ne 1 -or !$from -or $from -eq $to[0] -or
   $from -notmatch '^[^:\s]+:[^:]+$' -or $to[0] -notmatch '^[^:\s]+:[^:]+$'){throw 'Require one distinct named coordinator and a Runtime submitter.'}
& "$PSScriptRoot/k2access.ps1" verify $Manifest
[void][Reflection.Assembly]::LoadFrom("$bin/SourceCode.Workflow.Management.dll")
$s=New-Object SourceCode.Workflow.Management.WorkflowManagementServer
function Get-FirstReview {
    $s.GetWorklistItems('',$m.process,'','','','','')|Where-Object {
        $_.ProcName -eq $m.process -and $_.ProcInstID -eq $Instance -and $_.ActivityName -ceq 'Task' -and
        $_.ProcessInstanceStatus -eq 'Active'
    }
}
try{
    Open-K2Service $s
    $items=@(Get-FirstReview)
    $w=$items[0]
    if($items.Count -ne 1 -or $w.ID -ne $ItemId -or $w.ActInstDestID -ne $DestinationId -or
       $w.Destination -ne $from -or $w.Status -ne 'Available'){throw 'Stale, ambiguous, allocated or reassigned task.'}
    $due=$w.StartDate.AddMinutes($AfterMinutes)
    if($w.StartDate.Year -lt 2000 -or $due -gt [datetime]::Now){throw 'Task is not overdue.'}
    if($Operation -eq 'plan'){Write-Output "Eligible first review $Instance/$DestinationId/$ItemId. No redirect issued.";return}
    if(!$s.RedirectWorklistItem($from,$to[0],$Instance,$DestinationId,$ItemId)){throw 'Redirect declined.'}
    $result=@(Get-FirstReview)
    if($result.Count -ne 1 -or $result[0].Destination -ne $to[0]){throw 'Redirect not reconciled. Inspect without replay.'}
    Write-Output "Verified coordinator redirect for $Instance."
}finally{if($s.Connection){$s.Connection.Close()}}
