# Dot-sourced by Test-K2ApplicationEvidence. Bind each check to the definitions inspected at that point.
$baseline=if($kind -eq 'register'){'evidence/after.json'}else{'evidence/inventory.json'}
$previous=Read-Proof $baseline
$before=(Read-Proof 'brief.json').applicationDesign
$tag=$code.ToLowerInvariant()+'-case-gantt'
foreach($phase in $waves){
 $styled=($phase -eq 'style' -or ($phase -eq 'control' -and 'style' -in $waves))
 $waveProof=Read-Journey "$phase-proof"
 $verification=Read-Proof "evidence/$phase-verify.json"
 $designer=Read-Proof "evidence/$phase-designer.json"
 $package=Read-Proof "plan-$phase/inventory.json"
 $index=[array]::IndexOf($waves,$phase)
 $next=if($index+1 -lt $waves.Count){$waves[$index+1]}
 if($phase -ne 'native'){
  $old=Read-Proof "$phase/before.json"
  $after=Read-Proof "$phase/after.json"
  Compare-Versions $previous $old @()
  $allowed=if($phase -eq 'style'){$screens.application.forms.name}else{"$code.Schedule overview"}
  Compare-Versions $old $after @($allowed)
  $previous=$after
  $baseline="$phase/after.json"
 }
 Require-Result ($verification.code -ceq $code -and $verification.kind -ceq $kind -and $verification.wave -ceq $phase -and
  $verification.verifiedUtc -ge $waveProof.finished -and $package.checkedUtc -ge $verification.verifiedUtc) "Missing or unordered verification at $phase"
 $must=@('deployed.json','solution.json','forms.json','data.json','brief.json','trial.json','discovery.json','k2-data-access.json')
 if($kind -eq 'register'){$must+='report.json'}else{$must+=@('dispatch.json','application.sql','rights.json','policy.json')}
 foreach($file in $must){
  $path=if($file -ceq 'deployed.json'){$baseline}
    elseif($next -and $file -in 'solution.json','forms.json'){"$next/$($file.Replace('.json','-before.json'))"}
    else{$file}
  Require-Result ($verification.sha256.$file -ceq (Get-FileHash -LiteralPath "$dir/$path" -Algorithm SHA256).Hash) "$phase source differs at $file"
 }
 $manifest=if($next){Read-Proof "$next/forms-before.json"}else{$screens}
 $app=$manifest.application
 $uiCount=@($previous.artifacts|Where-Object kind -in @('Form','View')).Count
 Require-Result (($app.views.Count+$app.forms.Count) -eq $uiCount -and $app.debugTables -and
   $app.initialization -ceq 'server' -and [bool]$app.styleProfile -eq $styled -and
   [bool](@($app.views.webComponents|Where-Object {$_}).Count) -eq ($phase -eq 'control')) "Wave composition at $phase"
 Require-Result ($designer.code -ceq $code -and $designer.wave -ceq $phase -and $designer.nodes -gt 0 -and $designer.landingVisible -and
  $designer.diff -eq 0 -and $designer.pageErrors -eq 0 -and $designer.failedAssets -eq 0 -and $designer.counts.$tag -eq [int]($phase -eq 'control')) "Designer isolation at $phase"
 $editor=$designer.authoring
 Require-Result ($editor.readback -and $editor.forms.Count -eq $app.forms.Count -and $editor.forms.Count -gt 0) "Missing Designer Forms at $phase"
 Compare-Versions $previous $editor.readback @()
 $coverage=@()
 foreach($form in $app.forms){
  $entry=@($previous.artifacts|Where-Object {$_.kind -ceq 'Form' -and $_.name -ceq $form.name})
  $observed=@($editor.forms|Where-Object id -ceq $entry[0].id)
  $viewIds=@(foreach($v in $form.views){
   ($previous.artifacts|Where-Object {$_.kind -ceq 'View' -and $_.name -ceq $v}).id
  })
  $item=$observed[0]
  Require-Result ($entry.Count -eq 1 -and $item.version -eq $entry[0].version -and $observed.Count -eq 1 -and
    $viewIds.Count -gt 0 -and $viewIds.Count -eq $form.views.Count -and
    ($item.viewIds -join '|') -ceq (($viewIds|Sort-Object) -join '|') -and $item.events -gt 0 -and
    $item.validations -eq 0 -and $item.badges -eq 0 -and $item.popups -eq 0 -and $item.pageErrors -eq 0) "Designer authoring at $phase $($form.name)"
  $coverage+=$form.views
 }
 Require-Result ((($coverage|Sort-Object -Unique) -join '|') -ceq (($app.views.name|Sort-Object) -join '|')) "Designer View coverage at $phase"
 Require-Result ($package.code -ceq $code -and $package.mode -ceq 'local-analysis' -and $package.datasets -is [array] -and !$package.datasets.Count -and
   $package.artifactsVerifiedOnTarget -eq $false -and $package.promoted -eq $false -and $package.formsSha256 -ceq $verification.sha256.'forms.json' -and
   $package.planSha256 -ceq (Get-FileHash -LiteralPath "$dir/plan-$phase/plan.log").Hash) "Package scope at $phase"
 $providerNames=@($package.providers.PSObject.Properties.Name)
 $expectedProviders=@($previous.artifacts|Where-Object kind -ceq SmartObject|ForEach-Object name)
 Require-Result ($package.catalogScope -ceq 'project' -and $providerNames.Count -gt 0 -and
  (($providerNames|Sort-Object) -join '|') -ceq (($expectedProviders|Sort-Object) -join '|')) "Catalog scope at $phase"
 foreach($providerName in $expectedProviders){
  $expectedProvider=if($kind -ne 'register'){'sql'}elseif($providerName -ceq "$($code)_Reporting"){'query'}else{'smartbox'}
  Require-Result ($package.providers.$providerName -ceq $expectedProvider) "Missing or changed provider at $phase"
 }
 $expect=@($previous.artifacts|Where-Object kind -in @('Form','View')|ForEach-Object {$_.kind+'/'+$_.name})
 if($kind -eq 'register'){$expect+=@("SmartObject/$($code)_Record","SmartObject/$($code)_Reporting")}
 else{
  $expect+=@($data.k2.smartObjects.nativeRoleMethods|ForEach-Object {'SmartObject/'+$_.smartObject})
  $expect+=@("Workflow/$code.Route work","HTML5Process/$($trial.process)")
  Require-Result (($package.references -join ',') -ceq "$code.Core") 'Unexpected service instance'
 }
 $carrierFiles=$null
 if($phase -eq 'control'){$expect+="Control/$tag"}
 if($styled){
  $expect+="StyleProfile/$code.Workspace"
  $profile=Read-Proof 'style/profile.json'
  Require-Result ($verification.sha256.'style/profile.json' -ceq (Get-FileHash -LiteralPath "$dir/style/profile.json").Hash) 'Style Profile receipt'
  if($profile.packaged){
   $carrierFiles=& "$PSScriptRoot/../../k2-style-profiles/scripts/Test-K2PackagedAssets.ps1" -Profile "$dir/style/profile.json" -Code $code
   $expect+="Control/$($carrierFiles.tag)"
  }
 }
 Require-Result ((($package.definitions|Sort-Object) -join '|') -ceq (($expect|Sort-Object) -join '|')) "Unexpected artifact dependency at $phase"
 $hosted=@($package.assets|Where-Object kind -ceq hosted)
 $controls=@($package.assets|Where-Object kind -ceq 'modern-control')
 $resourceControls=@($package.assets|Where-Object kind -ceq 'profile-control')
 Require-Result ($controls.Count -eq [int]($phase -eq 'control') -and $hosted.Count -eq $(if($styled -and !$carrierFiles){3}else{0}) -and
  $resourceControls.Count -eq [int][bool]$carrierFiles -and $package.assets.Count -eq $controls.Count+$hosted.Count+$resourceControls.Count) "Unplanned asset at $phase"
 if($carrierFiles){
  foreach($file in 'style/carrier-live.json','style/resources.json','style/owned.json'){
   Require-Result ($verification.sha256.$file -ceq (Get-FileHash -LiteralPath "$dir/$file").Hash) "Changed asset evidence at $phase"
  }
  $links=Read-Proof 'style/resources.json'
  $controlRecord=Read-Proof 'style/carrier-live.json'
  $managed=Read-Proof 'style/owned.json'
  $t=$carrierFiles.tag
  $isolation=$designer.carrier
  Require-Result ($links.Count -eq 3 -and $managed.delivery -ceq 'package' -and $managed.tag -ceq $t -and
   $managed.sha256 -ceq $carrierFiles.sha256 -and $controlRecord.tag -ceq $t -and $controlRecord.id -and [guid]$controlRecord.id -ne [guid]::Empty -and
   $controlRecord.sha256 -ceq $carrierFiles.sha256 -and $resourceControls[0].name -ceq $t -and
   $resourceControls[0].sha256 -ceq $carrierFiles.sha256) "Carrier ownership at $phase"
  Require-Result ($isolation.counts.$t -eq 1 -and $isolation.nodes -gt 0 -and $isolation.landingVisible -eq $true -and
   $isolation.diff -eq 0 -and $isolation.pageErrors -eq 0 -and $isolation.failedAssets -eq 0) "Carrier Designer isolation at $phase"
  foreach($file in $carrierFiles.files){
   $actual=@($links|Where-Object file -ceq $file.target)
   $content=if($file.type -eq 'css'){@('text/css')}else{@('application/javascript','text/javascript')}
   Require-Result ($actual.Count -eq 1 -and $actual[0].status -eq 200 -and $actual[0].mime -in $content -and
     $actual[0].trailingCRLF -is [bool] -and $actual[0].sha256 -ceq (Get-FileHash -LiteralPath "$dir/style/$($file.source)").Hash) "Carrier resource content at $phase"
  }
 }elseif($styled){
  foreach($file in $profile.styleProfile.files){
   $match=@($hosted|Where-Object name -ceq $file.target)
   Require-Result ($file.source -cmatch '^[a-zA-Z0-9_.-]+[.](?:css|js)$' -and $match.Count -eq 1 -and
    $match[0].sha256 -ceq (Get-FileHash -LiteralPath "$dir/style/$($file.source)").Hash) "Mismatched hosted asset at $phase"
  }
 }
 $compact=$kind -ne 'register' -and $styled -and $discovery.workspace -in 'personal','pipeline'
 $label=if($compact){'compact home'}elseif($kind -ne 'register'){'home and chart'}elseif($styled){'styled register'}else{'native register'}
 $samples=@()
 foreach($width in 1366,768,375){
  $metric=Find-Check $waveProof "$label at $($width)px"
  Require-Result ($metric.width -eq $width -and $metric.overflow -le 2 -and $metric.offscreen -eq 0) "Layout at $phase $width"
  if($styled){
   Require-Result ($metric.sampled -gt 0 -and $metric.minimum -ge 4.5) "Styled contrast at $phase $width"
   if(!$compact){
    Require-Result ($metric.badgeLines -eq 1) "Project badge at $phase $width"
    Require-Result ($metric.chart.aligned -and $metric.chart.minFont -ge 10) "Styled chart at $phase $width"
   }
  }
  $samples+=$metric
 }
 $checks=@($samples.event)
 if($kind -ne 'register'){
  if(!$compact){
   $dashboard=$app.forms|Where-Object name -ceq "$code.Home"
   $checks+=@(& "$PSScriptRoot/Test-K2DashboardEvidence.ps1" -Application $app -Form $dashboard -Evidence $waveProof)
  }
  $checks+=@('record read, mobile validation, reduced motion dropdown, history, stages and files','intended visibility and manager authorization')
  if($styled){$checks+='native navigation and inputs when the profile script is blocked'}
  if('timeline' -in $discovery.capabilities){$checks+='retained the native schedule and zero unassigned rows'}
 }elseif(!$styled){$checks+='peer opened exact saved key with configured panels'}
 $waveResults.Add([ordered]@{name=$phase;definitions=$package.definitions.Count;datasetCount=0;assets=$package.assets.Count
  screenCount=$uiCount;editorForms=$editor.forms.Count;editorViewInstances=$coverage.Count;editorEvents=($editor.forms.events|Measure-Object -Sum).Sum;designerNodes=$designer.nodes;designerChanges=$designer.diff;sampleMinimum=($samples.minimum|Measure-Object -Minimum).Minimum
  contrastAcceptance=if($styled){'sampled'}else{'observed only'};planSha256=$package.planSha256})
 Add-Finding 8 "Authenticated $phase layout, Designer and local package inventory" "$phase-proof" $checks "$phase-verify.json, $phase-designer.json, plan-$phase/inventory.json"
 if($phase -eq 'control'){
  $visible=Find-Check $waveProof 'schedule dates, progress, row scope, keyboard and repeat selection'
  $empty=Find-Check $waveProof 'empty schedule, no hidden rows'
  $registered=Read-Proof 'control/live.json'
  Require-Result ($visible.count -eq 6 -and $empty.count -eq 0 -and $visible.refreshes -ge 1 -and $empty.refreshes -ge 1 -and
   $registered.tag -ceq $tag -and $registered.sha256 -ceq (Get-FileHash -LiteralPath "$dir/control/$tag.zip").Hash -and
   $registered.sha256 -ceq $controls[0].sha256) 'Schedule isolation and ZIP'
  Add-Finding 8 'Gantt data, keyboard operation, refresh and empty state' control-proof @($visible.event,$empty.event) 'control/live.json, control-designer.json, state.json'
 }
}
Compare-Versions $previous (Read-Proof 'deployed.json') @()
$downstream=if($kind -eq 'register'){'peer opened exact saved key with configured panels'}else{'intended visibility and manager authorization'}
Add-Finding 1 'Project-scoped native definitions, profiles and service bindings' native-proof @($downstream) 'plan-native/inventory.json, native-verify.json'
Add-Finding 2 'Recorded choices and applied presentation order' native-proof @($downstream) 'brief.json, discovery.json, per-wave verification'
