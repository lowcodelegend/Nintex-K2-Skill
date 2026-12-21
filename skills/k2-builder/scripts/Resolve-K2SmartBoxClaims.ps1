#requires -Version 7.2
# Validate the model before using any names in manifests, actions or native Query fields.
[CmdletBinding()]
param([Parameter(Mandatory)]$Brief)
$ErrorActionPreference='Stop'
Set-StrictMode -Off
if($Brief -is [string]){$Brief=Get-Content -LiteralPath $Brief -Raw -Encoding utf8|ConvertFrom-Json}
function Assert-Shape($item,[string]$keys,$name){
 $names=$keys.Split(' ')
 if($item -isnot [pscustomobject] -or (($item.PSObject.Properties.Name|Sort-Object) -join ',') -cne (($names|Sort-Object) -join ',')){
  throw "Check $name. Require exactly $keys."
 }
}
function Assert-Map($item,$map,$name){
 Assert-Shape $item ($map.Keys -join ' ') $name
 foreach($k in $map.Keys){
  if($null -eq $item.$k -or $item.$k.GetType() -ne $map[$k].GetType() -or $item.$k -cne $map[$k]){
   throw "Check $name.$k against the K2 contract."
  }
 }
}
function Assert-Whole($v,$low,$high,$name){
 if(($v -isnot [int] -and $v -isnot [long]) -or $v -lt $low -or $v -gt $high){throw "Check $name. Expected an integer in $low..$high."}
}
Assert-Shape $Brief 'shortCode title pattern synthetic applicationDesign model methods currency financeFrom requireDocument approvalMatrix workflow report accounting' brief
if($Brief.shortCode -isnot [string] -or $Brief.shortCode -cnotmatch '\A[A-Z]{3,4}\z' -or $Brief.shortCode -in 'CON','PRN','NUL','AUX','CPR','RQB','LON','KUEC' -or
   $Brief.title -isnot [string] -or $Brief.title -cnotmatch '\A[A-Za-z][A-Za-z0-9 -]{0,43}[A-Za-z0-9]\z' -or $Brief.title -match '  ' -or
   $Brief.pattern -isnot [string] -or $Brief.pattern -cne 'smartbox-expenses' -or $Brief.synthetic -isnot [bool] -or !$Brief.synthetic){
 throw 'Use a fresh uppercase code, plain application title and the synthetic smartbox-expenses pattern.'
}
Assert-Map $Brief.applicationDesign @{storage='smartbox';access='roles';documents='k2';uiHost='k2';styleProfile=$false} applicationDesign
Assert-Map $Brief.methods @{add='Create';open='Load';edit='Save';remove='Delete';list='GetList'} methods
Assert-Shape $Brief.model 'Claim Line Policy Review' model
Assert-Map $Brief.model.Claim @{ClaimId='AutoNumber';Purpose='Text';CostCentre='Text'} Claim
Assert-Map $Brief.model.Line @{LineId='AutoNumber';ClaimId='Number';ExpenseDate='Date';Category='Text';Description='Text';Amount='Decimal';Receipt='File'} Line
Assert-Map $Brief.model.Policy @{Category='Text';FinanceFrom='Decimal';Reason='Text'} Policy
Assert-Map $Brief.model.Review @{ClaimId='Number';ProcessId='Number';Stage='Text';Status='Text';Total='Decimal';NeedsFinance='YesNo'} Review
if($Brief.currency -isnot [string] -or $Brief.currency -cnotmatch '\A[A-Z]{3}\z' -or $Brief.requireDocument -isnot [bool] -or !$Brief.requireDocument){
 throw 'Use a three-letter currency code and enable mandatory receipts for the SmartBox pilot.'
}
$matrix=& "$PSScriptRoot/Get-K2ExpenseMatrix.ps1" -Brief $Brief
if(!$matrix){throw 'Enter an approval matrix.'}
$w=$Brief.workflow
Assert-Shape $w 'managerDays financeDays correction resumeAt combine match freeze notify' workflow
Assert-Whole $w.managerDays 1 30 managerDays
Assert-Whole $w.financeDays 1 30 financeDays
Assert-Map $w @{managerDays=$w.managerDays;financeDays=$w.financeDays;correction='$originator';resumeAt='Manager';combine='SumByCategory';match='Any';freeze=$true;notify=$false} workflow
Assert-Map $Brief.report @{source='Review';method='GetList';aggregate='COUNT';group='Status'} report
$a=$Brief.accounting
Assert-Shape $a 'columns headerKey lineKey postingDays vatPercent mode' accounting
Assert-Whole $a.columns 54 54 columns
if($a.postingDays -isnot [array] -or $a.postingDays.Count -ne 2){throw 'Supply two monthly payment days.'}
Assert-Whole $a.postingDays[0] 1 30 firstDay
Assert-Whole $a.postingDays[1] ($a.postingDays[0]+1) 31 secondDay
if($a.mode -isnot [string] -or $a.mode -cne 'local' -or $a.vatPercent -isnot [string] -or
   $a.vatPercent -cnotmatch '\A(?:0|[1-9][0-9]?)(?:\.[0-9]{1,2})?\z' -or $a.lineKey -ceq $a.headerKey){throw 'Only the local accounting exercise is supported.'}
foreach($key in $a.headerKey,$a.lineKey){if($key -isnot [string] -or $key -cnotmatch '\A[0-9]{2}\z'){throw 'Use two-digit posting keys.'}}
[pscustomobject]@{kind=$Brief.pattern;code=$Brief.shortCode;storage='smartbox';waves=@('native');matrix=$matrix;spec=$Brief}
