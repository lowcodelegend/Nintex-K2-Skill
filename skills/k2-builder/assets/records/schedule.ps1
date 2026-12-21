# A separate page makes the active calendar and its visualization optional. Keep the list usable on its own.
$agenda=$stem+'Agenda'
$visual="$code.Schedule overview"
$fields=@('ActivityId','CaseId','TaskName','StartDate','EndDate','Progress','StageStatus','Subject','CalendarDate')
$views+=@([ordered]@{name=$visual;type='capture';smartObject=$agenda;properties=$fields;defaultListMethod='List'
 methods=@();options=@();responsive=$true;commandPanel=@{method='List';rows=@(
  Row-Of (Cell lblCalendarGuide Label 'Pending work stays on the Progress tab until assigned.')
 )}})
$titles[$visual]='Delivery window'
Add-List 'Work calendar' 'Assigned stages' Agenda @('CaseId','Subject','TaskName','StartDate','EndDate','Progress')
$outputs=[ordered]@{SessionLabel='lblScheduleSession';CalendarDate='lblScheduleDay'}
Add-Panel "$code.Calendar actions" 'Work schedule' @(
 Row-Of (Info lblScheduleSession 'Signed in with project roles')
 Row-Of (Btn CalendarBack "Return to $($nav.ToLowerInvariant())" $null quietaction) (Info lblScheduleDay 'Business date')
 Row-Of (Cell lblWindow Label 'The latest 60 assignments appear with active work first. Dates run from assignment to deadline.')
)
Add-Rule Init New
Add-Rule btnCalendarBack -navigate $homeName
$calendarViews=@($header,"$code.Calendar actions",$visual,"$code.Work calendar")
$calendarTitles=@{}
foreach($name in $calendarViews){$calendarTitles[$name]=$titles[$name]}
$forms+=@([ordered]@{name="$code.Schedule";views=$calendarViews;options=@('no-tabs');behaviors=@();viewTitles=$calendarTitles
 preFill=@{enabled=$false;disabledReason='Read-only reporting page.'}
 commandFlow=(New-Flow "$code.Calendar actions" $false)})
