# A separate page makes the active calendar and its visualization optional. Keep the list usable on its own.
$agenda=$stem+'Agenda'
$visual="$code.Schedule overview"
$fields=@('ActivityId','CaseId','TaskName','StartDate','EndDate','Progress','StageStatus','Subject','CalendarDate')
$views+=@([ordered]@{name=$visual;type='capture';smartObject=$agenda;properties=$fields;defaultListMethod='List'
 methods=@();options=@();responsive=$true;commandPanel=@{method='List';rows=@(
  Row-Of (Cell lblCalendarGuide Label 'Pending stages appear on Progress once the record is submitted.')
 )}})
$titles[$visual]='Delivery window'
Add-List 'Work calendar' 'Assigned stages' Agenda @('CaseId','Subject','TaskName','StartDate','EndDate','Progress')
$outputs=[ordered]@{SessionLabel='lblScheduleSession';CalendarDate='lblScheduleDay'}
Add-Panel "$code.Calendar actions" 'Stage deadlines' @(
 Row-Of (Info lblScheduleSession 'Signed in with project roles')
 Row-Of (Btn CalendarBack 'Back to Home' $null quietaction) (Info lblScheduleDay 'Business date')
 Row-Of (Cell lblWindow Label 'Compare up to 60 assigned stages you can see, with active work first. Each date range runs from assignment to deadline.')
 Row-Of (Cell lblDeadlineHelp Label 'Open a record on Home and choose Progress for its full plan. Use Tasks to act on your own assignments.')
)
Add-Rule Init New
Add-Rule btnCalendarBack -navigate $homeName
$calendarViews=@($header,"$code.Calendar actions",$visual,"$code.Work calendar")
$calendarTitles=@{}
foreach($name in $calendarViews){$calendarTitles[$name]=$titles[$name]}
$forms+=@([ordered]@{name="$code.Schedule";views=$calendarViews;options=@('no-tabs');behaviors=@();viewTitles=$calendarTitles
 preFill=@{enabled=$false;disabledReason='Read-only reporting page.'}
 commandFlow=(New-Flow "$code.Calendar actions" $false)})
