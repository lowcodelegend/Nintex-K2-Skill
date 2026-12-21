#requires -Version 7.2
# Compose a dedicated SQL application. This script only writes new local source.
[CmdletBinding()]
param([Parameter(Mandatory)][string]$Brief,[Parameter(Mandatory)][string]$Directory,
 [Parameter(Mandatory)][string]$Accounts,[Parameter(Mandatory)][string]$EnvironmentName)
$ErrorActionPreference='Stop'
Set-StrictMode -Off
function Read-Document($file){Get-Content -LiteralPath $file -Raw -Encoding utf8|ConvertFrom-Json}
$spec=Read-Document $Brief
$privateRoster=Read-Document $Accounts
$code=$spec.shortCode
$title=$spec.title
$expense=$spec.pattern -ceq 'expense'
if($spec.pattern -cnotin 'expense','investigation' -or $code -cnotmatch '^[A-Z]{3,4}$' -or
 $title -cnotmatch '^[a-zA-Z][a-zA-Z0-9 -]{1,44}$'){throw 'Specify expense or investigation with a project code and simple title.'}
$p=& "$PSScriptRoot/Resolve-K2Application.ps1" -Design $spec.applicationDesign -RequireReady
$targetArch=if($expense){'process'}else{'case'}
$process=if($expense){'tracked'}else{'dynamic'}
if($p.scope -cne 'application' -or $p.architecture -cne $targetArch -or $p.process -cne $process -or $p.access -cne 'roles' -or
 $p.storage -cne 'sql' -or $p.documents -cne 'k2' -or $p.uiHost -cne 'k2' -or $p.wave -cne 'native'){
 throw 'This pattern requires its declared process, SQL records, K2 file methods, K2 host, role enforcement and a native first wave.'
}
if($spec.synthetic -isnot [bool] -or !$spec.synthetic -or $p.purpose -cne 'demo'){throw 'Use the synthetic trial only for a new demo. For production review role, calendar, delivery, upload and data policies.'}
$names=@($privateRoster.owner,$privateRoster.peer,$privateRoster.engine)
if(@($names|Where-Object {$_ -isnot [string] -or $_ -notmatch '^[^:\s]+:[^:\r\n]+$' -or $_.Length -gt 256}).Count -or
 @($names|Sort-Object -Unique).Count -ne 3){throw 'Choose two distinct Runtime subjects and the verified workflow execution identity. No passwords.'}
$profileData=& "$PSScriptRoot/k2env.ps1" show --name $EnvironmentName --summary --output json|ConvertFrom-Json
$envK2=$profileData.k2
$url=$profileData.urls.Runtime.TrimEnd('/')
if(!$profileData.lastValidatedUtc -or !$profileData.capabilities.workflowImporterSmartObjectId -or
 $envK2.host -notin 'localhost','127.0.0.1',$env:COMPUTERNAME -or $url -notmatch '^https://[^/?#@]+/Runtime$'){
 throw 'Validate the local K2 profile, HTTPS Runtime and workflow importer before generating.'
}
$k=[ordered]@{host=$envK2.host;port=$envK2.ManagementPort;securityLabel=$envK2.SecurityLabel;userName=$envK2.UserName
 domain=$envK2.Domain;integrated=$envK2.IntegratedAuthentication;passwordEnvironmentVariable='K2_DEPLOYMENT_PASSWORD'
 workflowPort=$envK2.WorkflowPort;designerHost=$envK2.DesignerHost}
$name="$code.$title"
$root="K2 Skills\$name"
$folder="$name WFs"
$processName="$code.Route work"
$currency=if($expense){$spec.currency}else{'NIL'}
$threshold=if($expense){[string]$spec.financeFrom}else{'0'}
if($currency -cnotmatch '^[A-Z]{3}$' -or $threshold -cnotmatch '^(0|[1-9][0-9]{0,7})(\.[0-9]{1,2})?$' -or
 $spec.requireDocument -isnot [bool]){throw 'Specify requireDocument as a Boolean and a three-letter currency and exact positive financeFrom threshold for claims.'}
$slots=@(& "$PSScriptRoot/Get-K2StagePlan.ps1" -Brief $spec)
$definitions=@(foreach($slot in $slots){
 $minimum=if($slot.key -ceq 'finance'){$threshold}else{'0'}
 $caption=$slot.caption.Replace("'","''")
 "(N'$caption','$($slot.role)',$($slot.position),$($slot.days),$([int]$slot.optional),$minimum)"
}) -join ','
$roleUsers=[ordered]@{Submitters=$privateRoster.owner;Reviewers=$privateRoster.peer;Managers=$privateRoster.owner;Engine=$privateRoster.engine}
$roles=[ordered]@{AccessOwn='Submitters';AccessReview='Reviewers';AccessManage='Managers'}
if($expense){$roles.AccessFinance='Finance';$roleUsers.Finance=$privateRoster.peer}
$logicalRoles=@($roles.Values)
$preview=$p.roleSwitcher -eq 'superusers'
if($preview){$roleUsers.Superusers=$privateRoster.owner}
$asset="$PSScriptRoot/../assets/records"
$operations=@()
$projections=@()
$settings=@()
$sources=@()
$sqlObjects=@()
$policy=[ordered]@{schemaVersion=1;code=$code;roles=@($roleUsers.Keys);objects=@();deferred=@()}
function Add-Endpoint([string]$key,[string]$identifier,[string]$method,[switch]$Parent){
 $system=$code+'_Core_'+$code+'_'+$key
 $procedure="$code-$key"
 $map=[ordered]@{}
 foreach($role in $roles.Keys){$map[$role]=$roles[$role]}
 if($preview -and $key -eq 'ChangeRecord'){$map.AccessPreview='Superusers'}
 if($key -eq 'Dispatch'){$map.AccessEngine='Engine'}
 $full=[ordered]@{}
 foreach($id in $map.Keys){$full[$id]="$code.$($map[$id])"}
 $item=[ordered]@{smartObject=$system;serviceObject=$procedure;method=$method;roles=$full}
 if($key -eq 'ChangeRecord'){$item.fileInputs=@('FileIn','SecondFileIn','ThirdFileIn');$item.fileOutputs=@('DownloadFile')}
 $script:operations+=$item
 $script:sources+=$procedure
 $script:settings+=@{smartObject=$system;method=$method;target='Caller';value='ConnectedUserFQN'}
 $script:sqlObjects+=@{schema=$code;name=$key;type='procedure'}
 $op=[ordered]@{method=$method;caller='Caller';action=if($method -eq 'List'){'read'}else{'update'};allow=$logicalRoles}
 if($key -eq 'Dispatch'){$op.allow=@('Workflow')}
 if($key -eq 'Templates'){$op.allow=@('Managers')}
 $o=[ordered]@{name=$system;serviceObject=$procedure;key=$identifier;store='SQL';scope='partition'
   partition='RecordVisibility';boundary='ProtectedService';nativeRoles=$map;operations=@($op)}
 if($Parent){$o.scope='parent';$o.Remove('partition');$o.parent=$code+'_Core_'+$code+'_Board';$o.foreignKey='Parent'}
 if($method -eq 'Execute'){
  $o.state='Status'
  $op.states=if($key -eq 'Dispatch'){@('Ready','Running','Cancelled')}else{@('New','Draft','Submitted','In progress','Changes requested','Approved','Closed','Cancelled','Rejected')}
 }
 $policy.objects+=@($o)
}
function Add-Projection($key,$id,$body,[string]$Argument,[switch]$Parent){
 Add-Endpoint $key $id List -Parent:$Parent
 if($Parent){$Argument='@Parent int=NULL'}
 $extra=if($Argument){', '+$Argument}else{''}
 $script:projections+=@"
CREATE PROCEDURE __APP__.$key @Caller nvarchar(256), __ROLES__$extra
AS
BEGIN
 SET NOCOUNT ON;
 __FLAGS__
 $body
END
GO
"@
}
Add-Endpoint ChangeRecord RecordKey Execute
Add-Endpoint Dispatch WorkId Execute
. "$asset/queries.ps1"
$finance=if($expense){'@AccessFinance'}else{"N'<values/>'"}
$flags=@'
DECLARE @own bit=__APP__.InRole(@Caller,@AccessOwn),@review bit=__APP__.InRole(@Caller,@AccessReview),
  @manage bit=__APP__.InRole(@Caller,@AccessManage),@finance bit=__APP__.InRole(@Caller,__FINANCE__);
'@
$vars=[ordered]@{KIND=$spec.pattern;CURRENCY=$currency;THRESHOLD=$threshold;RECEIPTS=[int]$spec.requireDocument;DEMO=1;DEFINITIONS=$definitions
 ROLES=(@($roles.Keys|ForEach-Object {"@$_ nvarchar(max)"}) -join ', ')
 MASKS=(@($roles.Keys|ForEach-Object {"CAST(N'<values/>' as nvarchar(16)) AS Mask$_"}) -join ', ')
 FLAGS=$flags;VISIBLE='__APP__.Visible(@Caller,@own,@review,@manage,@finance)';FINANCE=$finance;APP=$code}
function Read-Template([string]$file){Get-Content -Raw -LiteralPath "$asset/$file.sql" -Encoding utf8}
$command=(Read-Template change).Replace('__FILES__',(Read-Template files)).Replace('__ACTIONS__',(Read-Template actions)).Replace('__END__',(Read-Template result))
if($preview){
 $command=$command.Replace('__ROLES__','__ROLES__, @AccessPreview nvarchar(max)').Replace('__MASKS__',"__MASKS__, CAST(N'<values/>' as nvarchar(16)) AS MaskAccessPreview, __APP__.InRole(@Caller,@AccessPreview) AS CanSwitch")
}
$scriptText=@((Read-Template schema),(Read-Template security),$command,(Read-Template dispatch),($projections -join [Environment]::NewLine)) -join [Environment]::NewLine
foreach($key in $vars.Keys){$scriptText=$scriptText.Replace(('__'+$key+'__'),[string]$vars[$key])}
if($scriptText -match '__[A-Z]+__'){throw 'Unresolved SQL template variable.'}
$dir=$ExecutionContext.SessionState.Path.GetUnresolvedProviderPathFromPSPath($Directory)
if(Test-Path -LiteralPath $dir){throw 'Choose a fresh directory.'}
[void][IO.Directory]::CreateDirectory($dir)
function Save-File($file,$item){$item|ConvertTo-Json -Depth 70|Out-File -LiteralPath "$dir/$file.json" -NoClobber -Encoding utf8}
Save-File brief $spec
Save-File plan $p
Save-File 'k2-data-access' $policy
$trial=[ordered]@{code=$code;stages=$slots;kind=$spec.pattern;synthetic=$true;roles=@($roleUsers.Keys);process="$folder\$processName"}
if(!$expense){$trial.stageSamples=& "$PSScriptRoot/Get-K2StageSamples.ps1" -Stages $slots}
Save-File trial $trial
foreach($role in $roleUsers.Keys){
 Save-File "role-$role" @{k2=$k;role=@{name="$code.$role";description="Managed by $name";Users=@($roleUsers[$role])}}
}
Save-File rights @{k2=$k;process="$folder\$processName";startUser=$privateRoster.owner;viewParticipate=$true}
$base=[ordered]@{}
foreach($key in $k.Keys){$base[$key]=$k[$key]}
$base.serviceInstance=@{systemName="$code.Core";displayName="$code.Application Data";authenticationMode='service-account';useNativeSqlExecution=$true}
$base.smartObjects=@{protectedService=$true;nativeRoleMethods=$operations;systemValueMappings=$settings;createNew=$true;updateExisting=$false;deleteRemoved=$false}
Save-File data @{schemaVersion=1;name=$name;k2=$base;application=@{rootCategoryPath=$root};dataAccessManifest='k2-data-access.json'
 database=@{name=$name;createIfMissing=$true;server='localhost';integratedSecurity=$true;scripts=@('application.sql')}
 verification=@{smartObjectServiceObjects=$sources;smokeTestListMethods=$false;minimumGeneratedSmartObjects=$operations.Count;sqlObjects=$sqlObjects}}
$scriptText|Set-Content -LiteralPath "$dir/application.sql" -Encoding utf8
Save-File dispatch @{name=$processName;schemaVersion=1;k2=$k;application=@{rootCategoryPath=$root;workflowCategoryName=$folder};dataAccessManifest='k2-data-access.json'
 workflow=@{name=$processName;kind='dispatch';publish=$true;replaceExisting=$false;comment='Review current work and resolve the next authorized assignment.'
 dispatch=@{smartObject=($code+'_Core_'+$code+'_Dispatch');method='Execute'}
 userTask=@{name="$code.Review work";requestIdParameter='WorkId';assignees=@('$resolver');instructions='Open the task, record your decision and confirm.';actions=@('Confirm');notification=@{enabled=$false};formUrl="$url/Form/$code.Task/"}}}
Save-File solution @{schemaVersion=1;name=$name;shortCode=$code;application=@{rootCategoryPath=$root};applicationDesign=$spec.applicationDesign
 components=@{smartObjects=@{backend='sql';manifest='data.json'};forms=@{manifest='forms.json';dependsOn=@('smartObjects')};workflows=@(@{name=$processName;manifest='dispatch.json';dependsOn=@('smartObjects','forms')})}
 policies=@{dataModelComplexity='complex';modernForms=$true;versionFreeNames=$true;masterDetails=@();workflowEntries=@()};verification=@{runtimeBaseUrl=$url;scenarios=@()}}
foreach($component in 'data','dispatch'){
 $type=if($component -eq 'data'){'SQL'}else{'Workflow'}
 & "$PSScriptRoot/Test-K2DataAccess.ps1" -Path "$dir/k2-data-access.json" -Stage $type -Manifest "$dir/$component.json" -RequireResolved
}
"Generated $name with $($operations.Count) guarded methods. Review the local project before publication."
