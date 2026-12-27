# Publish validated single-source project definitions or the frozen pilot queries.
param([Parameter(Mandatory)][ValidateSet('Plan','Deploy','Resume','Verify','Cleanup')][string]$Operation,
 [Parameter(Mandatory)][string]$Manifest,[string]$Confirmation)
$ErrorActionPreference='Stop'
if($Operation -in 'Deploy','Resume','Cleanup' -and $Confirmation -cne 'confirm'){throw 'Confirm the exact native query operation.'}
if($PSVersionTable.PSEdition -eq 'Core'){
 & powershell.exe -NoProfile -NonInteractive -File $PSCommandPath $Operation $Manifest $Confirmation
 if($LASTEXITCODE){throw 'SmartBox Query operation failed. Check saved object identities before recovery.'}
 return
}
. "$PSScriptRoot/case-connection.ps1"
$dir=Split-Path $path
if(!(Test-Path -LiteralPath "$dir/trial.json")){throw "Add trial.json beside the data manifest. Copy assets/pieces/trial.json and set its code."}
$trial=Get-Content -LiteralPath "$dir/trial.json" -Raw -Encoding UTF8|ConvertFrom-Json
$authored=$trial.kind -ceq 'smartbox-project'
if($authored){
 $code=$trial.code
 $project=$m.name
 if($trial.project){
  $project=$trial.project
  $solution=Get-Content -LiteralPath "$dir/solution.json" -Raw -Encoding UTF8|ConvertFrom-Json
  if($project -cne $solution.name -or $solution.shortCode -cne $code -or
     $solution.application.rootCategoryPath -cne $m.application.rootCategoryPath){throw 'Unexpected solution ownership.'}
 }
 if($code -cnotmatch '^[A-Z]{3,4}$' -or $project -cnotmatch ('^'+$code+'\.[a-zA-Z][a-zA-Z0-9 _()-]{0,60}$') -or
    !$m.name.StartsWith("$code.") -or $trial.synthetic -ne $true -or $m.application.rootCategoryPath -cne "K2 Skills\$project"){throw 'Require the scoped project root.'}
 $queries=@(& "$PSScriptRoot/Resolve-K2ProjectQueries.ps1" -Manifest $path)
 $batch=@{code=$code;queries=$queries}
 if(!$queries.Count){return}
}else{
$spec=Get-Content -LiteralPath "$dir/brief.json" -Raw -Encoding UTF8|ConvertFrom-Json
$code=$spec.shortCode
$matrix=& "$PSScriptRoot/Get-K2ExpenseMatrix.ps1" -Brief $spec
$methods=$spec.methods
if($code -cnotmatch '^[A-Z]{3,4}$' -or $trial.kind -cne 'smartbox-expenses' -or $trial.code -cne $code -or
 $m.name -cne "$code.$($spec.title)" -or $m.application.rootCategoryPath -cne "K2 Skills\$($m.name)" -or
 $methods.list -cne 'GetList' -or $spec.report.group -cne 'Status' -or $spec.report.aggregate -cne 'COUNT' -or
 $spec.report.source -cne 'Review'){throw 'Use a generated SmartBox pilot with approved single-source methods.'}
. "$PSScriptRoot/../assets/expenses/queries.ps1"
$batch=Get-Content -LiteralPath "$dir/queries.json" -Raw -Encoding UTF8|ConvertFrom-Json
if($batch.code -cne $code -or $batch.queries.Count -ne $queries.Count){throw 'Unexpected query inventory.'}
}
[void][Reflection.Assembly]::LoadFrom("$bin/SourceCode.SmartObjects.Authoring.dll")
[void][Reflection.Assembly]::LoadFrom("$bin/SourceCode.SmartObjects.Client.dll")
[void][Reflection.Assembly]::LoadFrom("$bin/SourceCode.SmartObjects.Management.dll")
$client=New-Object SourceCode.SmartObjects.Client.SmartObjectClientServer
$so=New-Object SourceCode.SmartObjects.Management.SmartObjectManagementServer
function New-QueryXml($r,$meta,$id,$serviceId){
 $template=Get-Content "$PSScriptRoot/../assets/query-method.xml" -Raw -Encoding UTF8
 [xml]$doc=$template.Replace('__object__',$r.name).Replace('__method__',$r.method).Replace('__id__',$id.ToString()).Replace('__service__',$serviceId.ToString())
 $nodes=@($doc.SelectNodes('//*[@name="__field__" and not(ancestor::*[@name="__field__"])]'))
 if($nodes.Count -ne 5){throw 'Unexpected field shape.'}
 foreach($field in $meta.ReturnProperties){
  if($field.Name -cnotin $r.fields){throw "Unknown query output $($field.Name)."}
  $type=$field.SOType.ToString().ToLowerInvariant()
  foreach($node in $nodes){
   $fragment=$doc.CreateDocumentFragment()
   $fragment.InnerXml=$node.OuterXml.Replace('__field__',$field.Name).Replace('type="text"',('type="'+$type+'"'))
   [void]$node.ParentNode.InsertBefore($fragment,$node)
  }
 }
 foreach($node in $nodes){[void]$node.ParentNode.RemoveChild($node)}
 $source=[pscustomobject]@{Name=$meta.Dependencies[0].Name;DisplayName=$meta.Dependencies[0].DisplayName}
 foreach($node in $doc.SelectNodes('//key[@name="adoquery"]')){$node.InnerText=$r.query}
 foreach($node in $doc.SelectNodes('//key[@name="dependentSmartObjects"]')){$node.InnerText=ConvertTo-Json -InputObject @($source) -Compress}
 $outer=$doc.SelectSingleNode('/smartobjectroot/methods/method/parameters')
 $inner=$doc.SelectSingleNode('//serviceinstance/objects/object/methods/method/parameters')
 $extended=$doc.SelectSingleNode('//serviceextend/objects/objectdata/methods/methoddata/parameters')
 foreach($key in $r.parameters.Keys){
  $type=$r.parameters[$key].ToLowerInvariant()
  $dotnet=switch($type){'number'{'System.Int32'} 'decimal'{'System.Decimal'} 'text'{'System.String'} default{throw 'Unexpected Query type.'}}
  $markup='<metadata><display><displayname>'+ $key +'</displayname><description /></display><service><key name="parameterName">@'+ $key +'</key></service></metadata>'
  $public='<parameter name="'+$key+'" type="'+$type+'">'+$markup+'</parameter>'
  $native='<parameter name="'+$key+'" type="'+$dotnet+'" sotype="'+$type+'">'+$markup
  $outer.InnerXml+=$public
  $inner.InnerXml+=$native+'<mappings><mapping type="parameter"><parameter name="'+$key+'"/></mapping></mappings></parameter>'
  $extended.InnerXml+=$native.Replace(' sotype=', ' extendtype="Default" sotype=')+'</parameter>'
 }
 $doc
}
try{
 Open-K2Service $so
 Open-K2Service $client
 [xml]$catalog=$so.GetServiceExplorer([SourceCode.SmartObjects.Management.ServiceExplorerLevel]::ServiceInstance)
 $service=$catalog.SelectNodes('//servicetype[@name="SourceCode.SmartObjects.Services.SmartObjectQuery.Service"]//serviceinstance[@name="SmartObjectQueryService"]')
 if($service.Count -ne 1){throw 'Require one K2 Query service.'}
 $serviceId=[guid]$service[0].guid
 $results=@()
 foreach($q in $queries){
  $target=$q.name
  $expected=@($batch.queries|Where-Object name -ceq $target)
  if($expected.Count -ne 1 -or $expected[0].query -cne $q.query -or $q.source -cnotin $m.smartObjects.systemName){throw 'Different generated query or source.'}
  $file="$dir/$target.query-id"
  $pending=Test-Path -LiteralPath $file
  $exists=$so.CheckSmartObjectExists($target)
  if($authored -and $Operation -eq 'Cleanup' -and !$exists){
   Write-Output "Already absent $target."
   continue
  }
  if($Operation -eq 'Cleanup' -and !$pending){throw "Missing Query identity receipt for $target."}
  if($Operation -in 'Plan','Deploy' -or ($Operation -eq 'Resume' -and !$exists)){
   if(($pending -and $Operation -ne 'Resume') -or $exists){throw "Refusing to replace $target."}
   $params=New-Object SourceCode.SmartObjects.Client.SmartObjectQueryUserParameterCollection
   foreach($key in $q.parameters.Keys){
    $p=New-Object SourceCode.SmartObjects.Client.SmartObjectQueryUserParameter
    $p.Name=$key;$p.Type=$q.parameters[$key];$params.Add($p)
   }
   $meta=$client.GetSmartObjectQueryMetadata($q.query,$params)
   if($meta.Messages.Count -or $meta.Dependencies.Count -ne 1 -or $meta.Dependencies[0].Name -cne $q.source -or
      $meta.ReturnProperties.Count -ne $q.fields.Count -or $meta.Parameters.Count -ne $params.Count){
    throw "Invalid single-source query $target. $(@($meta.Messages|ForEach-Object Message) -join ' ')"
   }
   # Metadata accepts some reserved words (for example @Ref) that the K2 runtime parser rejects.
   # Exercise the same bounded single-SmartObject query with typed zero-reference arguments.
   [Data.Common.DbParameter[]]$argsForQuery=@(foreach($key in $q.parameters.Keys){
    $arg=New-Object System.Data.SqlClient.SqlParameter
    $arg.ParameterName='@'+$key
    if($q.parameters[$key] -eq 'Text'){$arg.DbType='String';$arg.Value='Sample'}
    elseif($q.parameters[$key] -eq 'Number'){$arg.DbType='Int32';$arg.Value=[int]0}
    else{$arg.DbType='Decimal';$arg.Value=[decimal]1}
    $arg
   })
   $testResult=$client.ExecuteSQLQueryDataTable($q.query,$argsForQuery)
   foreach($column in $q.fields){if(!$testResult.Columns.Contains($column)){throw "Missing $target.$column at runtime."}}
   $id=if($pending){[guid](Get-Content -LiteralPath $file -Raw).Trim()}else{[guid]::NewGuid()}
   $def=New-QueryXml $q $meta $id $serviceId
   # Authoring parses the extender too. Client-only parsing misses required extendtype metadata.
   $roundTrip=New-Object SourceCode.SmartObjects.Authoring.SmartObjectDefinition
   $roundTrip.FromXml($def.OuterXml)
   if($roundTrip.LoadErrors.Count){throw "SmartObject authoring rejected $target."}
   $candidate=$client.GetSmartObjectFromDefinition($def.OuterXml)
   if($candidate.ListMethods[$q.method].Parameters.Count -ne $params.Count){throw 'Unexpected published parameter signature.'}
   if($Operation -eq 'Plan'){Write-Output "Ready $target / $($q.parameters.Count) typed parameters.";continue}
   if(!$pending){$id.ToString()|Out-File -LiteralPath $file -Encoding ascii -NoClobber}
   [void]$so.PublishSmartObject($def.OuterXml,$m.application.rootCategoryPath)
  }
  $id=[guid](Get-Content -LiteralPath $file -Raw).Trim()
  [xml]$live=$so.GetSmartObjectDefinition($target)
  $saved=@($live.SelectNodes('//key[@name="adoquery"]'))
  if([guid]$live.DocumentElement.guid -ne $id -or $saved.Count -ne 2 -or @($saved|Where-Object {$_.InnerText -cne $q.query}).Count){throw "Query definition changed for $target."}
  if($Operation -eq 'Cleanup'){
   $so.DeleteSmartObject($id,$false)
   if($so.CheckSmartObjectExists($target)){throw "Query remains $target."}
   continue
  }
  $obj=$client.GetSmartObject($target)
  $obj.MethodToExecute=$q.method
  $actual=$obj.ListMethods[$q.method]
  if($actual.Parameters.Count -ne $q.parameters.Count){throw "Changed parameter count on $target."}
  foreach($key in $q.parameters.Keys){
   $actual.Parameters[$key].Value=switch($q.parameters[$key]){'Text'{'Sample'} 'Decimal'{'1.00'} 'Number'{'0'} default{throw 'Unexpected Query type.'}}
  }
  $result=$client.ExecuteListDataTable($obj)
  foreach($key in $q.fields){if(!$result.Columns.Contains($key)){throw "Missing $target.$key."}}
  if(!$authored -and $target -ceq ($code+'_Cursor') -and [int]$result.Rows[0].NextId -ne 0){throw 'Unexpected zero-reference result.'}
  $results+=@{name=$target;id=$id.ToString();method=$q.method;source=$q.source;fields=$q.fields;parameters=@($q.parameters.Keys);rows=$result.Rows.Count}
  Write-Output "Verified $target via K2 Query."
 }
 if($Operation -eq 'Verify'){
  [void][IO.Directory]::CreateDirectory("$dir/evidence")
  @{code=$code;queries=$results}|ConvertTo-Json -Depth 10|Out-File "$dir/evidence/queries.json" -Encoding utf8
 }
}finally{foreach($c in $client,$so){if($c.Connection){$c.Connection.Close()}}}
