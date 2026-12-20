# Composed inside New-K2RecordForms. Stage definitions never edit an active cycle.
$planClear=@{txtStageId='#';txtWorkId='#';txtStage='#';txtDays='#';txtPlanNote='#';lblPlanMessage='lblMessage'}
$planReads=[ordered]@{"$code.Route"='Parent=dlbRecordKey';"$code.Events"='Parent=dlbRecordKey';"$code.Inbox"=''}
Add-Panel "$code.Planning" 'Manage the current cycle' @(
 Row-Of (Info lblPlanMessage 'Update') (Btn RefreshPlan 'Refresh stages' CanSchedule quietaction)
 Row-Of (Info txtStageId 'Selected stage') (Info txtWorkId 'Active work')
 Row-Of (Input-Cell txtStage 'New review name' 70 'Unique in this cycle' CanSchedule) (Input-Cell txtDays 'Business days (1 to 30)' 2 'Days' CanSchedule)
 Row-Of (Input-Cell txtPlanNote 'Reason for change or transfer' 500 'Explain the change' CanSchedule)
 Row-Of (Btn Insert 'Insert optional review' CanSchedule mainaction) (Btn AddWork 'Start independent work' CanSchedule)
 Row-Of (Btn MoveUp 'Move earlier' CanSchedule) (Btn Skip 'Skip optional review' CanSchedule destructiveaction)
 Row-Of (Btn Reminder 'Send reminder' CanSchedule) (Btn Escalate 'Escalate overdue work' CanSchedule)
 Row-Of (Cell lblTransfer Label 'Authorise the manager here, then use the matching K2 worklist action.' CanSchedule)
 Row-Of (Btn GrantDelegate 'Allow delegation' CanSchedule) (Btn GrantRedirect 'Allow redirection' CanSchedule)
)
Add-Rule btnRefreshPlan Open @{KeyIn='dlbRecordKey'} $all $planClear
Add-Rule "$code.Route" -sets @{txtStageId='@StageId';txtWorkId='@WorkId'}
$newWork=@{TextIn='txtStage';ValueIn='txtDays';NoteIn='txtPlanNote'}
Add-Rule btnInsert Insert $newWork $planReads $planClear
Add-Rule btnAddWork AddWork $newWork $planReads $planClear -start
foreach($action in 'MoveUp','Skip','Reminder','Escalate'){
 Add-Rule "btn$action" $action @{ChildIn='txtStageId';NoteIn='txtPlanNote'} $planReads $planClear
}
foreach($op in 'GrantDelegate','GrantRedirect'){
 Add-Rule "btn$op" $op @{WorkIn='txtWorkId';ChildIn='txtStageId';NoteIn='txtPlanNote'} $planReads $planClear
}
Add-Tab Progress @("$code.Route","$code.Planning")
Add-Panel "$code.Access" 'Share this case' @(
 Row-Of (Info lblAccessMessage 'Update')
 Row-Of (Input-Cell txtParticipant 'K2 user in a project role' 256 'Provider and user name' CanInvite)
 Row-Of (Btn Invite 'Add participant' CanInvite mainaction) (Btn Revoke 'Remove participant' CanInvite destructiveaction)
)
Add-Rule "$code.Members" -sets @{txtParticipant='@MemberFqn'}
foreach($op in 'Invite','Revoke'){
 Add-Rule "btn$op" $op @{TextIn='txtParticipant'} ([ordered]@{"$code.Members"='Parent=dlbRecordKey';"$code.Events"='Parent=dlbRecordKey'}) @{txtParticipant='#';lblAccessMessage='lblMessage'}
}
Add-Tab People @("$code.Members","$code.Access")
