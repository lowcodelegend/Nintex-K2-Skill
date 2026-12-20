#requires -Version 7.2
# Disposable, shared synthetic sandbox only. This recipe intentionally uses a single test coordinator.
[CmdletBinding()]
param([Parameter(Mandatory)][ValidatePattern('^[A-Z]{3,4}$')][string]$Code,
 [Parameter(Mandatory)][string]$Directory,[Parameter(Mandatory)][string]$EnvironmentName)
$ErrorActionPreference='Stop'
Set-StrictMode -Off
$profileData=& "$PSScriptRoot/k2env.ps1" show --name $EnvironmentName --summary --output json|ConvertFrom-Json
$envK2=$profileData.k2
if(!$profileData.lastValidatedUtc -or !$profileData.capabilities.workflowImporterSmartObjectId -or $envK2.host -notin 'localhost','127.0.0.1',$env:COMPUTERNAME){throw 'Requires a validated local sandbox and Workflow Importer.'}
$Code=$Code.ToUpperInvariant()
$spec=Get-Content "$PSScriptRoot/../assets/patterns/investigations.json" -Raw|ConvertFrom-Json
$spec.shortCode=$Code
$spec.owned=$false
$spec.applicationDesign.access='shared'
$spec.applicationDesign.concurrency='shared' # The single-writer coordinator is the only writer.
$spec.applicationDesign.documents='k2'
$spec.applicationDesign.uiHost='k2'
$spec.applicationDesign.purpose='demo'
$spec.applicationDesign.styleProfile=$false
$spec.applicationDesign.capabilities=@('browse','dashboard','documents','worklist','participants','adhoc','comments','history','sla','timeline')
$dir=$ExecutionContext.SessionState.Path.GetUnresolvedProviderPathFromPSPath($Directory)
$tmp=Join-Path ([IO.Path]::GetTempPath()) ('case-'+[guid]::NewGuid()+'.json')
try{
 $spec|ConvertTo-Json -Depth 30|Out-File -LiteralPath $tmp -NoClobber
 & "$PSScriptRoot/New-K2Pattern.ps1" -Brief $tmp -Directory $dir -WarningAction SilentlyContinue
}finally{if(Test-Path -LiteralPath $tmp){Remove-Item -LiteralPath $tmp}}
function Load-CaseFile($name){Get-Content -LiteralPath "$dir/$name.json" -Raw|ConvertFrom-Json}
function Write-CaseFile($name,$obj){$obj|ConvertTo-Json -Depth 50|Set-Content -LiteralPath "$dir/$name.json"}
$sol=Load-CaseFile solution
$data=Load-CaseFile data
$ui=Load-CaseFile forms
$access=Load-CaseFile k2-data-access
$k=[ordered]@{host=$envK2.host;port=$envK2.ManagementPort;securityLabel=$envK2.SecurityLabel;userName=$envK2.UserName;domain=$envK2.Domain;integrated=$envK2.IntegratedAuthentication;passwordEnvironmentVariable='K2_DEPLOYMENT_PASSWORD';workflowPort=$envK2.WorkflowPort;designerHost=$envK2.DesignerHost}
$actor=if($k.integrated){[Security.Principal.WindowsIdentity]::GetCurrent().Name}elseif($k.domain){"$($k.domain)\$($k.userName)"}else{$k.userName}
$principal=$k.securityLabel+':'+$actor
$data.k2=$k
$ui.k2=$k
$url=$profileData.urls.Runtime.TrimEnd('/')
$ui.verification.runtimeBaseUrl=$url
$sol.verification.runtimeBaseUrl=$url
# This fixture contains one synthetic record. No real file bytes, user identities or private records.
$access.objects=@(foreach($object in $data.smartObjects){
 @{name=$object.systemName;key=$object.properties[0].name;store='SmartBox';scope='all';boundary='Shared';operations=@(@{action='read';method='GetList';allow=@('Authenticated')})}
})
$access.roles=@()
$access.deferred=@()
foreach($v in $ui.application.views){$v.smartObject=$v.smartObject -replace '_Access$',''}
$report=Load-CaseFile report
$report.source=$Code+'_StageInstance'
$report.title='Stages by status'
$report.method='ByStatus'
$report.view="$Code.Stage summary"
Write-CaseFile report $report
$recipe=& "$PSScriptRoot/New-K2DashboardQuery.ps1" "$dir/report.json"|ConvertFrom-Json
$access|Add-Member reports @(@{name=$report.reportingObject;source=$report.source;sourceMethod='GetList';method=$report.method})
$ui.application.views+=@($recipe.view)
$sol.components|Add-Member reports @(@{manifest='report.json'})
$ui.application.forms[0].views=@("$Code.Application Header","$Code.Record List","$Code.Stage summary","$Code.StageInstance List")
$ui.application.forms+=@([pscustomobject]@{name="$Code.Activity";views=@("$Code.Application Header","$Code.Event List","$Code.Comment List","$Code.Participant List","$Code.Document List","$Code.TaskLink List");options=@('no-tabs');preFill=@{enabled=$false;disabledReason='Read-only timeline'}})
$category="$Code.Investigations WFs"
$workflows=@()
$stages=@()
foreach($key in 'Review','Advice','Close','Followup'){
 $name="$Code.$key"
 $workflows+=@{name=$name;manifest="$key.json";dependsOn=@('smartObjects','forms')}
 $stages+=@{key=$key;role='Fixture coordinator';workflow="$category\$name";onDemand=($key -in 'Advice','Followup')}
 $wf=@{schemaVersion=1;name=$name;k2=$k;application=@{rootCategoryPath=$sol.application.rootCategoryPath;workflowCategoryName=$category}
 workflow=@{name=$name;kind='stage-task';publish=$true;replaceExisting=$false;comment='Disposable case benchmark'
 stageTask=@{requestIdField='RequestId';outcomeField='StageOutcome'}
 userTask=@{name="$Code.Perform $key";assignees=@('$originator');instructions="Synthetic $key task";actions=@('Complete');notification=@{enabled=$false};formUrl="$url/Form/$Code.Home/"}}}
 Write-CaseFile $key $wf
 Write-CaseFile "$key-rights" @{k2=$k;viewParticipate=$true;startUser=$principal;process="$category\$name"}
}
$sol.components|Add-Member workflows $workflows
Write-CaseFile coordinator @{code=$Code;k2=$k;startUser=$principal;definitions=$stages;synthetic=$true}
Write-CaseFile solution $sol
Write-CaseFile data $data
Write-CaseFile forms $ui
Write-CaseFile k2-data-access $access
Write-CaseFile view-contracts @{views=@($ui.application.views|ForEach-Object {@{name=$_.name;source=$_.smartObject;method=$_.defaultListMethod;properties=$_.properties}})}
& "$PSScriptRoot/k2build.ps1" validate -Manifest "$dir/solution.json"
