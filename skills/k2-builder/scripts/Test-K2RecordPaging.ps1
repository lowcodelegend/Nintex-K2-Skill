#requires -Version 7.2
# Extra data for the disposable expense benchmark only. Never run on the retained project.
param([Parameter(Mandatory)][ValidateSet('Seed','Restore')][string]$Action,
 [Parameter(Mandatory)][string]$Manifest,[Parameter(Mandatory)][string]$Evidence,[switch]$Confirm)
$ErrorActionPreference='Stop'
if(!$Confirm){throw 'Confirm the temporary expense paging fixture.'}
. "$PSScriptRoot/record-database.ps1"
try{
 $folder=(Resolve-Path -LiteralPath $Evidence).Path
 $ticket="$folder/window.json"
 $done=Get-Content "$folder/state.json" -Raw|ConvertFrom-Json
 if($done.code -cne $code -or $done.kind -cne 'expense' -or $trial.kind -cne 'expense' -or
    $done.counts.Record -ne 2 -or $done.verified.Count -lt 20){throw 'Complete the two-record expense trial first.'}
 $who=(Read-TrialFile role-Submitters).role.Users[0]
 if($Action -eq 'Seed'){
  if(Test-Path -LiteralPath $ticket){throw 'Existing paging receipt. Check the scoped records before any further operations.'}
  $token='Rows'+[guid]::NewGuid().ToString('N').Substring(0,12)
  $bind=@{who=$who;token=$token}
  $record=@{code=$code;scenario=$done.id;token=$token;extra=103}
  $record|ConvertTo-Json|Out-File -LiteralPath $ticket -Encoding utf8 -NoClobber
  $added=Read-TrialScalar @'
SET XACT_ABORT ON;
SET NOCOUNT ON;
BEGIN TRAN;
IF (SELECT COUNT(*) FROM __APP__.Record WITH(UPDLOCK,HOLDLOCK))<>2 OR
 (SELECT COUNT(*) FROM __APP__.Record WHERE OwnerFqn=@who AND Status IN ('Approved','Rejected'))<>2
 THROW 51001,'Changed fixture.',1;
DECLARE @created datetime2(3)=SYSUTCDATETIME();
;WITH seq AS (SELECT 1 AS i UNION ALL SELECT i+1 FROM seq WHERE i<103)
INSERT __APP__.Record (OwnerFqn,Subject,Department,Details,Priority,CreatedAt,UpdatedAt)
SELECT @who,CONCAT(@token,N' ',RIGHT(CONCAT('000',i),3)),@token,N'Temporary paging fixture',N'Normal',@created,@created
FROM seq ORDER BY i OPTION(MAXRECURSION 103);
DECLARE @count int=@@ROWCOUNT;
IF @count<>103 THROW 51002,'Incomplete fixture.',1;
COMMIT;
SELECT @count;
'@ $bind
  if($added -ne 103){throw 'Incorrect number of paging rows.'}
  'PASS prepared 103 temporary drafts beside two completed claims.'
 }else{
  $record=Get-Content -LiteralPath $ticket -Raw|ConvertFrom-Json
  if($record.code -cne $code -or $record.scenario -cne $done.id -or $record.token -cnotmatch '^Rows[a-f0-9]{12}$' -or
   $record.extra -ne 103){throw 'Invalid paging receipt.'}
  $remaining=Read-TrialScalar @'
SET XACT_ABORT ON;
SET NOCOUNT ON;
BEGIN TRAN;
DECLARE @total int=(SELECT COUNT(*) FROM __APP__.Record WITH(UPDLOCK,HOLDLOCK));
IF @total NOT IN (2,105) OR
 (SELECT COUNT(*) FROM __APP__.Record WHERE OwnerFqn=@who AND Status IN ('Approved','Rejected'))<>2
 THROW 51003,'Unexpected inventory.',1;
IF @total=105
BEGIN
 ;WITH seq AS (SELECT 1 AS i UNION ALL SELECT i+1 FROM seq WHERE i<103)
 DELETE r FROM __APP__.Record r JOIN seq ON r.Subject=CONCAT(@token,N' ',RIGHT(CONCAT('000',i),3))
 WHERE r.OwnerFqn=@who AND r.Department=@token AND r.Details=N'Temporary paging fixture' AND
  r.Priority='Normal' AND r.Amount=0 AND r.Status='Draft' AND r.Revision=1 AND r.Cycle=0 AND r.CreatedAt=r.UpdatedAt
 OPTION(MAXRECURSION 103);
 IF @@ROWCOUNT<>103 THROW 51004,'Fixture changed. No cleanup applied.',1;
END
COMMIT;
SELECT COUNT(*) FROM __APP__.Record;
'@ @{who=$who;token=$record.token}
  if($remaining -ne 2){throw 'Inspect paging data.'}
  'PASS only the two verified claims remain.'
 }
}finally{$db.Dispose()}
