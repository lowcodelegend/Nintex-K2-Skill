# Delegation retains the current owner's action rights. Only the authenticated task owner may run this.
param([string]$Manifest,[int]$Instance,[int]$ItemId,[ValidateSet('Advance','Return')][string]$Action,
      [ValidateSet('plan','confirm')][string]$Operation='plan')
$ErrorActionPreference='Stop'
if($Instance -le 0 -or $ItemId -le 0 -or !$Action){throw 'Require positive process and item IDs and one permitted action.'}
if($PSVersionTable.PSEdition -eq 'Core'){
    & powershell.exe -NonInteractive -NoProfile -File $PSCommandPath @PSBoundParameters
    if($LASTEXITCODE){throw 'Delegation failed. Reconcile before attempting any other change.'}
    return
}
. "$PSScriptRoot/case-connection.ps1"
$to=@($m.role.Users)
$code=$m.process.Split('.')[0]
if($code -cnotmatch '^[A-Z]{3,4}$' -or $m.process -ne "$code.ServiceCases WFs\$code.Case Review" -or
   $m.role.name -ne "$code.Case Coordinators" -or $to.Count -ne 1 -or $m.startUser -eq $to[0] -or
   $to[0] -notmatch '^[^:\s]+:[^:]+$'){throw 'Specify one distinct coordinator.'}
& "$PSScriptRoot/k2access.ps1" verify $Manifest
[void][Reflection.Assembly]::LoadFrom("$bin/SourceCode.Workflow.Client.dll")
$client=New-Object SourceCode.Workflow.Client.Connection
function Get-ReviewItem {
    $items=@($client.OpenWorklist()|Where-Object {
        $_.ProcessInstance.FullName -eq $m.process -and $_.ProcessInstance.ID -eq $Instance -and
        $_.ID -eq $ItemId -and $_.ActivityInstanceDestination.Name -ceq 'Task'
    })
    if($items.Count -ne 1){throw 'Expected one current first review.'}
    $client.OpenWorklistItem($items[0].SerialNumber,'ASP',$false)
}
try{
    $c.Port=$k.workflowPort
    $client.Open($k.host,$c.ToString())
    if(!$client.User.FQN -or $client.User.FQN -ne $m.startUser){throw 'Unexpected workflow identity.'}
    $task=Get-ReviewItem
    if($task.DelegatedUsers.Count -ne 1 -or @($task.DelegatedUsers|Where-Object Name -eq $client.User.FQN).Count -ne 1 -or !$task.Actions[$Action]){throw 'Already delegated or action unavailable.'}
    if($Operation -eq 'plan'){Write-Output "Eligible $Instance/$ItemId. No delegation issued.";return}
    $dest=New-Object SourceCode.Workflow.Client.Destination($to[0],[SourceCode.Workflow.Client.DestinationType]::User)
    $dest.AllowedActions.Add($Action)
    $task.Delegate($dest)
    $stillOwned=Get-ReviewItem
    $delegates=@($stillOwned.DelegatedUsers|Where-Object Name -eq $to[0])
    if($delegates.Count -ne 1 -or !$stillOwned.Actions[$Action]){throw 'Cannot confirm delegate and owner. Inspect without replay.'}
    Write-Output "Verified delegation and retained owner for $Instance."
}finally{$client.Close()}
