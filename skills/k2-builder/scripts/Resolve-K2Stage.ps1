# Deterministic reference for testing configured/dynamic stage designs. No access grants or workflow calls.
[CmdletBinding()]
param([Parameter(Mandatory)]$State,[Parameter(Mandatory)]$Command)
$ErrorActionPreference='Stop'
Set-StrictMode -Off
$s=$State|ConvertTo-Json -Depth 30|ConvertFrom-Json
if(!$s.caseId -or $s.mode -cnotin 'configured','dynamic' -or !$s.definitions.Count -or $s.instances -isnot [array]){throw 'Invalid stage state.'}
$keys=@()
foreach($def in $s.definitions){
 if(!$def.key -or !$def.workflow -or !$def.role -or $def.key -in $keys){throw 'Invalid stage definition.'}
 $keys+=$def.key
}
function Copy-Stage($key,$id){
 $def=$s.definitions|Where-Object key -CEQ $key
 if(!$def -or !$id){throw 'Stage outside allowlist.'}
 [pscustomobject]@{id=$id;caseId=$s.caseId;definition=$key;workflow=$def.workflow;role=$def.role;status='Pending';outcome=$null;sequence=0}
}
$ids=@()
foreach($row in $s.instances){
 if(!$row.id -or $row.id -in $ids -or $row.caseId -ne $s.caseId -or $row.status -cnotin 'Pending','Active','Completed','Skipped'){throw 'Corrupt stage instance.'}
 $ids+=$row.id
}
if(@($s.instances|Where-Object status -eq Active).Count -gt 1){throw 'Choose a parallel process design.'}
if($Command.caseId -ne $s.caseId -or $Command.revision -ne $s.revision){throw 'Wrong case or stale revision.'}
switch -CaseSensitive ($Command.action){
 'Initialize' {
  if($s.instances.Count){throw 'Already initialized.'}
  foreach($def in $s.definitions){if(!$def.onDemand){$s.instances+=Copy-Stage $def.key $def.key}}
  if(!$s.instances.Count){throw 'No initial stages.'}
 }
 'Insert' {
  if($s.mode -ne 'dynamic' -or !$Command.id -or $Command.id -in $ids -or !$Command.reason -or !$Command.actor -or $s.ended){throw 'Invalid stage insertion.'}
  $after=[array]::IndexOf($ids,$Command.after)
  if($after -lt 0 -or $s.instances[$after].status -notin 'Pending','Active'){throw 'Insert after an active or pending stage.'}
  $new=Copy-Stage $Command.definition $Command.id
  $new|Add-Member reason $Command.reason
  $new|Add-Member requestedBy $Command.actor
  $s.instances=@(for($i=0;$i -lt $ids.Count;$i++){$s.instances[$i];if($i -eq $after){$new}})
 }
 'Complete' {
  $active=$s.instances|Where-Object status -eq Active
  if(!$active -or $active.id -cne $Command.id -or !$Command.outcome){throw 'Expected the active instance and outcome.'}
  $active.status='Completed'
  $active.outcome=$Command.outcome
 }
 default {throw 'Unknown stage action.'}
}
$i=0
foreach($row in $s.instances){$row.sequence=(++$i)}
if(!($s.instances|Where-Object status -eq Active)){
 $next=$s.instances|Where-Object status -eq Pending|Select-Object -First 1
 if($next){$next.status='Active'}
}
$s|Add-Member ended (-not [bool]($s.instances|Where-Object status -eq Active)) -Force
$s.revision=[int]$s.revision+1
$s
