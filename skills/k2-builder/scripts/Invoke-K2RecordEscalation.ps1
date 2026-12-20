# Explicit, operator-attended handoff from an overdue-case decision to native K2 work.
param([string]$Manifest,[int]$WorkId,[ValidateSet('plan','confirm','verify')][string]$Operation='plan')
$ErrorActionPreference='Stop'
if($PSVersionTable.PSEdition -eq 'Core'){
 & powershell.exe -NonInteractive -NoProfile -File $PSCommandPath @PSBoundParameters
 if($LASTEXITCODE){throw 'Check the exact K2 assignment and the recorded transfer. Never replay an uncertain redirect.'}
 return
}
. "$PSScriptRoot/case-connection.ps1"
. "$PSScriptRoot/record-database.ps1"
function Current-Item {
 $items=@($wm.GetWorklistItems('',$trial.process,'','','','','')|Where-Object {
  $_.ProcName -ceq $trial.process -and $_.ProcInstID -eq $ticket.InstanceNo -and $_.ActivityName -ceq 'Task 5' -and $_.ProcessInstanceStatus -eq 'Active'
 })
 if($items.Count -ne 1 -or $items[0].ID -le 0 -or $items[0].ActInstDestID -le 0){throw 'No single live assignment.'}
 $items[0]
}
try{
 if($trial.kind -cne 'investigation' -or $WorkId -lt 1 -or $m.name -cne $data.name){throw 'Name the exact investigation work item.'}
 foreach($role in 'Managers','Reviewers'){& "$PSScriptRoot/k2access.ps1" verify "$trialRoot/role-$role.json"}
 $reviewers=(Read-TrialFile role-Reviewers).role.Users
 $managers=(Read-TrialFile role-Managers).role.Users
 [void][Reflection.Assembly]::LoadFrom("$bin/SourceCode.Workflow.Management.dll")
 $wm=New-Object SourceCode.Workflow.Management.WorkflowManagementServer
 Open-K2Service $wm
 $query=@'
SELECT w.WorkId,w.Assignee,w.Alternate,d.InstanceNo
FROM __APP__.Work w
JOIN __APP__.Stage s ON w.StageId=s.StageId
JOIN __APP__.Record r ON r.RecordId=s.RecordId AND r.Cycle=s.Cycle
JOIN __APP__.DispatchRun d ON w.LaunchRef=d.LaunchRef AND d.RecordId=r.RecordId AND d.Cycle=r.Cycle
CROSS JOIN __APP__.Policy p
WHERE w.WorkId=@id AND w.TransferMode='Escalate' AND w.Decision IS NULL AND w.ClosedAt IS NULL
 AND w.Alternate IS NOT NULL AND w.Assignee<>w.Alternate AND d.State='Running'
 AND r.Status='In progress' AND s.Status='Active' AND s.Escalated=1 AND s.Routing='Review'
 AND s.DueDate<CONVERT(date,DATEADD(day,p.DayShift,SYSUTCDATETIME()))
 AND EXISTS(SELECT 1 FROM __APP__.Notice n WHERE n.RecordId=r.RecordId AND n.Recipient=w.Alternate AND n.DistinctKey=CONCAT('Escalate/',w.WorkId))
'@
 function Current-Transfer {
  $rows=Read-TrialTable $query @{id=$WorkId}
  if($rows.Rows.Count -ne 1 -or $rows.Rows[0].Assignee -notin $reviewers -or $rows.Rows[0].Alternate -notin $managers){throw 'No eligible approved escalation.'}
  $rows.Rows[0]
 }
 $ticket=Current-Transfer
 $item=Current-Item
 if($item.Destination -eq $ticket.Alternate){"Verified existing escalation for work $WorkId.";return}
 if($Operation -eq 'verify' -or $item.Destination -ne $ticket.Assignee -or $item.Status -ne 'Available'){throw 'Reconcile allocation or transfer first.'}
 if($Operation -eq 'plan'){"Eligible escalation for work $WorkId, process $($ticket.InstanceNo).";return}
 $now=Current-Transfer
 if($now.Alternate -ne $ticket.Alternate -or $now.Assignee -ne $ticket.Assignee -or $now.InstanceNo -ne $ticket.InstanceNo){throw 'Transfer changed.'}
 if(!$wm.RedirectWorklistItem($ticket.Assignee,$ticket.Alternate,[int]$ticket.InstanceNo,$item.ActInstDestID,$item.ID)){throw 'K2 did not confirm the transfer.'}
 $after=Current-Item
 if($after.Destination -ne $ticket.Alternate){throw 'Inspect current destination before doing anything else.'}
 "Verified manager escalation for work $WorkId."
}finally{if($wm -and $wm.Connection){$wm.Connection.Close()};$db.Dispose()}
