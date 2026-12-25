#requires -Version 7.2
# Prepare K2 definitions for a fresh two-account SmartBox pilot. No server writes.
[CmdletBinding()]
param([Parameter(Mandatory)][string]$Brief,[Parameter(Mandatory)][string]$Directory,
 [Parameter(Mandatory)][string]$Accounts,[Parameter(Mandatory)][string]$EnvironmentName)
$ErrorActionPreference='Stop'
Set-StrictMode -Off
$dir=$ExecutionContext.SessionState.Path.GetUnresolvedProviderPathFromPSPath($Directory)
if(Test-Path -LiteralPath $dir){throw 'Generate to a fresh local folder.'}
$d=& "$PSScriptRoot/Resolve-K2SmartBoxClaims.ps1" -Brief $Brief
$spec=$d.spec
$matrix=$d.matrix
$code=$spec.shortCode
$name="$code.$($spec.title)"
$root="K2 Skills\$name"
$folder="$name WFs"
$processName="$code.Review expenses"
$process="$folder\$processName"
$actors=Get-Content -LiteralPath $Accounts -Raw -Encoding utf8|ConvertFrom-Json
$names=@($actors.owner,$actors.peer,$actors.engine)
if((($actors.PSObject.Properties.Name|Sort-Object) -join ',') -cne 'engine,owner,peer' -or
 @($names|Where-Object {$_ -isnot [string] -or $_ -notmatch '^[^:\s]+:[^:\r\n]+$' -or $_.Length -gt 256}).Count -or
 @($names|Sort-Object -Unique).Count -ne 3){throw 'Provide only distinct owner, peer and engine K2 identities.'}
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
$roles=[ordered]@{Claimants=$actors.owner;PolicyAdmins=$actors.owner;Managers=$actors.peer;Finance=$actors.peer;Engine=$actors.engine}
$art="$PSScriptRoot/../assets/expenses"
$methods=$spec.methods
[void][IO.Directory]::CreateDirectory($dir)
function Write-Project($file,$content){
 $content|ConvertTo-Json -Depth 45|Out-File -LiteralPath "$dir/$file.json" -Encoding utf8 -NoClobber
}
Write-Project brief $spec
Write-Project discovery @{waves=@('native');storage=$d.storage;access='roles';documents='k2';synthetic=$true;code=$code;scope='single claimant'}
foreach($role in $roles.Keys){Write-Project "role-$role" @{k2=$k;role=@{name="$code.$role";description="Managed by $name";Users=@($roles[$role])}}}
Write-Project rights @{k2=$k;process=$process;startUser=$actors.owner;viewParticipate=$true}
$objects=@()
$contracts=@()
$properties=@{}
$allReaders='Claimants Managers Finance Engine'
$writers='Claimants'
function Add-Box($noun,$key,$model,$extras,[string]$readers,[string]$create,[string]$edit='',[string]$remove=''){
 $values=[ordered]@{}
 if($model){foreach($p in $model.PSObject.Properties){$values[$p.Name]=$p.Value}}
 foreach($field in $extras.Keys){$values.Add($field,$extras[$field])}
 $props=@(foreach($field in (@($key)+@($values.Keys|Where-Object {$_ -ne $key}))){
  $type=$values[$field]
  $display=$field -creplace '([a-z])([A-Z])','$1 $2'
  $prop=[ordered]@{name=$field;displayName=$display;type=$type;key=($field -ceq $key)}
  if($type -eq 'Text'){$prop.maxLength=if($field -eq $key){60}else{250}}
  $prop
 })
 $sys=$code+'_'+$noun
 $script:objects+=@{systemName=$sys;displayName="$code.$noun";properties=$props}
 $script:properties[$noun]=@($props.name)
 $map=[ordered]@{GetList=$readers;Load=$readers;Create=$create;Save=$edit;Delete=$remove}
 $op=@(foreach($m in $map.Keys){
  if($map[$m]){@{method=$m;action=(@{Load='read';GetList='read';Create='create';Save='update';Delete='delete'})[$m];allow=@($map[$m].Split(' '))}}
 })
 $script:contracts+=@{name=$sys;key=$key;store='SmartBox';boundary='SmartBoxMethods';scope='all';operations=$op}
}
# Raw drafts and their receipts never need reviewer permissions. Reviewers see frozen rounds.
Add-Box Claim ClaimId $spec.model.Claim @{CanSubmit='YesNo'} 'Claimants Engine' $writers $writers
Add-Box Line LineId $spec.model.Line @{} 'Claimants Engine' $writers $writers $writers
# Claimants read the categories for the expense list. Only policy admins can change them.
Add-Box Policy Category $spec.model.Policy @{ManagerRule='Text'} 'Claimants PolicyAdmins Engine' '' 'PolicyAdmins'
Add-Box Change ChangeId $null ([ordered]@{ChangeId='AutoNumber';Category='Text';BeforeLimit='Decimal';AfterLimit='Decimal';Reason='Text'}) 'PolicyAdmins' 'PolicyAdmins'
Add-Box Ticket ClaimId $null @{ClaimId='Number';Purpose='Text'} 'Claimants Engine' 'Claimants'
$summaryFields=[ordered]@{RoundId='Number';Purpose='Text';CostCentre='Text';Claimant='Text';Basis='Text';ReviewBy='Date'}
Add-Box Review ClaimId $spec.model.Review $summaryFields $allReaders 'Engine' 'Engine'
Add-Box Round RoundId $null @{RoundId='AutoNumber';ClaimId='Number';ProcessId='Number'} $allReaders 'Engine'
Add-Box Entry EntryId $null ([ordered]@{EntryId='AutoNumber';RoundId='Number';ClaimId='Number';LineId='Number';ExpenseDate='Date';Category='Text';Description='Text';Amount='Decimal';Receipt='File'}) $allReaders 'Engine'
$limits=[ordered]@{RoundId='Number';ClaimId='Number';Total='Decimal';OverallFrom='Decimal';Basis='Text';NeedsFinance='YesNo'}
foreach($row in $matrix.rows){$limits['Limit'+$row.id]='Decimal';$limits['Sum'+$row.id]='Decimal'}
Add-Box Route RoundId $null $limits $allReaders 'Engine'
Add-Box Question QuestionId $null @{QuestionId='AutoNumber';RoundId='Number';ClaimId='Number';LineId='Number';Stage='Text';Body='Text'} $allReaders 'Managers Finance'
Add-Box Reply ReplyId $null @{ReplyId='AutoNumber';RoundId='Number';ClaimId='Number';Body='Text'} $allReaders 'Claimants'
Add-Box Posting ClaimId $null @{ClaimId='Number';FileName='Text';Total='Decimal';Net='Decimal';VAT='Decimal';DueOn='Date';CompletedOn='Date'} 'Finance Engine' 'Engine'
Write-Project data @{schemaVersion=1;name=$name;k2=$k;dataAccessManifest='k2-data-access.json';application=@{rootCategoryPath=$root}
 deployment=@{updateExisting=$false};smartObjects=$objects;verification=@{smokeTestLists=$false}}
. "$art/queries.ps1"
$reports=@(foreach($query in $queries){@{source=$query.source;name=$query.name;method=$query.method;sourceMethod=$methods.list}})
Write-Project k2-data-access @{schemaVersion=1;code=$code;roles=@($roles.Keys);singleClaimantPilot=$true;objects=$contracts;reports=$reports}
Write-Project queries @{code=$code;queries=$queries}
function New-Task($form,$actor,$actions,$instructions){
 @{name="$code.$form";requestIdParameter='WorkId';assignees=@($actor);instructions=$instructions;actions=$actions;notification=@{enabled=$false};formUrl="$url/Form/$code.$form/"}
}
$tasks=[ordered]@{
 manager=(New-Task Manager ('$role:'+$code+'.Managers') @('Approve','Query','Decline') "Check the claim within $($spec.workflow.managerDays) working days.")
 finance=(New-Task Finance ('$role:'+$code+'.Finance') @('Approve','Query','Decline') "Check the receipts and totals within $($spec.workflow.financeDays) working days.")
 correction=(New-Task Correction $spec.workflow.correction @('Respond','Withdraw') 'Correct the item, then reply or withdraw this claim.')
}
Write-Project routing @{schemaVersion=1;name=$processName;k2=$k;application=@{rootCategoryPath=$root;workflowCategoryName=$folder};dataAccessManifest='k2-data-access.json'
 workflow=@{name=$processName;kind='smartbox-review';publish=$true;replaceExisting=$false;comment='Review a frozen round of an expense claim.'
 smartBoxReview=@{code=$code;categories=@($matrix.rows.category);ceiling=$spec.financeFrom;manager=$tasks.manager;finance=$tasks.finance;correction=$tasks.correction}}}
Write-Project trial @{code=$code;synthetic=$true;kind=$d.kind;roles=@($roles.Keys);process=$process;matrix=$matrix}
. "$art/forms.ps1"
Write-Project solution @{schemaVersion=1;name=$name;shortCode=$code;application=@{rootCategoryPath=$root}
 components=@{smartObjects=@{backend='smartbox';manifest='data.json'};forms=@{manifest='forms.json';dependsOn=@('smartObjects')};workflows=@(@{name=$processName;manifest='routing.json';dependsOn=@('smartObjects','forms')})}
 policies=@{dataModelComplexity='complex';modernForms=$true;versionFreeNames=$true;masterDetails=@();workflowEntries=@()};verification=@{runtimeBaseUrl=$url;scenarios=@()}}
foreach($component in 'data','forms','routing'){
 $stage=(@{data='SmartBox';forms='Forms';routing='Workflow'})[$component]
 & "$PSScriptRoot/Test-K2DataAccess.ps1" -Path "$dir/k2-data-access.json" -Stage $stage -Manifest "$dir/$component.json" -RequireResolved
}
