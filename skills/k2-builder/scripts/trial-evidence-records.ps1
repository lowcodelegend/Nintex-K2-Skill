# Dot-sourced by Test-K2ApplicationEvidence. Cross-check independent SQL, SDK, task and browser observations.
$state=Read-Proof 'evidence/state.json'
$scenario=Read-Proof 'evidence/scenario.json'
$history=Read-Proof 'evidence/workflows.json'
$entries=@($data.k2.smartObjects.nativeRoleMethods)
$processes=@($history.instances)
$decisions=@($processes|ForEach-Object {$_.decisions})
Require-Result ($state.code -ceq $code -and $state.kind -ceq $kind -and $scenario.id -ceq $state.id -and $scenario.code -ceq $code -and
 $history.process -ceq $trial.process -and $history.code -ceq $code -and $history.active -eq 0 -and $processes.Count -eq 3 -and
 @($processes.number|Sort-Object -Unique).Count -eq 3 -and ($state.instances -join ',') -eq ($processes.number -join ',') -and
 $decisions.Count -eq $state.counts.Work -and $state.counts.DispatchReceipt -eq $state.counts.Work+$processes.Count) 'SQL and K2 process reconciliation'
function Require-State([string[]]$labels){
 foreach($label in $labels){Require-Result ($label -cin $state.verified) "Missing state check $label"}
}
Require-State @('only test-owned records','authorized test writes','no unfinished work','one intent and receipt per task','one process per launch','completed stage captions','two retained versions','withdrawn secondary file','one assignment notice per task','only expected recipients')
Require-Result (@($state.verified|Where-Object {$_ -ceq 'stored bytes'}).Count -eq 2) 'Two distinct stored file checks'
foreach($slot in $trial.stages){Require-State "stage policy $($slot.key)"}
$methodNames=@($entries.smartObject|Sort-Object -Unique)
Require-Result ($methodNames.Count -eq $entries.Count -and $methodNames.Count -ge 9) 'Protected method inventory'
foreach($stage in 'before','after'){
 $denied=Read-Proof "evidence/deny-$stage.json"
 Require-Result ($denied.code -ceq $code -and $denied.caller -ceq 'nonmember' -and $denied.record -eq 1 -and
  ($methodNames -join ',') -ceq (($denied.methods|Sort-Object) -join ',') -and
  ($denied.actions -join ',') -ceq 'New,Save,Open,Fetch,OpenWork,Submit,Approve,Complete,Define,Cancel') "Direct denials $stage"
}
$tx=Get-Content -LiteralPath "$dir/evidence/transactions.log"
foreach($label in 'concurrent writers, lost-response replay and stale revision','two document versions, invalid type and content, withdrawal and unauthorized direct fetch',
 'transaction rollback, workflow identity, recovery, retry, duplicate process, direct Confirm and live role recheck',
 '105 visible rows, oldest item by ID, subject, department, literal input, status and denial','local database checks complete'){
 Require-Result ($tx -ccontains "PASS $label") "Missing isolated SQL check $label"
}
$initial=Read-Journey $kind
if($brief.revisedSubjectHint){
 $change=Read-Proof 'evidence/entry-revision.json'
 $origin=Read-Proof 'evidence/entry-original.json'
 $revised=Read-Proof 'evidence/entry-current.json'
 $initialForm=Read-Proof 'evidence/entry-original-forms.json'
 $proposal=Read-Proof 'evidence/entry-proposal.json'
 $before=Read-Journey entry-before
 $proposed=Find-Check $initial 'revised native entry hint'
 $null=Find-Check $before 'original owner entry and ordinary reviewer exclusion'
 $first=Find-Check $before 'original native entry hint'
 $target=$homeForm.commandFlow.view
 $entry=$origin.artifacts|Where-Object {$_.name -ceq $target -and $_.kind -ceq 'View'}
 $parent=($origin.artifacts|Where-Object name -ceq "$code.Home").id
 Compare-Versions $origin $revised @($target)
 Compare-Versions $revised (Read-Proof 'evidence/inventory.json') @()
 $oldView=$initialForm.application.views|Where-Object name -ceq $target
 $actual=$screens.application.views|Where-Object name -ceq $target
 $control=$oldView.commandPanel.rows.cells|Where-Object name -ceq 'txtSubject'
 $after=$change.after
 $original=$change.before
 Require-Result ($target -and $parent -and $change.parent -ceq $parent -and ($entry.consumers -join ',') -ceq $parent -and
   $change.name -ceq $target -and $original.id -ceq $entry.id -and $original.subject -and $original.subject -ceq $after.subject -and
   $original.source -and $original.source -ceq $after.source -and $after.id -ceq $entry.id -and $control.hint -ceq 'Short summary' -and
   $first.hint -ceq $control.hint -and $original.hint -ceq $first.hint -and $proposed.hint -ceq $brief.revisedSubjectHint -and
   $after.hint -ceq $proposed.hint -and $before.finished -lt $initial.started -and $original.controls.Count -ge $oldView.commandPanel.rows.cells.Count -and
   @($after.controls|Where-Object {$_ -ceq "txtSubject/TextBox/$($after.subject)"}).Count -eq 1 -and
   ($after.controls -join '|') -ceq ($original.controls -join '|')) 'Targeted entry revision'
 $control.hint=$after.hint
 Require-Result ((ConvertTo-Json $oldView -Depth 70 -Compress) -ceq (ConvertTo-Json $proposal -Depth 70 -Compress) -and
  (ConvertTo-Json $proposal -Depth 70 -Compress) -ceq (ConvertTo-Json $actual -Depth 70 -Compress)) 'Additional entry changes'
 Add-Finding 4 'Revised entry View with stable control IDs and parent consumers' $kind @($proposed.event,'required and conditional rejection then saved draft') 'entry-before.json, entry-original.json, entry-revision.json, entry-current.json'
}
$tab=Find-Check $initial 'secondary list first visit, return and explicit reload'
Require-Result ($tab.first -eq 1 -and $tab.repeat -eq 0 -and $tab.afterReload -eq 1 -and ($tab.programmatic -or $tab.tabNavigation)) 'Deferred tab reads'
Add-Finding 3 'Protected record writes, caller restrictions and SQL concurrency checks' $kind @('empty list, ordinary reviewer and submitter permissions','required and conditional rejection then saved draft') 'state.json, deny-before.json, deny-after.json, transactions.log'
Add-Finding 4 'Keyboard validation, focus return and deferred document reads' $kind @('native accessible names, keyboard order, validation, dialog focus and return',$tab.event) 'state.json'
Add-Finding 5 'Visible aggregates, status selection and drill-through' $kind @('personalized aggregate, status selection, parent selection and peer exclusion') 'deny-after.json'
Add-Finding 6 'Local K2 files, two versions, bad version and withdrawal' $kind @('upload, revision, invalid version, download both versions and compare content','withdraw with history retained') 'state.json, transactions.log'
if($kind -eq 'expense'){
 Require-State @('currency','threshold amount','claim total','two expense claims','line selection and removal','return, approval and rejection','no self approval','all line totals','declined claim')
 $lines=Find-Check $initial 'claim line validation, create, selection, update, delete, exact total and submission requirements'
 $amount=[decimal]::Parse($scenario.total,[cultureinfo]::InvariantCulture)
 $indicatorEnabled=$brief.spendingReport -eq $true
 Require-Result ($indicatorEnabled -eq ("$code.Insights" -cin $screens.application.forms.name) -and
    $indicatorEnabled -eq (($code+'_Core_'+$code+'_Indicators') -cin $methodNames)) 'Report binding'
 if($indicatorEnabled){
  Require-State @('all visible amounts','approved spending')
  $bars=@($screens.application.views|Where-Object name -ceq "$code.Claim values")
  $amounts=@($screens.application.views|Where-Object name -ceq "$code.Claim breakdown")
  $figures=@($screens.application.views|Where-Object name -ceq "$code.Claim metrics")
  Require-Result ($bars.Count -eq 1 -and $bars[0].charts.Count -eq 1 -and $bars[0].charts[0].controlType -ceq 'DynamicChart' -and
    $bars[0].charts[0].categoryProperty -ceq 'Status' -and $bars[0].charts[0].valueProperty -ceq 'Amount' -and $amounts.Count -eq 1 -and
    $amounts[0].smartObject -ceq $bars[0].smartObject -and ($amounts[0].properties -join ',') -ceq 'Status,Total,Amount' -and
    $figures.Count -eq 1 -and ($figures[0].metricCards.property -join ',') -ceq 'ClaimCount,ApprovedCount,TotalAmount,ApprovedAmount' -and
    'PASS protected spending metrics, empty authorized and no-role results' -cin $tx) 'Spending report sources'
  $cents=[int64]($amount*100)
  $combined=$cents+[int64]([decimal]::Parse($scenario.lower,[cultureinfo]::InvariantCulture)*100)
  foreach($phase in $waves){
   $proof=Read-Journey "$phase-proof"
   $sums=Find-Check $proof 'native spending metrics, Dynamic Chart, equivalent table and keyboard navigation'
   $noData=Find-Check $proof 'former reviewer receives zero totals, empty chart and no claims'
   Require-Result ($sums.claims -eq 2 -and $sums.approved -eq 1 -and $sums.categories -eq 2 -and $sums.approvedCents -eq $cents -and
     $sums.totalCents -eq $combined -and $noData.claims -eq 0 -and $noData.approved -eq 0 -and $noData.categories -eq 0 -and
     $noData.approvedCents -eq 0 -and $noData.totalCents -eq 0 -and ($sums.panels.width -join ',') -ceq '1366,768,375' -and
     ($noData.panels.width -join ',') -ceq '375') "Spending report values at $phase"
   foreach($size in @($sums.panels)+@($noData.panels)){
    Require-Result ($size.overflow -le 2 -and $size.readable -and $size.textFits -and $size.aligned -and $size.pairing -and
      $size.figures -eq $(if($phase -eq 'style'){8}else{0})) "Spending report layout at $phase"
   }
   Add-Finding 5 "Claim metrics and native Dynamic Chart with authorized totals at $phase" "$phase-proof" @($sums.event,$noData.event) 'state.json, transactions.log, deny-after.json'
  }
 }
 $threshold=[decimal]::Parse($brief.financeFrom,[cultureinfo]::InvariantCulture)
 Require-Result ($lines.total -ceq "$($brief.currency) $($scenario.total)" -and $lines.lines -eq $scenario.parts.Count -and $amount -ge $threshold -and
  ($amount -eq $threshold -or $threshold -eq 0) -and ($decisions.outcome -join ',') -ceq 'Return,Approve,Approve,Reject' -and
  ($decisions.role -join ',') -ceq 'Review,Review,Finance,Review' -and !@($decisions|Where-Object actor -cne 'peer').Count) 'Expense boundary and recipient'
 Add-Finding 3 'Related expense lines, invalid amount, edit, removal and exact total' expense @($lines.event) 'state.json, transactions.log'
 Add-Finding 5 'Search across 105 rows, reset and denied lookup' record-pages @('eleven pages, all 105 authorized records and last boundary','search resets paging, literal term, status and show-all','peer denied by term and key','older approved item opened after reset') 'state.json, native-verify.json'
 Add-Finding 7 'Linked workflow, return, correction, finance and final rejection' expense @('workflow started from saved parent','return reason, reviewer download, correction and resubmission','approval, threshold finance, immutable status, personalized notices and ended grant','second record, exact threshold route, reason validation and terminal rejection') 'workflows.json, state.json'
}else{
 Require-Result ($tx -ccontains 'PASS unique stages, plan reasons, deadline simulation and authorized reset') 'Stage policy controls'
 if($brief.exampleCase){
  $n=$brief.exampleCase.drafts.Count
  Require-State @('sampled case count','no draft stage or file')
  foreach($num in 1..(1+$n)){Require-State "sampled case $num"}
  $authored=Find-Check (Read-Journey completion) 'additional owner drafts saved without dispatch'
  Require-Result ($authored.count -eq $n -and $state.counts.Record -eq $n+1) 'Sample case counts'
  foreach($phase in $waves){
   $switch=Find-Check (Read-Journey "$phase-proof") 'authorized drafts and master switch cleared old files and selection'
   Require-Result ($switch.drafts -eq $n -and $switch.peer -eq 0 -and $switch.downloaded -eq 2 -and $switch.selectionCleared -eq $true -and ($switch.visible -join ',') -ceq '1,0,1') "Master to child isolation at $phase"
   Add-Finding 4 "Single-session case switching and document isolation at $phase" "$phase-proof" @($switch.event) 'completion.json, state.json'
  }
 }
 Require-Result ($state.counts.ConfigurationLog -eq 5) 'Unexpected number of template or date changes'
 Require-State @('real business date restored','bounded deadline simulation','plan reasons recorded','configured holiday','retired template retained by active snapshot','first cycle','next cycle','working-day deadline','independent work','reissue after direct Confirm','delegation, redirect and escalation with decisions','one reminder','manager escalation','removed participant','authorized comment only','lifecycle')
 Require-Result (($processes.state -join ',') -ceq 'Finished,Finished,Cancelled' -and $processes[1].independent -and
  (($decisions.transfer|Where-Object {$_}) -join ',') -ceq 'Delegate,Redirect,Escalate' -and 'Reissued' -cin $decisions.outcome) 'Transferred task outcomes'
 if($brief.requireDocument){Add-Finding 6 'Required evidence before submission' investigation @('missing case evidence blocked submission') 'state.json'}
 Add-Finding 6 'Manager setup, role revocation and restoration' investigation @('manager navigation, ordinary reviewer direct URL denial and absent setup controls','role reassignment, access denied and verified restoration') 'deny-after.json, native-verify.json'
 Add-Finding 6 'Participants, concurrent edits, comment, removal and open-page denial' investigation @('invitation, comment, conflict, reopen, revocation, open-page denial and empty restricted dashboard') 'state.json'
 Add-Finding 6 'Calendar, reminder, escalation and inbox' investigation @('duration rejection, future template, holiday and return navigation','duplicate template and holiday rejected','early and duplicate reminder denied, inbox delivered, overdue escalation approved') 'state.json, workflows.json'
 Add-Finding 7 'Snapshot, insert, move and skip with reason' investigation @('retained snapshot, runtime insertion, ordering and optional skip with reason') 'state.json'
 Add-Finding 7 'K2 Share, redirection and loss of assignment' investigation @('authorized K2 Share to exact recipient, retained owner, delegated attachment and action','redirect, original page denial and target completion') 'workflows.json'
 Add-Finding 7 'Ad hoc work, premature closure, stale recovery, reopen and cancel' completion @('manager received escalated task, separate K2 process started and original process advanced','direct Confirm reissued work, independent work blocked closure, stale decision refused then recovered','closure, reasoned reopening, fresh template, cancellation and outstanding work acknowledged','simulation date restored') 'workflows.json, state.json'
 if('timeline' -in $accepted.plan.capabilities){
  foreach($name in 'investigation','completion'){
   $list=Find-Check (Read-Journey $name) 'native work schedule, back link and filtered stage count'
   Require-Result ($list.peer -eq 0 -and $list.owner -eq $(if($name -eq 'completion'){6}else{0})) 'Schedule scope'
   Add-Finding 5 "Native assigned schedule ($name)" $name @($list.event) 'state.json'
  }
 }
}
if($simulation){
 $sim=Read-Proof 'evidence/providers.json'
 Require-Result ($sim.code -ceq $code -and $sim.scenario -ceq $state.id -and $sim.mode -ceq 'simulation' -and $sim.externalRequests -eq 0 -and
   ($sim.providers.provider -join ',') -ceq 'sharepoint,custom' -and $sim.realVersionsCompared -eq 2) 'Simulated providers and real versions'
 foreach($provider in $sim.providers){
  Require-Result ($provider.lostReplyReconciled -and $provider.distinctItems -eq 2 -and $provider.version -eq 2 -and $provider.rejects.Count -eq 7) 'Connector simulation'
  Add-Finding 6 "Simulated $($provider.provider) repository and embedded host" connector-proof @('authenticated synthetic file digests','former reviewer record absent',"simulated $($provider.provider) host, keyboard message and denied origin") 'providers.json, state.json' -Simulated
 }
}
