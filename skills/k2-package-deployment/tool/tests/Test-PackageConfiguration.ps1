$ErrorActionPreference='Stop'
Set-StrictMode -Version 2.0
$scriptPath=Join-Path $PSScriptRoot '..\..\scripts\k2package.ps1'
$tokens=$null;$errors=$null
$ast=[Management.Automation.Language.Parser]::ParseFile((Resolve-Path -LiteralPath $scriptPath),[ref]$tokens,[ref]$errors)
if($errors.Count){throw 'Package script does not parse.'}
# Import only pure configuration functions; tests require no K2 snap-in/server.
foreach($name in @('Get-OptionalValue','Get-ExplicitArtifacts','Get-ArtifactNamespace','Get-ExcludeNamespace','Get-SelectedPackageArtifacts','Write-PackageConfiguration','Assert-PackageInventory','ConvertTo-WorkflowArtifacts')){
 $function=$ast.FindAll({param($node) $node -is [Management.Automation.Language.FunctionDefinitionAst]},$true)|Where-Object Name -eq $name
 if(@($function).Count -ne 1){throw ('Missing function '+$name)}
 . ([scriptblock]::Create($function.Extent.Text))
}
$types=$ast.Find({param($node) $node -is [Management.Automation.Language.AssignmentStatementAst] -and $node.Left.Extent.Text -eq '$artifactTypes'},$true)
if(!$types){throw 'Missing artifact types.'}
. ([scriptblock]::Create($types.Extent.Text))
function Assert($condition,$message){if(!$condition){throw $message}}
function AssertFailure($operation,$message){
 $caught=$false
 try{& $operation}catch{if($_.Exception.Message -notlike ('*'+$message+'*')){throw};$caught=$true}
 Assert $caught ('Expected rejection: '+$message)
}
$listed=@(
 [pscustomobject]@{Type='HTML5Process';Name='APP WFs\APP.Approve';Category='R\APP WFs'},
 [pscustomobject]@{Type='Workflow';Name='APP.Approve';Category='R\APP WFs'},
 [pscustomobject]@{Type='Workflow';Name='APP.Classic';Category='R\APP WFs'},
 [pscustomobject]@{Type='Workflow';Name='APP.Approve';Category='R\Other'},
 [pscustomobject]@{Type='Form';Name='APP.Approve';Category='R\APP WFs'}
)
$kept=@(ConvertTo-WorkflowArtifacts $listed|ForEach-Object {$_.Type+':'+$_.Category+':'+$_.Name})
Assert (($kept -join '|') -ceq 'Workflow:R\APP WFs:APP WFs\APP.Approve|Workflow:R\APP WFs:APP.Classic|Workflow:R\Other:APP.Approve|Form:R\APP WFs:APP.Approve') ('HTML5 workflows are not selected once by full name: '+($kept -join '|'))
Assert (@(ConvertTo-WorkflowArtifacts @()).Count -eq 0) 'An empty category must stay empty.'
$plan=[pscustomobject]@{
 RootCategoryPath='K2 Skills\APP.Application';Validate=$true;IncludeDependencies=$true;ExcludeTypes=@()
 Artifacts=@(
  [pscustomobject]@{Type='Form';Name='APP.Intake';Source='category'},
  [pscustomobject]@{Type='Form';Name='APP.Dashboard';Source='category'},
  [pscustomobject]@{Type='View';Name='APP.Editor';Source='explicit'},
  [pscustomobject]@{Type='StyleProfile';Name='APP.Workspace';Source='category'},
  [pscustomobject]@{Type='Control';Name='app-profile-assets';Source='explicit'}
 )
 DataDecisions=@(
  [pscustomobject]@{SmartObject='APP_Status';PackageData=$true},
  [pscustomobject]@{SmartObject='APP_Requests';PackageData=$false}
 )
}
$file=[IO.Path]::GetTempFileName()
try{
 Write-PackageConfiguration $plan $file
 [xml]$configuration=Get-Content -LiteralPath $file -Raw
 $ns=[Xml.XmlNamespaceManager]::new($configuration.NameTable);$ns.AddNamespace('p','http://schemas.k2.com/Package')
 $members=@($configuration.SelectNodes('/p:c/p:p/p:incs/p:i',$ns))
 Assert ($members.Count -eq 6) 'Category-derived Forms were omitted when explicit includes exist.'
 Assert (@($members|Where-Object {$_.GetAttribute('n') -eq 'APP.Intake'}).Count -eq 1) 'Nested category Form is explicitly selected.'
 Assert (@($members|Where-Object {$_.GetAttribute('n') -eq 'APP_Requests'}).Count -eq 0) 'Excluded transactional data must remain excluded.'
 Assert ($configuration.SelectSingleNode('/p:c/p:p',$ns).GetAttribute('validate') -eq 'true') 'Native validation must remain enabled.'
 $extra=@(Get-ExplicitArtifacts ([pscustomobject]@{artifacts=$plan.Artifacts[3,4]}))
 Assert ($extra.Count -eq 2) 'Explicit profile and carrier support.'
 foreach($item in $extra){
  $row=@($members|Where-Object {$_.GetAttribute('n') -eq $item.Name})
  Assert ($row.Count -eq 1 -and $row[0].GetAttribute('ns') -ceq ('urn:SourceCode/SmartForms/'+$item.Type)) 'Use the exact profile and control namespaces.'
 }
 AssertFailure {Get-ExplicitArtifacts ([pscustomobject]@{artifacts=@([pscustomobject]@{type='Control';name='APP Assets'})})} 'registered modern control tag'
 # Native Write-PackageConfig uses the dataset artifact display name.
 $data=$members|Where-Object {$_.GetAttribute('ns') -like '*/SmartObjectData?*'}
 $data.SetAttribute('n','APP_Status Data')
 Assert-PackageInventory $plan $configuration
 $missing=[xml]$configuration.OuterXml
 $missingNs=[Xml.XmlNamespaceManager]::new($missing.NameTable);$missingNs.AddNamespace('p','http://schemas.k2.com/Package')
 $node=$missing.SelectNodes('/p:c/p:p/p:incs/p:i',$missingNs)|Where-Object {$_.GetAttribute('n') -eq 'APP.Intake'}
 $null=$node.ParentNode.RemoveChild($node)
 AssertFailure {Assert-PackageInventory $plan $missing} 'omits a reviewed artifact'
 $data.SetAttribute('n','missing')
 AssertFailure {Assert-PackageInventory $plan $configuration} 'omits reviewed SmartBox data'
 $plan.ExcludeTypes=@('View');$plan.IncludeDependencies=$false
 Write-PackageConfiguration $plan $file
 [xml]$excluded=Get-Content -LiteralPath $file -Raw
 Assert ($excluded.OuterXml -notmatch 'n="APP.Editor"') 'Excluded artifact types must not be explicitly re-included.'
 Assert ($excluded.OuterXml -match 'includeDependencies="false"') 'Definition dependency selection must be retained.'
 Write-Output 'PACKAGE CONFIG TESTS PASSED: category plus explicit selection, exclusions, native validation, and complete definition/data inventory checks.'
}finally{Remove-Item -LiteralPath $file}
