# Authenticated, attended development simulation. The stage must be assigned to this test reviewer.
param([Parameter(Mandatory)][string]$Manifest,[int]$ClaimId,[ValidateSet('Start','Recover','Approve','Reject','RecoverDecision')][string]$Operation,[string]$Confirmation,[ValidateSet('interrupt')][string]$Fault)
$ErrorActionPreference='Stop'
if($PSVersionTable.PSEdition -eq 'Core'){
    & powershell.exe -NonInteractive -NoProfile -File $PSCommandPath @PSBoundParameters
    if($LASTEXITCODE){throw 'Dispatch incomplete. Inspect state before any further operation.'}
    return
}
if($Confirmation -cne 'confirm' -or $ClaimId -le 0){throw 'Supply a synthetic ClaimId and confirm'}
. "$PSScriptRoot/case-connection.ps1"
if($m.process -cnotmatch '^([A-Z]{3,4})\.Claims WFs\\\1\.Claim assessment$'){throw 'Unexpected demo workflow'}
$code=$Matches[1]
$store="$code.ClaimStore"
$folio="$code claim $ClaimId"
foreach($dll in 'SmartObjects.Client','Workflow.Client','Workflow.Management'){
    [void][Reflection.Assembly]::LoadFrom("$bin/SourceCode.$dll.dll")
}
$s=New-Object SourceCode.SmartObjects.Client.SmartObjectClientServer
$manager=New-Object SourceCode.Workflow.Management.WorkflowManagementServer
$client=New-Object SourceCode.Workflow.Client.Connection
$db=New-Object Data.SqlClient.SqlConnection "Server=localhost;Database=$store;Integrated Security=True;Pooling=False"
function Invoke-ClaimQuery($text,[int]$pidValue=0){
    $cmd=$db.CreateCommand();$cmd.CommandText=$text
    [void]$cmd.Parameters.AddWithValue('@id',$ClaimId)
    [void]$cmd.Parameters.AddWithValue('@process',$pidValue)
    [void]$cmd.Parameters.AddWithValue('@actor',[string]$m.startUser)
    $dt=New-Object Data.DataTable
    $reader=$cmd.ExecuteReader()
    try{$dt.Load($reader)}finally{$reader.Dispose();$cmd.Dispose()}
    return ,$dt
}
function Get-ReportedDecision([int]$processId){
    $parts=$m.process.Split([char]92)
    foreach($name in 'Process_Instance','Activity_Instance_Destination'){
        $o=$s.GetSmartObject($name)
        $o.MethodToExecute='List'
        $o.Properties['ProcessInstanceID'].Value=[string]$processId
        $t=$s.ExecuteListDataTable($o)
        if($t.Rows.Count -eq 0){return}
        if($t.Rows.Count -ne 1){throw 'Ambiguous process or activity history'}
        $r=$t.Rows[0]
        $folder=if($name -eq 'Process_Instance'){$r.Folder}else{$r.'Process Folder'}
        if($r.'Process Instance ID' -ne $processId -or $r.'Process Name' -cne $parts[1] -or
            $folder -cne $parts[0] -or $r.Folio -cne $folio){throw 'History binding mismatch'}
        if($r.Status -cne 'Completed'){return}
        if($name -eq 'Process_Instance'){
            if($r.Originator -ne $m.startUser){throw 'Wrong fixture originator'}
        }elseif($r.'Activity Display Name' -cne 'Assess claim' -or $r.Destination -ne $m.startUser -or
            $r.'Final Action' -cnotin 'Approve','Reject'){throw 'Unverified reviewer or action'}
    }
    return [string]$r.'Final Action'
}
try{
    $db.Open()
    $marker=Get-Content -LiteralPath (Join-Path (Split-Path $path) 'store-id.txt') -Raw
    if((Invoke-ClaimQuery 'SELECT CONVERT(varchar(36),service_broker_guid) AS Token FROM sys.databases WHERE name=DB_NAME()').Rows[0].Token -ne $marker.Trim()){throw 'Wrong store'}
    if((Invoke-ClaimQuery "SELECT OBJECT_ID('claims.Outcome','U') AS OutcomeId").Rows[0].OutcomeId -is [DBNull]){
        throw 'Missing private outcome ledger. Use a fresh fixture or review the schema migration.'
    }
    Open-K2Service $s
    Open-K2Service $manager
    $c.Port=$k.workflowPort
    $client.Open($k.host,$c.ToString())
    $check="SELECT c.Stage,c.Revision,d.Status,d.ProcessId,o.Actor,o.Accepted,o.Revision AS ProofRevision FROM claims.Claim c JOIN claims.Dispatch d ON c.Id=d.ClaimId LEFT JOIN claims.Outcome o ON o.ClaimId=c.Id AND o.ProcessId=d.ProcessId JOIN claims.Reviewer r ON r.Fqn=@actor WHERE c.Id=@id AND c.OwnerFqn<>@actor AND (r.CanApproveHigh=1 OR d.Route='Standard')"
    $row=(Invoke-ClaimQuery $check).Rows[0]
    if(!$row){throw 'Reviewer denied or claim is no longer pending'}
    if($row.Stage -ne 'Review' -and $Operation -ne 'RecoverDecision'){throw 'Already decided'}
    if($Operation -eq 'Start'){
        if($row.Status -ne 'Pending'){throw 'Already reserved. Reconcile without a second Start.'}
        $p=$client.CreateProcessInstance($m.process)
        $p.Folio=$folio
        $p.DataFields['RequestId'].Value=[string]$ClaimId
        if((Invoke-ClaimQuery 'EXEC claims.ReserveStart @id').Rows.Count -ne 1){throw 'Reservation lost'}
        $client.StartProcessInstance($p,$true)
        Write-Output "Started once for $folio. Test interruption before receipt. Run Recover."
        return
    }
    $prefix=$code+'_ClaimSql_'+$code+'_'
    if($Operation -ne 'RecoverDecision'){
        $active=@($manager.GetProcessInstancesAll($m.process,'','')|Where-Object Folio -ceq $folio)
        if($active.Count -ne 1){throw 'Expected exactly one active folio. Review completed, failed and pending instances. Do not restart.'}
        $processId=[int]$active[0].ID
        if(!$processId){$processId=[int]$active[0].ProcInstID}
        $items=@($client.OpenWorklist()|Where-Object {$_.ProcessInstance.FullName -eq $m.process -and $_.ProcessInstance.ID -eq $processId})
        if($items.Count -ne 1){throw 'Missing or ambiguous task. Do not restart.'}
        if($Operation -eq 'Recover'){
            if($row.Status -eq 'Uncertain'){[void](Invoke-ClaimQuery 'EXEC claims.ConfirmStart @id,@process' $processId)}
            $row=(Invoke-ClaimQuery $check).Rows[0]
            if($row.Status -ne 'Started' -or $row.ProcessId -ne $processId){throw 'Process binding mismatch'}
            Write-Output "Verified one active task and confirmed $folio against process $processId"
            return
        }
        if($row.Status -ne 'Started' -or $row.ProcessId -ne $processId){throw 'Recover before deciding.'}
        $queue=$s.GetSmartObject($prefix+'ReviewQueue')
        $queue.MethodToExecute='List'
        if(@($s.ExecuteListDataTable($queue).Rows|Where-Object {$_.ClaimId -eq $ClaimId -and $_.Revision -eq $row.Revision}).Count -ne 1){throw 'Claim absent from the connected reviewer queue'}
        $item=$client.OpenWorklistItem($items[0].SerialNumber)
        $item.Actions[$Operation].Execute()
        if($Fault -eq 'interrupt'){Write-Output 'Simulated interruption. Use RecoverDecision.';return}
    }else{
        if($row.Status -ne 'Started' -or [int]$row.ProcessId -lt 1){throw 'Missing process binding'}
        $processId=[int]$row.ProcessId
    }
    for($attempt=0;$attempt -lt 10;$attempt++){
        $action=Get-ReportedDecision $processId
        if($action){break}
        Start-Sleep -Seconds 1
    }
    if(!$action){throw 'No completed reporting evidence. Verify View Participate and retry RecoverDecision only.'}
    if($Operation -ne 'RecoverDecision' -and $Operation -ne $action){throw 'Unexpected outcome'}
    $accept=$action -eq 'Approve'
    $stage=if($accept){'Approved'}else{'Rejected'}
    if($row.Stage -ne 'Review'){
        if($row.Stage -ne $stage -or $row.Actor -ne $m.startUser -or $row.Accepted -ne $accept -or
           $row.Revision -ne ($row.ProofRevision+1)){throw 'Persisted decision mismatch'}
        Write-Output "Already verified $action for $folio"
        return
    }
    $rev=[int]$row.Revision
    $bit=[int]$accept
    [void](Invoke-ClaimQuery "EXEC claims.RecordOutcome @actor,@id,@process,$rev,$bit" $processId)
    $decision=$s.GetSmartObject($prefix+'Decision')
    $decision.MethodToExecute='List'
    $argsList=$decision.ListMethods['List'].Parameters
    $argsList['RecordId'].Value=[string]$ClaimId
    $argsList['Version'].Value=[string]$row.Revision
    $argsList['Accept'].Value=[string]$accept
    $receipt=$s.ExecuteListDataTable($decision)
    if($receipt.Rows.Count -ne 1 -or [int]$receipt.Rows[0].Revision -ne ([int]$row.Revision+1)){throw 'Check the task outcome against the database. Never resend the decision automatically.'}
    $saved=(Invoke-ClaimQuery $check).Rows[0]
    if($saved.Stage -ne $stage -or $saved.Revision -ne ($rev+1)){throw 'Persisted decision mismatch'}
    Write-Output "Verified $action for $folio"
}finally{
    $db.Dispose()
    if($s.Connection){$s.Connection.Close()}
    if($manager.Connection){$manager.Connection.Close()}
    $client.Close()
}
