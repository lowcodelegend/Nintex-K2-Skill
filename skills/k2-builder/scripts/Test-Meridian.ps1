[CmdletBinding()]
param([Parameter(Mandatory)][ValidatePattern('^[A-Z]{2}$')][string]$Prefix,[Parameter(Mandatory)][string]$Directory,[Parameter(Mandatory)][string]$EnvironmentName,[switch]$Confirm)
$dir=(Resolve-Path -LiteralPath $Directory).Path
$ErrorActionPreference='Stop'
if(!$Confirm){throw 'Only for a fresh, dedicated synthetic deployment. Specify -Confirm.'}
$Prefix=$Prefix.ToUpperInvariant()
if($Prefix -cnotmatch '^[A-Z]{2}$'){throw 'Use two ASCII letters.'}
$c=$Prefix+'S';$q=$Prefix+'Q';$x=$Prefix+'X'
$run="$PSScriptRoot/../../k2-smartforms/scripts/Test-K2Runtime.ps1"
& "$PSScriptRoot/new-meridian.ps1" -Mode Verify -Directory $dir -Prefix $Prefix -EnvironmentName $EnvironmentName
if($LASTEXITCODE){throw 'Verification failed.'}
& "$PSScriptRoot/Test-MeridianPlan.ps1" -Directory $dir -Prefix $Prefix -EnvironmentName $EnvironmentName
function Read-MeridianScalar($query){
    $db=[Data.SqlClient.SqlConnection]::new('Server=localhost;Database=master;Integrated Security=true;Pooling=False')
    try{$db.Open();$cmd=$db.CreateCommand();$cmd.CommandText=$query;$cmd.ExecuteScalar()}finally{$db.Dispose()}
}
if((Read-MeridianScalar "SELECT (SELECT COUNT_BIG(*) FROM [$c.ServiceCases].[$c].CaseRecord)+(SELECT COUNT_BIG(*) FROM [$x.ClaimStore].claims.Claim)+(SELECT COUNT_BIG(*) FROM [$q.QuoteStore].[$q].Quote)") -ne 0){throw 'Existing transactional data. Reconcile first. Do not replay the suite.'}
$case=@{Code=$c;Manifest="$dir/$c/case-forms.json";Authentication='Attended'}
$claim=@{Code=$x;Manifest="$dir/$x/claim-forms.json";Authentication='Attended'}
& "$PSScriptRoot/Test-MeridianSql.ps1" -Directory $dir -Prefix $Prefix -Confirm
& $run @claim -Journey workspace-check -ExpectedRoles Requester,Administrator,Manager
& $run @claim -Journey workspace-check -ExpectedRoles Requester,Reviewer -SessionName attended-peer
& $run @case -Journey measure
& $run @case -Journey review-start -Confirm |Tee-Object -FilePath "$dir/start.log"
$start=Get-Content "$dir/start.log"|Where-Object {$_ -match '^\{'}|ForEach-Object {$_|ConvertFrom-Json}|Where-Object name -eq 'submit once'
if(!$start.key -or !$start.unique){throw 'Reconcile workflow start.'}
foreach($decision in 'Return','Resubmit','Advance','Approve'){
    $who=if($decision -eq 'Approve'){'attended-peer'}else{'attended-dev'}
    & $run @case -Journey review-task -SessionName $who -Confirm -Decision $decision -CaseId $start.key -TestSubject $start.unique
}
$caseId=[int]$start.key
$stage="SELECT StageCode FROM [$c.ServiceCases].[$c].CaseRecord WHERE CaseId=$caseId"
foreach($i in 1..30){if((Read-MeridianScalar $stage) -eq 'Resolved'){break};Start-Sleep 1}
if((Read-MeridianScalar $stage) -ne 'Resolved'){throw 'Check workflow status before continuing.'}
& $run @case -Journey edit-detail -Confirm
& $run @claim -Journey drafts -Confirm
& $run @claim -Journey draft-isolation -SessionName attended-peer
$schema="[$x.ClaimStore].claims"
if((Read-MeridianScalar "SELECT CASE WHEN (SELECT COUNT(*) FROM $schema.Claim)=2 AND
 (SELECT COUNT(*) FROM $schema.Claim WHERE Amount=21 AND Revision=2 OR Amount=7.25 AND Revision=1)=2 AND
 (SELECT COUNT(*) FROM $schema.Allocation)=6 AND (SELECT COUNT(*) FROM $schema.DraftEvent)=3 AND
 (SELECT COUNT(*) FROM $schema.Attachment WHERE ScanState='Pending')=1 THEN 1 ELSE 0 END") -ne 1){throw 'Check draft totals and receipts.'}
& "$PSScriptRoot/new-quotation.ps1" -EnvironmentName $EnvironmentName -Directory "$dir/$q" -Code $q -Mode Exercise -SessionName attended-peer -Confirm
'PASS Meridian review cycle, adaptive access, drafts, quarantine and lost-response quotation'

