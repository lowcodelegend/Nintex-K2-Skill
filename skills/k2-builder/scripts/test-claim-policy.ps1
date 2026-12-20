param([string]$Manifest,[string]$Confirmation,[ValidateSet("samples")][string]$Scenario)
$ErrorActionPreference="Stop"
if($PSVersionTable.PSEdition -eq 'Core'){& powershell.exe -NonInteractive -NoProfile -File $PSCommandPath @PSBoundParameters;if($LASTEXITCODE){throw 'Claim test failed'};return}
. "$PSScriptRoot/case-connection.ps1"
if($Confirmation -cne 'confirm' -or $m.name -cnotmatch '^([A-Z]{3,4})\.Claims$'){throw 'Confirm a synthetic claims application.'}
$prefix=$Matches[1]+'_ClaimSql_'+$Matches[1]+'_'
[void][Reflection.Assembly]::LoadFrom("$bin/SourceCode.SmartObjects.Client.dll")
$s=New-Object SourceCode.SmartObjects.Client.SmartObjectClientServer
Open-K2Service $s
try{
function Invoke-ClaimMethod([string]$Name,$Inputs){
    $obj=$s.GetSmartObject($prefix+$Name)
    $obj.MethodToExecute='List'
    $method=$obj.ListMethods['List']
    if(!$method -or $method.Parameters.Name -contains 'Caller'){throw 'Unexpected method or unprotected caller'}
    foreach($key in $Inputs.Keys){$method.Parameters[$key].Value=[string]$Inputs[$key]}
    try{return ,$s.ExecuteListDataTable($obj)}
    catch{
        $ex=$_.Exception.GetBaseException()
        $reasons=($ex.BrokerData|ForEach-Object {$_.Message}) -join ' '
        if($reasons){throw "$Name failed $reasons"}
        throw
    }
}
function Assert-ClaimError([scriptblock]$Action,[string]$Expected){
    try{[void](& $Action)}catch{if($_.Exception.ToString().Contains($Expected)){return};throw}
    throw "Expected business rejection: $Expected"
}
$policy=Get-Content (Join-Path (Split-Path $path) 'policy.json') -Raw -Encoding UTF8|ConvertFrom-Json
$actor=if($k.integrated){[Security.Principal.WindowsIdentity]::GetCurrent().Name}elseif($k.domain){$k.domain+'\'+$k.userName}else{$k.userName}
$user=$k.securityLabel+':'+$actor
$expected=@($policy.roles|Where-Object {$user -in $_.Users}|ForEach-Object {$_.name.Split('.')[1]})
$roles=@((Invoke-ClaimMethod MyAccess @{}).Rows|ForEach-Object RoleName)
if(!$roles.Count -or (Compare-Object $expected $roles)){throw 'Wrong connected user roles.'}
$checks=@{Manager='ManagerTotals';Administrator='AccessCounts';Reviewer='ReviewQueue';Requester='MyClaims'}
foreach($role in $checks.Keys){
    $method=$checks[$role]
    if($role -in $roles){
        $data=Invoke-ClaimMethod $method @{}
        if($role -eq 'Administrator' -and $data.Rows.Count -ne 4){throw 'Role report mismatch.'}
        Write-Output "Allowed $method"
    }else{
        Assert-ClaimError {Invoke-ClaimMethod $method @{}} 'Role required'
        Write-Output "Denied $method"
    }
}
if($Scenario -eq 'samples' -and 'Requester' -in $roles){
    $code=$policy.code
    if($code -cnotmatch '^[A-Z]{3,4}$' -or $m.name -ne "$code.Claims"){throw 'Unexpected fixture.'}
    $db=New-Object Data.SqlClient.SqlConnection "Server=localhost;Database=$code.ClaimStore;Integrated Security=True;Pooling=False"
    try{
        $db.Open()
        $query=$db.CreateCommand()
        $query.CommandText="SELECT CONVERT(varchar(36),service_broker_guid) FROM sys.databases WHERE name=DB_NAME()"
        if($query.ExecuteScalar() -ne (Get-Content (Join-Path (Split-Path $path) 'store-id.txt') -Raw).Trim()){throw 'Store mismatch.'}
        $query.CommandText="SELECT Id FROM claims.Claim WHERE OwnerFqn='TEST:OtherOwner' AND Revision=1 AND Amount=93 AND Stage='Draft' AND (SELECT COUNT(*) FROM claims.Claim)=2"
        $other=$query.ExecuteScalar()
        if(!$other -or (Invoke-ClaimMethod MyLines @{RecordId=$other}).Rows.Count){throw 'Missing synthetic peer or exposed lines.'}
        $request=@{Request=[guid]::NewGuid();Items='[{"quantity":1,"price":85}]';RecordId=$other;Version=1;ForReview='false'}
        Assert-ClaimError {Invoke-ClaimMethod SaveDraft $request} 'Reload or request access'
        if($query.ExecuteScalar() -ne $other){throw 'Peer draft changed.'}
        Write-Output 'Denied peer detail and update. Draft unchanged.'
    }finally{$db.Dispose()}
}
if('Requester' -notin $roles){
    Assert-ClaimError {Invoke-ClaimMethod SaveDraft @{Request=[guid]::NewGuid();Items='[]';RecordId=0;Version=0;ForReview='false'}} 'Role required'
    Write-Output 'Denied SaveDraft'
}
if('Reviewer' -notin $roles){
    Assert-ClaimError {Invoke-ClaimMethod Decision @{RecordId=-1;Version=1;Accept='true'}} 'Role required'
    Write-Output 'Denied Decision'
}
}finally{$s.Connection.Close()}
