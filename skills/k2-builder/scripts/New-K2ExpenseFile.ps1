# Generate a deterministic, synthetic posting file from a single completed snapshot.
# Use only for the local reconciliation exercise, never send it to an ERP.
param([Parameter(Mandatory)]$Brief,[Parameter(Mandatory)]$Claim,[Parameter(Mandatory)][object[]]$Lines,
 [Parameter(Mandatory)][string]$Completed)
$ErrorActionPreference='Stop'
$inv=[cultureinfo]::InvariantCulture
$spec=$Brief.accounting
$code=$Brief.shortCode
$id=[int]$Claim.ClaimId
$day=[datetime]::ParseExact($Completed,'yyyy-MM-dd',$inv)
if($code -cnotmatch '^[A-Z]{3,4}$' -or !$Brief.synthetic -or $id -lt 1 -or $spec.mode -cne 'local' -or
 $spec.columns -ne 54 -or $spec.headerKey -cnotmatch '^[0-9]{2}$' -or $spec.lineKey -cnotmatch '^[0-9]{2}$' -or
 $Brief.currency -cnotmatch '^[A-Z]{3}$' -or $spec.postingDays.Count -ne 2 -or $spec.postingDays[0] -lt 1 -or
 $spec.postingDays[0] -ge $spec.postingDays[1] -or $spec.postingDays[1] -gt 31 -or $Claim.Status -cne 'Approved' -or
 $Claim.Stage -cne 'Complete' -or $Claim.CostCentre -cnotmatch '^[A-Z0-9-]{1,24}$' -or
 $Lines.Count -lt 1 -or $Lines.Count -gt 100){throw 'Only local, complete and approved claim snapshots can be posted.'}
$tax=[decimal]::Parse([string]$spec.vatPercent,$inv)
if($tax -lt 0 -or $tax -ge 100){throw 'Check the synthetic tax rate.'}
$due=$day
for($i=0;$i -lt 40;$i++){
 $due=$due.AddDays(1)
 $last=[datetime]::DaysInMonth($due.Year,$due.Month)
 if($due.Day -eq [Math]::Min([int]$spec.postingDays[0],$last) -or $due.Day -eq [Math]::Min([int]$spec.postingDays[1],$last)){break}
}
if($i -eq 40){throw 'No scheduled payment day.'}
$gross=0d;$vat=0d
$rows=@()
$ref=$code+'-'+$id
$seen=@{}
function Get-CommonColumns {
 $a=New-Object 'string[]' 54
 $a[0]=$ref;$a[1]=$day.ToString('yyyyMMdd',$inv);$a[2]=$a[1];$a[3]=$day.ToString('MM',$inv)
 $a[4]=$ref;$a[5]='Synthetic expenses';$a[6]='KE';$a[7]='TEST';$a[8]=$Brief.currency
 return ,$a
}
function Get-Row($a){
 if($a.Length -ne 54 -or @($a|Where-Object {$_ -match '[,"\r\n]|^\s*[=+@-]'}).Count){throw 'Invalid export cell.'}
 return ($a -join ',')
}
foreach($item in ($Lines|Sort-Object {[int]$_.LineId})){
 $num=[int]$item.LineId
 if($item.ClaimId -ne $id -or $item.RoundId -ne $Claim.RoundId -or $num -lt 1 -or $seen[$num] -or
    !$item.Receipt.sha256 -or $item.Category -cnotin $Brief.approvalMatrix.category){throw 'Unknown, duplicate or unreceipted item.'}
 $seen[$num]=$true
 $amount=[decimal]::Parse([string]$item.Amount,$inv)
 if($amount -le 0 -or [decimal]::Round($amount,2) -ne $amount){throw 'Unexpected expense amount.'}
 $taxPart=[decimal]::Round(($amount*$tax/(100d+$tax)),2,[MidpointRounding]::ToEven)
 $gross+=$amount;$vat+=$taxPart
 $r=Get-CommonColumns
 $r[9]=$spec.lineKey;$r[10]='EXPENSE';$r[12]=($amount-$taxPart).ToString('0.00',$inv)
 $r[13]='TEST';$r[15]=$taxPart.ToString('0.00',$inv);$r[16]='Receipt '+$num+' '+$item.Category
 $r[21]=$Claim.CostCentre
 $rows+=Get-Row $r
}
if($gross -ne [decimal]::Parse([string]$Claim.Total,$inv)){throw 'Snapshot does not reconcile.'}
$header=Get-CommonColumns
$header[9]=$spec.headerKey;$header[10]='EMPLOYEE';$header[12]=$gross.ToString('0.00',$inv)
$header[16]='Claim '+$ref;$header[18]=$due.ToString('yyyyMMdd',$inv)
$data=@(Get-Row $header)+$rows
[pscustomobject]@{claim=$id;file="$ref.csv";completed=$Completed;due=$due.ToString('yyyy-MM-dd',$inv)
 rows=$data.Count;gross=$header[12];net=($gross-$vat).ToString('0.00',$inv);vat=$vat.ToString('0.00',$inv)
 content=($data -join "`r`n")+"`r`n"}
