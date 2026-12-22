#requires -Version 7.5
# Bind a specific local K2 profile to an accepted, agent-authored project. No app generator.
[CmdletBinding()]
param([Parameter(Mandatory)][ValidateSet('Plan','Deploy','Snapshot','Retire')][string]$Operation,
 [Parameter(Mandatory)][string]$Skills,[Parameter(Mandatory)][string]$Directory,
 [Parameter(Mandatory)][string]$EnvironmentName,[Parameter(Mandatory)][string]$Accounts,
 [switch]$Confirm,[switch]$UseSavedSignIn)
$ErrorActionPreference='Stop'
$ProgressPreference='SilentlyContinue'
$PSStyle.OutputRendering='PlainText'
if($Operation -ne 'Plan' -and !$Confirm){throw 'Confirm the live test or retirement first.'}
$b=(Resolve-Path -LiteralPath "$Skills/k2-builder/scripts").Path
$e="$b/k2env.ps1"
. "$b/application-environment.ps1"
$f=(Resolve-Path "$b/../../k2-smartforms/scripts").Path
function Read-Artifact($file){Get-Content -LiteralPath $file -Raw -Encoding utf8|ConvertFrom-Json}
function Invoke-Bound([string]$file,[string[]]$options){
 $global:LASTEXITCODE=0
 & $e invoke --name $EnvironmentName --command (Resolve-Path -LiteralPath $file).Path @options
 if($LASTEXITCODE){throw "Profile operation failed at $(Split-Path $file -Leaf)."}
}
function Save-Artifact($file,$value){$value|ConvertTo-Json -Depth 80|Out-File -LiteralPath $file -Encoding utf8 -NoClobber}
function Compare-Inventory($first,$current,$allowed=''){
 $a=Read-Artifact $first
 $z=Read-Artifact $current
 if($a.code -cne $z.code -or $a.root -cne $z.root -or !$a.artifacts.Count -or $a.artifacts.Count -ne $z.artifacts.Count){throw 'Project namespace or inventory changed.'}
 foreach($item in $a.artifacts){
  $other=@($z.artifacts|Where-Object {$_.name -ceq $item.name -and $_.kind -ceq $item.kind})
  if($other.Count -ne 1 -or $other[0].id -ne $item.id -or ($item.consumers -join ',') -ne ($other[0].consumers -join ',')){throw "Identity or consumers changed for $($item.name)."}
  if($item.name -cin @($allowed)){
   if([int]$other[0].version -le [int]$item.version){throw 'In-place update did not advance the expected version.'}
  }elseif($other[0].version -ne $item.version){throw "Unexpected version change at $($item.name)."}
 }
}
$dir=(Resolve-Path -LiteralPath $Directory).Path
$code=Split-Path $dir -Leaf
$box=(Resolve-Path "$Skills/k2-smartbox-smartobjects/scripts/k2smartbox.ps1").Path
$forms="$f/k2forms.ps1"
$wf=(Resolve-Path "$Skills/k2-workflows/scripts/k2wf.ps1").Path
$observe="$PSScriptRoot/observe.ps1"
$queries="$b/Invoke-K2SmartBoxQueries.ps1"
$methods="$b/Set-K2SmartBoxMethods.ps1"
$acl="$b/Set-K2RolePolicy.ps1"
$access="$b/k2access.ps1"
$identify="$b/Get-K2ApplicationIdentity.ps1"
$data="$dir/data.json"
$policy="$dir/policy.json"
$solution="$dir/solution.json"
$flow="$dir/workflow.json"
$ui="$dir/forms.json"
$ev="$dir/evidence"
$summary=Read-Artifact $solution
$name=$summary.name
$root=$summary.application.rootCategoryPath
$process="$name WFs\$((Read-Artifact $flow).workflow.name)"
if($code -cnotmatch '^[A-Z]{3,4}$' -or $code -in 'CPR','LON','RQB' -or $summary.shortCode -cne $code -or
 !$name.StartsWith("$code.") -or $root -cne "K2 Skills\$name" -or !$process.StartsWith("$name WFs\$code.")){
 throw 'Unexpected project or process scope.'
}
$actors=Get-Content -LiteralPath $Accounts -Raw -Encoding utf8|ConvertFrom-Json
$names=@($actors.owner,$actors.peer,$actors.engine)
if((($actors.PSObject.Properties.Name|Sort-Object) -join ',') -cne 'engine,owner,peer' -or
 @($names|Where-Object {$_ -isnot [string] -or $_ -notmatch '^[^:\s]+:[^:\r\n]+$' -or $_.Length -gt 256}).Count -or
 @($names|Sort-Object -Unique).Count -ne 3){throw 'Provide only distinct owner, peer and engine K2 identities.'}
$profileData=Invoke-TrialEnvironment show --name $EnvironmentName --summary --output json|ConvertFrom-Json
$envK2=$profileData.k2
$url=$profileData.urls.Runtime.TrimEnd('/')
if(!$profileData.lastValidatedUtc -or !$profileData.capabilities.workflowImporterSmartObjectId -or
 $envK2.host -notin 'localhost','127.0.0.1',$env:COMPUTERNAME -or $url -notmatch '^https://[^/?#@]+/Runtime$'){
 throw 'Validate the local K2 profile, HTTPS Runtime and workflow importer before binding.'
}
$k=[ordered]@{host=$envK2.host;port=$envK2.ManagementPort;securityLabel=$envK2.SecurityLabel;userName=$envK2.UserName
 domain=$envK2.Domain;integrated=$envK2.IntegratedAuthentication;passwordEnvironmentVariable='K2_DEPLOYMENT_PASSWORD'
 workflowPort=$envK2.WorkflowPort;designerHost=$envK2.DesignerHost}
$roles=[ordered]@{Claimants=$actors.owner;PolicyAdmins=$actors.owner;Managers=$actors.peer;Finance=$actors.peer;Engine=$actors.engine}
$env:K2_WORKFLOW_IMPORTER_SMARTOBJECT_ID=[guid]$profileData.capabilities.workflowImporterSmartObjectId
function Test-Done($id){Test-Path -LiteralPath "$ev/$id.ok.json"}
function Invoke-Stage([string]$id,[scriptblock]$action){
 $stage=[ordered]@{code=$code;action=$id;utc=[datetime]::UtcNow.ToString('o')}
 Save-Artifact "$ev/$id.start.json" $stage
 $watch=[Diagnostics.Stopwatch]::StartNew()
 Write-Host "STEP $id"
 $global:LASTEXITCODE=0
 try{
  & $action|Out-Host
  if($LASTEXITCODE){throw "Nonzero exit at $id"}
  $status='ok'
 }catch{$status='failed';throw}
 finally{
  $stage.seconds=[math]::Round($watch.Elapsed.TotalSeconds,4)
  $stage.status=$status
  Save-Artifact "$ev/$id.$status.json" $stage
 }
}
function Invoke-Observer($operationName){
 $argv=@($operationName,$data,$b)
 if($operationName -in 'Seed','Authorize','WithdrawTests'){$argv+='confirm'}
 Invoke-Bound $observe $argv
}
function Get-CurrentState {
 Invoke-Observer Inspect | ConvertFrom-Json -DateKind String
}
function Test-Ownership {
 $trial=Read-Artifact "$dir/trial.json"
 if($trial.process -cne $process -or $trial.kind -cne 'smartbox-project' -or $trial.code -cne $code -or !$trial.synthetic -or
    $trial.environment -cne $EnvironmentName -or $trial.roles.Count -ne 5 -or $trial.runtime -cne $url){throw 'Changed project or environment.'}
 foreach($role in $roles.Keys){
  $r=Read-Artifact "$dir/role-$role.json"
  if($r.role.name -cne "$code.$role" -or $r.role.Users.Count -ne 1 -or $r.role.Users[0] -ne $roles[$role]){
   throw 'Role or identity changed.'
  }
 }
 foreach($file in $flow,$ui,$data){
  $current=Read-Artifact $file
  if($current.application.rootCategoryPath -cne $root -or $current.k2.host -cne $k.host -or $current.k2.port -ne $k.port -or
     $current.k2.userName -ne $k.userName -or $current.k2.integrated -ne $k.integrated){throw 'Changed target.'}
 }
}
if($Operation -in 'Plan','Deploy'){
 [void][IO.Directory]::CreateDirectory($ev)
 Invoke-Stage bind {
  $status=@(Invoke-TrialEnvironment check-short-code --name $EnvironmentName --code $code --live)
  if($status -cnotcontains "Short code $code is available in environment '$EnvironmentName'."){throw 'Code is already in use.'}
  foreach($file in $data,$flow,$ui,$solution){
   $doc=Get-Content -LiteralPath $file -Raw -Encoding utf8 | ConvertFrom-Json -AsHashtable -DateKind String -Depth 65
   if($file -ne $solution){$doc['k2']=$k}
   if($file -in $ui,$solution){
    if(!$doc.verification){$doc['verification']=@{}}
    $doc.verification['runtimeBaseUrl']=$url
   }
   if($file -eq $flow){
    foreach($item in $doc.workflow.smartBoxFlow.steps){
     if($item.task){
      if(!$item.task.formUrl.StartsWith("https://localhost/Runtime/Form/$code.")){throw 'Unexpected task URL.'}
      $item.task.formUrl=$url+$item.task.formUrl.Substring('https://localhost/Runtime'.Length)
     }
    }
   }
   $doc|ConvertTo-Json -Depth 80|Set-Content -LiteralPath $file -Encoding utf8
  }
  foreach($role in $roles.Keys){
   Save-Artifact "$dir/role-$role.json" @{k2=$k;role=@{name="$code.$role";description="Managed by $name";Users=@($roles[$role])}}
  }
  Save-Artifact "$dir/rights.json" @{k2=$k;process=$process;startUser=$actors.owner;viewParticipate=$true}
  Save-Artifact "$dir/trial.json" @{code=$code;synthetic=$true;kind='smartbox-project';project=$name;roles=@($roles.Keys);process=$process
   environment=$EnvironmentName;runtime=$url}
  Test-Ownership
 }
 Invoke-Stage plan {
  & "$b/k2build.ps1" validate -Manifest $solution
  Invoke-Bound $forms @('validate','--manifest',$ui)
  Invoke-Bound $box @('plan','--manifest',$data)
  Invoke-Bound $wf @('plan',$flow)
 }
 if($Operation -eq 'Plan'){return}
 Save-Artifact "$ev/started.json" @{code=$code;utc=[datetime]::UtcNow.ToString('o')}
 Invoke-Stage reserve {
  Invoke-TrialEnvironment reserve-short-code --name $EnvironmentName --code $code --solution $name --root-category $root --manifest $solution --live --new-only
 }
 foreach($role in $roles.Keys){
  Invoke-Stage "bind-$role" {Invoke-Bound $access @('ensure-role',"$dir/role-$role.json",'confirm')}
 }
 Invoke-Stage policy { & "$b/New-K2SmartBoxPolicy.ps1" -Directory $dir }
 Invoke-Stage smartbox {Invoke-Bound $box @('deploy','--manifest',$data,'--confirm')}
 Invoke-Stage seed {Invoke-Observer Seed}
 Invoke-Stage restrict {Invoke-Bound $methods @('Apply',$data,'confirm')}
 Invoke-Stage grants { Invoke-Bound $methods @('Verify',$data) }
 Invoke-Stage query-plan {Invoke-Bound $queries @('Plan',$data)}
 Invoke-Stage queries {Invoke-Bound $queries @('Deploy',$data,'confirm')}
 Invoke-Stage read-data {
  Invoke-Bound $queries @('Verify',$data)
  Invoke-Bound $box @('verify','--manifest',$data)
 }
 Invoke-Stage forms-plan {Invoke-Bound $forms @('plan','--manifest',$ui)}
 Invoke-Stage forms {Invoke-Bound $forms @('deploy','--manifest',$ui,'--confirm')}
 Invoke-Stage identify {Invoke-Bound $identify @($ui,"$dir/deployed.json")}
 Invoke-Stage acl-plan {Invoke-Bound $acl @('Plan',$policy)}
 Invoke-Stage acl {Invoke-Bound $acl @('Apply',$policy,'confirm')}
 Invoke-Stage render {Invoke-Bound $wf @('render',$flow,'--output',"$dir/graph.json")}
 Invoke-Stage workflow {Invoke-Bound $wf @('deploy',$flow,'--confirm','--activate')}
 Invoke-Stage start {Invoke-Bound $access @('deploy',"$dir/rights.json",'confirm')}
 Invoke-Stage reporting {Invoke-Observer Authorize}
 Invoke-Stage read-security {
  Invoke-Bound $access @('verify',"$dir/rights.json")
  foreach($role in $roles.Keys){Invoke-Bound $access @('verify',"$dir/role-$role.json")}
  Invoke-Bound $acl @('Verify',$policy)
 }
 Invoke-Stage read-ui {
  Invoke-Bound $wf @('verify',$flow)
  Invoke-Bound $forms @('verify','--manifest',$ui)
  Invoke-Bound $identify @($ui,"$ev/inventory.json")
  Compare-Inventory "$dir/deployed.json" "$ev/inventory.json"
 }
 return
}
Test-Ownership
if(!(Test-Done reserve)){throw 'No completed reservation.'}
if($Operation -eq 'Snapshot'){
 if(!(Test-Done reporting)){throw 'No reporting identity.'}
 Invoke-Stage observe {
  Save-Artifact "$ev/state.json" (Get-CurrentState)
  Save-Artifact "$ev/history.json" (Invoke-Observer History|ConvertFrom-Json -DateKind String)
 }
 return
}

function Test-Began($id){Test-Path -LiteralPath "$ev/$id.start.json"}
function Get-CanonicalRows($items){
 foreach($r in $items){
  $row=[ordered]@{}
  foreach($n in $r.PSObject.Properties.Name|Sort-Object){
   $v=$r.$n
   $row[$n]=if($v -is [pscustomobject]){$v|Select-Object name,bytes,sha256}else{$v}
  }
  $row|ConvertTo-Json -Depth 5 -Compress
 }
}
function Invoke-Retirement([string]$id,[scriptblock]$action){
 if(Test-Done "retire-$id"){return}
 Invoke-Stage "retire-$id" $action
}
if(Test-Done retire-release){throw 'Already retired.'}
# Reconcile changes before removing any target. The operator must inspect uncertain SDK writes.
if((Test-Began forms) -and !(Test-Done forms) -and !(Test-Done retire-forms-reconciled)){
 # Confirm absence after an operator has reconciled a partial publish. Never replay it or
 # infer permission to delete a Form from its name. A failed plan leaves the data intact.
 if(!(Test-Path -LiteralPath "$ev/forms.failed.json") -or (Test-Began identify)){
  throw 'Inspect the interrupted Forms operation before retirement.'
 }
 $application=(Read-Artifact $ui).application
 $expected=@($application.views|ForEach-Object {"View: create $($_.name)"})+
           @($application.forms|ForEach-Object {"Form: create $($_.name)"})
 $actual=@(Invoke-Bound $forms @('plan','--manifest',$ui) |
  ForEach-Object {([string]$_).Trim()} | Where-Object {$_ -cmatch '^(View|Form): '})
 if(!$expected.Count -or $actual.Count -ne $expected.Count -or (Compare-Object $expected $actual -CaseSensitive)){
  throw 'Reconcile published UI identities, versions, checkouts and consumers before retirement.'
 }
 Invoke-Retirement forms-reconciled {Write-Host 'Confirmed every declared Form and View is absent.'}
}
foreach($id in 'smartbox','workflow','restrict','acl'){
 if((Test-Began $id) -and !(Test-Done $id)){throw "Reconcile the interrupted $id operation before proceeding."}
}
foreach($role in $roles.Keys){
 if((Test-Began "bind-$role") -and !(Test-Done "bind-$role")){throw 'Reconcile an interrupted role deployment.'}
 if((Test-Done "bind-$role") -and !(Test-Done "retire-$role")){
  Invoke-Bound $access @('verify',"$dir/role-$role.json")
 }
}
if((Test-Done smartbox) -and !(Test-Done retire-data)){
 Invoke-Bound $box @('verify','--manifest',$data)
 if(Test-Done seed){
  $state=Get-CurrentState
  $checkpoint=if(Test-Path -LiteralPath "$ev/state.json"){'state'}else{'seed'}
  $prior=Get-Content -LiteralPath "$ev/$checkpoint.json" -Raw -Encoding utf8|ConvertFrom-Json -DateKind String
  foreach($obj in (Read-Artifact $data).smartObjects){
   $key=$obj.systemName
   if($null -eq $state.tables.$key -or $null -eq $prior.tables.$key -or
      (Compare-Object @(Get-CanonicalRows $state.tables.$key) @(Get-CanonicalRows $prior.tables.$key))){
    throw 'Data changed after inspection. Reconcile activity before cleanup.'
   }
  }
 }else{throw 'An identity and seed receipt is required for cleanup.'}
}
if((Test-Done forms) -and !(Test-Done retire-forms)){
 $review="$ev/check-"+[guid]::NewGuid().ToString('N')+'.json'
 Invoke-Bound $identify @($ui,$review)
 Compare-Inventory "$dir/deployed.json" $review
 $inventory=Read-Artifact $review
 $owned=@($inventory.artifacts|Where-Object kind -eq Form|ForEach-Object id)
 foreach($item in $inventory.artifacts){
  if(@($item.consumers|Where-Object {$_ -and $_ -notin $owned}).Count){throw 'A View has an external consumer.'}
 }
}
if((Test-Done workflow) -and !(Test-Done retire-workflow)){
 Invoke-Bound $wf @('verify',$flow)
 if(Test-Done reporting){
  $current=Invoke-Observer History|ConvertFrom-Json -DateKind String
  if($current.instances.Count -or $current.active -or $current.work){
   $original=Get-Content -LiteralPath "$ev/history.json" -Raw -Encoding utf8|ConvertFrom-Json -DateKind String
   if($original.processSet -ne $current.processSet -or $current.instances.Count -ne $original.instances.Count -or
     @($current.instances|Where-Object {$_.number -notin $original.instances.number -or $_.origin -ne 'owner'}).Count){
    throw 'Unexpected workflow instance.'
   }
   if($current.active -or $current.work){Invoke-Retirement tasks {Invoke-Observer WithdrawTests}}
  }
 }
}
if(Test-Done acl){
 Invoke-Retirement access {
  Invoke-Bound $acl @('Verify',$policy)
  $undo="$dir/cleanup-policy.json"
  Copy-Item -LiteralPath $policy -Destination $undo
  Copy-Item -LiteralPath "$policy.acl.json" -Destination "$undo.acl.json"
  Invoke-Bound $acl @('Undo',$undo,'confirm')
 }
}
if(Test-Done workflow){Invoke-Retirement workflow {Invoke-Bound $wf @('cleanup',$flow,'--delete-deployed','--confirm')}}
if(Test-Done forms){Invoke-Retirement forms {Invoke-Bound $forms @('cleanup','--manifest',$ui,'--manifest-only','--confirm')}}
if(Test-Began queries){Invoke-Retirement queries {Invoke-Bound $queries @('Cleanup',$data,'confirm')}}
if(Test-Done restrict){Invoke-Retirement grants {Invoke-Bound $methods @('Undo',$data,'confirm')}}
if(Test-Done smartbox){
 Invoke-Retirement data {Invoke-Bound $box @('cleanup','--manifest',$data,'--delete-root-category','--confirm')}
}
foreach($role in $roles.Keys){
 if(Test-Done "bind-$role"){Invoke-Retirement $role {Invoke-Bound $access @('remove-role',"$dir/role-$role.json",'confirm')}}
}
Invoke-Retirement release {Release-TrialNamespace}
