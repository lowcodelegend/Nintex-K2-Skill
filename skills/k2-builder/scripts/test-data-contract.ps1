$ErrorActionPreference='Stop'
Set-StrictMode -Off
$check="$PSScriptRoot/Test-K2DataAccess.ps1"
$pre="$PSScriptRoot/Invoke-K2DataPreflight.ps1"
$fixture=Get-Content "$PSScriptRoot/../assets/data-access.example.json" -Raw
$dir=Join-Path ([IO.Path]::GetTempPath()) ('k2-contract-'+[guid]::NewGuid())
[void][IO.Directory]::CreateDirectory($dir)
$path=Join-Path $dir 'k2-data-access.json'
$file=Join-Path $dir 'component.json'
function Save-Document($doc,$destination){$doc|ConvertTo-Json -Depth 30|Set-Content -LiteralPath $destination -Encoding UTF8}
function Expect-Rejection([scriptblock]$Run,[string]$Reason){
 try{& $Run}catch{if($_.Exception.Message -notlike "*$Reason*"){throw};return}
 throw "Accepted invalid contract. Expected $Reason"
}
try{
 $c=$fixture|ConvertFrom-Json
 Save-Document $c $path
 & $check $path -Quiet
 $sql=@{verification=@{smartObjectServiceObjects=@('app-Requests','app-Lines')};k2=@{smartObjects=@{systemValueMappings=@()}}}
 $policy=Get-Content "$PSScriptRoot/../assets/native-access.json" -Raw|ConvertFrom-Json
 foreach($o in $c.objects|Where-Object store -eq SQL){
  $bindings=@()
  foreach($op in $o.operations){
   $sql.k2.smartObjects.systemValueMappings+=@{smartObject=$o.name;method=$op.method;target=$op.caller;value='ConnectedUserFQN'}
   $bindings+=@{method=$op.method;target=$op.caller}
  }
  if($o.name -eq 'EXP_Lines'){
   $policy.targets+=[pscustomobject]@{name=$o.name;kind='SmartObject';roles=@('Requesters');store='SQL';rows='caller';enforcement='ProtectedService';bindings=$bindings}
  }else{$policy.targets[6].bindings=$bindings}
 }
 Save-Document $sql $file
 & $pre SQL $file deploy
 $sql.k2.smartObjects.systemValueMappings[1].value='FormUser'
 Save-Document $sql $file
 Expect-Rejection {& $pre SQL $file deploy} 'ConnectedUserFQN'
 $box=@{smartObjects=@(@{systemName='EXP_Reference';properties=@(@{name='ReferenceId';key=$true},@{name='Region'})})}
 Save-Document $box $file
 & $pre SmartBox $file plan
 $box.smartObjects[0].properties[1].name='Wrong'
 Save-Document $box $file
 Expect-Rejection {& $pre SmartBox $file deploy} 'Missing SmartBox field'
 $forms=@{application=@{views=@(@{name='Inbox';type='list';smartObject='EXP_Requests';methods=@()})}}
 Save-Document $forms $file
 & $pre Forms $file verify
 $forms.application.views[0].methods=@('Transition')
 Save-Document $forms $file
 Expect-Rejection {& $pre Forms $file deploy} 'Workflow-only'
 $forms.application.views[0].methods=@('RawDelete')
 Save-Document $forms $file
 Expect-Rejection {& $pre Forms $file deploy} 'Undeclared method'
 $moreViews=$forms.application.views+@{name='Review';type='list';smartObject='EXP_Requests';methods=@('Transition')}
 Save-Document @{application=@{views=$moreViews}} $file
 Expect-Rejection {& $pre Forms $file validate} 'Undeclared method*Workflow-only'
 $wf=@{dataAccessManifest='k2-data-access.json';workflow=@{requestStatusUpdate=@{smartObject='EXP_Requests';method='Transition';identifierProperty='RequestId';statusProperty='Status'}}}
 Save-Document $wf $file
 & $pre Workflow $file activate
 $wf.workflow.requestStatusUpdate.method='Save'
 Save-Document $wf $file
 Expect-Rejection {& $pre Workflow $file integrate} 'execution principal'
 Save-Document $policy $file
 & $pre Policy $file apply
 $policy.targets[6].rows='all'
 Save-Document $policy $file
 Expect-Rejection {& $pre Policy $file apply} 'policy drift'
 foreach($case in @(
  @({param($x) $x.objects[1].parent='EXP_Lines'},'cycle'),
  @({param($x) $x.objects[1].parent='EXP_Missing'},'Unclassified'),
  @({param($x) $x.objects[0].owner=''},'Missing owner'),
  @({param($x) $x.objects[0].operations[2].states=@()},'source states'),
  @({param($x) $x.objects[2].operations[0].method='Save';$x.objects[2].operations[0].action='update'},'native SmartBox reads'),
  @({param($x) $x.objects[0].operations[0].allow=@('Unknown')},'Invalid principal')
 )){
  $x=$fixture|ConvertFrom-Json
  & $case[0] $x
  Save-Document $x $path
  Expect-Rejection {& $check $path -Quiet} $case[1]
 }
 $x=$fixture|ConvertFrom-Json
 $x.objects[2].boundary='ProtectedService'
 $x.objects[2]|Add-Member facade EXP_SafeReference
 $x.objects[2].operations[0]|Add-Member caller Caller
 Save-Document $x $path
 $forms.application.views[0]=@{type='list';smartObject='EXP_Reference';defaultListMethod='GetList'}
 Save-Document $forms $file
 Expect-Rejection {& $pre Forms $file plan} 'Raw SmartBox'
 $forms.application.views[0].smartObject='EXP_SafeReference'
 Save-Document $forms $file
 & $pre Forms $file plan
 $c.roles=@()
 $c.objects=@($c.objects[0])
 $c.objects[0].operations=@($c.objects[0].operations[0])
 $c.objects[0].operations[0].allow=@('Owner')
 Save-Document $c $path
 & $check $path -Quiet
 $c.deferred=@('Confirm reviewer scope')
 Save-Document $c $path
 Expect-Rejection {& $check $path -RequireResolved} 'deferred'
 $simple=@{schemaVersion=1;code='EXP';roles=@();objects=@(@{name='EXP_Country';key='Code';store='SmartBox';scope='all';boundary='Shared';operations=@(@{method='GetList';action='read';allow=@('Authenticated')})})}
 Save-Document $simple $path
 & $check $path -Quiet
 'PASS data-first design, no-role ownership, reference reads, SQL, SmartBox, Forms, workflow, policy and negative checks'
}finally{
 foreach($temp in $file,$path){if(Test-Path -LiteralPath $temp){Remove-Item -LiteralPath $temp}}
 [IO.Directory]::Delete($dir)
}
