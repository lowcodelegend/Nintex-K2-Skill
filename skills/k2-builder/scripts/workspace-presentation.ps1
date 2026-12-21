# Dot-source from Invoke-K2Application after profile verification and inventory comparison.
$styleScripts=(Resolve-Path "$b/../../k2-style-profiles/scripts").Path
$styleCli="$styleScripts/k2style.ps1"
. "$b/workspace-assets.ps1"
. "$b/workspace-component.ps1"
. "$b/workspace-carrier.ps1"
function Test-ReviewedContinuation([string]$part,[object]$receipt){
 # An interrupted trial can never qualify. A reviewed continuation can support development or removal
 # when terminal state and actual process histories are independently checked again below.
 if(!$Continuation -or $receipt.complete -isnot [bool] -or $receipt.complete -or
    !$receipt.stoppedAt -or $receipt.code -cne $code -or $receipt.journey -cne $trial.kind){return $false}
 $check=Read-Artifact "$ev/$Continuation.json"
 if($check.complete -isnot [bool] -or !$check.complete -or $check.stoppedAt -or $check.code -cne $code -or
    $check.journey -cne $trial.kind -or $check.started -le $receipt.started -or $check.finished -le $check.started){return $false}
 foreach($log in $receipt,$check){
  if('owner identity' -cnotin $log.passed.event -or 'peer identity' -cnotin $log.passed.event){return $false}
 }
 $events=@($receipt.passed.event)+@($check.passed.event)
 $required=switch($part){
  investigation {
   'invitation, comment, conflict, reopen, revocation, open-page denial and empty restricted dashboard'
   'retained snapshot, runtime insertion, ordering and optional skip with reason'
   'authorized K2 Share to exact recipient, retained owner, delegated attachment and action'
   'redirect, original page denial and target completion'
   'early and duplicate reminder denied, inbox delivered, overdue escalation approved'
  }
  completion {
   'manager received escalated task, separate K2 process started and original process advanced'
   'direct Confirm reissued work, independent work blocked closure, stale decision refused then recovered'
   'closure, reasoned reopening, fresh template, cancellation and outstanding work acknowledged'
   if($spec.application.forms.name -ccontains "$code.Schedule"){
    $event=@($check.passed|Where-Object event -ceq 'native work schedule, back link and filtered stage count')
    if($event.Count -ne 1 -or $event[0].owner -ne 6 -or $event[0].peer -ne 0){throw 'Expected a completed schedule read.'}
   }
  }
  expense {
   'workflow started from saved parent'
   'return reason, reviewer download, correction and resubmission'
   'approval, threshold finance, immutable status, personalized notices and ended grant'
   'second record, exact threshold route, reason validation and terminal rejection'
  }
  default {throw 'Unknown interrupted step.'}
 }
 $last=-1
 foreach($label in $required){
  $position=[array]::IndexOf($events,$label)
  if($position -le $last -or [array]::LastIndexOf($events,$label) -ne $position){return $false}
  $last=$position
 }
 return $true
}
function Assert-WorkspaceBaseline {
 if(!$protected){
  foreach($file in 'test','pages'){
   $record=Read-Artifact "$ev/$file.json"
   if($record.code -cne $code -or !$record.complete -or $record.journey -cne 'register'){throw 'Complete the shared register test first.'}
  }
  Invoke-Bound "$b/Test-K2RegisterData.ps1" @('Check',$data,"$ev/test.json")
  $current="$ev/after.json"
  if($spec.application.styleProfile){
   Compare-Inventory $current "$dir/style/after.json" @($spec.application.forms.name)
   $current="$dir/style/after.json"
  }
  Compare-Inventory $current $deployed
  return
 }
 $state=Read-Artifact "$ev/state.json"
 $workflowProof=Read-Artifact "$ev/workflows.json"
 if($state.code -cne $code -or $state.kind -cne $trial.kind -or $state.id -cne (Read-Artifact "$ev/scenario.json").id -or
   $workflowProof.process -cne $trial.process -or $workflowProof.active -ne 0 -or $workflowProof.instances.Count -ne 3){
  throw 'Expected completed native trial evidence for this project.'
 }
 $parts=if($trial.kind -eq 'expense'){@('expense')}else{@('investigation','completion')}
 foreach($key in $parts){
  $receipt=Read-Artifact "$ev/$key.json"
  if(Test-ReviewedContinuation $key $receipt){
   Write-Warning "Assisted $Step using $Continuation. The qualification stays incomplete."
   if($Step -ne 'Retire'){
    Invoke-Bound "$b/Test-K2RecordHistory.ps1" @('Verify',$data,"$ev/assisted-$Step-$([guid]::NewGuid().ToString('N')).json")
   }
   continue
  }
  if($receipt.complete -isnot [bool] -or !$receipt.complete -or $receipt.stoppedAt -or $receipt.code -cne $code -or $receipt.journey -cne $trial.kind -or
    @($receipt.passed).Count -lt 4){throw "Complete the $key journey and its independent checks first."}
 }
 & "$b/Test-K2RecordState.ps1" Retire $data $ev
 $origin="$ev/inventory.json"
 foreach($phase in 'style','control'){
  $after="$dir/$phase/after.json"
  if(!(Test-Path -LiteralPath $after)){continue}
  $changes=if($phase -eq 'style'){@($spec.application.forms.name)}else{@("$code.Schedule overview")}
  Compare-Inventory $origin $after $changes
  $origin=$after
 }
 Compare-Inventory $origin $deployed
}
function Backup-Workspace($phase){
 $dest="$dir/$phase"
 Copy-Item -LiteralPath $forms -Destination "$dest/forms-before.json" -ErrorAction Stop
 Copy-Item -LiteralPath $solution -Destination "$dest/solution-before.json" -ErrorAction Stop
 Invoke-Bound "$b/Get-K2ApplicationIdentity.ps1" @($forms,"$dest/before.json","$dest/definitions")
 Compare-Inventory $deployed "$dest/before.json"
}
function Set-WorkspaceWave([string]$phase,[string[]]$changed){
 $dest="$dir/$phase"
 $draft="$dir/$phase-forms.json"
 $contract=Read-Artifact $solution
 $contract.applicationDesign|Add-Member -NotePropertyName wave -NotePropertyValue $phase -Force
 $contract.applicationDesign|Add-Member -NotePropertyName nativeVerified -NotePropertyValue $true -Force
 if($phase -eq 'control' -and $spec.application.styleProfile){
  $contract.applicationDesign|Add-Member -NotePropertyName styledVerified -NotePropertyValue $true -Force
 }
 $plan=& "$b/Resolve-K2Application.ps1" -Design $contract.applicationDesign -RequireReady
 if(!$plan.readyForGeneration -or $plan.wave -cne $phase){throw 'Unexpected wave order.'}
 Invoke-Bound "$f/k2forms.ps1" @('verify','--manifest',$draft)
 Invoke-Bound "$b/Get-K2ApplicationIdentity.ps1" @($draft,"$dest/after.json")
 Compare-Inventory "$dest/before.json" "$dest/after.json" $changed
 Save-Artifact "$dest/solution-after.json" $contract
 Copy-Item -LiteralPath $draft -Destination $forms
 Copy-Item -LiteralPath "$dest/solution-after.json" -Destination $solution
 Copy-Item -LiteralPath "$dest/after.json" -Destination $deployed
 & "$b/k2build.ps1" validate -Manifest $solution
 "PASS $phase definitions and preserved identities. Inspect authenticated Runtime before accepting the wave."
}
function Add-WorkspaceStyle {
 $design=$summary.applicationDesign
 if($design.portability -eq 'definitions-only' -or ($design.PSObject.Properties['customCode'] -and !$design.customCode)){
  throw 'This workspace wave adds custom CSS and JavaScript. For native colours only, use the native Style Profile route.'
 }
 if($spec.application.styleProfile -or (Test-Path -LiteralPath "$dir/style/owned.json") -or (Test-Path -LiteralPath "$dir/style/before.json") -or (Test-Path -LiteralPath "$dir/style-forms.json")){throw 'Inspect existing style assets. Never overwrite a wave.'}
 if(!(Test-Path -LiteralPath "$dir/style/profile.json")){& "$styleScripts/New-K2WorkspaceProfile.ps1" -Forms $forms -Output "$dir/style" -Presentation $(if($protected){& "$b/Resolve-K2Application.ps1" -Design $summary.applicationDesign -RequireReady})}
 $profilePath="$dir/style/profile.json"
 $style=Read-Artifact $profilePath
 if($style.packaged){
  $meta=Get-ProfileCarrier
  $map=[ordered]@{delivery='package';tag=$meta.tag;sha256=$meta.sha256}
 }else{
  if(!$AllowIis){throw 'Existing hosted profile draft. Confirm the approved mapping with -AllowIis or generate a packaged profile.'}
  $map=Get-WorkspaceHosting
  if($map.exists -or (Test-Path -LiteralPath $map.path)){throw 'Existing IIS assets. Choose a new project.'}
 }
 Invoke-Bound "$b/Test-K2WorkspaceIdentity.ps1" @('Before',$forms)
 Invoke-Bound $styleCli @('plan','--manifest',$profilePath)
 Backup-Workspace style
 $draft=Read-Artifact $forms
 $draft.application|Add-Member -NotePropertyName styleProfile -NotePropertyValue "$code.Workspace"
 Save-Artifact "$dir/style-forms.json" $draft
 Save-Artifact "$dir/style/owned.json" $map
 if($style.packaged){Install-ProfileCarrier}
 $deploy=@('deploy','--manifest',$profilePath,'--confirm')
 if(!$style.packaged -and $AllowIis){$deploy+='--allow-iis'}
 Invoke-Bound $styleCli $deploy
 Invoke-Bound "$b/Test-K2WorkspaceIdentity.ps1" @('Created',$forms)
 Invoke-Bound $styleCli @('verify','--manifest',$profilePath)
 if($style.packaged){Invoke-Bound "$b/Test-K2ProfileAssetUse.ps1" @('Linked',$forms)}
 Invoke-Bound "$f/k2forms.ps1" @('reconcile','--manifest',"$dir/style-forms.json",'--confirm')
 Invoke-Bound "$b/Test-K2WorkspaceIdentity.ps1" @('Attached',"$dir/style-forms.json")
 Set-WorkspaceWave style @($spec.application.forms.name)
}
function Invoke-WorkspaceWave {
 Assert-WorkspaceBaseline
 $plan=& "$b/Resolve-K2Application.ps1" -Design $summary.applicationDesign -RequireReady
 $phase=[string]$plan.wave
 if($Step -eq 'Inspect'){
  & "$f/Test-K2ApplicationSessions.ps1" -Manifest $forms -Accounts $Accounts -UseSavedSignIn:$UseSavedSignIn
  $receipt="$ev/$phase-$([guid]::NewGuid().ToString('N')).json"
  if($protected){
   Start-Journey workspace-journey $receipt
   & "$b/Test-K2RecordState.ps1" Retire $data $ev
  }elseif($phase -eq 'native'){
   Start-Journey register-native $receipt
   Invoke-Bound "$b/Test-K2RegisterData.ps1" @('Check',$data,"$ev/test.json")
  }else{
   if($phase -ne 'style'){throw 'Expected native or styled register.'}
   Start-Journey register-style $receipt
   if($Confirm){
    $snapshot="$ev/paging-$([guid]::NewGuid().ToString('N'))"
    [void][IO.Directory]::CreateDirectory($snapshot)
    $copy="$snapshot/test.json"
    Copy-Item -LiteralPath "$ev/test.json" -Destination $copy
    $registerCheck="$b/Test-K2RegisterData.ps1"
    try{
     Invoke-Bound $registerCheck @('Page',$data,$copy,'confirm')
     Start-Journey register-pages "$snapshot/pages.json"
    }finally{
     if(Test-Path -LiteralPath "$copy.paging.json"){Invoke-Bound $registerCheck @('Restore',$data,$copy,'confirm')}
    }
   }
   Invoke-Bound "$b/Test-K2RegisterData.ps1" @('Check',$data,"$ev/test.json")
  }
  $designerReceiptProof=@(Test-CalendarDesigner -Absent:($phase -ne 'control'))
  $designerReceiptProof
  $result=@($designerReceiptProof|Where-Object {$_ -cmatch '^\{"counts":'})
  if($result.Count -ne 1){throw 'Missing isolated Designer metrics.'}
  $metrics=$result[0]|ConvertFrom-Json
  if($spec.application.styleProfile -and (Read-Artifact "$dir/style/profile.json").packaged){
   $carrierResult=@(Test-CarrierDesigner)
   $carrierResult
   $json=@($carrierResult|Where-Object {$_ -cmatch '^\{"counts":'})
   if($json.Count -ne 1){throw 'Missing Designer profile resource metrics.'}
   $metrics|Add-Member carrier ($json[0]|ConvertFrom-Json)
  }
  # The shell can load while a generated Form contains source or rule errors.
  # Confirm that opening the editor changed no versions, consumers or checkout states, even on failure.
  $readback="$dir/designer-$([guid]::NewGuid().ToString('N')).json"
  try{
   try{$authoring=& "$f/Test-K2FormDesigner.ps1" -Manifest $forms -Inventory $deployed}
   finally{
    Invoke-Bound "$b/Get-K2ApplicationIdentity.ps1" @($forms,$readback)
    Compare-Inventory $deployed $readback
   }
   $authoring|Add-Member readback (Read-Artifact $readback)
   $metrics|Add-Member authoring $authoring
   "PASS opened $($authoring.forms.Count) Forms and reviewed layouts and Rules without changes."
  }finally{if(Test-Path -LiteralPath $readback){Remove-Item -LiteralPath $readback}}
  $metrics|Add-Member code $code
  $metrics|Add-Member wave $phase
  if(!(Test-Path -LiteralPath "$ev/$phase-designer.json")){Save-Artifact "$ev/$phase-designer.json" $metrics}
  $file="$ev/$phase-proof.json"
  if(!(Test-Path -LiteralPath $file)){Save-Artifact $file (Read-Artifact $receipt)}
  "PASS inspected $phase and compared business state."
  return
 }
 if(@($plan.remainingWaves)[0] -ne $Step){throw 'Check discovery choices and requested wave order.'}
 $prior=Read-Artifact "$ev/$phase-proof.json"
 $verified=Read-Artifact "$ev/$phase-verify.json"
 $designerReceipt=Read-Artifact "$ev/$phase-designer.json"
 if(!$prior.complete -or $prior.code -cne $code -or $prior.journey -cne $trial.kind -or $prior.stoppedAt -or
    $verified.code -cne $code -or $verified.wave -cne $phase -or $verified.verifiedUtc -lt $prior.finished -or
    $designerReceipt.code -cne $code -or $designerReceipt.wave -cne $phase -or !$designerReceipt.landingVisible -or
    !$designerReceipt.authoring.readback -or $designerReceipt.authoring.forms.Count -ne $spec.application.forms.Count -or
    @($designerReceipt.authoring.forms|Where-Object {$_.validations -ne 0 -or $_.badges -ne 0 -or $_.events -lt 1 -or $_.popups -ne 0 -or $_.pageErrors -ne 0}).Count -gt 0 -or
    $designerReceipt.pageErrors -ne 0 -or $designerReceipt.failedAssets -ne 0 -or $designerReceipt.diff -ne 0){
  throw 'Inspect and verify the current wave before adding a presentation dependency.'
 }
 foreach($name in 'forms.json','solution.json','deployed.json','brief.json','data.json','trial.json','k2-data-access.json','discovery.json'){
  if($verified.sha256.$name -cne (Get-FileHash -LiteralPath "$dir/$name").Hash){throw "Review the changed $name before adding another wave."}
 }
 if($Step -eq 'Style'){Add-WorkspaceStyle}
 elseif($Step -eq 'Control'){Add-CalendarComponent}
}
