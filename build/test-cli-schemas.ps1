#requires -Version 7.5
# Offline contract, lookup and regression checks. No K2 profile or project credentials.
[CmdletBinding()]
param([string]$Skills=(Join-Path $PSScriptRoot '../skills'))
$ErrorActionPreference='Stop'
$root=(Resolve-Path -LiteralPath $Skills).Path
$scripts=Join-Path $root 'k2-builder/scripts'
$lookup="$scripts/k2schema.ps1"
. "$scripts/manifest-contracts.ps1"
$files=@(Get-ChildItem -Path "$root/k2-*/assets/schemas/*.schema.json" -File)
if(Compare-Object @($K2SchemaOwners.psbase.Keys) @($files|ForEach-Object {$_.Name -replace '\.schema\.json$',''}) -CaseSensitive){
 throw 'The installed CLI inventory and generated contracts disagree.'
}
# Use the local Draft 2020-12 meta-schema included with Test-Json. No HTTP lookups.
$null=Test-Json -Json '{}' -Schema '{}'
$draft=[Json.Schema.MetaSchemas]::Draft202012
if(!$draft -or $draft.Evaluate([System.Text.Json.Nodes.JsonNode]::Parse('{"type":"invalid"}')).IsValid){
 throw 'Expected a working offline Draft 2020-12 meta-schema.'
}
function Test-Sample($cli,$path){
 $result=& "$scripts/Test-K2ManifestSchema.ps1" -Cli $cli -Manifest $path
 if(!$result.valid){throw "$cli sample failed at $path. $($result.issues|ConvertTo-Json -Compress)"}
}
$diskSamples=@{}
foreach($file in $files){
 $name=$file.Name -replace '\.schema\.json$',''
 if($file.FullName -ine (Resolve-Path -LiteralPath (Get-K2ContractFile $name)).Path){throw "Wrong owner for $name"}
 $node=[System.Text.Json.Nodes.JsonNode]::Parse((Get-Content -LiteralPath $file.FullName -Raw -Encoding utf8))
 if(!$draft.Evaluate($node).IsValid){throw "Invalid Draft 2020-12 schema for $name"}
 $model=& $lookup $name -Json|ConvertFrom-Json -AsHashtable
 if(!$model['fields']){throw "No root fields for $name"}
}
foreach($dir in Get-ChildItem -LiteralPath $root -Directory -Filter 'k2-*'){
 $assets=Join-Path $dir.FullName 'assets'
 if(!(Test-Path -LiteralPath $assets)){continue}
 foreach($file in Get-ChildItem -LiteralPath $assets -Recurse -File -Filter '*.json'){
  if($file.FullName -match '[\\/](schemas|node_modules)[\\/]'){continue}
  $spec=Get-Content -Raw -LiteralPath $file.FullName|ConvertFrom-Json -AsHashtable -DateKind String
  if($spec -isnot [Collections.IDictionary]){continue}
  $cli=if($spec.database){'k2sql'}
   elseif($spec.application -and $spec.components){'k2build'}
   elseif($spec.workflow -and $spec.k2){'k2wf'}
   elseif($spec.smartObjects -and $spec.k2){'k2smartbox'}
   elseif($spec.application -and $spec.k2){'k2forms'}
   elseif($spec.styleProfile -and $spec.k2){'k2style'}
   elseif($spec.tagName){'k2controls'}
   elseif($spec.roles -and $spec.objects){'data-access'}
   elseif($spec.serviceInstance -and $spec.script){'k2jssp'}
   elseif($spec.serviceInstance -and $spec.serviceType){'k2broker'}
   elseif($spec.deployment -and $spec.package){'k2package'}
   else{''}
  if(!$cli){continue}
  Test-Sample $cli $file.FullName
  $diskSamples[$cli]++
 }
}
if(@($K2SchemaOwners.psbase.Keys|Where-Object {$_ -ne 'queries' -and !$diskSamples[$_]}).Count){throw 'Missing CLI sample coverage.'}
function Assert-Lookup($cli,$at,$expected){
 $short=& $lookup $cli $at
 if(!$short.Contains($expected) -or $short.Length -gt 3000){throw "Check lookup $cli / $at."}
}
Assert-Lookup k2forms 'application.views[0].commandPanel.rows[].cells.kind' 'FilePostBack|DropDown'
Assert-Lookup k2forms 'SmartBoxStep.method' 'Load|Create|Save|Delete'
Assert-Lookup k2forms 'SmartBoxStep.inputs' 'minProperties=1'
Assert-Lookup k2forms 'View.defaultListMethod' 'SmartBox typically uses GetList'
Assert-Lookup k2forms 'ViewCall.method' 'exact defaultListMethod'
Assert-Lookup k2forms 'ViewCall.filterParameter' 'blank or opening literal'
Assert-Lookup k2forms 'CommandRule.confirm' 'workflow task button with decision'
Assert-Lookup k2forms 'CommandRule.decision' 'Approve|Query|Decline|Respond|Withdraw'
Assert-Lookup k2wf 'UserTaskSettings' '*instructions'
Assert-Lookup k2wf 'BoxStep.outputs' 'zero loop iterations'
Assert-Lookup k2wf 'BoxStep.inputs' '|#[^;\x00-\x1F]{0,200}'
Assert-Lookup k2wf 'BoxStep.call' '\.(Create|Load|Save|List)'
Assert-Lookup k2wf 'BoxStep.routes' 'maxProperties=8'
Assert-Lookup k2wf 'UserTaskSettings.notification' 'enabled=false'
Assert-Lookup k2wf 'UserTaskSettings.notification.enabled' 'enabled=false'
Assert-Lookup k2forms 'PanelControl.kind' '(required)'
foreach($name in 'CommandPanel','PanelRow','PanelControl.kind'){
 if((& $lookup k2forms "types.$name" -Json) -cne (& $lookup k2forms $name -Json)){
  throw 'Qualified type must resolve to exactly the same definition.'
 }
}
foreach($name in 'Form','View'){
 if((& $lookup k2forms "$name.name" -Json) -cne (& $lookup k2forms "$($name)Definition.name" -Json)){
  throw 'Short type selectors must resolve to the canonical name.'
 }
}
$pair=& $lookup k2forms PanelControl.kind,PanelControl.style -Json | ConvertFrom-Json
if($pair.Count -ne 2 -or $pair[0].at -cne 'PanelControl.kind' -or !$pair[0].isRequired -or
   $pair[1].at -cne 'PanelControl.style' -or $pair[1].isRequired){throw 'Wrong grouped lookup.'}
$one=& $lookup k2forms PanelControl.kind -Json
if(!$one.StartsWith('{')){throw 'Single lookup must return a JSON object.'}
foreach($bad in 'PanelControl.kind,,types','root,root,root,root,root,root,root,root,root','types,../files','types.application','types.Panelrow',('root,'+'a'*196)){
 $rejected=$false
 try{$null=& $lookup k2forms $bad}catch{$rejected=$true}
 if(!$rejected){throw 'Unexpected selector group was accepted.'}
}
$batch='SmartObjectDefinition,SmartObjectDefinition.properties,ApplicationOptions,DeploymentOptions,VerificationOptions'
$answers=& $lookup k2smartbox $batch -Json|ConvertFrom-Json
if($answers.Count -ne 5 -or $answers[-1].at -cne 'VerificationOptions'){throw 'Lost a batched SmartBox question.'}
foreach($item in @(@('k2wf','smartBoxFlow.steps','root.workflow.smartBoxFlow'),@('k2forms','forms','root.application.forms'),
                   @('data-access','Operation','root.objects.operations'),@('k2wf','TaskSettings','UserTaskSettings'))){
 $message=''
 try{$null=& $lookup $item[0] $item[1]}catch{$message=$_.Exception.Message}
 if(!$message.StartsWith('Unknown field on root.') -or !$message.Contains($item[2])){throw "Missing declared selector for $($item[1]). $message"}
 $null=& $lookup $item[0] $item[2]
}
Assert-Lookup k2forms 'ViewChartDefinition' 'Omit on GenericChart.'
Assert-Lookup k2forms 'ViewChartDefinition.height' 'minimum=180 maximum=800'
Assert-Lookup k2forms 'ViewChartDefinition.valueDecimals' 'minimum=0 maximum=4'
Assert-Lookup data-access 'objects' 'inherited row authorization'
foreach($pair in @(@('kind',$true),@('readOnly',$false))){
 $leaf=& $lookup k2forms "PanelControl.$($pair[0])" -Json|ConvertFrom-Json -AsHashtable
 if($leaf.isRequired -isnot [bool] -or $leaf.isRequired -ne $pair[1]){throw 'Lost required/optional field information.'}
}
Assert-Lookup k2sql 'approvalMatrices.rules' '*stage integer minimum=1'
Assert-Lookup k2sql 'k2.serviceInstance.authenticationMode' 'service-account|impersonate|static'
Assert-Lookup data-access 'objects.scope' 'all|owner|parent|partition'
Assert-Lookup k2forms 'ViewDefinition.options' 'labels-left'
Assert-Lookup k2forms 'ViewDefinition.projectLinks' 'minProperties=1 maxProperties=6'
Assert-Lookup k2wf 'workflow.smartBoxFlow.steps' '[BoxStep] minItems=1 maxItems=120'
Assert-Lookup k2wf 'BoxStep.label' 'pattern=^(?:[A-Za-z0-9][A-Za-z0-9 ._()-]{0,78})$'
Assert-Lookup k2wf 'BoxStep.id' 'pattern=^(?:[A-Za-z][A-Za-z0-9_]{0,47})$'
Assert-Lookup k2forms 'PanelControl.choices' '[string]'
Assert-Lookup queries 'queries' '[Query] maxItems=64'
$info=& $lookup k2wf workflow.smartBoxFlow.steps -Json|ConvertFrom-Json
if(!$info.fields.task -or $info.collection -notlike '*maxItems=120' -or $info.model -cne 'BoxStep'){
 throw 'Missing array metadata or nested type details.'
}
Assert-Lookup k2style 'styleProfile.previewFormId' 'string|null'
Assert-Lookup k2smartbox 'smartObjects.properties.systemValue' 'ConnectedUserFQN'
Assert-Lookup data-access 'objects.operations.action' 'read|create|update|delete|approve'
Assert-Lookup data-access 'objects.0.operations.3.action' 'read|create|update|delete|approve'
Assert-Lookup data-access 'objects.items.operations' 'read|create|update|delete|approve'
Assert-Lookup k2forms 'application.views.0.commandPanel.rows[1].cells.0.kind' 'FilePostBack|DropDown'
Assert-Lookup k2forms 'application.forms.viewSettings.ViewInstanceSettings' 'collapsible boolean|null'
Assert-Lookup k2forms 'application.forms.viewSettings.collapsed' 'boolean|null'
$advice=''
try{$null=& $lookup k2forms 'application.forms.FormDefinition.connections.ViewCall'}catch{$advice=$_.Exception.Message}
if(!$advice.Contains('application.forms.connections.actions') -or !$advice.Contains('ViewCall alone')){
 throw 'An incorrect child type must still fail and identify the actual member.'
}
Assert-Lookup k2forms 'application.views.ViewDefinition.commandPanel.CommandPanel.rows' 'PanelRow'
foreach($pair in @(@('application.views','ViewDefinition'),@('application.forms','FormDefinition'))){
 $plain=& $lookup k2forms $pair[0] -Json
 $qualified=& $lookup k2forms "$($pair[0]).$($pair[1])" -Json
 if($plain -cne $qualified){throw 'A copied type name changed the contract.'}
}
foreach($bad in 'application.forms.ViewDefinition','application.views.ViewDefinition.ViewDefinition',
               'application.forms.viewSettings.WrongType','application.forms.viewSettings.someKey.collapsed'){
 $rejected=$false
 try{$null=& $lookup k2forms $bad}catch{$rejected=$true}
 if(!$rejected){throw 'Unexpected type label was accepted.'}
}
foreach($bad in 'objects.0.0.operations','objects.name[0]','objects.-1','objects..operations','objects[1].1','objects[0]/foo'){
 $rejected=$false
 try{$null=& $lookup data-access $bad}catch{$rejected=$true}
 if(!$rejected){throw 'Unexpected field path was accepted.'}
}
Assert-Lookup queries 'queries.parameters' 'Number|Decimal|Text'
Assert-Lookup k2build 'policies.masterDetails' 'detailSmartObject string'
Assert-Lookup data-access 'objects.nativeRoles' '{key: string}'
Assert-Lookup k2package 'package.artifacts.type' 'StyleProfile|Control'
Assert-Lookup k2package 'deployment.resolutions.action' 'Default|Deploy|Exclude|UseExisting'
Assert-Lookup k2package 'package.smartObjectData.action' 'auto|include|exclude'
Assert-Lookup k2jssp 'k2.userName' 'string'
foreach($bad in @('../data','other','https://example.invalid','C:\')){
 $rejected=$false
 try{$null=& $lookup $bad}catch{$rejected=$true}
 if(!$rejected){throw 'Unexpected CLI name was accepted.'}
}
$temp=New-TemporaryFile
try{
 $sample=@{code='ABC';queries=@(@{name='ABC_Open';source='ABC_Job';parameters=@{Target='Text'}
  columns=@{State='[State]'};where='[State]=@Target'})}
 $sample|ConvertTo-Json -Depth 10|Set-Content -LiteralPath $temp.FullName
 Test-Sample 'queries' $temp.FullName
 $sample.queries[0].parameters.Target='Unsupported'
 $sample|ConvertTo-Json -Depth 10|Set-Content -LiteralPath $temp.FullName
 $bad=& "$scripts/Test-K2ManifestSchema.ps1" -Cli queries -Manifest $temp.FullName
 if($bad.valid -or $bad.issues[0].pointer -cne '/queries/0/parameters/Target' -or
   $bad.issues[0].message -notmatch 'Number, Decimal, Text'){throw 'Missing field-level parameter correction.'}
 $sample.code='invalid'
 $sample|ConvertTo-Json -Depth 10|Set-Content -LiteralPath $temp.FullName
 $bad=& "$scripts/Test-K2ManifestSchema.ps1" -Cli queries -Manifest $temp.FullName
 if(!($bad.issues|Where-Object {$_.pointer -ceq '/code' -and $_.message.Contains('^[A-Z]{3,4}$')})){
  throw 'Expected the exact code pattern at the failing pointer.'
 }
}finally{Remove-Item -LiteralPath $temp.FullName -Force}
$accessCheck="$scripts/Test-K2DataAccess.ps1"
& $accessCheck -Path "$root/k2-builder/assets/data-access.example.json" -Quiet
$temp=New-TemporaryFile
try{
 $grant=@{schemaVersion=1;code='ABC';singleClaimantPilot=$true;roles=@('Editors');objects=@(
  foreach($key in 'Header','Line','File'){
   @{name="ABC_$key";key='Id';store='SmartBox';boundary='SmartBoxMethods';scope='all'
     operations=@(@{method='Load';action='read';allow=@('Editors')})}
  }
 )}
 $grant|ConvertTo-Json -Depth 10|Set-Content -LiteralPath $temp.FullName
 & $accessCheck -Path $temp.FullName -Quiet
 $reader=New-TemporaryFile
 try{
  $grant.roles+=@('Engine')
  $grant.objects[0].operations+=@(@{method='GetList';action='read';allow=@('Editors')})
  $grant.reports=@(@{name='ABC_Total';source='ABC_Header';method='List';sourceMethod='GetList'})
  $grant|ConvertTo-Json -Depth 10|Set-Content -LiteralPath $temp.FullName
  @{workflow=@{kind='smartbox-flow';smartBoxFlow=@{code='ABC';steps=@(
    @{id='total';call='ABC_Total.List'},@{id='read';call='ABC_Header.Load';inputs=@{Id='LaunchRef'}}
  )}}}|ConvertTo-Json -Depth 10|Set-Content -LiteralPath $reader.FullName
  $message=''
  try{& $accessCheck -Path $temp.FullName -Stage Workflow -Manifest $reader.FullName -Quiet}catch{$message=$_.Exception.Message}
  if(!$message.Contains('k2-data-access.json Engine lacks ABC_Header.GetList for Query ABC_Total.List') -or
     !$message.Contains('Engine lacks ABC_Header.Load on read')){throw "Expected exact missing method grants in one pass. $message"}
  foreach($op in $grant.objects[0].operations){$op.allow+=@('Engine')}
  $grant|ConvertTo-Json -Depth 10|Set-Content -LiteralPath $temp.FullName
  & $accessCheck -Path $temp.FullName -Stage Workflow -Manifest $reader.FullName -Quiet
  $view=@{name='ABC.Items';type='content';smartObject='ABC_Header';defaultListMethod='GetList';methods=@()}
  $page=@{application=@{views=@($view);forms=@()}}
  $view.Remove('defaultListMethod')
  $page|ConvertTo-Json -Depth 10|Set-Content -LiteralPath $reader.FullName
  $message=''
  try{& $accessCheck -Path $temp.FullName -Stage Forms -Manifest $reader.FullName -Quiet}catch{$message=$_.Exception.Message}
  if(!$message.Contains('Set defaultListMethod to GetList')){throw "Expected declared read method guidance. $message"}
  $view.defaultListMethod='GetList'
  foreach($kind in 'content','capture-list'){
   $view.type=$kind
   $page|ConvertTo-Json -Depth 10|Set-Content -LiteralPath $reader.FullName
   & $accessCheck -Path $temp.FullName -Stage Forms -Manifest $reader.FullName -Quiet
   $view.defaultListMethod='UnknownRead'
   $page|ConvertTo-Json -Depth 10|Set-Content -LiteralPath $reader.FullName
   $message=''
   try{& $accessCheck -Path $temp.FullName -Stage Forms -Manifest $reader.FullName -Quiet}catch{$message=$_.Exception.Message}
   if(!$message.Contains('ABC_Header.UnknownRead')){throw "Expected method check for $kind. $message"}
   $view.defaultListMethod='GetList'
  }
 }finally{Remove-Item -LiteralPath $reader.FullName -Force}
 $grant.objects[1].parent='ABC_Header'
 $grant.objects[2].foreignKey='LineId'
 $grant|ConvertTo-Json -Depth 10|Set-Content -LiteralPath $temp.FullName
 $message=''
 try{& $accessCheck -Path $temp.FullName -Quiet}catch{$message=$_.Exception.Message}
 if($message -notmatch 'ABC_Line, ABC_File' -or $message -notmatch 'scope=parent'){
  throw 'Report all objects confusing relationship keys with inherited permissions.'
 }
 $grant.objects[1].scope='parent'
 $grant.objects[1].foreignKey='HeaderId'
 $grant.objects[2].Remove('foreignKey')
 $grant|ConvertTo-Json -Depth 10|Set-Content -LiteralPath $temp.FullName
 $message=''
 try{& $accessCheck -Path $temp.FullName -Quiet}catch{$message=$_.Exception.Message}
 if($message -notmatch 'ABC_Line' -or $message -notmatch 'scope=all' -or $message -notmatch 'protected service'){
  throw 'Reject inherited scope for whole-object methods and explain the boundary.'
 }
}finally{Remove-Item -LiteralPath $temp.FullName -Force}
$flowCli="$root/k2-workflows/scripts/k2wf.ps1"
$flowGuide=Get-Content -LiteralPath "$root/k2-workflows/references/smartbox-flow.md" -Raw
$flow=[regex]::Match($flowGuide,'(?s)```json\s*(.+?)\s*```').Groups[1].Value|ConvertFrom-Json -AsHashtable
$temp=New-TemporaryFile
$access=New-TemporaryFile
try{
 $flow.Remove('dataAccessManifest')
 $flow.workflow.smartBoxFlow.steps[2].label='Dispatch to reviewer'
 $flow|ConvertTo-Json -Depth 30|Set-Content -LiteralPath $temp.FullName
 Test-Sample k2wf $temp.FullName
 $plan=@(& $flowCli validate $temp.FullName)
 if($LASTEXITCODE -ne 0 -or !($plan -match "plan label 'Dispatch to reviewer' uses K2 activity 'LAB.Dispatch'")){
  throw 'Expected plan label and original scoped K2 activity.'
 }
 $inputs=$flow.workflow.smartBoxFlow.steps[3].inputs
 $flow.workflow.smartBoxFlow.steps[3]['unknown/custom~key']=$true
 $flow|ConvertTo-Json -Depth 30|Set-Content -LiteralPath $temp.FullName
 $bad=& "$scripts/Test-K2ManifestSchema.ps1" -Cli k2wf -Manifest $temp.FullName
 if($bad.valid -or !$bad.issues[0].unknownOption -or $bad.issues[0].at -cne 'BoxStep'){
  throw 'Unknown options should point to the declared parent model only.'
 }
 $flow.workflow.smartBoxFlow.steps[3].Remove('unknown/custom~key')
 foreach($invalidValue in 'Reviewer question','#Invalid;value',('#'+'a'*201),"#two`nlines"){
  $inputs.State=$invalidValue
  $flow|ConvertTo-Json -Depth 30|Set-Content -LiteralPath $temp.FullName
  $bad=& "$scripts/Test-K2ManifestSchema.ps1" -Cli k2wf -Manifest $temp.FullName
  if($bad.valid -or $bad.issues[0].pointer -cne '/workflow/smartBoxFlow/steps/3/inputs/State' -or
     $bad.issues[0].at -cne 'BoxStep.inputs'){
   throw 'Missing workflow input correction at the specific map value.'
  }
  $message=@(& $flowCli validate $temp.FullName 2>&1) -join "`n"
  if($LASTEXITCODE -eq 0 -or !$message.Contains('Check step log. inputs.State needs a variable or #literal') -or $message.Contains($invalidValue)){
   throw 'Identify the failing input without echoing its value.'
  }
 }
 $inputs.State='#'+'z'*200
 $flow|ConvertTo-Json -Depth 30|Set-Content -LiteralPath $temp.FullName
 Test-Sample k2wf $temp.FullName
 $null=& $flowCli validate $temp.FullName
 $inputs.State='#Accepted'
 $flow.dataAccessManifest=$access.Name
 '{}'|Set-Content -LiteralPath $access.FullName
 foreach($mutate in $false,$true){
  if($mutate){$flow.workflow.smartBoxFlow.steps[1].when='NoSource'}
  $flow|ConvertTo-Json -Depth 30|Set-Content -LiteralPath $temp.FullName
  $message=''
  try{$null=& $flowCli validate $temp.FullName}catch{$message=$_.Exception.Message}
  if($message -notmatch 'Access preflight failed' -or $LASTEXITCODE -eq 0){
   throw 'Workflow validation lost the access rejection.'
  }
  if($mutate -and ($message -notmatch 'reads NoSource' -or $message -notmatch 'No assignment on read ->')){
   throw 'Workflow validation did not return the independent missing assignment route.'
  }
  if(!$mutate -and $message -match 'No assignment'){throw 'The unmodified graph should validate.'}
 }
}finally{
 Remove-Item -LiteralPath $temp.FullName,$access.FullName -Force
 $global:LASTEXITCODE=0
}
$formsCli="$root/k2-smartforms/scripts/k2forms.ps1"
$sampleFile="$root/k2-smartforms/assets/quotation/quote-forms.json"
$temp=New-TemporaryFile
$access=New-TemporaryFile
try{
 # No SDK operations. A valid native form still fails an invalid access preflight.
 $doc=Get-Content -LiteralPath $sampleFile -Raw|ConvertFrom-Json -AsHashtable
 $doc.dataAccessManifest=$access.Name
 '{}'|Set-Content -LiteralPath $access.FullName
 foreach($mutate in $false,$true){
  if($mutate){
   foreach($view in $doc.application.views){$view.projectLinks=@{}}
  }
  $doc|ConvertTo-Json -Depth 60|Set-Content -LiteralPath $temp.FullName
  $message=''
  try{$null=& $formsCli validate --manifest $temp.FullName}catch{$message=$_.Exception.Message}
  if($message -notlike '*Access preflight failed*' -or $LASTEXITCODE -eq 0){
   throw 'Offline validation lost the access rejection.'
  }
  if($mutate -and ($message -notmatch 'application\.views\[0\]' -or $message -notmatch 'application\.views\[1\]')){
   throw 'Expected diagnostics for both Views with the access rejection.'
  }
  if(!$mutate -and $message -match 'application\.views'){throw 'The unmodified Views should validate.'}
 }
}finally{
 Remove-Item -LiteralPath $temp.FullName,$access.FullName -Force
 $global:LASTEXITCODE=0
}
"Passed $($files.Count) contracts, $(($diskSamples.Values|Measure-Object -Sum).Sum) shipped manifests, typed Query and scoped lookups."
