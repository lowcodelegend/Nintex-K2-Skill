# Creates real cases. Run on a development build through new-service-case -Mode Exercise.
param([string]$Manifest,[string]$Confirmation)
$ErrorActionPreference='Stop'
if($PSVersionTable.PSEdition -eq 'Core'){
    & powershell.exe -NonInteractive -NoProfile -File $PSCommandPath @PSBoundParameters
    if($LASTEXITCODE){throw 'Service case exercise failed.'}
    return
}
if($Confirmation -cne 'confirm'){throw 'Explicit confirmation required.'}
. "$PSScriptRoot/case-connection.ps1"

$code=$m.process.Split('.')[0]
if($code -cnotmatch '^[A-Z]{3,4}$' -or $m.process -ne "$code.ServiceCases WFs\$code.Case Review"){throw 'Unexpected service case process'}
$prefix=$code+'_ServiceSql_'+$code+'_'
foreach($dll in 'SmartObjects.Client','Workflow.Client','Workflow.ItemReferences.Base','Workflow.ItemReferences.SmartObjectItem'){
    [void][Reflection.Assembly]::LoadFrom("$bin\SourceCode.$dll.dll")
}
$server=New-Object SourceCode.SmartObjects.Client.SmartObjectClientServer
$client=New-Object SourceCode.Workflow.Client.Connection
function Invoke-CaseMethod($table,$method,$values){
    $o=$server.GetSmartObject($prefix+$table)
    $o.MethodToExecute=$method
    foreach($key in $values.Keys){$o.Properties[$key].Value=[string]$values[$key]}
    if($method -eq 'List'){return ,$server.ExecuteListDataTable($o)}
    $server.ExecuteScalar($o)
}
function Read-Stage($id){
    $record=Invoke-CaseMethod CaseRecord Read @{CaseId=$id}
    $record.Properties['StageCode'].Value
}
try {
    Open-K2Service $server
    $c.Port=$k.workflowPort
    $client.Open($k.host,$c.ToString())
    $workflow=(Get-Content -LiteralPath (Join-Path (Split-Path $path) 'case-workflow.json') -Raw -Encoding UTF8|ConvertFrom-Json).workflow
    $paths=@('Resolve:Resolved','Close:Closed')
    if($workflow.reviewCycle){
        foreach($task in $workflow.userTask,$workflow.reviewCycle.finalReview,$workflow.reviewCycle.correction){
            if(@($task.assignees).Count -ne 1 -or $task.assignees[0] -cne '$originator'){
                throw 'Exercise requires self-assignment. Use dedicated Runtime sessions for role or named reviewers.'
            }
        }
        $paths=@('Advance:Final,Approve:Resolved','Return:Correction,Resubmit:Review,Advance:Final,Reject:Closed','Return:Correction,Withdraw:Closed')
    }
    foreach($journey in $paths){
        $action=$journey.Split(':')[0]
        $p=$client.CreateProcessInstance($m.process)
        $create=Invoke-CaseMethod CaseRecord Create @{
            Subject="Demo $action - parcel arrived damaged";Details='Inspect the packaging and arrange collection.'
            CategoryCode='Incident';Reporter='TEST:WrongReporter'
        }
        $id=[int]$create.Properties['CaseId'].Value
        if($id -le 0){throw 'Missing identity result'}
        Write-Output "Created case $id"
        $record=Invoke-CaseMethod CaseRecord Read @{CaseId=$id}
        if($record.Properties['Reporter'].Value -ne $m.startUser -or (Read-Stage $id) -ne 'New'){throw 'Bad initial state or reporter'}
        $mine=Invoke-CaseMethod MyCases List @{}
        $row=@($mine.Rows|Where-Object CaseId -eq $id)
        if($row.Count -ne 1 -or ($row[0].DueUtc-$row[0].CreatedUtc).TotalHours -ne 8){throw 'Reporter filter or service target mismatch'}
        $activity=Invoke-CaseMethod Activity Create @{
            CaseId=$id;TaskName="Inspect parcel $id";Progress=25
            StartDate=[datetime]::UtcNow.ToString('yyyy-MM-dd');EndDate=[datetime]::UtcNow.AddDays(2).ToString('yyyy-MM-dd')
        }
        $contact=Invoke-CaseMethod Contact Create @{CaseId=$id;ContactName='Demo Recipient';Email='recipient@example.org'}
        $detail=Invoke-CaseMethod Contact Read @{ContactId=$contact.Properties['ContactId'].Value}
        if($detail.Properties['CaseId'].Value -ne $id){throw 'Wrong contact parent'}
        $timeline=Invoke-CaseMethod MyTimeline List @{}
        if(@($timeline.Rows|Where-Object CaseId -eq $id).Count -ne 1){throw 'Missing timeline item'}
        $ref=New-Object SourceCode.Workflow.ItemReferences.SmartObjectItem.SOItemReferenceManager $p.XmlFields['ItemReferences'].Value
        $fields=New-Object 'System.Collections.Generic.Dictionary[string,string]'
        $fields.Add('CaseId',[string]$id)
        $params=New-Object 'System.Collections.Generic.Dictionary[string,string]'
        $item=New-Object SourceCode.Workflow.ItemReferences.SmartObjectItem.SOItem $fields,$params
        $ref.AddItem($prefix+'CaseRecord',$item)
        $p.XmlFields['ItemReferences'].Value=$ref.ItemReferencesXml
        # Hold the correlation key independently of any process ID returned by Start.
        $folio="$code case $id "+[guid]::NewGuid().ToString('N')
        $p.Folio=$folio
        $client.StartProcessInstance($p,$true)
        $expectedId=$p.ID
        $p=$null # Simulate losing the response before writing a process receipt.
        [void][Reflection.Assembly]::LoadFrom("$bin/SourceCode.Workflow.Management.dll")
        $manager=New-Object SourceCode.Workflow.Management.WorkflowManagementServer
        $c.Port=$k.port
        try{
            Open-K2Service $manager
            $deadline=[datetime]::UtcNow.AddSeconds(25)
            do{
                $candidates=@($manager.GetProcessInstancesAll($m.process,'','')|Where-Object Folio -ceq $folio)
                if(!$candidates.Count){Start-Sleep -Milliseconds 450}
            }until($candidates.Count -or [datetime]::UtcNow -gt $deadline)
            if($candidates.Count -ne 1){throw "Uncertain or duplicate start for case $id. Reconcile manually without replaying Start."}
            $recovered=[int]$candidates[0].ID
            if(!$recovered){$recovered=[int]$candidates[0].ProcInstID}
            if($recovered -ne $expectedId){throw 'Recovered process differs from test oracle.'}
            Write-Output "Started $recovered. Recovered a single process by exact folio."
        }finally{if($manager.Connection){$manager.Connection.Close()}}
        $sequence='New/Review'
        $current='Review'
        $used=@()
        foreach($transition in $journey.Split(',')){
            $action,$expected=$transition.Split(':')
            $deadline=[datetime]::UtcNow.AddSeconds(45)
            do{
                Start-Sleep -Milliseconds 500
                $tasks=@($client.OpenWorklist()|Where-Object {
                    $_.ProcessInstance.FullName -eq $m.process -and $_.ProcessInstance.ID -eq $recovered -and $_.SerialNumber -notin $used
                })
            }until($tasks.Count -or [datetime]::UtcNow -gt $deadline)
            if($tasks.Count -ne 1 -or (Read-Stage $id) -ne $current){throw 'Review task or state missing'}
            $task=$client.OpenWorklistItem($tasks[0].SerialNumber)
            $used+=$tasks[0].SerialNumber
            if(!$task.Actions[$action]){throw "Missing $action on $current"}
            $task.Actions[$action].Execute()
            $deadline=[datetime]::UtcNow.AddSeconds(45)
            do{Start-Sleep -Milliseconds 500}until((Read-Stage $id) -eq $expected -or [datetime]::UtcNow -gt $deadline)
            if((Read-Stage $id) -ne $expected){throw "Case $id did not reach $expected after $action. Reconcile before retry."}
            $current=$expected
            $sequence+="/$expected"
        }
        $events=Invoke-CaseMethod StageHistory List @{}
        $history=($events.Rows|Where-Object CaseId -eq $id|Sort-Object EntryId|ForEach-Object StageCode) -join '/'
        if($history -ne $sequence){throw "Unexpected history $history"}
        $timeline=Invoke-CaseMethod MyTimeline List @{}
        if(@($timeline.Rows|Where-Object CaseId -eq $id).Count){throw 'Closed activity still visible'}
        Write-Output "PASS case $id - $history, reporter, SLA, contacts and timeline"
    }
}finally{
    $client.Close()
    if($server.Connection){$server.Connection.Close()}
}
