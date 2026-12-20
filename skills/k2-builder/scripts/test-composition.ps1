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
 Assert-Design ($q.questions.Count -eq 1 -and $q.questions[0].key -eq 'futureApp') 'Ask about the app first'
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
   Assert-Design ($solution.components.reports.Count -eq 1 -and $ui.application.views[-1].charts[0].categoryProperty -eq 'Category') 'Missing query binding'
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
 'PASS shared editors, search, list defaults, discovery, deployment gates, nine document and host combinations, native scaffolds, view contracts, charts and stage insertion'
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
