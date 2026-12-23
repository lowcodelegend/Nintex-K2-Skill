# Runs in PS 5.1 and PS 7. Loads only pure functions and exercises the service boundary with fake responses.
$ErrorActionPreference='Stop'
Set-StrictMode -Version 2.0
$script:SmartBoxServiceClass='SmartBox'
$script:SqlServiceClass='SQL'
$tokens=$null;$errors=$null
$ast=[System.Management.Automation.Language.Parser]::ParseFile("$PSScriptRoot/k2package.ps1",[ref]$tokens,[ref]$errors)
if($errors.Count){throw 'Cannot parse package entry point.'}
foreach($name in 'Get-OptionalValue','Get-CatalogScope','Get-CategoryPath','Set-ProjectSmartObjectNames',
 'ConvertTo-WorkflowArtifacts','Get-CategoryArtifacts','Get-SmartObjectDescriptor','Get-ProjectDescriptor'){
 $function=@($ast.FindAll({param($n)$n -is [Management.Automation.Language.FunctionDefinitionAst] -and $n.Name -ceq $name},$false))
 if($function.Count -ne 1){throw "Missing function $name."}
 . ([scriptblock]::Create($function[0].Extent.Text))
}
$scopes=$ast.Find({param($n)$n -is [Management.Automation.Language.AssignmentStatementAst] -and $n.Left.Extent.Text -ceq '$catalogScopes'},$true)
if(!$scopes){throw 'Missing catalog scopes.'}
. ([scriptblock]::Create($scopes.Extent.Text))
function Assert-Refused([scriptblock]$Run,[string]$Expected){
 $failure=$null
 try{& $Run|Out-Null}catch{$failure=$_.Exception.Message}
 if(!$failure -or $failure -notlike "*$Expected*"){throw "Expected rejection for $Expected. Got $failure"}
}
if((Get-CatalogScope ([pscustomobject]@{})) -cne 'environment' -or
 (Get-CatalogScope ([pscustomobject]@{catalogScope='project'})) -cne 'project'){throw 'Scope selection.'}
foreach($bad in $null,'all','',$true,'Project'){
 Assert-Refused {Get-CatalogScope ([pscustomobject]@{catalogScope=$bad})} 'catalogScope'
}
$service=[pscustomobject]@{log=(New-Object Collections.Generic.List[int]);map=@{};fault=''}
$service|Add-Member ScriptMethod GetSmartObjects {
 param([guid[]]$ids)
 if(!$ids.Count -or $ids.Count -gt 64){throw 'Unbounded discovery.'}
 $this.log.Add($ids.Count)
 $reported=@(foreach($id in $ids){
  if(!$this.map.ContainsKey($id)){throw 'Unexpected scope.'}
  [pscustomobject]@{Guid=$id;Name=$this.map[$id]}
 })
 switch($this.fault){
  'missing' {$reported=@()}
  'unexpected' {$reported[0].Guid=[guid]::NewGuid()}
  'blank' {$reported[0].Name=' '}
  'duplicate' {$reported+=$reported[0]}
  'ambiguous' {$reported[1].Name=$reported[0].Name.ToLowerInvariant()}
 }
 [pscustomobject]@{SmartObjectList=$reported}
}
$items=@(foreach($i in 1..65){
 $id=[guid]::NewGuid()
 $service.map[$id]="TST_Item$i"
 [pscustomobject]@{DataType='SmartObject';Type='SmartObject';Guid=$id;Name='Display'}
})
$other=[pscustomobject]@{Name='TST.View';Type='View';DataType='View';Guid=[guid]::NewGuid()}
Set-ProjectSmartObjectNames @($other) $service
if($service.log.Count -ne 0){throw 'Unexpected call for an empty selection.'}
$root='K2 Skills\TST.Project'
$category=[pscustomobject]@{Categories=@(
 [pscustomobject]@{Name='TST.Project';Path='K2 Skills';HasLoadedData=$true;DataList=@($other)}
 [pscustomobject]@{Name='Data';Path=$root;HasLoadedData=$true;DataList=$items}
 [pscustomobject]@{Name='TST.ProjectCopy';Path='K2 Skills';HasLoadedData=$true;DataList=@(
  [pscustomobject]@{DataType='SmartObject';Guid=[guid]::NewGuid();Name='Other'}
 )}
)}
$category|Add-Member ScriptMethod GetCategoryManager {$this}
$found=@(Get-CategoryArtifacts $category $root $service 'project')
if($found.Count -ne 66 -or ($service.log -join ',') -ne '64,1' -or $found.Name -cnotcontains 'TST_Item65' -or
    $found.Name -cnotcontains 'TST.View' -or $found.Name -contains 'Other'){throw 'Project filtering or batching.'}
Assert-Refused {Set-ProjectSmartObjectNames @([pscustomobject]@{Type='SmartObject';Guid=[guid]::Empty}) $service} 'Missing project'
foreach($bad in 'missing','unexpected','blank','duplicate','ambiguous'){
 $service.fault=$bad
 $message=if($bad -eq 'missing'){'Cannot resolve'}else{'ambiguous'}
 Assert-Refused {Set-ProjectSmartObjectNames @($items[0],$items[1]) $service} $message
}
$service|Add-Member ScriptMethod GetSmartObjectDefinition {
 param([string]$name)
 if($this.fault -eq 'timeout'){throw 'timeout'}
 $key=($this.map.Keys|Where-Object {$this.map[$_] -ceq $name})
 if($this.fault -eq 'renamed'){$name='Other'}
 if($this.fault -eq 'changed'){$key=[guid]::NewGuid()}
 "<smartobjectroot guid='$key' name='$name'><methods><method name='List' type='list'/></methods></smartobjectroot>"
}
$service.fault=''
$selected='TST_Item1'
if((Get-ProjectDescriptor $selected $found $service $null).Name -cne $selected){throw 'Valid metadata refused.'}
foreach($bad in 'timeout','changed','renamed'){
 $service.fault=$bad
 Assert-Refused {Get-ProjectDescriptor $selected $found $service $null} 'unavailable or changed'
}
Assert-Refused {Get-ProjectDescriptor 'Unknown' $found $service $null} 'unambiguous definition'
'PASS project discovery, scope, 65 resolved IDs and rejected ambiguous, missing, unavailable or changed definitions.'
