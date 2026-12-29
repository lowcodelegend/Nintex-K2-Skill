# Whole-object SmartBox method rights for fresh single-claimant pilot objects.
# Native Management exposes users and groups here. Resolve the reviewed one-member role
# snapshots to exact labeled users. Refuse drift rather than resyncing a production policy.
param([Parameter(Mandatory)][ValidateSet('Apply','Verify','Undo')][string]$Operation,
 [Parameter(Mandatory)][string]$Manifest,[string]$Confirmation)
$ErrorActionPreference='Stop'
if($Operation -ne 'Verify' -and $Confirmation -cne 'confirm'){throw 'Confirm applying or removing the scoped method grant set.'}
if($PSVersionTable.PSEdition -eq 'Core'){
 & powershell.exe -NoProfile -NonInteractive -File $PSCommandPath $Operation $Manifest $Confirmation
 if($LASTEXITCODE){throw 'Check the SmartBox method permission receipt.'}
 return
}
. "$PSScriptRoot/case-connection.ps1"
$dir=Split-Path $path
function Read-Definition($key){Get-Content -LiteralPath "$dir/$key.json" -Raw -Encoding utf8|ConvertFrom-Json}
$contract=Read-Definition k2-data-access
$code=$contract.code
$trial=Read-Definition trial
$owned=Read-Definition 'box-ids'
$project=$m.name
if($trial.kind -ceq 'smartbox-project' -and $trial.project){
 $solution=Read-Definition solution
 $project=$trial.project
 if($project -cne $solution.name -or $solution.shortCode -cne $code -or
    $solution.application.rootCategoryPath -cne $m.application.rootCategoryPath -or
    $project -cnotmatch ('^'+[regex]::Escape($code)+'\.[a-zA-Z][a-zA-Z0-9 _()-]{0,60}$') -or
    !$m.name.StartsWith("$code.")){throw 'Unexpected solution ownership.'}
}
if($trial.kind -cnotin 'smartbox-expenses','smartbox-project' -or $trial.code -cne $code -or $code -cnotmatch '^[A-Z]{3,4}$' -or $owned.code -cne $code -or
 $contract.singleClaimantPilot -ne $true -or !$trial.synthetic -or $m.application.rootCategoryPath -cne "K2 Skills\$project" -or
 $contract.objects.Count -ne $m.smartObjects.Count -or $owned.objects.Count -ne $contract.objects.Count){throw 'Unexpected grant scope.'}
& "$PSScriptRoot/Test-K2DataAccess.ps1" -Path "$dir/k2-data-access.json" -Stage SmartBox -Manifest $Manifest -RequireResolved
foreach($lib in 'SmartObjects.Client','SmartObjects.Management'){[void][Reflection.Assembly]::LoadFrom("$bin/SourceCode.$lib.dll")}
$folder=Join-Path (Split-Path $bin) 'Host Server\Bin'
foreach($dll in 'Common','Interfaces','Client'){[void][Reflection.Assembly]::LoadFrom("$folder\SourceCode.Authorization.$dll.dll")}
$ac=New-Object SourceCode.Authorization.Client.AuthorizationClient
try{Open-K2Service $ac;$operator=$ac.GetCurrentUser()}finally{if($ac.Connection){$ac.Connection.Close()};$ac.Dispose()}
$accounts=@{}
foreach($role in $contract.roles){
 if($role -cnotin 'Claimants','PolicyAdmins','Finance','Managers','Engine'){throw 'Unexpected role.'}
 $r=(Read-Definition "role-$role").role
 if($r.name -cne "$code.$role" -or $r.Users.Count -ne 1 -or $operator -in $r.Users){throw 'Review account separation.'}
 $accounts[$role]=$r.Users[0]
}
if($accounts.Claimants -ne $accounts.PolicyAdmins -or $accounts.Finance -ne $accounts.Managers -or
 @($accounts.Values|Sort-Object -Unique).Count -ne 3){throw 'Expected separate claimant, reviewer and engine.'}
# K2 runs workflow steps as the account in its own settings, not as the deployment account.
$workflowAccount=''
$hostFile=Join-Path $folder 'K2HostServer.exe.config'
if(Test-Path -LiteralPath $hostFile){
 [xml]$hostConfig=Get-Content -LiteralPath $hostFile -Raw
 $workflowAccount=[string]@($hostConfig.configuration.appSettings.add|Where-Object key -eq 'administratorFQN')[0].value
}
if($workflowAccount -and $accounts.Engine -ne $workflowAccount){
 Write-Warning "Engine is $($accounts.Engine), but K2 is set to run workflow steps as $workflowAccount. Workflows can fail at their first SmartBox step."
}
$client=New-Object SourceCode.SmartObjects.Client.SmartObjectClientServer
$admin='com_K2_System_SmartBox_SmartObject_ObjectAdmin'
$columns='Create','Delete','GetList','Load','Save','ModifyObject'
function Get-GrantList($object){
 $o=$client.GetSmartObject($admin);$o.MethodToExecute='List'
 $o.Properties['ObjectName'].Value=$object
 $t=$client.ExecuteListDataTable($o)
 foreach($row in $t.Rows){
  $entry=[ordered]@{Name=$row.Name;Type=$row.Type}
  foreach($c in $columns){$entry[$c]=[bool]$row[$c]}
  [pscustomobject]$entry
 }
}
function Set-GrantList($object,$entries,$action){
 $o=$client.GetSmartObject($admin);$o.MethodToExecute=$action
 $o.Properties['ObjectName'].Value=$object
 $o.Properties['SmartBoxObjectAdmins__SmartBoxObjectAdmin___'].Value=ConvertTo-Json -InputObject @($entries) -Compress
 $saved=$client.ExecuteScalar($o)
 if($saved.Properties['Success'].Value -notin 'True','1'){throw "K2 did not accept method grants on $object."}
}
function Compare-Grants($actual,$expected,$name){
 if($actual.Count -ne $expected.Count){throw "Unexpected method principals on $name."}
 foreach($record in $expected){
  $matches=@($actual|Where-Object {$_.Name -eq $record.Name -and $_.Type -eq 'User'})
  if($matches.Count -ne 1){throw "Wrong identity on $name."}
  foreach($c in $columns){if($matches[0].$c -ne $record.$c){throw "Wrong method grant on $name.$c."}}
 }
}
try{
 Open-K2Service $client
 $mgmt=New-Object SourceCode.SmartObjects.Management.SmartObjectManagementServer
 Open-K2Service $mgmt
 $targets=@()
 $receipt="$dir/methods-granted.json"
 if($Operation -eq 'Apply' -and (Test-Path -LiteralPath $receipt)){throw 'Existing method grant receipt.'}
 if($Operation -ne 'Apply' -and !(Test-Path -LiteralPath $receipt)){throw 'Missing method grant receipt.'}
 $evidence=@()
 foreach($entry in $contract.objects){
  $sys=$entry.name
  $obj=$client.GetSmartObject($sys)
  if($sys -cnotmatch "^$($code)_[A-Za-z][A-Za-z0-9_]{0,55}$" -or $entry.boundary -cne 'SmartBoxMethods' -or
    @($owned.objects|Where-Object {$_.name -ceq $sys -and [guid]$_.id -eq $obj.Guid}).Count -ne 1){throw 'Object identity changed.'}
  $expected=@()
  foreach($actor in @($accounts.Values|Sort-Object -Unique)+@($operator)){
   $keys=@($accounts.Keys|Where-Object {$accounts[$_] -eq $actor})
   $grant=[ordered]@{Name=$actor;DisplayName=$actor;Type='User'}
   $allowed=@()
   foreach($c in $columns){
    $rights=@(($entry.operations|Where-Object method -ceq $c).allow)
    $permit=@($keys|Where-Object {$_ -in $rights}).Count -gt 0
    if($actor -eq $operator){
     # Inspect every result. Local posting is an explicit operator action after final approval.
     $permit=($c -in 'GetList','Load' -or ($trial.kind -eq 'smartbox-expenses' -and $sys -eq ($code+'_Posting') -and $c -eq 'Create'))
    }
    $grant[$c]=$permit
    if($permit){$allowed+=$c}
   }
   if($allowed.Count){
    $expected+=[pscustomobject]$grant
    $who=if($actor -eq $operator){'operator'}elseif($actor -eq $accounts.Engine){'engine'}elseif($actor -eq $accounts.Claimants){'owner'}else{'peer'}
    $evidence+=@{object=$sys;subject=$who;methods=$allowed}
   }
  }
  [xml]$published=$mgmt.GetSmartObjectDefinition($sys)
  $internal=$published.SelectSingleNode('/smartobjectroot/metadata/service/key[@name="serviceobject"]').InnerText
  $services=@($published.SelectNodes('//serviceinstance/objects/object'))
  if([guid]$published.DocumentElement.guid -ne $obj.Guid -or $internal -cnotmatch "^$($sys)_[a-f0-9]{8}$" -or
    $services.Count -ne 5 -or @($services|Where-Object {$_.Name -cne $internal}).Count){throw 'Unexpected SmartBox service mapping.'}
  $actual=@(Get-GrantList $internal)
  if($Operation -eq 'Apply'){
   if($actual.Count){throw "Method rights already defined on $sys."}
  }else{Compare-Grants $actual $expected $sys}
  $targets+=@{name=$internal;grants=$expected}
 }
 if($Operation -eq 'Apply'){
  @{code=$code;entries=$evidence}|ConvertTo-Json -Depth 8|Out-File -LiteralPath $receipt -NoClobber -Encoding utf8
  foreach($target in $targets){
   Set-GrantList $target.name $target.grants Update
   Compare-Grants @(Get-GrantList $target.name) $target.grants $target.name
  }
 }elseif($Operation -eq 'Undo'){
  foreach($target in $targets){
   Set-GrantList $target.name $target.grants Delete
   if(@(Get-GrantList $target.name).Count){throw 'Method grants remain.'}
  }
 }else{
  # Read back through the public SmartObject, then exercise a forbidden Save with
  # the unchanged row. Permissions on the public alias alone do not enforce it.
  $denied=$null
  $probe=$null
  if($trial.kind -ceq 'smartbox-project'){
   # The application's reference data can use any declared object and key, including generated keys.
   # Never manufacture business data to perform a negative check.
   $reference=Read-Definition seed
   foreach($def in $m.smartObjects){
    $sys=$def.systemName
    # Seed files hold either one list per object or a shared rows list.
    if(!$reference.$sys.Count -and !@($reference.rows|Where-Object object -ceq $sys).Count){continue}
    $list=$client.GetSmartObject($sys)
    $list.MethodToExecute='GetList'
    $rows=$client.ExecuteListDataTable($list)
    if(!$rows.Rows.Count){throw 'Expected seeded reference rows for the permission probe.'}
    $source=$client.GetSmartObject($sys)
    $source.MethodToExecute='Load'
    $keys=@($def.properties|Where-Object key -eq $true)
    if(!$keys.Count){throw 'Expected a reference key.'}
    foreach($key in $keys){
     $column=if($rows.Columns.Contains($key.name)){$key.name}else{$key.displayName}
     if(!$rows.Columns.Contains($column)){throw 'Cannot resolve reference key.'}
     $source.Properties[$key.name].Value=[string]$rows.Rows[0][$column]
    }
    $probe=$client.ExecuteScalar($source)
    foreach($key in $keys){
     if($probe.Properties[$key.name].Value -ne $source.Properties[$key.name].Value){throw 'Reference key changed.'}
    }
    break
   }
  }else{
   $category=(Read-Definition trial).matrix.standard
   $policy=$client.GetSmartObject($code+'_Policy')
   $policy.MethodToExecute='Load'
   $policy.Properties['Category'].Value=$category
   $probe=$client.ExecuteScalar($policy)
   if($probe.Properties['Category'].Value -cne $category){throw 'No policy record for the read-only operator.'}
  }
  if($null -ne $probe){
   $probe.MethodToExecute='Save'
   $denied=$false
   try{[void]$client.ExecuteScalar($probe)}catch{
    if($_.Exception.InnerException.GetType().Name -ne 'SecurityException'){throw}
    $denied=$true
   }
   if(!$denied){throw 'Reference Save allowed for the read-only operator.'}
  }
  [void][IO.Directory]::CreateDirectory("$dir/evidence")
  if($null -eq $denied){Write-Warning 'No seeded reference row, so a refused Save was not tested.'}
  @{code=$code;entries=$evidence;operatorSaveDenied=$denied;checked=[datetime]::UtcNow.ToString('o')}|ConvertTo-Json -Depth 8|Out-File -LiteralPath "$dir/evidence/permissions.json" -Encoding utf8
 }
 "Checked $($targets.Count) object-level permission sets."
 if($Operation -eq 'Apply'){'Start one workflow now and read the stored result, before you build on these rights.'}
}finally{foreach($service in $client,$mgmt){if($service.Connection){$service.Connection.Close()}}}
