# Works in the Windows SDK host too. Test values never affect the application schema.
[CmdletBinding()]
param([Parameter(Mandatory)]$Brief)
$ErrorActionPreference='Stop'
Set-StrictMode -Off
$code=$Brief.shortCode
$group=$Brief.reportGroup
$values=@()
$option=$Brief.listExperience
$target=if($option.field){$option.field}else{$group}
$presets=@($option.presets|Where-Object {$_})
$initial='Initial group'
$first='North'
$second='South'
if($target -ceq $group){
 if($presets.Count){$first=$presets[0]}
 if($presets.Count -gt 1){$second=$presets[1]}elseif($second -eq $first){$second='Central'}
}
while($first -eq $initial -or $second -eq $initial){$initial+=' A'}
foreach($entry in $Brief.fields){
 $parts=$entry.Split(':')
 $key=$parts[0]
 $type=if($parts.Count -eq 2){$parts[1]}else{'Text'}
 $one="Sample $key 1";$two="Sample $key 2"
 if($key -ceq $group){$one=$first;$two=$second}
 elseif($type -eq 'Number'){$one='41';$two='72'}
 elseif($type -eq 'Decimal'){$one='23.45';$two='10.25'}
 elseif($key -ceq $target){
  if($presets.Count){$one=$presets[0]}
  if($presets.Count -gt 1){$two=$presets[1]}elseif($one -eq $two){$two+=' B'}
 }
 $values+=[ordered]@{name=$key;type=$type;one=$one;two=$two}
}
[ordered]@{from=$initial;group=$first;other=$second;fields=$values;newItem="$code First item";second="$code Second item";saved="$code Updated item";edited="$code Amended item"}
