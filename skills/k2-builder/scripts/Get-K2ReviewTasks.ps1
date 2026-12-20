# Read-only projection for local service-case handoffs. Do not expose serials, names or request contents.
param([string]$Manifest)
$ErrorActionPreference='Stop'
if($PSVersionTable.PSEdition -eq 'Core'){
    & powershell.exe -NonInteractive -NoProfile -File $PSCommandPath @PSBoundParameters
    if($LASTEXITCODE){throw 'Worklist inspection failed.'}
    return
}
. "$PSScriptRoot/case-connection.ps1"
$code=$m.process.Split('.')[0]
if($code -cnotmatch '^[A-Z]{3,4}$' -or $m.process -ne "$code.ServiceCases WFs\$code.Case Review"){throw 'Expected a service-case process.'}
[void][Reflection.Assembly]::LoadFrom("$bin/SourceCode.Workflow.Management.dll")
$s=New-Object SourceCode.Workflow.Management.WorkflowManagementServer
try{
    Open-K2Service $s
    $rows=$s.GetWorklistItems('',$m.process,'','','','','')
    foreach($w in $rows){
        if($w.ProcName -ne $m.process -or $w.ProcessInstanceStatus -ne 'Active'){continue}
        [ordered]@{
            instance=$w.ProcInstID;destination=$w.ActInstDestID;item=$w.ID;task=$w.ActivityName
            status=[string]$w.Status;start=$w.StartDate.ToString('o')
            sdkOwner=($w.Destination -eq $m.startUser)
            runtimeOwner=($w.Destination -eq $m.runtimeStartUser)
            coordinator=($w.Destination -in $m.role.Users)
        }|ConvertTo-Json -Compress
    }
}finally{if($s.Connection){$s.Connection.Close()}}
