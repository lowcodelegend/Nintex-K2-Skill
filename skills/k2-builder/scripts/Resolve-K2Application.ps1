# Offline resolver shared by discovery, solution validation and handoff.
[CmdletBinding()]
param([Parameter(Mandatory)]$Design,[switch]$RequireReady,[switch]$Json)
$ErrorActionPreference='Stop'
Set-StrictMode -Off
$d=if($Design -is [string]){Get-Content -LiteralPath $Design -Raw -Encoding UTF8|ConvertFrom-Json}else{$Design}
if($Design -is [Collections.IDictionary]){$d=$Design|ConvertTo-Json -Depth 40|ConvertFrom-Json}
if($d.applicationDesign){$d=$d.applicationDesign}
if(!$d){throw 'Supply an applicationDesign object.'}
function Choice($name,$values,$default){
 $v=$d.$name
 if(!$d.PSObject.Properties[$name]){return $default}
 if($v -isnot [string] -or $v -cnotin $values){throw "Invalid $name. Choose $($values -join ', ')."}
 $v
}
$questions=@()
$checks=@()
$deps=@('K2 categories and artifact dependencies','Confirm P&D analysis on the target')
function Ask($name,$prompt,$options){
 if(!$d.PSObject.Properties[$name]){
  $script:questions+=[pscustomobject]@{key=$name;question=$prompt;options=$options}
 }
}
$scope=Choice scope @('data','application','component') application
$mode=Choice discovery @('guided','delegated') guided
$purpose=Choice purpose @('demo','departmental','production') departmental
$future=Choice futureApp @('yes','anticipate','no','existing') no
$full=$scope -eq 'application' -or ($scope -eq 'data' -and $future -eq 'yes')
if($scope -eq 'data'){Ask futureApp 'Will this data model support a wider application?' @('yes','anticipate','no','existing')}
$available='maintenance','browse','admin','dashboard','drafts','approval','correction','history','comments','documents','participants','notifications','adhoc','worklist','sla','timeline','gantt','stages','parallel','reports','lines','search','reopen','cancel','assignment','delegation','escalation'
if($d.PSObject.Properties['capabilities'] -and $d.capabilities -isnot [array]){throw 'Use a capabilities array.'}
$cap=@($d.capabilities|Where-Object {$_})
if(@($cap|Sort-Object -Unique).Count -ne $cap.Count -or $cap.Count -ne @($d.capabilities|Where-Object {$null -ne $_}).Count){throw 'Use distinct non-empty capability names.'}
foreach($v in $cap){if($v -isnot [string] -or $v -cnotin $available){throw "Unknown capability $v"}}
if($d.documents -and $d.documents -ne 'none' -and 'documents' -notin $cap){$cap+='documents'}
$shape=if('stages' -in $cap -or $d.process -in 'dynamic','configured'){'case'}elseif('approval' -in $cap -or 'correction' -in $cap -or $d.process -in 'simple','tracked'){'process'}else{'data'}
$architecture=Choice architecture @('data','process','case') $shape
$process=Choice process @('none','simple','tracked','configured','dynamic') $(if($architecture -eq 'case'){'configured'}elseif($architecture -eq 'process'){'simple'}else{'none'})
if($process -eq 'none' -and ('approval' -in $cap -or 'correction' -in $cap -or 'stages' -in $cap)){throw 'Choose a process pattern for the requested workflow capabilities.'}
if($process -in 'dynamic','configured'){$cap+='stages'}
if('correction' -in $cap){$cap+='approval'}
if('escalation' -in $cap){$cap+='sla'}
if('gantt' -in $cap){$cap+='timeline'}
if('search' -in $cap -or 'maintenance' -in $cap){$cap+='browse'}
if($scope -eq 'application' -and !$d.PSObject.Properties['capabilities']){
 $cap+='browse'
 if($process -ne 'none'){$cap+=@('dashboard','history','worklist')}
}
$cap=@($cap|Sort-Object -Unique)
if($process -eq 'dynamic' -and $architecture -ne 'case'){throw 'Dynamic stages require case architecture.'}
if($architecture -eq 'data' -and $process -ne 'none'){throw 'Use process or case architecture for tracked work.'}
if('stages' -in $cap -and $process -notin 'configured','dynamic'){throw 'Select configured or dynamic stages.'}
if($full -and $mode -eq 'guided' -and !$d.PSObject.Properties['architecture'] -and $shape -eq 'data' -and $purpose -ne 'demo'){
 Ask architecture 'Does the app maintain data, run a business process or manage cases?' @('data','process','case')
}
if($full){
 if($mode -eq 'guided'){Ask purpose 'What level of delivery do you need?' @('demo','departmental','production')}
 if($architecture -eq 'process' -and $mode -eq 'guided'){Ask process 'Is workflow history sufficient, or must the record track its business stage?' @('simple','tracked')}
 if($architecture -eq 'case' -and $mode -eq 'guided'){Ask process 'Can authorised users add stages to running cases, or are stages configured in advance?' @('configured','dynamic','tracked')}
}
$concurrency=Choice concurrency @('shared','revision','existing') $(if($d.atomicWrites){'revision'}elseif($d.storage -eq 'existing'){'existing'}else{'shared'})
$portability=Choice portability @('prefer-native','definitions-only','extensions') 'prefer-native'
if($mode -eq 'guided' -and $full -and $purpose -ne 'demo'){
 if('maintenance' -in $cap -or 'lines' -in $cap -or $process -ne 'none'){
  Ask concurrency 'Can simultaneous updates overwrite one another or must stale changes be rejected?' @('revision','existing','shared')
 }
 if($d.storage -in 'sql','smartbox-sql','existing' -or $d.customCode -or $d.styleProfile -or 'gantt' -in $cap -or $d.documents -in 'custom','sharepoint'){
  Ask portability 'Must deployment fit in native definitions, or can we provision dependencies separately?' @('prefer-native','definitions-only','extensions')
 }
}
$storage=Choice storage @('auto','smartbox','sql','existing','smartbox-sql') auto
if($storage -eq 'auto'){$storage=if($d.atomicWrites -or $d.relationalIntegrity -or $concurrency -eq 'revision'){'sql'}elseif($d.crossObjectReporting){'smartbox-sql'}else{'smartbox'}}
if($mode -eq 'guided' -and $full -and $purpose -ne 'demo'){Ask storage 'Any system-of-record or database constraints?' @('auto','smartbox','smartbox-sql','sql','existing')}
if($concurrency -eq 'revision' -and $storage -like 'smartbox*'){$checks+='Specify a trusted version-checked command or change the backend before selecting revision control.'}
if($concurrency -eq 'existing' -and $storage -ne 'existing'){$checks+='Identify the existing service responsible for concurrent writes.'}
if($storage -eq 'existing'){
 Ask recordSource 'Which verified service or system owns these records?' @()
 if($d.PSObject.Properties['recordSource'] -and ($d.recordSource -isnot [string] -or !$d.recordSource.Trim())){$checks+='Specify the existing recordSource.'}
}
$access=Choice access @('shared','owner','roles','existing') shared
if($scope -ne 'component'){
 Ask access 'Who may see and change records and documents?' @('owner','roles','shared','existing')
}
$docs=Choice documents @('none','k2','sharepoint','custom') $(if('documents' -in $cap){'k2'}else{'none'})
$hostUI=Choice uiHost @('k2','sharepoint','custom') k2
if($docs -eq 'none' -and 'documents' -in $cap){throw 'Resolve contradictory document requirements.'}
if('documents' -in $cap){
 Ask documents 'Where do documents belong? Choose K2, a SharePoint library or another DMS.' @('k2','sharepoint','custom')
 if($d.documents -in 'sharepoint','custom'){Ask uiHost 'Should the repository also host the embedded application?' @('k2',$docs)}
}
foreach($flag in 'atomicWrites','relationalIntegrity','crossObjectReporting','styleProfile','customCode','nativeVerified','styledVerified','controlsVerified'){
 if($d.PSObject.Properties[$flag] -and $d.$flag -isnot [bool]){throw "Expected Boolean $flag"}
}
if($storage -in 'smartbox','smartbox-sql' -and ($d.atomicWrites -or $d.relationalIntegrity)){
 $checks+='Resolve transactional integrity before choosing SmartBox. A reporting database cannot guarantee atomic writes.'
}
if($storage -eq 'smartbox' -and $d.crossObjectReporting){$checks+='Choose independent methods, a protected projection or a SQL extension for cross-object reporting.'}
if($storage -ne 'smartbox'){$deps+="External record or reporting service ($storage), connection, grants and schema"}
if($access -eq 'roles'){$deps+='K2 role IDs, membership, effective access, record enforcement and workflow rights'}
if($access -in 'roles','owner' -and $storage -like 'smartbox*'){$deps+='Prove SmartBox restrictions and close raw writes or choose a trusted service'}
if($process -eq 'dynamic'){$deps+='Authorized insertion, ordered pending-stage resolver and workflow allowlist'}
if($docs -eq 'k2'){$deps+='K2 File storage, size policy and direct file authorization'}
if($docs -in 'sharepoint','custom'){
 $deps+=if($docs -eq 'sharepoint'){'Existing library SmartObject, site, library, runtime identity and library grants'}else{'DMS connector, credentials, stable IDs, versions and grants'}
 foreach($key in 'repository','connector','identity','upload','download','metadata','stableId','fileInput','fileOutput'){
  if(!([string]$d.documentBinding.$key).Trim()){$checks+="Map documentBinding.$key"}
 }
}
if($hostUI -ne 'k2'){
 $deps+="Embedded $hostUI host, frame policy, sign-in, deep links and host permissions"
 $hostUri=$null
 if(![uri]::TryCreate([string]$d.hostUrl,[UriKind]::Absolute,[ref]$hostUri) -or $hostUri.Scheme -ne 'https' -or $hostUri.UserInfo -or $hostUri.Query -or $hostUri.Fragment){$checks+='Specify an HTTPS hostUrl without query or fragment'}
}
if($portability -eq 'definitions-only' -and ($storage -ne 'smartbox' -or $hostUI -ne 'k2' -or $docs -in 'sharepoint','custom' -or $d.customCode -or $d.control -or 'gantt' -in $cap)){
 $checks+='Resolve external service, host, code or component dependencies before requesting a definitions-only package.'
}
if($concurrency -eq 'revision'){$deps+='Reject stale writes and reconcile repeated requests with a trusted, transactional revision check'}
$styled=$d.styleProfile -or $d.customCode
$custom='gantt' -in $cap -or $d.control
$waves=@('native')
if($styled){
 $waves+='style'
 if($portability -eq 'definitions-only' -or ($d.PSObject.Properties['customCode'] -and !$d.customCode)){
  $deps+='Native Style Profile colours only. Do not register a control or publish scripts.'
 }else{
  $deps+='For custom CSS or JS, include the unplaced control and profile explicitly, then verify the target K2 resource URLs.'
 }
}
if($custom){$waves+='control';$deps+='Control package, registration and Designer isolation test'}
$workspace=Choice workspace @('auto','personal','operations','pipeline') auto
if($workspace -eq 'auto'){
 $workspace=if('dashboard' -in $cap -and ('admin' -in $cap -or 'reports' -in $cap)){'operations'}elseif('stages' -in $cap -or 'worklist' -in $cap){'pipeline'}else{'personal'}
}
$switcher=Choice roleSwitcher @('off','superusers','roles') off
$languages=Choice languages @('en','en-ar') en
if($switcher -eq 'superusers' -and ($purpose -ne 'demo' -or $access -ne 'roles')){$checks+='Role preview requires an explicitly scoped role-based demo.'}
if($switcher -eq 'roles' -and ($purpose -ne 'demo' -or $access -ne 'roles' -or $storage -eq 'existing')){$checks+='Demo role switching requires a role-based demo with SmartBox or application-owned SQL records.'}
if($switcher -eq 'roles'){$deps+='demoPersonas in the data access contract, one operator account and a second real user for native access checks'}
if($switcher -eq 'roles' -and $storage -like 'smartbox*'){$deps+='The SmartBox role switcher filters the screens. Give the operator every business role and report native permissions separately.'}
if(($switcher -eq 'superusers' -or $languages -ne 'en') -and (!$styled -or $d.customCode -ne $true -or $portability -eq 'definitions-only')){$checks+='Interactive demo tools require approved packaged profile scripts.'}
$examples=@()
if($full){
 $gallery=Join-Path $PSScriptRoot '../assets/examples/gallery'
 foreach($sample in (Get-Content "$gallery/patterns.json" -Raw|ConvertFrom-Json)){
  if($sample.id -in 'personal','pipeline','operations' -or $sample.id -eq $architecture -or $sample.id -in 'decision','intake'){
   $examples+=[ordered]@{id=$sample.id;question=$sample.question;desktop=([uri](Resolve-Path "$gallery/$($sample.desktop)").Path).AbsoluteUri;phone=([uri](Resolve-Path "$gallery/$($sample.phone)").Path).AbsoluteUri}
  }
 }
}
$suggestions=@()
if($full -and $mode -eq 'guided'){
 if(!$d.workspace){$suggestions+="Who opens the app most often? Compare the $workspace concept with one other relevant layout."}
 if(!$d.languages){$suggestions+='Which languages and text directions are needed?'}
 if($purpose -eq 'demo' -and $access -eq 'roles' -and !$d.roleSwitcher){$suggestions+='Offer a Superusers-only layout selector, or roles to run every role from one account.'}
}
$wave=Choice wave $waves native
if($wave -ne 'native' -and !$d.nativeVerified){$checks+='Verify native wave first'}
if($wave -eq 'control' -and $styled -and !$d.styledVerified){$checks+='Verify styling before adding controls'}
if($scope -eq 'data' -and $wave -ne 'native'){throw 'Data-only delivery stops before UI waves.'}
if($scope -eq 'data' -and !$d.PSObject.Properties['futureApp']){$questions=@($questions|Where-Object key -eq futureApp)}
if($RequireReady -and ($questions.Count -or $checks.Count)){throw "Resolve design decisions first. $($questions.key -join ', ') $($checks -join ' ')"}
$recipes=@()
$remaining=@($waves|Select-Object -Skip ([array]::IndexOf($waves,$wave)+1))
if($scope -eq 'application'){
 $recipes+=@('Details','Edit')
 if('browse' -in $cap){$recipes+='Browse'}
 if('dashboard' -in $cap){$recipes+='Home'}
 if($process -ne 'none'){$recipes+=@('Intake','Task')}
 if('admin' -in $cap){$recipes+='Administration'}
 if('reports' -in $cap){$recipes+='Reporting'}
}
$result=[pscustomobject]@{
 scope=$scope;purpose=$purpose;discovery=$mode;concurrency=$concurrency;portability=$portability;architecture=$architecture;storage=$storage;documents=$docs;uiHost=$hostUI
 hybridDocuments=($docs -in 'sharepoint','custom' -or ($docs -eq 'k2' -and $storage -eq 'sql'))
 access=if($scope -ne 'component' -and !$d.PSObject.Properties['access']){'unresolved'}else{$access}
 presentationQuestions=$suggestions;workspace=$workspace;roleSwitcher=$switcher;languages=$languages;examples=$examples
 remainingWaves=$remaining;process=$process;capabilities=$cap;recipes=$recipes;waves=$waves;wave=$wave
 nextQuestions=@($questions|Select-Object -First 4);questions=$questions;pending=$checks;dependencies=$deps
 readyForGeneration=($questions.Count+$checks.Count -eq 0)
}
if($Json){$result|ConvertTo-Json -Depth 12}else{$result}
