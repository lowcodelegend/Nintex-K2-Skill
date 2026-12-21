# A stable category catalogue feeds the native pick list and server policy.
[CmdletBinding()]
param([Parameter(Mandatory)]$Brief)
$ErrorActionPreference='Stop'
if(!$Brief.PSObject.Properties['approvalMatrix']){return}
$money='\A(0|[1-9][0-9]{0,7})(\.[0-9]{1,2})?\z'
$culture=[cultureinfo]::InvariantCulture
if($Brief.pattern -cne 'smartbox-expenses' -or $Brief.financeFrom -isnot [string] -or $Brief.financeFrom -cnotmatch $money -or
 $Brief.approvalMatrix -isnot [array] -or $Brief.approvalMatrix.Count -notin (2..10)){
 throw 'Provide two to ten expense categories and a decimal-string overall financeFrom.'
}
$ceiling=[decimal]::Parse($Brief.financeFrom,$culture)
if($ceiling -lt 1d -or $ceiling -gt 1000000d){throw 'The synthetic trial needs a positive overall threshold between 1 and 1000000.'}
$rows=@()
foreach($row in $Brief.approvalMatrix){
 if($row -isnot [pscustomobject] -or ($row.PSObject.Properties.Name|Sort-Object) -join ',' -cne 'category,financeFrom' -or
  $row.category -isnot [string] -or $row.category -cnotmatch '\A[A-Za-z][A-Za-z0-9 &()/-]{0,58}[A-Za-z0-9)]\z' -or
  $row.category -match '  ' -or $row.category -in $rows.category -or $row.financeFrom -isnot [string] -or $row.financeFrom -cnotmatch $money){
  throw 'Use distinct, plain expense category names and nonnegative financeFrom strings with at most two decimals.'
 }
 $limit=[decimal]::Parse($row.financeFrom,$culture)
 if($limit -gt $ceiling){throw 'A category cannot relax the overall Finance rule.'}
 $rows+=[pscustomobject]@{id=$rows.Count+1;category=$row.category;limit=$limit;amount=$limit.ToString('0.00',$culture)}
}
# Pick the least restrictive category for the overall boundary and a different
# category for a real, temporary policy change in the synthetic trial.
$base=@($rows|Sort-Object -Property @{Expression='limit';Descending=$true},id)[0]
$test=@($rows|Where-Object {$_.id -ne $base.id -and $_.limit -ge 0.03d -and $_.limit -le 1000000d}|Sort-Object limit,id)[0]
if($base.limit -ne $ceiling -or !$test){
 throw 'The two-boundary trial needs one category at the overall limit and another positive limit of 0.03 to 1000000. Use a custom test for other policies.'
}
$limit=[decimal]::Floor($test.limit * 80)/100d
$half=[decimal]::Floor($limit * 50)/100d
[pscustomobject]@{rows=$rows;standard=$base.category;category=$test.category;current=$test.amount;rule=$test.id
 temporary=$limit.ToString('0.00',$culture);parts=@($half.ToString('0.00',$culture),($limit-$half).ToString('0.00',$culture))}
