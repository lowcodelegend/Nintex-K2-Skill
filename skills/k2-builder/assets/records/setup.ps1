# A distinct Form provides a direct Execute boundary and independent loading.
$setupFields=@('DefinitionKey','RequestToken','CanManage','StepKey','CanRetire')
$outputs=[ordered]@{SessionLabel='lblSetupSession';DefinitionKey='dlbDefinitionKey';RequestToken='dlbRequestToken';CanManage='dlbCanManage'
 MessageText='lblPolicyMessage';CalendarDate='lblCurrentDay'}
Add-Rule Init New
Add-Rule btnBack -navigate $homeName
Add-Panel "$code.Template" 'Case settings' @(
 Row-Of (Info lblSetupSession 'Signed in with project roles')
 Row-Of (Btn Back 'Back to Home' $null quietaction) (Info lblCurrentDay 'Business date')
 Row-Of (Info lblPolicyMessage 'Update')
 Row-Of (Cell lblStageSettings Label 'Review stages')
 Row-Of (Cell lblStageScope Label 'Select a review above to edit it or start a new stage. The manager decision is fixed. Changes apply at the next submission. To adjust one running case, use Progress.')
 Row-Of (Input-Cell txtStepName 'Review name' 70 'Stage name' CanManage) (Input-Cell txtStepDays 'Business days (1 to 30)' 2 'Days' CanManage)
 Row-Of (Btn DefineRequired 'Save required stage' CanManage mainaction) (Btn DefineOptional 'Save optional stage' CanManage)
 Row-Of (Btn ClearStep 'New stage' CanManage quietaction) (Btn RetireStep 'Retire optional stage' CanRetire destructiveaction)
 Row-Of (Cell lblHolidays Label 'Holidays')
 Row-Of (Cell lblHolidayScope Label 'New deadlines skip weekends and holidays. Adding a holiday leaves existing deadlines unchanged.')
 Row-Of (Input-Cell txtHoliday 'Holiday (YYYY-MM-DD)' 10 'Date' CanManage) (Input-Cell txtHolidayName 'Holiday name' 80 'Reason for closure' CanManage)
 Row-Of (Btn Calendar 'Add holiday' CanManage)
 if($trial.synthetic){
  Row-Of (Cell lblClock Label 'Test date')
  Row-Of (Cell lblDemo Label 'Advance the date for reminder and escalation checks across this demo. This leaves assignment dates and history unchanged. Restore today after testing.' CanManage)
  Row-Of (Input-Cell txtShift 'Simulation days (1 to 30)' 2 'Test only' CanManage)
  Row-Of (Btn AdvanceDay 'Advance test calendar' CanManage) (Btn ResetDay 'Restore today' CanManage quietaction)
 }
) @(Debug-Fields $setupFields)
$confReset=@{dlbCanRetire='#false';dlbStepKey='#';txtStepName='#';txtStepDays='#';txtHoliday='#';txtHolidayName='#'}
if($trial.synthetic){$confReset.txtShift='#'}
$confReads=@{"$code.Definition"=''}
$confChange=@{RequestIn='dlbRequestToken';DefinitionIn='dlbDefinitionKey'}
$confResult=$confReset
Add-Rule "$code.Definition" -sets @{dlbCanRetire='@Retirable';dlbStepKey='@DefinitionId';txtStepName='@Caption';txtStepDays='@DurationDays'}
Add-Rule btnClearStep -sets $confReset
foreach($type in 'Required','Optional'){
 Add-Rule "btnDefine$type" Define ($confChange+@{ChildIn='dlbStepKey';TextIn='txtStepName';ValueIn='txtStepDays';TypeIn="#$type"}) $confReads $confResult
}
Add-Rule btnRetireStep RetireStep ($confChange+@{ChildIn='dlbStepKey'}) $confReads $confResult
Add-Rule btnCalendar Calendar ($confChange+@{DateIn='txtHoliday';TextIn='txtHolidayName'}) $confReads $confResult
if($trial.synthetic){
 Add-Rule btnAdvanceDay AdvanceDay ($confChange+@{ValueIn='txtShift'}) $confReads $confResult
 Add-Rule btnResetDay ResetDay $confChange $confReads $confResult
}
$adminViews=@($header,"$code.Definition","$code.Template")
$adminTitles=@{}
foreach($name in $adminViews){$adminTitles[$name]=$titles[$name]}
$forms+=@([ordered]@{name="$code.Setup";views=$adminViews;options=@('no-tabs');behaviors=@();viewTitles=$adminTitles
 preFill=@{enabled=$false;disabledReason='Manager configuration is loaded from current policy.'}
 commandFlow=(New-Flow "$code.Template" $false)})
