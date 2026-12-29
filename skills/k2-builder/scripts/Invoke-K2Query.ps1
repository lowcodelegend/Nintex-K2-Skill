# Publish one native aggregate per project-owned reporting object.
[CmdletBinding()]
param([Parameter(Mandatory)][ValidateSet('Plan','Deploy','Verify','Cleanup')][string]$Operation,
 [Parameter(Mandatory)][string]$Report,[Parameter(Mandatory)][string]$Manifest,[string]$Confirmation)
$ErrorActionPreference='Stop'
if($Operation -in 'Deploy','Cleanup' -and $Confirmation -cne 'confirm'){throw 'Mutation requires confirm.'}
if($PSVersionTable.PSEdition -eq 'Core'){
 & powershell.exe -NoProfile -NonInteractive -File $PSCommandPath $Operation $Report $Manifest $Confirmation
 if($LASTEXITCODE){throw 'Native Query operation failed.'}
 return
}
$reportFile=(Resolve-Path -LiteralPath $Report).Path
$r=Get-Content -LiteralPath $reportFile -Raw -Encoding UTF8|ConvertFrom-Json
$recipe=& "$PSScriptRoot/New-K2DashboardQuery.ps1" $reportFile|ConvertFrom-Json
. "$PSScriptRoot/case-connection.ps1"
. "$PSScriptRoot/query-folder.ps1"
$name=$r.reportingObject
$category=$m.application.rootCategoryPath
$prefix=($category -split '\\')[-1].Split('.')[0]
if($prefix -cnotmatch '^[A-Z]{3,4}$' -or $name -cnotmatch "^$($prefix)_[A-Za-z0-9_]+$" -or $name -eq $r.source){throw 'Use a distinct reporting object in the project namespace.'}
$receipt=$reportFile+'.query-id'
if($Operation -ne 'Cleanup'){
 $contract=& "$PSScriptRoot/Invoke-K2DataPreflight.ps1" -Manifest $path -Operation plan -ReturnPath
 if(!$contract){throw 'Report requires an access contract.'}
 $policy=Get-Content -LiteralPath $contract -Raw -Encoding UTF8|ConvertFrom-Json
 $entry=@($policy.objects|Where-Object {$_.name -ceq $r.source -and $_.store -ceq 'SmartBox' -and ($_.boundary -ceq 'Shared' -or ($_.boundary -ceq 'OpenDemo' -and $policy.syntheticSharedEdits -is [bool] -and $policy.syntheticSharedEdits)) -and $_.scope -ceq 'all'})
 $mapping=@($policy.reports|Where-Object {$_.source -ceq $r.source -and $_.name -ceq $name -and $_.method -ceq $r.method -and $_.sourceMethod -ceq 'GetList'})
 if($policy.code -cne $prefix -or $policy.deferred.Count -or $entry.Count -ne 1 -or $mapping.Count -ne 1 -or
  $r.source -cnotin $m.smartObjects.systemName -or $r.source -cnotmatch "^$($prefix)_" -or
  !@($entry[0].operations|Where-Object {$_.action -ceq 'read' -and $_.method -ceq 'GetList' -and 'Authenticated' -cin $_.allow}).Count){
  throw 'Automatic publication requires a project-owned shared SmartBox GetList. Review scoped sources separately.'
 }
}
[void][Reflection.Assembly]::LoadFrom("$bin/SourceCode.SmartObjects.Client.dll")
[void][Reflection.Assembly]::LoadFrom("$bin/SourceCode.SmartObjects.Management.dll")
$client=New-Object SourceCode.SmartObjects.Client.SmartObjectClientServer
$so=New-Object SourceCode.SmartObjects.Management.SmartObjectManagementServer
try{
 Open-K2Service $so
 if($Operation -in 'Plan','Deploy'){
  [xml]$catalog=$so.GetServiceExplorer([SourceCode.SmartObjects.Management.ServiceExplorerLevel]::ServiceInstance)
  $service=$catalog.SelectNodes('//servicetype[@name="SourceCode.SmartObjects.Services.SmartObjectQuery.Service"]//serviceinstance[@name="SmartObjectQueryService"]')
  if($service.Count -ne 1){throw 'Require one native SmartObject Query Service.'}
  $serviceId=[guid]$service[0].guid
  Open-K2Service $client
  $meta=$client.GetSmartObjectQueryMetadata($recipe.query,(New-Object SourceCode.SmartObjects.Client.SmartObjectQueryUserParameterCollection))
  if($meta.Messages.Count -or $meta.Dependencies.Count -ne 1 -or $meta.Dependencies[0].Name -cne $r.source -or $meta.ReturnProperties.Count -ne $recipe.view.properties.Count){throw 'Query metadata does not match the selected source.'}
  $source=[pscustomobject]@{Name=$meta.Dependencies[0].Name;DisplayName=$meta.Dependencies[0].DisplayName}
  $id=[guid]::NewGuid()
  $template=Get-Content "$PSScriptRoot/../assets/query-method.xml" -Raw -Encoding UTF8
  [xml]$doc=$template.Replace('__object__',$name).Replace('__method__',$r.method).Replace('__id__',$id.ToString()).Replace('__service__',$serviceId.ToString())
  $nodes=@($doc.SelectNodes('//*[@name="__field__" and not(ancestor::*[@name="__field__"])]'))
  if($nodes.Count -ne 5){throw 'Unexpected field shape.'}
  foreach($field in $meta.ReturnProperties){
   if($field.Name -cnotin $recipe.view.properties -or $field.Name -cnotmatch '^[A-Za-z][A-Za-z0-9_]*$'){throw 'Output field mismatch.'}
   $type=$field.SOType.ToString().ToLowerInvariant()
   if($field.Name -ceq $r.output -and $type -notin 'number','decimal'){throw 'Chart measures must be numeric.'}
   foreach($node in $nodes){
    $fragment=$doc.CreateDocumentFragment()
    $fragment.InnerXml=$node.OuterXml.Replace('__field__',$field.Name).Replace('type="text"',('type="'+$type+'"'))
    [void]$node.ParentNode.InsertBefore($fragment,$node)
   }
  }
  foreach($node in $nodes){[void]$node.ParentNode.RemoveChild($node)}
  foreach($node in $doc.SelectNodes('//key[@name="adoquery"]')){$node.InnerText=$recipe.query}
  foreach($node in $doc.SelectNodes('//key[@name="dependentSmartObjects"]')){$node.InnerText=ConvertTo-Json -InputObject @($source) -Compress}
  if($Operation -eq 'Plan'){Write-Output "Native Query $name.$($r.method) from $($r.source), exists=$($so.CheckSmartObjectExists($name))";return}
  if($so.CheckSmartObjectExists($name) -or (Test-Path -LiteralPath $receipt)){throw 'Existing object or receipt. Refusing replacement.'}
  $id.ToString()|Out-File -FilePath $receipt -Encoding ascii -NoClobber
  Set-K2QueryFolder $category
  [void]$so.PublishSmartObject($doc.OuterXml,(Get-K2QueryFolder $category))
  Set-K2QueryFolder $category $id
 }
 $id=[guid](Get-Content -LiteralPath $receipt -Raw).Trim()
 [xml]$live=$so.GetSmartObjectDefinition($name)
 $methods=$live.SelectNodes('/smartobjectroot/methods/method')
 $queries=$live.SelectNodes('//key[@name="adoquery"]')
 if([guid]$live.DocumentElement.guid -ne $id -or $methods.Count -ne 1 -or $methods[0].name -cne $r.method -or $queries.Count -ne 2 -or @($queries|Where-Object {$_.InnerText -cne $recipe.query}).Count){throw 'Reported identity, method or query changed.'}
 $deps=$live.SelectNodes('//key[@name="dependentSmartObjects"]')
 if($deps.Count -ne 2){throw 'Missing query dependency.'}
 foreach($node in $deps){if(($node.InnerText|ConvertFrom-Json).Name -cne $r.source){throw 'Source drift.'}}
 if($Operation -eq 'Cleanup'){
  $so.DeleteSmartObject($id,$false)
  if($so.CheckSmartObjectExists($name)){throw 'Query still exists.'}
  Remove-Item -LiteralPath $receipt
  Remove-K2QueryFolder $category
  Write-Output "Removed $name";return
 }
 if($Operation -eq 'Verify'){Open-K2Service $client}
 $reportObject=$client.GetSmartObject($name)
 $reportObject.MethodToExecute=$r.method
 $table=$client.ExecuteListDataTable($reportObject)
 foreach($property in $recipe.view.properties){if(!$table.Columns.Contains($property)){throw 'Published result mismatch.'}}
 Write-Output "Verified $name [$id] $($r.method), dependencies and $($table.Rows.Count) result rows."
}finally{
 foreach($connection in $client.Connection,$so.Connection){if($connection){$connection.Close()}}
}
