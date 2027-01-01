# An authored SmartObject Query has one project-owned SmartBox GetList source.
# Emit only the query subset below. The command never connects to K2.
[CmdletBinding()]
param([Parameter(Mandatory)][string]$Manifest,[string]$QueryFile)
$ErrorActionPreference='Stop'
Set-StrictMode -Off
if(!$QueryFile){$QueryFile=Join-Path (Split-Path (Resolve-Path -LiteralPath $Manifest).Path) 'queries.json'}
$data=Get-Content -LiteralPath $Manifest -Raw -Encoding UTF8|ConvertFrom-Json
$bundle=Get-Content -LiteralPath $QueryFile -Raw -Encoding UTF8|ConvertFrom-Json
$maxQueries = 64
$maxColumns = 32
$maxParameters = 20
$maxExpression = 3000
$parameterTypes = @("Number","Decimal","Text")
# @schema queries
# @schema-read {"members":{"bundle":"","q":"queries"}}
# @schema {"type":"object","required":["code","queries"],"properties":{"code":{"type":"string","pattern":"^[A-Z]{3,4}$"},"queries":{"type":"array","maxItems":{"$ps":"maxQueries"},"items":{"$ref":"#/$defs/Query"}}}}
# @schema {"$defs":{"Query":{"type":"object","required":["name","source","parameters","columns"],"additionalProperties":false,"properties":{"name":{"type":"string"},"source":{"type":"string"},"columns":{"type":"object","minProperties":1,"maxProperties":{"$ps":"maxColumns"},"additionalProperties":{"type":"string","maxLength":{"$ps":"maxExpression"}}},"parameters":{"type":"object","description":"Input names must differ from every output column name, ignoring case.","maxProperties":{"$ps":"maxParameters"},"additionalProperties":{"enum":{"$ps":"parameterTypes"}}},"where":{"type":"string","maxLength":{"$ps":"maxExpression"}},"groupBy":{"type":"array","items":{"type":"string"}}}}}}
$code=$bundle.code
if($code -cnotmatch '^[A-Z]{3,4}$' -or !$data.name.StartsWith("$code.") -or
 $bundle.queries -isnot [array]){throw 'Require the project code and a queries array.'}
if($bundle.queries.Count -gt $maxQueries){throw "Received $($bundle.queries.Count) Queries. This helper accepts at most $maxQueries definitions."}
function Get-WorkingDate([int]$days){
 if($days -notin (1..30)){throw 'WORKDAY requires an integer between 1 and 30.'}
 # Monday through Friday, excluding today. Avoid reliance on DATEFIRST.
 $cases=foreach($start in 0..6){
  $n=0;$remaining=$days
  while($remaining -gt 0){$n++;if((($start+$n)%7) -lt 5){$remaining--}}
  "WHEN $start THEN $n"
 }
 "CAST(DATEADD(day,CASE DATEDIFF(day, CAST('20000103' AS DATE), GETDATE())%7 $($cases -join ' ') END,GETDATE()) AS DATE)"
}
# K2 accepts a column only when its outermost part is a field, value, function or CASE.
function Test-OuterArithmetic([string]$value){
 $rest=[regex]::Replace($value,"'[^']*'",'0').Trim()
 $open=$rest.StartsWith('(')
 do{$before=$rest;$rest=[regex]::Replace($rest,'\([^()]*\)','#')}while($rest -cne $before)
 do{$before=$rest;$rest=[regex]::Replace($rest,'(?i)\bCASE\b(?:(?!\b(?:CASE|END)\b).)*\bEND\b','#')}while($rest -cne $before)
 ($rest -match '[+*/%-]') -or ($open -and $rest.Trim() -ceq '#')
}
function Test-Expression([string]$value,[switch]$Column){
 if($value.Length -gt $maxExpression -or !$value.Trim() -or $value -match '--|/\*|\*/'){throw "Invalid or oversized expression on $target."}
 if($Column -and $value -cmatch '^WORKDAY\(([0-9]{1,2})\)$'){return Get-WorkingDate ([int]$Matches[1])}
 $cursor=0;$depth=0
 while($cursor -lt $value.Length){
  $token=$reader.Match($value,$cursor)
  if(!$token.Success -or $token.Index -ne $cursor){throw "Unsupported expression at position $cursor on $target."}
  $cursor+=$token.Length
  $part=$token.Value
  if($part -ceq '('){$depth++}
  if($part -ceq ')'){$depth--}
  if($depth -lt 0 -or $depth -gt 12){throw "Check parentheses on $target."}
  if($part.StartsWith('[') -and $part.Trim('[',']') -cnotin $object.properties.name){throw "Unknown column $part on $target."}
  if($part.StartsWith('@')){
   $paramName=$part.Substring(1)
   if($paramName -cnotin @($parameters.Keys)){throw "Undeclared query parameter $part on $target."}
   $used[$paramName]=$true
  }
  if($part -cmatch '^[a-zA-Z]' -and $part -notin $words){throw "Unsupported keyword $part on $target. Use [Field] for a property."}
 }
 if($depth -ne 0){throw "Unbalanced expression on $target."}
 return $value
}
# K2 5.1021 refuses these as input names when the query runs, not before.
$refused='Ref Free Keys Values Count User Type Key Table Plan Level Rule Current Role Position Session Index Value State Row Rows Limit Start Open Close Action Public Primary Default Check Column Database File Function Language Zone' -split ' '
$words=('AND OR NOT IS NULL IN BETWEEN CASE WHEN THEN ELSE END COALESCE ISNULL NULLIF SUM MIN MAX COUNT AVG ROUND ABS CAST AS DATE GETDATE DATEADD DATEDIFF DAY MONTH YEAR LEN TRIM' -split ' ')
$reader=[regex]'\G(?:\s+|\[[A-Za-z][A-Za-z0-9_]{0,59}\]|@[A-Za-z][A-Za-z0-9_]{0,47}|[a-zA-Z][a-zA-Z0-9_]*|''[A-Za-z0-9 _./&()-]{0,90}''|[0-9]+(?:\.[0-9]+)?|[+*/%<>=(),-])'
# K2 passes Number and Decimal inputs as text, so @A+@B joins the digits and @A-@B fails.
function Find-TextArithmetic([string]$value,$parameters){
 $tokens=@([regex]::Matches($value,"'[^']*'|\[[^\]]*\]|@?[A-Za-z0-9_.]+|[^\s]")|ForEach-Object Value)
 for($i=0;$i -lt $tokens.Count-2;$i++){
  $a,$op,$b=$tokens[$i..($i+2)]
  if($a[0] -ne '@' -or $b[0] -ne '@' -or $op -notin '+','-','*','/','%'){continue}
  if($parameters[$a.Substring(1)] -eq 'Text' -or $parameters[$b.Substring(1)] -eq 'Text'){continue}
  $strong='*','/','%'
  $before=if($i){$tokens[$i-1]}else{''};$after=if($i+3 -lt $tokens.Count){$tokens[$i+3]}else{''}
  # A number or column on the left, or a stronger operator on the right, already makes the sum numeric.
  if($before -in $strong -or ($op -notin $strong -and ($before -in '+','-' -or $after -in $strong))){continue}
  return "$a$op$b"
 }
}
function Resolve-Definition($q){
 $target=$q.name
 $object=@($data.smartObjects|Where-Object systemName -ceq $q.source)
 $rule="^"+$code+'_[A-Za-z][A-Za-z0-9_]{0,55}$'
 $extra=@($q.PSObject.Properties.Name|Where-Object {$_ -cnotin 'name','source','columns','where','parameters','groupBy'})
 if($extra.Count){
  $hint=if($extra -contains 'query'){' Raw query text is not accepted. Write each output in columns and the filter in where.'}else{''}
  throw "Remove unknown field $($extra -join ', ') on '$target'. Allowed fields are name, source, parameters, columns, where and groupBy.$hint"
 }
 if($target -cnotmatch $rule){throw "Name '$target' must look like $($code)_LineTotal, with letters, digits and underscores only."}
 if($target -in $seen){throw "Name '$target' is already used by a SmartObject or another Query."}
 if($object.Count -ne 1 -or $q.source -cnotmatch $rule){throw "Source '$($q.source)' on '$target' is not a SmartObject in this data manifest. Choose from $(@($data.smartObjects.systemName) -join ', ')."}
 if($q.columns -isnot [pscustomobject]){throw "columns on '$target' must be an object of output names to expressions, e.g. {`"Total`":`"SUM([Amount])`"}."}
 if($q.parameters -isnot [pscustomobject]){throw "parameters on '$target' must be an object of names to types, e.g. {`"ParentKey`":`"Number`"}. Use {} for none."}
 $object=$object[0]
 $parameters=[ordered]@{};$used=@{}
 foreach($p in $q.parameters.PSObject.Properties){
  if($p.Name -in $refused+$words){throw "K2 refuses $($p.Name) as the name of an input on $target. Use two words, such as $($p.Name)Wanted, and update its @reference and the lists that fill it."}
  if($p.Name -cnotmatch '^[A-Za-z][A-Za-z0-9_]{0,47}$' -or
   $p.Value -isnot [string] -or $p.Value -cnotin $parameterTypes){throw "Invalid parameter $($p.Name) on $target. Use $($parameterTypes -join ', ') and avoid reserved names."}
  $parameters[$p.Name]=$p.Value
 }
 $names=@()
 $items=@(foreach($p in $q.columns.PSObject.Properties){
  if($p.Name -in $parameters.psbase.Keys){throw "Query $target uses $($p.Name) as both an input parameter and output column. Rename the input, then update its @reference and calling bindings."}
  if($p.Name -cnotmatch '^[A-Za-z][A-Za-z0-9_]{0,47}$' -or $p.Value -isnot [string]){throw "Invalid output on $target."}
  $names+=$p.Name
  $expr=Test-Expression $p.Value -Column
  if(Test-OuterArithmetic $expr){
   $texts=@($object.properties|Where-Object {$_.type -in 'Text','Memo'}|ForEach-Object {"\[$($_.name)\]"})+"'"
   if($expr -match ($texts -join '|') -and $expr -notmatch '(?i)\b(CASE|LEN|COUNT)\b'){throw "K2 refuses + around a whole column. To join texts write $($p.Name) on $target as TRIM($($p.Value)). K2 cannot join a text with a date or a number. Store such a label as text instead."}
   throw "K2 refuses arithmetic or brackets around a whole column. Write $($p.Name) on $target as ROUND($($p.Value),0), with the decimals you need."
  }
  if($expr -ceq "[$($p.Name)]"){$expr}else{"$expr AS [$($p.Name)]"}
 })
 if($items.Count -lt 1 -or $items.Count -gt $maxColumns -or $parameters.Count -gt $maxParameters){throw "Use 1 to $maxColumns Query fields and up to $maxParameters parameters."}
 $text="SELECT $($items -join ', ') FROM $($q.source).GetList"
 if($q.where){
  $filter=Test-Expression $q.where
  $text+=" WHERE $filter"
 }
 if($q.groupBy){
  if($q.groupBy -isnot [array]){throw 'groupBy is a list of source properties.'}
  $columns=@(foreach($field in $q.groupBy){
   if($field -isnot [string] -or $field -cnotmatch '^[A-Za-z][A-Za-z0-9_]{0,47}$' -or $field -cnotin $object.properties.name){throw "Unknown group on $target."}
   "[$field]"
  })
  $text+=" GROUP BY $($columns -join ', ')"
 }
 if($used.Count -ne $parameters.Count){throw "Unused parameters on $target."}
 foreach($expression in @($q.columns.PSObject.Properties.Value)+@($q.where|Where-Object {$_})){
  $sum=Find-TextArithmetic $expression $parameters
  if($sum){
   $start=if($sum -match '[*/%]'){'1*'}else{'0+'}
   throw "K2 passes number inputs as text, so $sum on $target joins the digits or fails. Start with a number or a stored column, e.g. $start$sum."
  }
 }
 [pscustomobject]@{name=$target;source=$q.source;method='List';parameters=$parameters;fields=$names;query=$text}
}
# Collect one precise error per definition before handing anything to the publisher.
$seen=@($data.smartObjects.systemName)
$problems=@()
$definitions=@(for($i=0;$i -lt $bundle.queries.Count;$i++){
 $q=$bundle.queries[$i]
 try{Resolve-Definition $q}
 catch{$problems+="queries[$i] $($q.name) - $($_.Exception.Message)"}
 $seen+=$q.name
})
if($problems.Count){throw ($problems -join [Environment]::NewLine)}
$definitions
