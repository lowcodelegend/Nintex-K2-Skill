#requires -Version 7.2
# Child script of Invoke-K2Application. Never continue a write from an incomplete browser receipt.
[CmdletBinding()]
param([ValidateSet('Test','Retire')][string]$Step,[string]$Directory,[string]$Evidence,
 [string]$Accounts,[string]$EnvironmentName,[switch]$Confirm)
$ErrorActionPreference='Stop'
Set-StrictMode -Off
if(!$Confirm -or !(Get-Command Compare-Inventory -CommandType Function -ErrorAction SilentlyContinue) -or
 !$protected -or $Directory -cne $dir -or !$trial.synthetic){throw 'Run via Invoke-K2Application with confirmed project context.'}
$history="$b/Test-K2RecordHistory.ps1"
$state="$b/Test-K2RecordState.ps1"
$parts=if($trial.kind -ceq 'expense'){@('expense')}else{@('investigation','completion')}
function Assert-Receipt([string]$key){
 $receipt=Read-Artifact "$ev/$key.json"
 if(!$receipt.complete -or $receipt.code -cne $code -or $receipt.journey -cne $trial.kind -or
  @($receipt.passed).Count -lt 4){throw "Inspect the $key journey before more writes."}
}
function Invoke-UIPhase([string]$key){
 $out="$ev/$key.json"
 if(Test-Path -LiteralPath $out){throw 'Never replay a trial.'}
 & node "$f/record-journey.cjs" $dir (Resolve-Path -LiteralPath $Accounts).Path $out confirm $key $EnvironmentName "$PSHOME/pwsh.exe"
 if($LASTEXITCODE){throw "Trial interrupted in $key. Reconcile first."}
 Assert-Receipt $key
}
if($Step -eq 'Retire'){
 foreach($key in $parts){Assert-Receipt $key}
 Compare-Inventory "$ev/inventory.json" $deployed
 & $state Retire $data $ev
 Invoke-Bound $history @('Verify',$data,"$ev/final-$([guid]::NewGuid().ToString('N')).json")
 $wf=(Resolve-Path "$b/../../k2-workflows/scripts/k2wf.ps1").Path
 $sql=(Resolve-Path "$b/../../k2-sql-smartobjects/scripts/k2sql.ps1").Path
 Invoke-Bound $wf @('verify',"$dir/dispatch.json")
 Invoke-Bound $sql @('verify','--manifest',$data)
 Invoke-Bound "$b/Set-K2RolePolicy.ps1" @('Undo',"$dir/policy.json",'confirm')
 Invoke-Bound $wf @('cleanup',"$dir/dispatch.json",'--delete-deployed','--confirm')
 Invoke-Bound "$f/k2forms.ps1" @('cleanup','--manifest',$forms,'--manifest-only','--confirm')
 Invoke-Bound $sql @('cleanup','--manifest',$data,'--delete-root-category','--drop-database','--confirm')
 foreach($role in $trial.roles){Invoke-Bound "$b/k2access.ps1" @('remove-role',"$dir/role-$role.json",'confirm')}
 & $e release-short-code --name $EnvironmentName --code $code --solution $summary.name --confirm
 & $e check-short-code --name $EnvironmentName --code $code --live
 $connection=[System.Data.SqlClient.SqlConnection]::new('Server=localhost;Database=master;Integrated Security=True;Connect Timeout=10')
 try{
  $connection.Open();$cmd=$connection.CreateCommand()
  $cmd.CommandText='SELECT COUNT(*) FROM sys.databases WHERE name=@database'
  [void]$cmd.Parameters.AddWithValue('@database',$summary.name)
  if($cmd.ExecuteScalar() -ne 0){throw 'The trial database remains.'}
 }finally{$connection.Dispose()}
 Save-Artifact "$ev/retired.json" @{code=$code;utc=[datetime]::UtcNow.ToString('o');removed=$true}
 "PASS retired $code."
 return
}
if($Step -ne 'Test' -or !$Accounts -or (Test-Path -LiteralPath $ev)){throw 'Use a new evidence directory and the private identity map.'}
$users=Read-Artifact $Accounts
if($users.owner -ne (Read-Artifact "$dir/role-Submitters.json").role.Users[0] -or
 $users.peer -ne (Read-Artifact "$dir/role-Reviewers.json").role.Users[0] -or
 $users.engine -ne (Read-Artifact "$dir/role-Engine.json").role.Users[0]){throw 'Identity map and project differ.'}
if(!$env:NODE_PATH -and (Test-Path "$HOME/.cache/k2-runtime/node_modules/playwright-core")){$env:NODE_PATH="$HOME/.cache/k2-runtime/node_modules"}
$run=[ordered]@{code=$code;id=[guid]::NewGuid().ToString('N').Substring(0,8)}
if($trial.kind -ceq 'expense'){
 $threshold=[decimal]::Parse($design.financeFrom,[cultureinfo]::InvariantCulture)
 $total=[math]::Max(526.47d,$threshold)
 if($total -gt 1000000d){throw 'Use a multi-line finance threshold scenario above the single-line cap.'}
 $run.total=$total.ToString('0.00',[cultureinfo]::InvariantCulture)
}
[void][IO.Directory]::CreateDirectory($ev)
Save-Artifact "$ev/scenario.json" $run
Copy-Item -LiteralPath $deployed -Destination "$ev/inventory.json"
& $state Empty $data $ev
& "$b/Test-K2RecordSql.ps1" -Directory $dir -Confirm |Tee-Object -FilePath "$ev/transactions.log"
Invoke-Bound $history @('Deny',$data)
Invoke-UIPhase $trial.kind
if($trial.kind -eq 'investigation'){
 $work=& $state Escalation $data $ev
 $esc="$b/Invoke-K2RecordEscalation.ps1"
 foreach($op in 'plan','confirm','verify'){Invoke-Bound $esc @($data,[string]$work,$op)}
 Invoke-UIPhase 'completion'
}
Invoke-Bound $history @('Deny',$data)
Invoke-Bound $history @('Verify',$data,"$ev/workflows.json")
& $state Verify $data $ev
"PASS authenticated $code journeys, SQL inspection and workflow reconciliation."
