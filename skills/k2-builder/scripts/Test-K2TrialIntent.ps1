#requires -Version 7.2
# Check decisions against the actual generated manifests. No deployment or identity output.
[CmdletBinding()]
param([Parameter(Mandatory)][string]$Directory,[switch]$Initial)
$ErrorActionPreference='Stop'
Set-StrictMode -Off
function Read-Local($file){Get-Content -LiteralPath (Join-Path $Directory $file) -Raw -Encoding utf8|ConvertFrom-Json}
function Assert-Intent($ok,[string]$label){if(!$ok){throw "Application contract mismatch. $label"}}
$brief=Read-Local 'brief.json'
$solution=Read-Local 'solution.json'
$forms=Read-Local 'forms.json'
$data=Read-Local 'data.json'
$access=Read-Local 'k2-data-access.json'
$trial=Read-Local 'trial.json'
$design=Read-Local 'discovery.json'
$resolve="$PSScriptRoot/Resolve-K2Application.ps1"
$accepted=& "$PSScriptRoot/Resolve-K2Trial.ps1" -Brief $brief
$kind=$accepted.kind
$register=$kind -eq 'register'
$active=& $resolve -Design $solution.applicationDesign -RequireReady
$code=$brief.shortCode
$root="K2 Skills\$code.$($brief.title)"
$app=$forms.application
$parts=$solution.components
$source=$parts.smartObjects
$rules=$accepted.plan
foreach($key in 'scope','architecture','storage','access','purpose','documents','uiHost','process','capabilities','concurrency','portability','waves','workspace','languages','roleSwitcher'){
 Assert-Intent ((($design.$key -join ',') -ceq ($rules.$key -join ',')) -and
                (($active.$key -join ',') -ceq ($rules.$key -join ','))) "Decision $key"
}
Assert-Intent ($trial.code -ceq $code -and $access.code -ceq $code -and $app.solutionCode -ceq $code -and
 $solution.shortCode -ceq $code -and $data.application.rootCategoryPath -ceq $root -and $app.rootCategoryPath -ceq $root -and
 $solution.application.rootCategoryPath -ceq $root -and $data.dataAccessManifest -ceq 'k2-data-access.json' -and
 $forms.dataAccessManifest -ceq 'k2-data-access.json' -and $source.backend -ceq $rules.storage -and
 $parts.forms.manifest -ceq 'forms.json' -and $source.manifest -ceq 'data.json') 'Project boundary'
$allowed=if($register){'smartObjects','reports','forms'}else{'smartObjects','workflows','forms'}
Assert-Intent ((($parts.PSObject.Properties.Name|Sort-Object) -join '|') -ceq (($allowed|Sort-Object) -join '|')) 'Project components'
$objects=@($data.smartObjects.systemName)+@($data.k2.smartObjects.nativeRoleMethods.smartObject)
if($register){
 $report=Read-Local 'report.json'
 Assert-Intent ($parts.reports.Count -eq 1 -and $parts.reports[0].manifest -ceq 'report.json' -and
  $report.source -ceq ($code+'_Record') -and $report.reportingObject -ceq ($code+'_Reporting') -and
  $report.group -ceq $brief.reportGroup -and $report.source -cin $objects -and
  $access.reports.source -ceq $report.source -and $access.reports.sourceMethod -ceq 'GetList') 'Register and Query source'
 $objects+=$report.reportingObject
}else{
 $work=Read-Local 'dispatch.json'
 $workflow=$work.workflow
 $task=$workflow.userTask
 $url=$forms.verification.runtimeBaseUrl.TrimEnd('/')+"/Form/$code.Task/"
 Assert-Intent ($parts.workflows.Count -eq 1 -and $parts.workflows[0].manifest -ceq 'dispatch.json' -and
   $workflow.name -ceq "$code.Route work" -and $workflow.kind -ceq 'dispatch' -and $workflow.dispatch.smartObject -cin $objects -and
   $workflow.dispatch.method -ceq 'Execute' -and ($task.assignees -join ',') -ceq '$resolver' -and
   $task.formUrl -ceq $url -and $task.notification.enabled -is [bool] -and !$task.notification.enabled) 'Native dispatch or fixed destination'
}
$objects=@($objects|Where-Object {$_})
Assert-Intent ($objects.Count -gt 1 -and !@($objects|Where-Object {!$_.StartsWith($code+'_')}).Count -and
 !@($app.views|Where-Object {$_.reuseExisting -or !$_.name.StartsWith("$code.") -or $_.smartObject -cnotin $objects}).Count -and
 !@($app.forms|Where-Object {!$_.name.StartsWith("$code.") -or $_.useCommonHeader -or $_.useCommonFooter}).Count -and
 !$app.commonHeader -and !$app.commonFooter -and !(($app|ConvertTo-Json -Depth 80 -Compress) -match 'https?://')) 'Foreign source or fixed host'
$header=@($app.views|Where-Object projectTitle)
$embedded=@($app.forms|Where-Object subformEditor|ForEach-Object {$_.subformEditor.target})
$standalone=@($app.forms|Where-Object name -cnotin $embedded)
Assert-Intent ($header.Count -eq 1 -and $header[0].projectTitle -ceq $brief.title -and $header[0].name -ceq "$code.Application Header" -and
 $standalone.Count -gt 0 -and !@($standalone|Where-Object {$_.views[0] -cne $header[0].name}).Count) 'Shared project header'
if($Initial){
 Assert-Intent ($active.wave -ceq 'native' -and !$app.styleProfile -and !@($app.views.webComponents|Where-Object {$_}).Count) 'Unexpected initial wave'
}
# A partially answered data-first brief must not implicitly request or publish a full application.
$start=& $resolve -Design @{scope='data'}
$wide=& $resolve -Design @{scope='data';futureApp='yes';capabilities=@('documents','approval','maintenance')}
Assert-Intent (($start.nextQuestions.key -join ',') -ceq 'futureApp' -and !$start.readyForGeneration -and
 $wide.scope -ceq 'data' -and !$wide.readyForGeneration -and !$wide.recipes.Count -and
 !@('documents','access','storage','concurrency','process'|Where-Object {$_ -cnotin $wide.questions.key}).Count) 'Data-first discovery'
$reject=@()
foreach($case in 'storage','owner','repository','authority','waves'){
 $bad=$brief.applicationDesign|ConvertTo-Json -Depth 12|ConvertFrom-Json
 switch($case){
  storage {$bad|Add-Member storage 'smartbox' -Force;$bad|Add-Member atomicWrites $true -Force}
  owner {$bad|Add-Member storage 'existing' -Force;$bad.PSObject.Properties.Remove('recordSource')}
  repository {$bad|Add-Member documents 'custom' -Force;$bad.PSObject.Properties.Remove('documentBinding')}
  authority {$bad.PSObject.Properties.Remove('access')}
  waves {$bad|Add-Member styleProfile $true -Force;$bad|Add-Member wave 'style' -Force;$bad.PSObject.Properties.Remove('nativeVerified')}
 }
 $unready=& $resolve -Design $bad
 Assert-Intent (!$unready.readyForGeneration -and ($unready.questions.Count -or $unready.pending.Count)) "Open decision $case"
 try{$null=& $resolve -Design $bad -RequireReady}catch{if($_.Exception.Message -notlike 'Resolve design decisions first*'){throw};$reject+=$case}
}
Assert-Intent ($reject.Count -eq 5) 'Unresolved decision allowed'
[pscustomobject]@{code=$code;kind=$kind;ownedSources=$objects.Count;headerConsumers=$standalone.Count;embedded=$embedded.Count
 firstQuestion=$start.nextQuestions[0].key;deferred=@($wide.questions.key);refusals=$reject;storage=$rules.storage;access=$rules.access
 documents=$rules.documents;uiHost=$rules.uiHost;portability=$rules.portability;concurrency=$rules.concurrency;waves=$rules.waves}
