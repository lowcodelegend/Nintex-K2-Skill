# Native single-source K2 Query methods. Parameter names are generated from ordinal slots.
# The workflow supplies the policy values it loads, never browser-supplied totals.
$queries=@()
function Add-NativeQuery($key,$source,$select,$where,$params,$fields){
 $sys=$code+'_'+$source
 $script:queries+=@{name=$code+'_'+$key;source=$sys;method='List';parameters=$params;fields=$fields
  query="SELECT $select FROM $sys.$($methods.list) $where".Trim()}
}
$group=$spec.report.group
Add-NativeQuery ByStatus $spec.report.source "[$group], $($spec.report.aggregate)(*) AS [Claims]" "GROUP BY [$group]" @{} @($group,'Claims')
Add-NativeQuery Cursor Line 'COALESCE(MIN([LineId]),0) AS [NextId]' 'WHERE [ClaimId]=@ClaimKey AND [LineId]>@Previous' @{ClaimKey='Number';Previous='Number'} @('NextId')
$allowed=(@($matrix.rows|ForEach-Object {"'$($_.category)'"}) -join ',')
$noReceipt=if($spec.requireDocument){'[Receipt] IS NULL OR '}else{''}
$bad="[Amount] IS NULL OR [Amount]<=0 OR $noReceipt[Description] IS NULL OR [Description]='' OR [Category] IS NULL OR [Category] NOT IN ($allowed) OR [ExpenseDate] IS NULL OR [ExpenseDate]>GETDATE() OR [ExpenseDate]<DATEADD(month,-6,CAST(GETDATE() AS DATE))"
$valid="COUNT(*) BETWEEN 1 AND 100 AND SUM(CASE WHEN $bad THEN 1 ELSE 0 END)=0"
$money='COALESCE(SUM([Amount]),0)'
Add-NativeQuery Preview Line "COUNT(*) AS [Items], $money AS [Total], CASE WHEN $valid THEN 'Ready' ELSE 'Check items' END AS [Checks]" 'WHERE [ClaimId]=@ClaimKey' @{ClaimKey='Number'} @('Items','Total','Checks')
$parameters=[ordered]@{Batch='Number'}
$names=@('Total','NeedsFinance','Basis','Checks')
$reasons=@()
$must=@()
$amounts=@()
foreach($row in $matrix.rows){
 $i=$row.id
 $label=$row.category
 $parameters["Limit$i"]='Decimal'
 $subtotal="SUM(CASE WHEN [Category]='$label' THEN [Amount] ELSE 0 END)"
 $test="($subtotal>0 AND $subtotal>=@Limit$i)"
 $amounts+="$subtotal AS [Sum$i]"
 $must+=$test
 $reasons+="WHEN $test THEN '$label'"
 $names+="Sum$i"
}
# Zero thresholds apply only when the category is present. A category can never weaken the ceiling.
$globalRule="$money>=$($spec.financeFrom)"
$columns=@("$money AS [Total]",
 "CASE WHEN $globalRule OR $($must -join ' OR ') THEN 'true' ELSE 'false' END AS [NeedsFinance]",
 "CASE WHEN $globalRule THEN 'Overall' $($reasons -join ' ') ELSE 'Manager only' END AS [Basis]",
 "CASE WHEN $valid THEN 'Ready' ELSE 'Invalid' END AS [Checks]")+$amounts
Add-NativeQuery Evaluate Entry ($columns -join ', ') 'WHERE [RoundId]=@Batch' $parameters $names

# Start counting tomorrow. The local pilot uses Monday-Friday, independent of DATEFIRST.
# Use a reviewed holiday calendar and time zone for a real employer.
function Get-WeekdayProjection([int]$days,$alias){
 if($days -notin (1..30)){throw 'Expected a bounded number of working days.'}
 $counts=foreach($weekday in 0..6){
  $offset=0;$remaining=$days
  while($remaining -gt 0){
   $offset++
   if((($weekday+$offset)%7) -lt 5){$remaining--}
  }
  "WHEN $weekday THEN $offset"
 }
 $weekdayKey="DATEDIFF(day, CAST('20000103' AS DATE), GETDATE())%7"
 "CAST(DATEADD(day,CASE $weekdayKey $($counts -join ' ') END,GETDATE()) AS DATE) AS [$alias]"
}
$manager=Get-WeekdayProjection $spec.workflow.managerDays ManagerDue
$finance=Get-WeekdayProjection $spec.workflow.financeDays FinanceDue
Add-NativeQuery ReviewClock Review "$manager, $finance" 'WHERE [ClaimId]=@ClaimKey' @{ClaimKey='Number'} @('ManagerDue','FinanceDue')
