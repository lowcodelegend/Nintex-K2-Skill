#requires -Version 7.2
$ErrorActionPreference='Stop'
Set-StrictMode -Off
$base="$PSScriptRoot/../assets/patterns"
$resolve="$PSScriptRoot/Resolve-K2Application.ps1"
$stage="$PSScriptRoot/Resolve-K2Stage.ps1"
$dir=Join-Path ([IO.Path]::GetTempPath()) ('k2-design-'+[guid]::NewGuid())
[void][IO.Directory]::CreateDirectory($dir)
function Assert-Design($condition,$message){if(!$condition){throw $message}}
function Expect-Failure([scriptblock]$Action,$pattern){
 try{& $Action}catch{if($_.Exception.Message -notmatch $pattern){throw};return}
 throw "Expected failure for $pattern"
}
function Plan($json){& $resolve -Design ($json|ConvertFrom-Json)}
function Read-Design($path){Get-Content -LiteralPath $path -Raw|ConvertFrom-Json}
function Save-Design($path,$obj){$obj|ConvertTo-Json -Depth 50|Set-Content -LiteralPath $path}
try{
 $q=Plan '{"scope":"data","capabilities":["documents"]}'
 Assert-Design ($q.questions.Count -eq 1 -and $q.questions[0].key -eq 'futureApp' -and $q.access -eq 'unresolved') 'Ask about the app first'
 $q=Plan '{"scope":"data","futureApp":"yes","architecture":"case"}'
 Assert-Design ($q.questions.key -contains 'process' -and !$q.recipes.Count) 'Early questions, data-only output'
 Assert-Design ((Plan '{"atomicWrites":true}').storage -eq 'sql') 'Atomic selection'
 Assert-Design ((Plan '{"crossObjectReporting":true}').storage -eq 'smartbox-sql') 'Extension selection'
 Assert-Design ((Plan '{"capabilities":["gantt"]}').waves -join ',' -eq 'native,control') 'Gantt ordering'
 $external=@{purpose='demo';storage='smartbox';access='roles';documents='sharepoint';uiHost='sharepoint';hostUrl='https://portal.example.test/team';documentBinding=@{repository='Docs';connector='AST_Library';metadata='Info';download='Open';upload='Upload';stableId='UniqueId';identity='delegated';fileInput='Content';fileOutput='Document'}}
 Assert-Design ((& $resolve $external -RequireReady).readyForGeneration) 'Complete mapping'
 $external.hostUrl='https://user:password@example.test'
 Expect-Failure {& $resolve $external -RequireReady} 'hostUrl'
 $advance=@{purpose='demo';access='shared';capabilities=@('gantt');styleProfile=$true;wave='control'}
 Expect-Failure {& $resolve $advance -RequireReady} 'native wave'
 $advance.nativeVerified=$true
 Expect-Failure {& $resolve $advance -RequireReady} 'styling'
 $advance.styledVerified=$true
 Assert-Design ((& $resolve $advance -RequireReady).remainingWaves.Count -eq 0) 'Wave completion'
 foreach($backend in 'k2','sharepoint','custom'){
  foreach($ui in 'k2','sharepoint','custom'){
   $r=& $resolve ([pscustomobject]@{documents=$backend;uiHost=$ui;storage='sql';access='roles';purpose='demo'})
   Assert-Design ($r.uiHost -ceq $ui -and $r.documents -ceq $backend -and $r.storage -ceq 'sql') 'Document and host coupling'
  }
 }
 . "$PSScriptRoot/application-environment.ps1"
 $e={ $global:LASTEXITCODE=1; 'A native failure may still have output' }
 Expect-Failure {Invoke-TrialEnvironment check-short-code} 'Environment operation'
 $global:LASTEXITCODE=0
 $e={ $global:LASTEXITCODE=0; 'Unrecognized inventory' }
 Expect-Failure {$null=Release-TrialNamespace} 'Live availability'
 $trial="$PSScriptRoot/Resolve-K2Trial.ps1"
 foreach($recipe in 'expense-desk','investigation-desk','equipment'){
  $intent=Read-Design "$base/$recipe.json"
  $accepted=& $trial -Brief $intent
  Assert-Design ($accepted.plan.readyForGeneration -and $accepted.plan.wave -ceq 'native') 'Unexpected trial'
  $intent.applicationDesign.capabilities+=@('parallel')
  Expect-Failure {& $trial -Brief $intent} 'Unimplemented trial'
 }
 $intent=Read-Design "$base/expense-desk.json"
 $intent|Add-Member stagePlan ([pscustomobject]@{finance=[pscustomobject]@{caption='Count costs';days=4}})
 $stages=@(& "$PSScriptRoot/Get-K2StagePlan.ps1" -Brief $intent)
 Assert-Design ($stages[1].days -eq 4 -and $stages[1].caption -ceq 'Count costs' -and $stages[0].caption -ceq 'Approval') 'Stage overrides'
 $intent.stagePlan.finance.days=31
 Expect-Failure {& $trial -Brief $intent} 'business days'
 $intent.stagePlan.finance.days=3
 $intent.stagePlan.finance.caption='Approval'
 Expect-Failure {& $trial -Brief $intent} 'Duplicate'
 $intent.stagePlan.finance|Add-Member role Engine
 Expect-Failure {& $trial -Brief $intent} 'caption and days'
 $intent=Read-Design "$base/investigation-desk.json"
 $samples=& "$PSScriptRoot/Get-K2StageSamples.ps1" -Stages @([pscustomobject]@{caption='Site visit'},[pscustomobject]@{caption='Site visit 2'},[pscustomobject]@{caption='Specialist opinion'})
 Assert-Design ($samples.visit -ceq 'Site visit 3' -and $samples.independent -ceq 'Specialist opinion 2') 'Test tasks collided with real steps'
 $draft=[pscustomobject]@{subject='Damaged label';department='Goods in';description='Confirm the identifier.'}
 $case=[pscustomobject]@{subject='Supplier statement';department='Purchasing';description='Check the delivery records.';impact='Assess the stock.';drafts=@($draft)}
 # A new Settings section inherits its parent policy and cannot leak onto Home.
 & {
  $probe="$PSScriptRoot/Get-K2RecordSettingsViews.ps1"
  $header='APP.Application Header'
  $private=@('APP.Template','APP.Definition','APP.Routing rules')
  $app=@{solutionCode='APP';views=@(($private+@($header))|ForEach-Object {@{name=$_}})
   forms=@(@{name='APP.Home';views=@($header)},@{name='APP.Setup';views=$private+@($header)})}
  $actual=@(& $probe $app investigation)
  Assert-Design (($actual -join ',') -ceq ($private -join ',')) 'Settings children need manager access'
  Expect-Failure {& $probe $app expense} 'manager settings policy'
  $app.forms[0].views+='APP.Routing rules'
  Expect-Failure {& $probe $app investigation} 'exclusive'
  $app.forms[0].views=@($header,'APP.routing rules')
  Expect-Failure {& $probe $app investigation} 'exclusive'
  $app.forms[0].views=@($header)
  $app.forms[1].views+='APP.Missing'
  Expect-Failure {& $probe $app investigation} 'exclusive'
  $app.forms=@($app.forms[0])
  Expect-Failure {& $probe $app investigation} 'dedicated manager settings'
 }
 # Exercise the same native About copy as the generator, without a K2 connection.
 & {
  function Cell($name,$kind,$label){@{name=$name;label=$label}}
  function Row-Of {@{cells=@($args)}}
  function Add-Panel($name,$title,$rows){
   $text=$rows.cells.label -join ' '
   Assert-Design ($text.Contains('K2 workflow assignment') -and $text.Contains('different eligible reviewer')) 'About must explain K2 and the solo limit'
   Assert-Design ($text.Contains('Superuser') -eq !$expense) 'About described an unavailable switcher'
   foreach($page in 'Setup','Schedule','Insights'){
    $caption=@{Setup='Settings';Schedule='Stage deadlines';Insights='Spending report'}[$page]
    Assert-Design ($text.Contains($caption) -eq $pagesByKey.Contains($page)) "About scope mismatch for $page"
   }
   Assert-Design ($text.Contains('test date') -eq ($trial.synthetic -and !$expense)) 'Scope the demo clock'
   if($expense){Assert-Design ($text.Contains('GBP 500.00') -and $text.Contains('Add line')) 'About missed the expense route'}
   else{Assert-Design ($text.Contains('optional') -and $text.Contains('Save draft')) 'About missed the investigation route'}
  }
  foreach($expense in $true,$false){
   $main=if($expense){'Claim'}else{'Case'}
   $spec=Read-Design "$base/$(if($expense){'expense'}else{'investigation'})-desk.json"
   $spec.applicationDesign|Add-Member roleSwitcher $(if($expense){'off'}else{'superusers'}) -Force
   $spec.applicationDesign|Add-Member styleProfile $true -Force
   $trial=@{stages=@(& "$PSScriptRoot/Get-K2StagePlan.ps1" -Brief $spec)}
   $code=$spec.shortCode
   foreach($extras in $true,$false){
    $trial.synthetic=$extras
    $spec|Add-Member spendingReport ($expense -and $extras) -Force
    $spec.applicationDesign.capabilities=if($extras){@('timeline')}else{@('search')}
    . "$PSScriptRoot/../assets/records/navigation.ps1"
    Assert-Design ($pagesByKey.Contains('Schedule') -eq $extras) 'Unselected deadlines page'
    Assert-Design ($pagesByKey.Contains('Insights') -eq ($expense -and $extras)) 'Spending report selection'
    if(!$expense){Assert-Design ($pagesByKey.Setup.gate -ceq 'CanManage') 'Settings needs a trusted manager flag'}
    . "$PSScriptRoot/../assets/records/about.ps1"
   }
  }
 }
 $intent|Add-Member about ([pscustomobject]@{audience='Site teams at factories and warehouses.';need='Track damage from intake through inspection.'})
 $null=& $trial -Brief $intent
 $intent.about.need='<strong>Unsafe</strong>'
 Expect-Failure {& $trial -Brief $intent} 'about.need'
 $intent.PSObject.Properties.Remove('about')
 $intent|Add-Member exampleCase $case
 $null=& $trial -Brief $intent
 $case.drafts=@($draft,$draft)
 Expect-Failure {& $trial -Brief $intent} 'distinct sample'
 $case.drafts=$draft
 Expect-Failure {& $trial -Brief $intent} 'one to three'
 $case.drafts=@($draft)
 $draft.description='<span>Invalid</span>'
 Expect-Failure {& $trial -Brief $intent} 'plain synthetic'
 $draft.description='Compare labels.'
 $draft|Add-Member owner 'fixed'
 Expect-Failure {& $trial -Brief $intent} 'additional requirements'
 $intent.PSObject.Properties.Remove('exampleCase')
 $intent|Add-Member fees 10
 Expect-Failure {& $trial -Brief $intent} 'additional requirements'
 $intent=Read-Design "$base/expense-desk.json"
 $intent|Add-Member spendingReport 'true'
 Expect-Failure {& $trial -Brief $intent} 'Boolean spendingReport'
 $intent|Add-Member revisedSubjectHint '<b>markup</b>'
 Expect-Failure {& $trial -Brief $intent} 'revisedSubjectHint'
 $intent.revisedSubjectHint='Short summary'
 Expect-Failure {& $trial -Brief $intent} 'revisedSubjectHint'
 $intent.revisedSubjectHint='Project or reason for travel'
 $intent.spendingReport=$true
 $null=& $trial -Brief $intent
 $invalid=Read-Design "$base/investigation-desk.json"
 $invalid|Add-Member spendingReport $true
 Expect-Failure {& $trial -Brief $invalid} 'additional requirements'
 $intent.financeFrom='21.999'
 Expect-Failure {& $trial -Brief $intent} 'decimal string'
 $intent.financeFrom='0.00'
 $null=& $trial -Brief $intent
 $intent.requireDocument='false'
 Expect-Failure {& $trial -Brief $intent} 'Boolean requireDocument'
 $intent=Read-Design "$base/equipment.json"
 $intent|Add-Member pattern unknown
 Expect-Failure {& $trial -Brief $intent} 'known trial'
 $intent.pattern='register'
 $intent.fields+=@('Cost:Decimal','Units:Number')
 $null=& $trial -Brief $intent
 $intent.reportGroup='Cost'
 Expect-Failure {& $trial -Brief $intent} 'text field'
 Assert-Design ((Plan '{"concurrency":"revision"}').storage -eq 'sql') 'Revision storage'
 Assert-Design ((Plan '{"storage":"existing"}').questions.key -contains 'recordSource') 'Missing existing source'
 Assert-Design ((Plan '{"scope":"data","futureApp":"yes","capabilities":["gantt","maintenance"]}').questions.key -contains 'portability') 'External assets'
 Assert-Design ((Plan '{"storage":"sql","portability":"definitions-only"}').pending.Count -gt 0) 'Contradictory packaging'
 Assert-Design ((Plan '{"storage":"smartbox","concurrency":"revision"}').pending.Count -gt 0) 'Contradictory concurrency'
 Expect-Failure {Plan '{"capabilities":["browse","browse"]}'} 'distinct'
 # Reused control names must still require separate proof. Deliberately
 # avoid the names shipped by either dashboard template.
 & {
  $app=@{views=@()}
  $page=@{views=@();connections=@()}
  $proof=@{passed=@()}
  foreach($field in 'Channel','Region'){
   $source="APP.$field overview"
   $app.views+=@{name=$source;charts=@(@{name='chtTotals';categoryProperty=$field})}
   $page.views+=$source
   $page.connections+=@{source=$source;event='ChartClick';chart='chtTotals'}
   foreach($way in 'native chart','keyboard'){
    $key="$source/chtTotals"
    $proof.passed+=@{event="$way filtered authorized records for $key";field=$field;chart=$key;count=2}
   }
  }
  $test="$PSScriptRoot/Test-K2DashboardEvidence.ps1"
  Assert-Design (@(& $test $app $page $proof).Count -eq 4) 'Pointer and keyboard proof for both breakdowns'
  $proof.passed[3].count=1
  Expect-Failure {& $test $app $page $proof} 'Region'
  $proof.passed=$proof.passed[0..1]
  Expect-Failure {& $test $app $page $proof} 'Region'
  $page.connections=$page.connections[0..0]
  Expect-Failure {& $test $app $page $proof} 'route.*Region'
  $app.views[1].charts[0].informationOnlyReason='Regional trends are published as quarterly snapshots.'
  Assert-Design (@(& $test $app $page $proof).Count -eq 2) 'Informational chart exception'
 }
 $p="$dir/equipment"
 & "$PSScriptRoot/New-K2Pattern.ps1" -Brief "$base/equipment.json" -Directory $p
 $u=(Read-Design "$p/forms.json").application
 $main=$u.views|Where-Object name -ceq 'EQT.Record List'
 $summary=$u.views|Where-Object name -ceq 'EQT.Group totals'
 $inline=$u.views|Where-Object name -ceq 'EQT.Corrections list'
 $child=$u.forms|Where-Object name -ceq 'EQT.Item editor'
 Assert-Design ($main.listSearch.autoLoad -and $main.listSearch.presets.Count -eq 3 -and !$main.listSettings.filtering -and $main.listSettings.paging) 'Dedicated search and presets'
 Assert-Design (($main.properties -join ',') -ceq 'RecordId,Title,Category' -and !$summary.listSettings.paging -and $summary.listSettings.toolbarLabel) 'Compact record and summary lists'
 Assert-Design (($u.views|Where-Object name -ceq 'EQT.Saved searches').listSettings.filtering -and $inline.listSettings.editOnDoubleClick -and 'Delete' -notin $inline.methods) 'Admin search and update-only grid'
 Assert-Design ($child.views.Count -eq 1 -and !$child.preFill.enabled -and ($u.forms|Where-Object subformEditor).subformEditor.target -ceq $child.name) 'Contained editor'
 $choices=Read-Design "$base/equipment.json"
 $choices.listExperience|Add-Member search native -Force
 Save-Design "$dir/replacement.json" $choices
 Expect-Failure {& "$PSScriptRoot/New-K2Pattern.ps1" -Brief "$dir/replacement.json" -Directory "$dir/conflict"} 'purpose-built'
 foreach($name in 'register','expenses','investigations'){
  $path="$dir/$name"
  & "$PSScriptRoot/New-K2Pattern.ps1" -Brief "$base/$name.json" -Directory $path -WarningAction SilentlyContinue
  $plan=Read-Design "$path/plan.json"
  $ui=Read-Design "$path/forms.json"
  $data=Read-Design "$path/data.json"
  $solution=Read-Design "$path/solution.json"
  Assert-Design (!$ui.application.styleProfile -and !@($ui.application.views|Where-Object {$_.webComponents}).Count) 'Advanced work leaked into native wave'
  & "$PSScriptRoot/Test-K2DataAccess.ps1" "$path/k2-data-access.json" -Stage SmartBox -Manifest "$path/data.json" -Quiet -WarningAction SilentlyContinue
  & "$PSScriptRoot/Test-K2DataAccess.ps1" "$path/k2-data-access.json" -Stage Forms -Manifest "$path/forms.json" -Quiet -WarningAction SilentlyContinue
  $build=& "$PSScriptRoot/k2build.ps1" plan -Manifest "$path/solution.json" -Output json -WarningAction SilentlyContinue|ConvertFrom-Json
  Assert-Design ($build.valid -and $build.applicationDesign.wave -eq 'native') 'Plan failed'
  if($name -eq 'register'){
   $plot=$ui.application.views|Where-Object charts
   Assert-Design ($solution.components.reports.Count -eq 1 -and $plot.charts[0].categoryProperty -ceq 'Category') 'Missing query binding'
   $landing=$ui.application.forms[0]
   $categoryLink=$landing.connections|Where-Object event -ceq ChartClick
   $categoryTable=$landing.connections|Where-Object event -ceq ListClick
   $list=$ui.application.views|Where-Object name -ceq $categoryLink.actions[0].view
   Assert-Design ($categoryLink.chart -ceq $plot.charts[0].name -and $categoryLink.actions[0].fields.Category -ceq 'Category' -and
      $categoryTable.actions[0].fields.Category -ceq 'Category' -and $list.listSearch.presets[0].text -ceq 'All records' -and
      !$list.listSearch.inputs.Count -and !$list.methods.Count -and $categoryLink.actions.Count -eq 1) 'Read-only chart, keyboard and reset'
   $access=Read-Design "$path/k2-data-access.json"
   $access.reports[0].sourceMethod='Delete'
   Save-Design "$dir/replacement.json" $access
   Expect-Failure {& "$PSScriptRoot/Test-K2DataAccess.ps1" "$dir/replacement.json" -Stage Forms -Manifest "$path/forms.json" -Quiet} 'method|read|report'
   $v=$ui.application.views[0]
   $v.properties=@('RecordId','Title','Location','Category')
   Save-Design "$dir/replacement.json" $v
   & "$PSScriptRoot/Update-K2ViewDraft.ps1" "$path/forms.json" "$dir/replacement.json" "$path/review.json"|Out-Null
   Assert-Design ((Read-Design "$path/review.json").application.views[0].properties[2] -eq 'Location') 'Replacement did not apply'
   $v.properties=@('Title')
   Save-Design "$dir/replacement.json" $v
   Expect-Failure {& "$PSScriptRoot/Update-K2ViewDraft.ps1" "$path/forms.json" "$dir/replacement.json" "$path/bad.json"} 'Missing required'
   foreach($change in 'binding','method','additional','validation'){
    $copy=(Read-Design "$path/forms.json").application.views|Where-Object name -ceq $plot.name
    switch($change){
     binding {$copy.charts[0].categoryProperty='Title'}
     method {$copy.methods=@('Delete')}
     additional {$copy|Add-Member role 'Admin' -Force}
     validation {$copy|Add-Member commandPanel @{rows=@(@{cells=@(@{name='Note';kind='TextBox';hint='Additional input'})})} -Force}
    }
    Save-Design "$dir/replacement.json" $copy
    Expect-Failure {& "$PSScriptRoot/Update-K2ViewDraft.ps1" "$path/forms.json" "$dir/replacement.json" "$path/bad.json"} 'View contract changed'
   }
   $ui.application|Add-Member styleProfile 'Too early'
   Save-Design "$path/forms.json" $ui
   Expect-Failure {& "$PSScriptRoot/k2build.ps1" validate -Manifest "$path/solution.json" -Output json|Out-Null} 'validation failed'
   continue
  }
  $doc=$data.smartObjects|Where-Object systemName -like '*_Document'
  Assert-Design ('ExternalId' -in $doc.properties.name -and 'Content' -notin $doc.properties.name) 'External bytes stored locally'
  Expect-Failure {& $resolve $solution.applicationDesign -RequireReady} 'Resolve design'
  $report=& "$PSScriptRoot/New-K2DashboardQuery.ps1" "$path/report.json"|ConvertFrom-Json
  Assert-Design ($report.view.charts.Count -eq 1 -and $report.query -match 'GROUP BY') 'Chart recipe'
  $spec=Read-Design "$path/report.json";$spec.source='A JOIN B'
  Save-Design "$path/report.json" $spec
  Expect-Failure {& "$PSScriptRoot/New-K2DashboardQuery.ps1" "$path/report.json"} 'single SmartObject'
  if($name -eq 'investigations'){
   Assert-Design ($plan.waves -join ',' -eq 'native,style,control' -and 'INV_StageInstance' -in $data.smartObjects.systemName) 'Dynamic plan'
   Assert-Design (!@($ui.application.views|Where-Object {$_.projectTitle}).Count) 'Duplicate embedded header'
  }
 }
 $s='{"caseId":7,"revision":0,"mode":"dynamic","instances":[],"definitions":[{"key":"review","role":"Team","workflow":"Review"},{"key":"legal","role":"Legal","workflow":"Advise","onDemand":true},{"key":"finish","role":"Team","workflow":"Close"}]}'|ConvertFrom-Json
 $s=& $stage $s @{caseId=7;revision=0;action='Initialize'}
 $insert=@{caseId=7;revision=1;action='Insert';id='extra';after='review';definition='legal';reason='Advice';actor='test'}
 $s=& $stage $s $insert
 Assert-Design ($s.instances.id -join ',' -eq 'review,extra,finish') 'Sequence'
 Expect-Failure {& $stage $s $insert} 'stale'
 $s=& $stage $s @{caseId=7;revision=2;action='Complete';id='review';outcome='Proceed'}
 Assert-Design ($s.instances[1].status -eq 'Active' -and $s.instances[1].workflow -eq 'Advise') 'Stage routing'
 $s.mode='configured';$insert.revision=3;$insert.id='more'
 Expect-Failure {& $stage $s $insert} 'Invalid stage insertion'
 'PASS shared editors, search, list defaults, discovery, deployment gates, nine document and host combinations, native scaffolds, view contracts, chart actions and evidence by field, stage insertion, private Settings and feature-specific About'
}finally{
 $full=(Resolve-Path -LiteralPath $dir).Path
 if((Split-Path $full -Leaf) -notmatch '^k2-design-[a-f0-9-]{36}$' -or (Split-Path $full) -ne [IO.Path]::GetTempPath().TrimEnd('\','/')){throw 'Unexpected test directory'}
 foreach($sub in 'register','expenses','investigations','equipment','conflict'){
  $child=Join-Path $full $sub
  if(Test-Path -LiteralPath $child){
   Get-ChildItem -LiteralPath $child -File -Filter '*.json'|ForEach-Object {Remove-Item -LiteralPath $_.FullName}
   [IO.Directory]::Delete($child)
  }
 }
 if(Test-Path -LiteralPath "$full/replacement.json"){Remove-Item -LiteralPath "$full/replacement.json"}
 [IO.Directory]::Delete($full)
}
