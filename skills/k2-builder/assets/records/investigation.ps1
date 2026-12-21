# Composed inside New-K2RecordForms. Stage definitions never edit an active cycle.
$planClear=@{dlbActiveChoice='#false';dlbPendingChoice='#false';dlbOptionalChoice='#false';dlbStageKey='#';dlbSelectedWork='#';txtStage='#';txtDays='#';txtPlanNote='#';lblPlanMessage='lblMessage'}
$planReads=[ordered]@{"$code.Route"='Parent=dlbRecordKey';"$code.Events"='Parent=dlbRecordKey';"$code.Inbox"=''}
Add-Panel "$code.Planning" 'Stage actions' @(
 Row-Of (Info lblPlanContext 'Case')
 Row-Of (Cell lblPlanMessage DataLabel 'Update' CanSchedule) (Btn RefreshPlan 'Refresh stages' CanSchedule quietaction)
 Row-Of (Cell lblPlanGuide Label 'Choose an active stage for task actions or a pending stage to change its order. Enter a name, duration and reason to insert a review.' CanSchedule)
 Row-Of (Input-Cell txtStage 'New review name' 70 'Unique in this round' CanInsert) (Input-Cell txtDays 'Business days (1 to 30)' 2 'Days' CanInsert)
 Row-Of (Input-Cell txtPlanNote 'Reason for change or transfer' 500 'Explain the change' CanSchedule)
 Row-Of (Btn Insert 'Insert optional review' CanInsert mainaction) (Btn AddWork 'Start independent work' CanInsert)
 Row-Of (Btn MoveUp 'Move earlier' PendingChoice) (Btn Skip 'Skip optional review' OptionalChoice destructiveaction)
 Row-Of (Btn Reminder 'Send reminder' ActiveChoice) (Btn Escalate 'Escalate overdue work' ActiveChoice)
 Row-Of (Cell lblTransfer Label 'Authorise the manager here, then use the matching K2 worklist action.' ActiveChoice)
 Row-Of (Btn GrantDelegate 'Allow delegation' ActiveChoice) (Btn GrantRedirect 'Allow redirection' ActiveChoice)
)
Add-Rule btnRefreshPlan Open @{KeyIn='dlbRecordKey'} $all $planClear
Add-Rule "$code.Route" -sets @{dlbActiveChoice='@ActiveSelection';dlbPendingChoice='@PendingSelection';dlbOptionalChoice='@OptionalSelection';dlbStageKey='@StageId';dlbSelectedWork='@WorkId'}
$newWork=@{TextIn='txtStage';ValueIn='txtDays';NoteIn='txtPlanNote'}
Add-Rule btnInsert Insert $newWork $planReads $planClear
Add-Rule btnAddWork AddWork $newWork $planReads $planClear -start
foreach($action in 'MoveUp','Skip','Reminder','Escalate'){
 Add-Rule "btn$action" $action @{ChildIn='dlbStageKey';NoteIn='txtPlanNote'} $planReads $planClear
}
foreach($op in 'GrantDelegate','GrantRedirect'){
 Add-Rule "btn$op" $op @{WorkIn='dlbSelectedWork';ChildIn='dlbStageKey';NoteIn='txtPlanNote'} $planReads $planClear
}
Add-Tab Progress @("$code.Route","$code.Planning")
Add-Panel "$code.Access" 'Share this case' @(
 Row-Of (Info lblPeopleContext 'Case')
 Row-Of (Cell lblAccessHint Label 'Select an eligible project user to invite as a participant. Select a participant to remove their case access.' CanInvite)
 Row-Of (Cell lblAccessMessage DataLabel 'Update' CanInvite)
 Row-Of (Cell txtParticipant DataLabel 'Selected user' CanInvite) (Cell lblParticipation Label 'Case role · Participant' CanInvite)
 Row-Of (Btn Invite 'Add participant' CanAddPerson mainaction) (Btn Revoke 'Remove participant' CanRemovePerson destructiveaction)
)
Add-Rule "$code.Directory" -sets @{txtParticipant='@Principal';dlbCanAddPerson='@InviteSelection';dlbCanRemovePerson='@RevokeSelection'}
foreach($op in 'Invite','Revoke'){
 Add-Rule "btn$op" $op @{TextIn='txtParticipant'} ([ordered]@{"$code.Directory"='Parent=dlbRecordKey';"$code.Events"='Parent=dlbRecordKey'}) @{dlbCanAddPerson='#false';dlbCanRemovePerson='#false';txtParticipant='#';lblAccessMessage='lblMessage'}
}
Add-Tab People @("$code.Access","$code.Directory")
