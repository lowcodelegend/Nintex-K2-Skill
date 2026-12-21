# Inspect the native trial through K2 clients. No business database connection.
param([Parameter(Mandatory)][ValidateSet('Seed','Authorize','History','Inspect','State','VerifySeed','Post','Tasks')][string]$Operation,
 [Parameter(Mandatory)][string]$Manifest,[string]$Confirmation,[string]$Output)
$ErrorActionPreference='Stop'
if($Operation -in 'Seed','Authorize','Post' -and $Confirmation -cne 'confirm'){throw 'Confirm the scoped pilot operation.'}
if($PSVersionTable.PSEdition -eq 'Core'){
 & powershell.exe -NoProfile -NonInteractive -File $PSCommandPath @PSBoundParameters
 if($LASTEXITCODE){throw "SmartBox $Operation failed. Check the project receipts."}
 return
}
. "$PSScriptRoot/case-connection.ps1"
$dir=Split-Path $path
function Read-TrialFile($key){Get-Content -LiteralPath "$dir/$key.json" -Raw -Encoding UTF8|ConvertFrom-Json}
$trial=Read-TrialFile trial
$code=$trial.code
$spec=Read-TrialFile brief
$matrix=& "$PSScriptRoot/Get-K2ExpenseMatrix.ps1" -Brief $spec
$kinds='Claim','Line','Policy','Change','Ticket','Review','Round','Entry','Route','Question','Reply','Posting'
$expected=@($kinds|ForEach-Object {$code+'_'+$_})
if($code -cnotmatch '^[A-Z]{3,4}$' -or $trial.kind -cne 'smartbox-expenses' -or $trial.synthetic -ne $true -or
 $spec.shortCode -cne $code -or $m.name -cne "$code.$($spec.title)" -or $m.application.rootCategoryPath -cne "K2 Skills\$($m.name)" -or
 (Compare-Object $expected @($m.smartObjects.systemName) -CaseSensitive) -or $trial.process -cne (Read-TrialFile rights).process){
 throw 'Expected an isolated SmartBox expense pilot and matching manifests.'
}
$inv=[globalization.cultureinfo]::InvariantCulture
$owner=(Read-TrialFile role-Claimants).role.Users[0]
$peer=(Read-TrialFile role-Managers).role.Users[0]
$engine=(Read-TrialFile role-Engine).role.Users[0]
function Get-Actor($name){
 if($name -eq $owner){return 'owner'}
 if($name -eq $peer){return 'peer'}
 if($name -eq $engine){return 'engine'}
 return 'unknown'
}
function New-Receipt($name,$object){
 $object|ConvertTo-Json -Depth 15|Out-File -LiteralPath "$dir/evidence/$name.json" -NoClobber -Encoding utf8
}
function Get-Table($kind){
 $obj=$cl.GetSmartObject($code+'_'+$kind);$obj.MethodToExecute='GetList'
 $r=$cl.ExecuteListDataTable($obj)
 # K2 returns display captions, whereas the manifests and the scorer use system names.
 foreach($p in $obj.ListMethods['GetList'].ReturnProperties){
  $caption=$p.Metadata.DisplayName
  if($caption -and $caption -cne $p.Name -and $r.Columns.Contains($caption)){$r.Columns[$caption].ColumnName=$p.Name}
 }
 return ,$r
}
function Add-Item($kind,$values){
 $obj=$cl.GetSmartObject($code+'_'+$kind);$obj.MethodToExecute='Create'
 foreach($key in $values.Keys){$obj.Properties[$key].Value=[Convert]::ToString($values[$key],$inv)}
 [void]$cl.ExecuteScalar($obj)
}
function Read-Receipt([string]$xml){
 if(!$xml){return $null}
 $doc=New-Object Xml.XmlDocument
 $doc.XmlResolver=$null
 $doc.LoadXml($xml)
 $name=[string]$doc.file.name
 if($name -cnotmatch '^[a-zA-Z0-9_. -]{1,80}$'){throw 'Unexpected receipt name in the synthetic pilot.'}
 $bytes=[Convert]::FromBase64String($doc.file.content)
 $sha=[Security.Cryptography.SHA256]::Create()
 try{$hash=[bitconverter]::ToString($sha.ComputeHash($bytes)).Replace('-','').ToLowerInvariant()}finally{$sha.Dispose()}
 return @{name=$name;bytes=$bytes.Length;sha256=$hash}
}
function Get-NativeState {
 $state=[ordered]@{code=$code;tables=[ordered]@{};utc=[datetime]::UtcNow.ToString('o')}
 foreach($def in $m.smartObjects){
  $kind=$def.systemName.Substring($code.Length+1)
  $table=Get-Table $kind
  $items=@()
  foreach($row in $table.Rows){
   $item=[ordered]@{}
   foreach($p in $def.properties){
    $key=$p.name
    if(!$table.Columns.Contains($key)){throw "Missing field $kind.$key."}
    $v=$row[$key]
    if($v -is [DBNull]){$item[$key]=$null}
    elseif($key -eq 'Claimant'){$item[$key]=Get-Actor $v}
    else{
     $item[$key]=switch($p.type){
      'Decimal'{([decimal]$v).ToString('0.00',$inv)}
      'Date'{([datetime]$v).ToString('yyyy-MM-dd',$inv)}
      'Number'{[int]$v}
      'AutoNumber'{[int]$v}
      'YesNo'{[Convert]::ToBoolean($v)}
      'File'{Read-Receipt ([string]$v)}
      'Text'{[string]$v}
      default{throw "Unexpected evidence property $kind.$key."}
     }
    }
   }
   $items+=$item
  }
  $state.tables[$kind]=$items
 }
 return $state
}
function Test-InitialPolicy {
 $table=Get-Table Policy
 if($table.Rows.Count -ne $matrix.rows.Count){throw 'Wrong policy size.'}
 foreach($r in $matrix.rows){
  $match=@($table.Rows|Where-Object {$_.Category -ceq $r.category -and $_.ManagerRule -ceq 'Always' -and [decimal]$_.FinanceFrom -eq $r.limit})
  if($match.Count -ne 1){throw 'Initial approval levels differ.'}
 }
}
try{
 foreach($lib in 'SmartObjects.Client','Workflow.Management'){[void][Reflection.Assembly]::LoadFrom("$bin/SourceCode.$lib.dll")}
 $cl=New-Object SourceCode.SmartObjects.Client.SmartObjectClientServer
 Open-K2Service $cl
 $ids=@()
 foreach($name in $expected){$ids+=@{name=$name;id=$cl.GetSmartObject($name).Guid.ToString()}}
 $file="$dir/box-ids.json"
 if($Operation -eq 'Seed' -and !(Test-Path -LiteralPath $file)){
  foreach($kind in $kinds){if((Get-Table $kind).Rows.Count){throw 'Require fresh empty SmartBox data.'}}
  @{code=$code;objects=$ids}|ConvertTo-Json -Depth 5|Out-File -LiteralPath $file -NoClobber -Encoding utf8
 }
 $owned=Read-TrialFile box-ids
 if($owned.code -cne $code -or $owned.objects.Count -ne $ids.Count){throw 'Wrong ownership receipt.'}
 foreach($row in $ids){
  if(@($owned.objects|Where-Object {$_.name -ceq $row.name -and $_.id -eq $row.id}).Count -ne 1){throw 'SmartBox identity changed.'}
 }
 if($Operation -eq 'Seed'){
  if(Test-Path -LiteralPath "$dir/methods-granted.json"){throw 'Seed before applying methods.'}
  foreach($kind in $kinds){if($kind -ne 'Policy' -and (Get-Table $kind).Rows.Count){throw 'Seed before using the pilot.'}}
  $current=Get-Table Policy
  foreach($r in $matrix.rows){
   if($r.category -notin $current.Rows.Category){
    Add-Item Policy @{Category=$r.category;ManagerRule='Always';FinanceFrom=$r.amount;Reason='Initial approval policy'}
   }
  }
  Test-InitialPolicy
  "Verified $($matrix.rows.Count) approval matrix rows."
  return
 }
 if($Operation -eq 'VerifySeed'){
  Test-InitialPolicy
  New-Receipt seed (Get-NativeState)
  return
 }
 if($Operation -in 'Inspect','State'){
  $state=Get-NativeState
  if($Operation -eq 'State'){New-Receipt state $state}
  else{Write-Output ($state|ConvertTo-Json -Depth 10 -Compress)}
  return
 }
 if($Operation -eq 'Post'){
  . "$PSScriptRoot/../assets/expenses/post.ps1"
  return
 }
$folder=Join-Path (Split-Path $bin) 'Host Server\Bin'
foreach($dll in 'Common','Interfaces','Client'){[void][Reflection.Assembly]::LoadFrom("$folder\SourceCode.Authorization.$dll.dll")}
$ac=New-Object SourceCode.Authorization.Client.AuthorizationClient
try{Open-K2Service $ac;$actor=$ac.GetCurrentUser()}finally{if($ac.Connection){$ac.Connection.Close()};$ac.Dispose()}
 $wm=New-Object SourceCode.Workflow.Management.WorkflowManagementServer
 foreach($role in $trial.roles){
  if($role -cnotin 'Claimants','PolicyAdmins','Managers','Finance','Engine' -or
    $actor -in (Read-TrialFile "role-$role").role.Users){throw 'Require a separate reporting identity.'}
 }
 Open-K2Service $wm
 $pset=$wm.GetProcSet($trial.process)
 if(!$pset.ProcSetID -or $pset.FullName -cne $trial.process){throw 'Workflow mismatch.'}
 $id=$pset.ProcSetID
 $rows=@($wm.GetProcessUserPermissions($id)|Where-Object UserName -eq $actor)
 if($Operation -eq 'Authorize' -and !$rows.Count){
  if($Confirmation -cne 'confirm'){throw 'Confirm project-only report access.'}
  $rights=New-Object SourceCode.Workflow.Management.Permissions
  $row=New-Object SourceCode.Workflow.Management.ProcSetPermissions
  $row.ProcSetID=$id;$row.UserName=$actor;$row.View=$true
  [void]$rights.Add($row)
  if(!$wm.UpdateOrAddProcUserPermissions($id,$rights)){throw 'Reporter assignment failed.'}
  $rows=@($wm.GetProcessUserPermissions($id)|Where-Object UserName -eq $actor)
 }
 if($rows.Count -ne 1 -or !$rows[0].View -or $rows[0].Admin -or $rows[0].Start){throw 'Verify separate workflow report rights.'}
 if($Operation -eq 'Authorize'){'Verified independent workflow reporting access.';return}

 $work=@($wm.GetWorklistItems('',$trial.process,'','','','','')|Where-Object ProcName -eq $trial.process)
 $runs=@($wm.GetProcessInstancesAll($trial.process,'','')|Where-Object ProcSetID -eq $id|ForEach-Object {
  [enum]::Parse([SourceCode.Workflow.Management.ProcessInstanceStatus],[string]$_.Status).ToString()
 })
 if($Operation -eq 'Tasks'){
  # Local ephemeral IPC only. Never save task serials in a report.
  $tasks=@(foreach($w in $work){
   if($w.ProcessInstanceStatus -eq 'Active'){
    @{instance=$w.ProcInstID;destination=$w.ActInstDestID;task=$w.ActivityName;actor=(Get-Actor $w.Destination);status=[string]$w.Status}
   }
  })
  @{processSet=[int]$id;tasks=$tasks;states=@($runs)}|ConvertTo-Json -Depth 5 -Compress
  return
 }
 if($work.Count -or @($runs|Where-Object {$_ -notin 'Completed','Deleted'}).Count){throw 'Reconcile outstanding work before closing the pilot.'}
 $reviews=Get-Table Review
 # Management returns in-flight processes. Use the reporting SmartObject for completed instances.
 $all=$cl.GetSmartObject('Process_Instance');$all.MethodToExecute='List'
 $all.Properties['ProcessSetID'].Value=[string]$id
 $all.Properties['IncludeDeletedStatus'].Value='True'
 for($i=0;$i -lt 15;$i++){
  $reports=$cl.ExecuteListDataTable($all)
  if($reports.Rows.Count -ge $reviews.Rows.Count -and !@($reports.Rows|Where-Object Status -ne 'Completed').Count){break}
  Start-Sleep -Seconds 1
 }
 if(!$reviews.Rows.Count -or $reports.Rows.Count -ne $reviews.Rows.Count -or $i -eq 15 -or
    (Compare-Object @($reports.Rows.'Process Instance ID') @($reviews.Rows.ProcessId))){throw 'Unexpected count or identity of K2 instances.'}
 function Get-Report($kind,$instance){
  $o=$cl.GetSmartObject($kind);$o.MethodToExecute='List'
  $o.Properties['ProcessInstanceID'].Value=[string]$instance
  $t=$cl.ExecuteListDataTable($o)
  return ,$t
 }
 $proof=[ordered]@{code=$code;verifiedUtc=[datetime]::UtcNow.ToString('o');process=$trial.process;processSet=[int]$id;active=0;instances=@()}
 foreach($r in $reviews.Rows){
  $instance=[int]$r.ProcessId
  for($attempt=0;$attempt -lt 15;$attempt++){
   $procs=Get-Report Process_Instance $instance
   $activities=Get-Report Activity_Instance_Destination $instance
   $ended=@($activities.Rows|Where-Object {$_.Status -eq 'Completed' -and $_.'Final Action' -isnot [DBNull] -and $_.'Final Action'}|Sort-Object {[int]$_.'Activity Instance Destination ID'})
   if($procs.Rows.Count -eq 1 -and $procs.Rows[0].Status -eq 'Completed' -and $ended.Count){break}
   Start-Sleep -Seconds 1
  }
  if($attempt -eq 15 -or $procs.Rows[0].Originator -ne $owner -or $r.Claimant -ne $owner -or $instance -in $proof.instances.number){throw "Invalid origin or incomplete process $instance."}
  $run=[ordered]@{number=$instance;claim=[int]$r.ClaimId;origin='owner';state=$r.Status;completed=([datetime]$procs.Rows[0].'Finish Date').ToString('yyyy-MM-dd',$inv);decisions=@()}
  foreach($row in @($procs.Rows)+@($activities.Rows)){
   if($row.'Process Instance ID' -ne $instance -or $row.'Process Name' -cne ($trial.process -split '\\')[-1] -or $row.Folio -cne $procs.Rows[0].Folio -or
      $row.Status -notin 'Completed','Expired'){throw "Mismatched history for $instance."}
  }
  foreach($act in $ended){
   $subject=Get-Actor $act.Destination
   if($subject -notin 'owner','peer'){throw 'Unrecognised task destination.'}
   $run.decisions+=@{assigned=([datetime]$act.'Start Date').ToString('yyyy-MM-dd',$inv);actor=$subject;action=$act.'Final Action';task=$act.'Activity Display Name'}
  }
  $proof.instances+=$run
 }
 New-Receipt history $proof
}finally{foreach($service in $wm,$cl){if($service.Connection){$service.Connection.Close()}}}
