#requires -Version 7.2
# Independent, offline consistency checks on receipts created by a trusted runner.
[CmdletBinding()]
param([Parameter(Mandatory)][string]$Directory,[switch]$RequireRelease)
$ErrorActionPreference='Stop'
$dir=(Resolve-Path -LiteralPath $Directory).Path
$hashes=[ordered]@{}
function Assert-Proof($ok,$reason){if(!$ok){throw "SmartBox evidence failed. $reason"}}
function Read-Pinned([string]$file){
 if($file -cnotmatch '\A(?:evidence/)?[a-zA-Z0-9][a-zA-Z0-9.-]*\z'){throw 'Unexpected receipt path.'}
 $item=Get-Item -LiteralPath "$dir/$file"
 if($item.LinkType -or $item.PSIsContainer -or $item.Length -gt 16MB){throw 'Invalid receipt.'}
 $hashes[$file]=(Get-FileHash -LiteralPath $item.FullName).Hash
 if($file.EndsWith('.json')){Get-Content -LiteralPath $item.FullName -Raw -Encoding utf8 |ConvertFrom-Json -Depth 100}
}
$begin=Read-Pinned run.json
$end=Read-Pinned run-result.json
$brief=Read-Pinned brief.json
$code=$brief.shortCode
$design=& "$PSScriptRoot/Resolve-K2SmartBoxClaims.ps1" -Brief $brief
$build=& "$PSScriptRoot/Get-K2ApplicationBuild.ps1" -RequireRelease:$RequireRelease
Assert-Proof ($begin.code -ceq $code -and $end.code -ceq $code -and $begin.kind -ceq $design.kind -and
 $begin.generatedBriefSha256 -ceq $hashes['brief.json'] -and $begin.inputSha256 -cmatch '^[0-9A-F]{64}$' -and
 (Split-Path -Leaf $dir) -ceq $code) 'Different input, app or scope.'
foreach($r in $begin,$end){
 Assert-Proof (($build|ConvertTo-Json -Depth 20 -Compress) -ceq ($r.build|ConvertTo-Json -Depth 20 -Compress)) 'Wrong installed release.'
}
$steps=@('Generate','Deploy','Test','Inspect','Export','Verify')
Assert-Proof ($end.operations.Count -eq $steps.Count) 'Incomplete timeline.'
$previous=[datetimeoffset]$begin.started
for($i=0;$i -lt $steps.Count;$i++){
 $s=$steps[$i]
 $record=Read-Pinned "native-$s.done.json"
 Assert-Proof ($record.step -ceq $s -and $record.phase -ceq 'native' -and $record.code -ceq $code -and
  $previous -le [datetimeoffset]$record.started -and [datetimeoffset]$record.started -le [datetimeoffset]$record.ended -and
  ($record|ConvertTo-Json -Compress) -ceq ($end.operations[$i]|ConvertTo-Json -Compress)) 'Different or out-of-order operations.'
 $previous=[datetimeoffset]$record.ended
}
Assert-Proof ($previous -le [datetimeoffset]$end.finished) 'Invalid completion time.'
foreach($name in 'trial','solution','discovery','data','forms','routing','rights','policy','screens','k2-data-access','queries','box-ids','graph','methods-granted'){
 $null=Read-Pinned "$name.json"
}
foreach($name in 'Claimants','Engine','Managers','PolicyAdmins','Finance'){$null=Read-Pinned "role-$name.json"}
$installed=Read-Pinned deployed.json
$readback=Read-Pinned evidence/inventory.json
Assert-Proof ($installed.code -ceq $code -and $readback.artifacts.Count -ge 45 -and
 ($installed|ConvertTo-Json -Depth 30 -Compress) -ceq ($readback|ConvertTo-Json -Depth 30 -Compress)) 'Artifact inventory or consumers changed.'
$receipts=@{}
foreach($name in 'access','permissions','queries','seed','scenario','journey','history','payments','register','state'){
 $value=Read-Pinned "evidence/$name.json"
 Assert-Proof ($value.code -ceq $code) "Unrelated $name."
 $receipts[$name]=$value
}
foreach($name in 'journey','register'){
 $value=$receipts[$name]
 Assert-Proof ($value.complete -eq $true -and $value.journey -ceq $design.kind -and $value.passed.Count -ge 3 -and
  'owner identity' -cin $value.passed.event -and 'peer identity' -cin $value.passed.event) "Incomplete $name test."
}
$t=$receipts.state.tables
$history=$receipts.history
Assert-Proof ($receipts.permissions.operatorSaveDenied -eq $true -and $receipts.access.checked -eq $true -and
 $receipts.queries.queries.Count -eq 5 -and $history.active -eq 0 -and $history.instances.Count -gt 0 -and
 $history.instances.Count -eq $t.Review.Count -and $t.Ticket.Count -eq $t.Review.Count) 'Access or process reconciliation.'
foreach($record in $t.Review){
 Assert-Proof (@($history.instances|Where-Object {$_.claim -eq $record.ClaimId -and $_.number -eq $record.ProcessId -and $_.state -ceq $record.Status}).Count -eq 1) 'Process and claim disagree.'
}
Assert-Proof ($t.Posting.Count -eq @($t.Review|Where-Object Status -ceq Approved).Count -and $t.Posting.Count -eq $receipts.payments.postings.Count) 'Payment count differs.'
foreach($p in $receipts.payments.postings){
 Assert-Proof ($p.file -ceq "$code-$($p.claim).csv" -and $p.sha256 -ceq $p.retriedHash) 'Unexpected export.'
 Read-Pinned "evidence/$($p.file)"
 Assert-Proof ($p.sha256 -eq $hashes["evidence/$($p.file)"]) 'Payment file changed.'
}
foreach($name in 'claim','matrix','history','phone','phone-entry'){Read-Pinned "evidence/$name.png"}
[ordered]@{kind=$design.kind;code=$code;revision=$build.revision;suite=$build.suite;files=$hashes;
 local=@($history.instances).Count;simulated=@($receipts.payments.postings).Count}
