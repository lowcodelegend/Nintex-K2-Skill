# Windows K2 SDK observer. Receipts contain actor aliases and attachment digests only.
param([Parameter(Mandatory)][ValidateSet('Seed','Authorize','Inspect','Tasks','History','WithdrawTests')][string]$Operation,
 [Parameter(Mandatory)][string]$Manifest,[Parameter(Mandatory)][string]$Builder,[string]$Confirmation)
$ErrorActionPreference='Stop'
if($Operation -in 'Seed','Authorize','WithdrawTests' -and $Confirmation -cne 'confirm'){throw 'Confirmation required.'}
if($PSVersionTable.PSEdition -eq 'Core'){
 & powershell.exe -NoProfile -NonInteractive -File $PSCommandPath @PSBoundParameters
 if($LASTEXITCODE){throw "SmartBox $Operation failed. Check the project receipts."}
 return
}
. "$Builder/case-connection.ps1"
$dir=Split-Path $path
function Read-TrialFile($key){Get-Content -LiteralPath "$dir/$key.json" -Raw -Encoding UTF8|ConvertFrom-Json}
$trial=Read-TrialFile trial
$code=$trial.code
$expected=@($m.smartObjects.systemName)
if($code -cnotmatch '^[A-Z]{3,4}$' -or $trial.kind -cne 'smartbox-project' -or $trial.synthetic -ne $true -or
   $code -cne (Split-Path $dir -Leaf) -or !$m.name.StartsWith("$code.") -or
   $trial.project -cne (Read-TrialFile solution).name -or $m.application.rootCategoryPath -cne "K2 Skills\$($trial.project)" -or
   !$trial.process.StartsWith("$($trial.project) WFs\$code.") -or $trial.process -cne (Read-TrialFile rights).process -or
   !$expected.Count -or @($expected|Where-Object {$_ -cnotmatch "^$($code)_[a-zA-Z][a-zA-Z0-9_]*$"}).Count){
 throw 'Expected the isolated application and its original process.'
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
 $obj=$cl.GetSmartObject($kind);$obj.MethodToExecute='GetList'
 $r=$cl.ExecuteListDataTable($obj)
 # K2 returns display captions, whereas the manifests and the scorer use system names.
 foreach($p in $obj.ListMethods['GetList'].ReturnProperties){
  $caption=$p.Metadata.DisplayName
  if($caption -and $caption -cne $p.Name -and $r.Columns.Contains($caption)){$r.Columns[$caption].ColumnName=$p.Name}
 }
 return ,$r
}
function Read-Receipt([string]$xml){
 if(!$xml){return $null}
 if($xml.Length -gt 1500000 -or $xml -match '<!'){throw 'Unexpected receipt XML.'}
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
  $kind=$def.systemName
  $table=Get-Table $kind
  $items=@()
  foreach($row in $table.Rows){
   $item=[ordered]@{}
   foreach($p in $def.properties){
    $key=$p.name
    if(!$table.Columns.Contains($key)){throw "Missing field $kind.$key."}
    $v=$row[$key]
    if($v -is [DBNull]){$item[$key]=$null}
    elseif([string]$v -in $owner,$peer,$engine){$item[$key]=Get-Actor $v}
    else{
     $item[$key]=switch($p.type){
      'Decimal'{([decimal]$v).ToString('0.00',$inv)}
      'Date'{([datetime]$v).ToString('yyyy-MM-dd',$inv)}
      'Number'{[int]$v}
      'AutoNumber'{[int]$v}
      'YesNo'{[Convert]::ToBoolean($v)}
      'File'{Read-Receipt ([string]$v)}
      'Text'{[string]$v}
      'DateTime'{([datetime]$v).ToString('s',$inv)}
      'Time'{[string]$v}
      'Image'{Read-Receipt ([string]$v)}
      default{[string]$v}
     }
    }
   }
   $items+=$item
  }
  $state.tables[$kind]=$items
 }
 return $state
}
try{
 foreach($lib in 'SmartObjects.Client','Workflow.Management'){[void][Reflection.Assembly]::LoadFrom("$bin/SourceCode.$lib.dll")}
 $cl=New-Object SourceCode.SmartObjects.Client.SmartObjectClientServer
 Open-K2Service $cl
 $ids=@()
 foreach($name in $expected){$ids+=@{name=$name;id=$cl.GetSmartObject($name).Guid.ToString()}}
 $file="$dir/box-ids.json"
 if($Operation -eq 'Seed'){
  if(Test-Path -LiteralPath $file){throw 'Use a fresh namespace. Do not replay seeding.'}
  foreach($kind in $expected){if((Get-Table $kind).Rows.Count){throw 'Fresh SmartBox data required.'}}
  @{code=$code;objects=$ids}|ConvertTo-Json -Depth 5|Out-File -LiteralPath $file -NoClobber -Encoding utf8
 }
 $owned=Read-TrialFile box-ids
 if($owned.code -cne $code -or $owned.objects.Count -ne $ids.Count){throw 'Wrong ownership receipt.'}
 foreach($row in $ids){
  if(@($owned.objects|Where-Object {$_.name -ceq $row.name -and $_.id -eq $row.id}).Count -ne 1){throw 'SmartBox identity changed.'}
 }
 if($Operation -eq 'Seed'){
  $seed=Read-TrialFile seed
  foreach($entry in $seed.PSObject.Properties){
   if($entry.Name -cnotin $expected){throw 'Unknown reference table.'}
   foreach($record in $entry.Value){
    $obj=$cl.GetSmartObject($entry.Name)
    $obj.MethodToExecute='Create'
    foreach($field in $record.PSObject.Properties){
     $obj.Properties[$field.Name].Value=[Convert]::ToString($field.Value,$inv)
    }
    [void]$cl.ExecuteScalar($obj)
   }
   if((Get-Table $entry.Name).Rows.Count -ne $entry.Value.Count){throw 'Reference data count differs.'}
  }
  New-Receipt seed (Get-NativeState)
  return
 }
 if($Operation -eq 'Inspect'){Get-NativeState|ConvertTo-Json -Depth 12 -Compress;return}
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
 $active=@($wm.GetProcessInstancesAll($trial.process,'','')|Where-Object ProcSetID -eq $id)
 $runs=@($active|ForEach-Object {
  [enum]::Parse([SourceCode.Workflow.Management.ProcessInstanceStatus],[string]$_.Status).ToString()
 })
 if($Operation -eq 'Tasks'){
  # Local ephemeral IPC only. Never save task serials in a report.
  $tasks=@(foreach($w in $work){
   if($w.ProcessInstanceStatus -eq 'Active'){
    @{instance=$w.ProcInstID;destination=$w.ActInstDestID;task=$w.ActivityDisplayName;system=$w.ActivityName;actor=(Get-Actor $w.Destination);status=[string]$w.Status}
   }
  })
  $instances=@(foreach($p in $active){if($p.ProcInstID){[int]$p.ProcInstID}else{[int]$p.ID}})
  @{processSet=[int]$id;tasks=$tasks;states=@($runs);activeInstances=$instances}|ConvertTo-Json -Depth 5 -Compress
  return
 }
 # Process and activity metadata come from K2 reporting, independent of the authored review data.
 $all=$cl.GetSmartObject('Process_Instance');$all.MethodToExecute='List'
 $all.Properties['ProcessSetID'].Value=[string]$id
 $all.Properties['IncludeDeletedStatus'].Value='True'
 $reports=$cl.ExecuteListDataTable($all)
 if($reports.Rows.Count -gt 30){throw 'Unexpected volume of work.'}
 function Get-Report($kind,$instance){
  $o=$cl.GetSmartObject($kind);$o.MethodToExecute='List'
  $o.Properties['ProcessInstanceID'].Value=[string]$instance
  $t=$cl.ExecuteListDataTable($o)
  return ,$t
 }
 $proof=[ordered]@{code=$code;verifiedUtc=[datetime]::UtcNow.ToString('o');process=$trial.process;processSet=[int]$id
  active=$active.Count;work=$work.Count;instances=@()}
 foreach($report in $reports.Rows){
  $instance=[int]$report.'Process Instance ID'
  $procs=Get-Report Process_Instance $instance
  $activities=Get-Report Activity_Instance_Destination $instance
  if($procs.Rows.Count -ne 1 -or $instance -lt 1 -or $instance -in $proof.instances.number){throw 'Changed process identity.'}
  $r=$procs.Rows[0]
  if($r.'Process Name' -cne ($trial.process -split '\\')[-1] -or $r.'Process Instance ID' -ne $instance){throw 'Unexpected process.'}
  $run=[ordered]@{number=$instance;origin=(Get-Actor $r.Originator);state=[string]$r.Status;completed=$null;decisions=@()}
  if($r.Status -eq 'Completed' -and $r.'Finish Date' -isnot [DBNull]){
   $run.completed=([datetime]$r.'Finish Date').ToString('yyyy-MM-dd',$inv)
  }
  foreach($act in @($activities.Rows|Where-Object {$_.Status -eq 'Completed' -and $_.'Final Action' -isnot [DBNull] -and $_.'Final Action'}|
    Sort-Object {[int]$_.'Activity Instance Destination ID'})){
   if($act.'Process Instance ID' -ne $instance -or $act.'Process Name' -cne $r.'Process Name' -or $act.Folio -cne $r.Folio){
    throw 'Inconsistent activity identity.'
   }
   $run.decisions+=@{assigned=([datetime]$act.'Start Date').ToString('yyyy-MM-dd',$inv);actor=(Get-Actor $act.Destination)
    action=$act.'Final Action';task=$act.'Activity Display Name'}
  }
  $proof.instances+=$run
 }
 if($Operation -eq 'History'){$proof|ConvertTo-Json -Depth 8 -Compress;return}
 if($Operation -eq 'WithdrawTests'){
  $before=Read-TrialFile 'evidence/history'
  $started=Read-TrialFile 'evidence/started'
  if($before.processSet -ne $id -or $before.process -cne $trial.process -or $started.code -cne $code -or
    $before.active -ne $active.Count -or $proof.instances.Count -ne $before.instances.Count -or
    @($proof.instances|Where-Object {$_.origin -ne 'owner' -or $_.number -notin $before.instances.number}).Count){
    throw 'Workflow changed or unknown origin. Reconcile before cleanup.'
  }
  # Only our captured, still-open instances from this timed browser test may be withdrawn.
  $deletions=@(foreach($p in $active){
    $n=if($p.ProcInstID){[int]$p.ProcInstID}else{[int]$p.ID}
    $r=@($reports.Rows|Where-Object {$_.'Process Instance ID' -eq $n})
    $original=@($before.instances|Where-Object number -eq $n)
    if($n -le 0 -or $r.Count -ne 1 -or $original.Count -ne 1 -or $original[0].state -ne $r[0].Status -or
       $r[0].Status -in 'Completed','Deleted' -or ([datetime]$r[0].'Start Date').ToUniversalTime() -lt ([datetime]$started.utc).ToUniversalTime().AddSeconds(-5)){
     throw 'Unknown or changed process. Reconcile before cleanup.'
    }
    $n
  })
  foreach($n in $deletions){if(!$wm.DeleteProcessInstances([int]$n,$true)){throw 'Could not remove disposable work.'}}
  if(@($wm.GetProcessInstancesAll($trial.process,'','')|Where-Object ProcSetID -eq $id).Count){throw 'Unreconciled work.'}
 }
}finally{foreach($service in $wm,$cl){if($service.Connection){$service.Connection.Close()}}}
