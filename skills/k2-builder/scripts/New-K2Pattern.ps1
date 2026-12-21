#requires -Version 7.2
# Create-only native planning scaffold. No environment writes.
[CmdletBinding()]
param([Parameter(Mandatory)][string]$Brief,[Parameter(Mandatory)][string]$Directory,[string]$EnvironmentName)
$ErrorActionPreference='Stop'
Set-StrictMode -Off
$spec=Get-Content -LiteralPath $Brief -Raw|ConvertFrom-Json
$code=$spec.shortCode
$title=$spec.title
if($code -cnotmatch '^[A-Z]{3,4}$' -or $title -notmatch '^[\p{L}\d][\p{L}\d &-]{1,70}$'){throw 'Use a 3-4 letter code and simple project title.'}
$d=$spec.applicationDesign
$p=& "$PSScriptRoot/Resolve-K2Application.ps1" -Design $d
if($p.questions.Count){throw "Answer first: $($p.questions.key -join ', ')"}
if($p.access -eq 'roles' -and !$spec.roles.Count){throw 'List logical role suffixes in roles before generating the draft.'}
if($p.wave -ne 'native'){throw 'Start with a native scaffold.'}
if(Test-Path -LiteralPath $Directory){throw 'Use a fresh directory. Do not overwrite custom work.'}
$root="K2 Skills\$code.$title"
$cap=$p.capabilities
$openEdits='maintenance' -in $cap -and $p.purpose -eq 'demo' -and $p.access -eq 'shared' -and $spec.syntheticSharedEdits -is [bool] -and $spec.syntheticSharedEdits
if('maintenance' -in $cap -and $p.access -eq 'shared' -and !$openEdits){throw 'Define protected editing rights, or explicitly allow syntheticSharedEdits for a shared demo.'}
$objects=@()
$views=@()
$forms=@()
$contracts=@()
function Get-RegisterCaption([string]$name){
 $words=$name.Replace('_',' ') -creplace '([A-Z]+)([A-Z][a-z])','$1 $2' -creplace '([a-z0-9])([A-Z])','$1 $2'
 return (($words -split ' +'|Where-Object {$_}|ForEach-Object {
   if($_ -ceq 'Id'){'ID'}elseif($_ -cmatch '^[A-Z]{2,}$'){$_}else{$_.ToLowerInvariant()}
 }) -join ' ')
}
function PropertySpec($key,$type='Text'){
 $item=[ordered]@{name=$key;displayName=$key;type=$type}
 if($type -eq 'Text'){$item.maxLength=250}
 if($type -eq 'AutoNumber'){$item.key=$true}
 $item
}
function Add-Entity($noun,$fields){
 $id=$noun+'Id'
 $props=@((PropertySpec $id AutoNumber))
 foreach($entry in $fields){
  $parts=$entry.Split(':')
  if($parts[0] -cnotmatch '^[A-Za-z][A-Za-z0-9_]*$' -or $parts[0] -in $props.name -or $parts.Count -gt 2){throw "Invalid or duplicate $noun field."}
  $type=if($parts.Count -eq 2){$parts[1]}else{'Text'}
  if($type -cnotin 'Text','Number','Decimal','Guid','Memo','YesNo','Date','DateTime','File'){throw "Unsupported field type $type"}
  $props+=PropertySpec $parts[0] $type
 }
 $system=$code+'_'+$noun
 $script:objects+=@{systemName=$system;displayName="$code.$noun";properties=$props}
 if($p.scope -ne 'application'){return}
 $listName="$code.$noun List"
 $visible=@($props|Where-Object {$_.type -notin 'Memo','File' -and $_.name -notin 'OwnerFqn','ExternalId','Repository','WebUrl'}|ForEach-Object {$_.name})
 $script:views+=@{name=$listName;type='list';smartObject=$system;properties=$visible;methods=@();defaultListMethod='GetList';options=@('toolbar')}
 $script:contracts+=@{name=$listName;key=$id;source=$system;method='GetList';properties=$visible;parent=if('RecordId' -in $visible -and $noun -ne 'Record'){'RecordId'}else{$null}}
}
$fields=@('Title')+@($spec.fields|Where-Object {$_})
if($p.process -ne 'none' -or 'drafts' -in $cap){$fields+='Status'}
if($p.access -eq 'owner' -or $spec.owned){$fields+='OwnerFqn'}
if('sla' -in $cap){$fields+='DueAt:DateTime'}
Add-Entity Record $fields
$map=[ordered]@{
 lines=@('Line','RecordId:Number','Description','Amount:Decimal')
 comments=@('Comment','RecordId:Number','Body:Memo','AuthorFqn','CreatedAt:DateTime')
 history=@('Event','RecordId:Number','Action','ActorFqn','OccurredAt:DateTime','Outcome')
 participants=@('Participant','RecordId:Number','ParticipantFqn','Relationship')
 adhoc=@('TaskLink','RecordId:Number','ProcessId:Number','AssignedTo','DueAt:DateTime','Outcome')
}
foreach($entry in $map.GetEnumerator()){
 if($entry.Key -in $cap){Add-Entity $entry.Value[0] $entry.Value[1..($entry.Value.Length-1)]}
}
if($p.documents -ne 'none'){
 $docFields=@('RecordId:Number','FileName','Status','OperationId:Guid')
 if($p.documents -eq 'k2'){$docFields+='Content:File'}
 else{$docFields+=@('Repository','ExternalId','VersionToken','WebUrl:Memo')}
 Add-Entity Document $docFields
}
if($p.process -in 'configured','dynamic'){
 Add-Entity StageDefinition @('Label','Sequence:Number','WorkflowName','ResponsibleRole','TargetDays:Number','Optional:YesNo')
 Add-Entity StageInstance @('RecordId:Number','StageDefinitionId:Number','Label','Sequence:Number','WorkflowName','ResponsibleRole','Status','StartedAt:DateTime','DueAt:DateTime','CompletedAt:DateTime','Outcome','ProcessId:Number','OperationId:Guid')
}
if('timeline' -in $cap -and $p.process -notin 'configured','dynamic'){
 Add-Entity Schedule @('RecordId:Number','Label','StartDate:DateTime','EndDate:DateTime','Status')
}
$dir=New-Item -ItemType Directory -Path $Directory
function Save-Artifact($name,$value){$value|ConvertTo-Json -Depth 60|Set-Content -LiteralPath (Join-Path $dir.FullName $name) -Encoding utf8}
Save-Artifact 'brief.json' $spec
Save-Artifact 'plan.json' $p
Save-Artifact 'model.json' @{objects=$objects;storage=$p.storage;documents=$p.documents;uiHost=$p.uiHost}
if($p.storage -notin 'smartbox','smartbox-sql'){return}
$k=@{host='localhost';port=5555;integrated=$true;securityLabel='K2'}
$url='https://localhost/Runtime'
if($EnvironmentName){
 $profileData=& "$PSScriptRoot/k2env.ps1" show --name $EnvironmentName --summary --output json|ConvertFrom-Json
 $envK2=$profileData.k2
 if(!$profileData.lastValidatedUtc -or !$envK2.host -or !$profileData.urls.Runtime){throw 'Validate environment and Runtime URL first.'}
 $k=@{host=$envK2.host;port=$envK2.ManagementPort;securityLabel=$envK2.SecurityLabel;userName=$envK2.UserName;domain=$envK2.Domain;integrated=$envK2.IntegratedAuthentication;passwordEnvironmentVariable='K2_DEPLOYMENT_PASSWORD';workflowPort=$envK2.WorkflowPort;designerHost=$envK2.DesignerHost}
 $url=$profileData.urls.Runtime.TrimEnd('/')
}
$data=@{schemaVersion=1;name="$code.$title";k2=$k;application=@{rootCategoryPath=$root};deployment=@{updateExisting=$false};smartObjects=$objects;verification=@{smokeTestLists=$false}}
$components=@{smartObjects=@{backend='smartbox';manifest='data.json'}}
if($p.scope -eq 'application'){
 $header="$code.Application Header"
 $views+=@{name=$header;type='capture';smartObject=$objects[0].systemName;properties=@('Title');projectTitle=$title;methods=@();options=@()}
 $main=@("$code.Record List")
 if($p.uiHost -eq 'k2'){$main=@($header)+$main}else{$views=@($views|Where-Object name -ne $header)}
 $forms+=@{name="$code.Home";views=$main;options=@('no-tabs');preFill=@{enabled=$false;disabledReason='Browse only'}}
 $ui=@{name="$code.$title";k2=$k;verification=@{runtimeBaseUrl=$url};application=@{rootCategoryPath=$root;solutionCode=$code;theme='Lithium';debugTables=$true;checkIn=$true;initialization='server';views=$views;forms=$forms}}
 Save-Artifact 'view-contracts.json' @{views=$contracts}
 $components.forms=@{manifest='forms.json';dependsOn=@('smartObjects')}
 if('dashboard' -in $cap){
  $report=@{source=$objects[0].systemName;reportingObject=($code+'_Reporting');method='RecordCount';title='Records';output='Total';view="$code.Record Count";aggregate='COUNT'}
  if($spec.reportGroup){
   if($spec.reportGroup -isnot [string] -or $spec.reportGroup -cnotin $objects[0].properties.name){throw 'Unknown reportGroup.'}
   $report.group=$spec.reportGroup
   $report.title="Records by $(Get-RegisterCaption $spec.reportGroup)"
  }elseif('Status' -in $objects[0].properties.name){$report.group='Status'}
  Save-Artifact 'report.json' $report
 }
}
# Never advertise a draft with unscoped children or raw endpoints as deployable.
$standalone=$p.purpose -eq 'demo' -and $p.access -eq 'shared' -and $p.storage -eq 'smartbox' -and $p.process -eq 'none' -and $p.uiHost -eq 'k2' -and !$p.pending.Count -and !@($cap|Where-Object {$_ -notin 'browse','dashboard','search','maintenance'}).Count -and !$spec.owned
$data.dataAccessManifest='k2-data-access.json'
if($ui){$ui.dataAccessManifest=$data.dataAccessManifest;Save-Artifact 'forms.json' $ui}
Save-Artifact 'data.json' $data
$policy=@{schemaVersion=1;code=$code;roles=@();objects=@();deferred=@()}
if($standalone){
 if($ui){
  $landingForm=$ui.application.forms[0]
  $landingForm.viewTitles=@{"$code.Record List"='Records'}
  $landingForm.untitledViews=@{($header)='Shared application header contains its own title.'}
  $landingForm.viewSettings=@{("$code.Record List")=@{collapsible=$false};($header)=@{collapsible=$false}}
  $indexView=$ui.application.views|Where-Object name -ceq "$code.Record List"
  $summary=$null;$edit=$null
  if($report){$landingForm.viewTitles[$report.view]='Overview'}
 }
 if($report){
  $recipe=& "$PSScriptRoot/New-K2DashboardQuery.ps1" "$($dir.FullName)/report.json"|ConvertFrom-Json
  $ui.application.views+=@($recipe.view)
  $ui.application.forms[0].views+=@($recipe.view.name)
  $components.reports=@(@{manifest='report.json'})
  $policy.reports=@(@{name=$report.reportingObject;source=$report.source;sourceMethod='GetList';method=$report.method})
  $contracts+=@{name=$report.view;source=$report.reportingObject;method=$report.method;properties=$recipe.view.properties}
  Save-Artifact 'view-contracts.json' @{views=$contracts}
  Save-Artifact 'forms.json' $ui
 }
 $policy.objects+=@{name=$objects[0].systemName;key='RecordId';store='SmartBox';scope='all';boundary='Shared';operations=@(@{action='read';method='GetList';allow=@('Authenticated')})}
 if($openEdits -and $ui){
  $policy.syntheticSharedEdits=$true
  $policy.objects[0].boundary='OpenDemo'
  $ops=[ordered]@{Create='create';Load='read';Save='update';Delete='delete'}
  foreach($method in $ops.Keys){$policy.objects[0].operations+=@{action=$ops[$method];method=$method;allow=@('Authenticated')}}
  $fields=@($objects[0].properties.name)
  $required=@($spec.required|Where-Object {$_})
  if(!$required.Count){$required=@('Title')}
  if(@($required|Where-Object {$_ -cnotin $fields -or $_ -eq 'RecordId'}).Count){throw 'Unknown required field.'}
  $labels=@{RecordId='Record ID'}
  foreach($field in $fields[1..($fields.Count-1)]){$labels[$field]=($field -creplace '([a-z])([A-Z])','$1 $2')}
  $edit=@{name="$code.Edit record";type='capture';smartObject=$objects[0].systemName;properties=$fields
   requiredProperties=$required;readOnlyProperties=@('RecordId');propertyLabels=$labels
   validations=@(foreach($field in $required){@{property=$field;required=$true;message="Enter $($labels[$field])."}})
   methods=@($ops.Keys);options=@('editable','toolbar');semanticButtons=$true;recordEditorKey='RecordId';layoutColumns=4;responsive=$true}
  $ui.application.views+=@($edit)
  $landingForm.views=@($header,"$code.Record List",$edit.name)
  if($report -and !$report.group){$landingForm.views+=@($report.view)}
  $landingForm.viewTitles[$edit.name]='Record details'
  $landingForm.viewSettings[$edit.name]=@{collapsible=$false}
  $landingForm.behaviors=@('load-form-list-click','refresh-list-form-submit','refresh-list-form-load')
  $landingForm.preFill.disabledReason='Maintain one record at a time'
  $contracts+=@{name=$edit.name;key='RecordId';source=$edit.smartObject;methods=$edit.methods;properties=$fields}
  Save-Artifact 'view-contracts.json' @{views=$contracts}
 }
 # A read-only dashboard needs the same drill-through as an editable one.
 if($report -and $report.group){
  if($report.group -cnotin $indexView.properties -or $report.group -cnotin @($objects[0].properties|Where-Object type -ceq Text).name){
   throw 'Use a visible text field as the report group.'
  }
  $summary=@{name="$code.Group totals";type='list';smartObject=$report.reportingObject;properties=$recipe.view.properties;methods=@();defaultListMethod=$report.method;options=@()
   listSettings=@{filtering=$false;paging=$true;pageSize=10;multiSelect=$false}}
  $landingForm.viewSettings[$summary.name]=@{collapsible=$false}
  $ui.application.views+=@($summary)
  $contracts+=@{name=$summary.name;source=$summary.smartObject;method=$report.method;properties=$summary.properties}
  $landingForm.views=@($header,$report.view,$summary.name,$indexView.name)
  if($edit){$landingForm.views+=@($edit.name)}
  $landingForm.viewTitles[$summary.name]="Filter by $(Get-RegisterCaption $report.group)"
  $landingForm.connections=@(if($edit){
   foreach($method in 'Create','Save','Delete'){
    @{source=$edit.name;event=$method;actions=@(@{view=$report.view;method=$report.method;chart=$recipe.view.charts[0].name},@{view=$summary.name;method=$report.method})}
   }
  })
  $landingForm.connections+=@{source=$summary.name;event='ListClick';actions=@(@{view=$indexView.name;method='GetList';fields=@{($report.group)=$report.group}})}
 }
 if($ui){
  . "$PSScriptRoot/register-experience.ps1"
  Set-RegisterExperience $spec $ui.application $indexView $landingForm $edit $summary $objects[0].properties $cap
  ($contracts|Where-Object name -ceq $indexView.name).properties=$indexView.properties
  foreach($v in $ui.application.views|Where-Object {$_.name -cnotin $contracts.name -and !$_.projectTitle}){
   $contracts+=@{name=$v.name;key='RecordId';source=$v.smartObject;properties=$v.properties;method=$v.defaultListMethod;methods=$v.methods}
  }
  Save-Artifact 'view-contracts.json' @{views=$contracts}
  Save-Artifact 'forms.json' $ui
 }
}else{
 $policy.deferred=@('Finish application-specific access, methods, parent filters, integration and workflow contracts')
 $policy.roles=@($spec.roles|Where-Object {$_})
 foreach($o in $objects){
  $rootRecord=$o.systemName -eq ($code+'_Record')
  $child=!$rootRecord -and 'RecordId' -in $o.properties.name
  $scope=if($child){'parent'}elseif($rootRecord -and 'OwnerFqn' -in $o.properties.name){'owner'}else{'all'}
  $allowed=if($p.access -eq 'roles'){$policy.roles}elseif($scope -eq 'owner' -or ($child -and $p.access -eq 'owner')){'Owner'}else{'Authenticated'}
  if($p.access -eq 'shared' -and $scope -eq 'all'){
   $policy.objects+=@{name=$o.systemName;key=$o.properties[0].name;store='SmartBox';scope='all';boundary='Shared';operations=@(@{action='read';method='GetList';allow=@('Authenticated')})}
   continue
  }
  $entry=[ordered]@{name=$o.systemName;key=$o.properties[0].name;store='SmartBox';scope=$scope;boundary='ProtectedService';facade=($o.systemName+'_Access');operations=@(@{action='read';method='GetList';caller='Caller';allow=@($allowed)})}
  if($child){$entry.parent=$code+'_Record';$entry.foreignKey='RecordId'}
  if($scope -eq 'owner'){$entry.owner='OwnerFqn'}
  if('Status' -in $o.properties.name){$entry.state='Status'}
  $policy.objects+=$entry
 }
 if($ui){
  $protected=@($policy.objects|Where-Object {$_.facade}|ForEach-Object {$_.name})
  foreach($v in $ui.application.views){if($v.smartObject -in $protected){$v.smartObject+='_Access'}}
  foreach($contract in $contracts){if($contract.source -in $protected){$contract.source+='_Access'}}
  Save-Artifact 'forms.json' $ui
  Save-Artifact 'view-contracts.json' @{views=$contracts}
  if($report -and $report.source -in $protected){$report.source+='_Access';Save-Artifact 'report.json' $report}
 }
}
Save-Artifact 'k2-data-access.json' $policy
$solution=@{schemaVersion=1;shortCode=$code;name="$code.$title";application=@{rootCategoryPath=$root};components=$components;applicationDesign=$d;policies=@{dataModelComplexity='small';modernForms=$true;versionFreeNames=$true;masterDetails=@();workflowEntries=@()};verification=@{runtimeBaseUrl=$url;scenarios=@()}}
Save-Artifact 'solution.json' $solution
if($standalone -and $openEdits){
 $samples=& "$PSScriptRoot/Get-K2RegisterSamples.ps1" -Brief $spec
 Save-Artifact 'trial.json' @{code=$code;synthetic=$true;kind='register';samples=$samples}
}
if(!$standalone){Write-Warning 'Draft only. Complete data access, views, workflows and integration before deployment.'}
