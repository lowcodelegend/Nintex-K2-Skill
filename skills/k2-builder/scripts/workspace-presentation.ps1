# Dot-source from Invoke-K2Application after profile verification and inventory comparison.
$styleScripts=(Resolve-Path "$b/../../k2-style-profiles/scripts").Path
$styleCli="$styleScripts/k2style.ps1"
. "$b/workspace-assets.ps1"
. "$b/workspace-component.ps1"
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
  if(!$receipt.complete -or $receipt.code -cne $code -or $receipt.journey -cne $trial.kind -or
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
 if($spec.application.styleProfile -or (Test-Path -LiteralPath "$dir/style/owned.json") -or (Test-Path -LiteralPath "$dir/style/before.json") -or (Test-Path -LiteralPath "$dir/style-forms.json")){throw 'Inspect existing style assets. Never overwrite a wave.'}
 if(!(Test-Path -LiteralPath "$dir/style/profile.json")){& "$styleScripts/New-K2WorkspaceProfile.ps1" -Forms $forms -Output "$dir/style"}
 $profilePath="$dir/style/profile.json"
 $map=Get-WorkspaceHosting
 if($map.exists -or (Test-Path -LiteralPath $map.path)){throw 'Existing IIS assets. Choose a new project.'}
 Invoke-Bound "$b/Test-K2WorkspaceIdentity.ps1" @('Before',$forms)
 Invoke-Bound $styleCli @('plan','--manifest',$profilePath)
 Backup-Workspace style
 $draft=Read-Artifact $forms
 $draft.application|Add-Member -NotePropertyName styleProfile -NotePropertyValue "$code.Workspace"
 Save-Artifact "$dir/style-forms.json" $draft
 Save-Artifact "$dir/style/owned.json" $map
 Invoke-Bound $styleCli @('deploy','--manifest',$profilePath,'--confirm')
 Invoke-Bound "$b/Test-K2WorkspaceIdentity.ps1" @('Created',$forms)
 Invoke-Bound $styleCli @('verify','--manifest',$profilePath)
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
  }else{
   if($phase -ne 'style'){throw 'Complete the register Style wave first.'}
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
  if($phase -eq 'control'){Test-CalendarDesigner}
  $file="$ev/$phase-proof.json"
  if(!(Test-Path -LiteralPath $file)){Save-Artifact $file (Read-Artifact $receipt)}
  "PASS inspected $phase and compared business state."
  return
 }
 if(@($plan.remainingWaves)[0] -ne $Step){throw 'Check discovery choices and requested wave order.'}
 if($phase -eq 'style'){
  $prior=Read-Artifact "$ev/style-proof.json"
  if(!$prior.complete -or $prior.code -cne $code -or $prior.journey -cne $trial.kind){throw 'Inspect the current Style Profile before adding a component.'}
 }
 if($Step -eq 'Style'){Add-WorkspaceStyle}
 elseif($Step -eq 'Control'){Add-CalendarComponent}
}
