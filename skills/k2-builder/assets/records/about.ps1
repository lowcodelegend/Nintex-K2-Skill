# Native, read-only guidance. Use the configured stages and the same sample as the rest of the app.
$demoPreview=$spec.applicationDesign.purpose -eq 'demo' -and $spec.applicationDesign.roleSwitcher -eq 'superusers' -and $spec.applicationDesign.styleProfile
$sample=$spec.exampleCase
$audience=$spec.about.audience
$need=$spec.about.need
if(!$audience){
 if($expense){
  $audience='Staff at organisations such as engineering firms and charities use this app to claim travel and other costs. Reviewers check the evidence and decide what to reimburse.'
  $need='A receipt shows a price. A claim brings the reason for the trip, the costs, the receipts and the approval together.'
 }elseif($sample.subject -match '\b(berth|quay|cargo|shipping seal)\b'){
  $audience='At container terminals and freight companies, receiving staff report problems, inspectors check the evidence and managers decide whether cargo can move.'
  $need='When a shift changes, a case keeps the inspection notes, evidence, owner and deadline with the release decision.'
 }else{
  $audience='Manufacturers investigating defects and facilities teams responding to incidents use this app to report issues, review evidence and decide when to close a case.'
  $need='When work changes hands, the case keeps the evidence, next owner, deadline and decision together.'
 }
}
$subject=if($expense){'Site visit travel'}elseif($sample){$sample.subject}else{'Damaged delivery'}
$department=if($sample){$sample.department}else{'Operations'}
$subject='Trial '+$subject.Substring(0,[Math]::Min(119,$subject.Length))
$routeText=($trial.stages|ForEach-Object {
 $actor=@{Review='Reviewer';Manage='Manager';Finance='Finance'}[$_.role]
 $condition=if($_.optional){', optional'}elseif($_.role -eq 'Finance'){", from $($spec.currency) $($spec.financeFrom)"}
 "$($_.caption) ($actor, $($_.days) working day$(if($_.days -ne 1){'s'})$condition)"
}) -join ' → '
Add-Panel "$code.Help" "About $($spec.title)" @(
 Row-Of (Cell lblAudience Label $audience)
 Row-Of (Cell lblNeed Label $need)
 if($sample){Row-Of (Cell lblExample Label "For example, the $department team reports «$($sample.subject)». $($sample.impact)")}
 Row-Of (Cell lblRouteTitle Label 'Starting stage plan')
 Row-Of (Cell lblRoute Label $routeText)
 if($pagesByKey.Setup){
  Row-Of (Cell lblPolicyTour Label 'Managers use Settings to change reviews for future submissions. Each submission copies the current plan. To add a review to one running case, use Progress instead.')
 }
 if($pagesByKey.Schedule){
  Row-Of (Cell lblTour Label 'On Home, pick a bar or filter to replace a search. Reset shows all records you can see. Open Stage deadlines to compare up to 60 assignments. Open a record to see pending stages in Progress and past decisions in History.')
 }else{
  Row-Of (Cell lblTour Label 'On Home, pick a bar or filter to replace a search. Reset shows all records you can see. Open a record to see stages, owners and deadlines in Progress and decisions in History. A draft has no active review.')
 }
 Row-Of (Cell lblInstructions Label 'Try it on your own')
 if($demoPreview){
  Row-Of (Cell lblPreview Label 'Superuser preview is optional. If you see Role, choose Submitter. Changing the layout keeps your own permissions and assignments.')
 }
 Row-Of (Cell lblWrites Label 'These steps save a test draft and file. Use sample data only. If you cannot see New, ask a submitter to demonstrate.')
 Row-Of (Cell lblTryNew Label "1. On Home, choose New $($main.ToLowerInvariant()). Enter «$subject» as the subject and «$department» as the department. Add a description, choose Normal and select Save draft.")
 Row-Of (Cell lblTryFind Label '2. On Home, search for the subject. Note the reference and search for it. Open the result and check the Draft status and description.')
 if($expense){
  Row-Of (Cell lblTryLines Label "On Lines, enter today's date as YYYY-MM-DD, category Travel, description Rail ticket and amount 25. Choose Add line. The total should increase by $($spec.currency) 25.")
 }
 Row-Of (Cell lblTryFile Label "3. On Documents, enter Evidence as the document label. Select a test PDF under 1 MiB and choose Add file. Check the filename after reopening.$(if($spec.requireDocument){' A document is required for review.'})")
 if($pagesByKey.Insights){
  Row-Of (Cell lblReportTour Label 'Return Home to check the Spending report. The draft counts towards all amounts. Only final approvals count towards the approved amount.')
 }
 if($demoPreview -and $pagesByKey.Setup){
  Row-Of (Cell lblTryRole Label '4. If Role is available, choose Reviewer to see Tasks. An empty list means you have no visible assignments. Choose Manager to compare Home, then restore Superuser. Settings requires manager access.')
 }elseif($demoPreview){
  Row-Of (Cell lblTryRole Label '4. If Role is available, choose Reviewer to open Tasks. An empty list means you have no visible assignments. Choose Manager to compare Home, then restore Superuser.')
 }else{
  Row-Of (Cell lblTryRole Label '4. Open a submitted record you can access. Compare its current stage on Progress with the decisions on History.')
 }
 Row-Of (Cell lblStop Label 'Stop at Draft for a solo trial')
 Row-Of (Cell lblHandoff Label "Submit for review starts real K2 work. With a different eligible reviewer ready, submit from $main. The reviewer opens Tasks and records a decision. Refresh Progress and History to check the result.")
 Row-Of (Cell lblTerms Label 'How the business terms map to K2')
 Row-Of (Cell lblRecordTerm Label "A $($main.ToLowerInvariant()) is the business record. Its reference stays the same across submissions. K2 SmartObjects read and update the record.")
 Row-Of (Cell lblFormTerm Label 'Home is a K2 SmartForm. Each list or input area is a View. Selecting a row tells the other Views which record to load.')
 if($pagesByKey.Setup){
  Row-Of (Cell lblRoundTerm Label 'A round is one submission and its stages. When work is assigned, the deadline skips weekends and holidays in Settings. Adding a holiday leaves existing deadlines in place.')
  if($trial.synthetic){
   Row-Of (Cell lblClockTerm Label 'Managers can advance the test date in Settings to check reminders and escalations on Progress. This affects the whole demo. Leave it unchanged during a solo trial.')
  }
 }else{
  Row-Of (Cell lblRoundTerm Label 'Each submission starts a round with a copy of the stage plan. Resubmitting starts a new round. History keeps previous decisions.')
 }
 Row-Of (Cell lblRoleTerm Label 'A role groups people who can do a job. An assignee receives a particular task. Tasks shows your K2 worklist for this app.')
 Row-Of (Cell lblStageTerm Label "A stage is a business step such as $($trial.stages[0].caption). A task is a K2 workflow assignment. Recent updates on Home are messages.")
 if(!$expense){Row-Of (Cell lblPlanHelp Label 'People gives someone access to a particular case. Their project roles stay the same. Parallel work must finish before that case can close.')}
)
