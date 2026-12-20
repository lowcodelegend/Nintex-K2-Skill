param([string]$Manifest,[string]$Confirmation)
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
$key=[guid]::NewGuid()
$request=@{Request=$key;Items='[{"quantity":2,"price":499.99},{"quantity":1,"price":0.02}]';RecordId=0;Version=0;ForReview='false'}
$created=Invoke-ClaimMethod SaveDraft $request
if($created.Rows.Count -ne 1 -or $created.Rows[0].Revision -ne 1){throw 'Invalid creation response'}
$id=$created.Rows[0].ClaimId
Write-Output "Saved synthetic draft $id"
$replayed=Invoke-ClaimMethod SaveDraft $request
if($replayed.Rows[0].ClaimId -ne $id){throw 'Replay did not return the first receipt'}
$lines=Invoke-ClaimMethod MyLines @{RecordId=$id}
$claims=Invoke-ClaimMethod MyClaims @{}
if($lines.Rows.Count -ne 2 -or ($lines.Rows|Measure-Object LineTotal -Sum).Sum -ne 1000 -or
   @($claims.Rows|Where-Object {$_.ClaimId -eq $id -and $_.Amount -eq 1000}).Count -ne 1){throw 'Incorrect line totals'}
$file=[guid]::NewGuid()
$upload=@{RecordId=$id;FileId=$file;DocumentName='sample.pdf';Encoded=[Convert]::ToBase64String([Text.Encoding]::ASCII.GetBytes('%PDF-1.4 synthetic test only'))}
[void](Invoke-ClaimMethod Attach $upload)
[void](Invoke-ClaimMethod Attach $upload)
$files=Invoke-ClaimMethod MyFiles @{RecordId=$id}
if($files.Rows.Count -ne 1 -or $files.Rows[0].ScanState -ne 'Pending' -or
    (Invoke-ClaimMethod ReadFile @{FileId=$file}).Rows.Count){throw 'Quarantine or replay failure'}
$request.Request=[guid]::NewGuid();$request.RecordId=$id;$request.Version=1;$request.ForReview='true'
Assert-ClaimError {Invoke-ClaimMethod SaveDraft $request} 'Uncleared attachments'
[void](Invoke-ClaimMethod RemoveFile @{FileId=$file})
if((Invoke-ClaimMethod MyFiles @{RecordId=$id}).Rows.Count){throw 'Unexpected attachment after delete'}
$sent=Invoke-ClaimMethod SaveDraft $request
if($sent.Rows[0].Revision -ne 2){throw 'Wrong revision'}
$request.Request=[guid]::NewGuid()
Assert-ClaimError {Invoke-ClaimMethod SaveDraft $request} 'Reload or request access'
Assert-ClaimError {Invoke-ClaimMethod Decision @{RecordId=$id;Version=2;Accept='true'}} 'Review denied or stale'
Write-Output 'PASS authenticated claims, atomic lines, replay, totals, attachment upload, quarantine, delete, submit, stale and approval denial'
}finally{$s.Connection.Close()}
