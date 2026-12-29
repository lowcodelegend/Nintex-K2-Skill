# List, then remove, every K2 and IIS item of one application code. Apply needs the unchanged list from Plan.
# Run through k2env.ps1 invoke. Items outside the code's own category and name prefix stop the removal.
param([Parameter(Mandatory)][ValidateSet('Plan','Apply')][string]$Operation,
 [Parameter(Mandatory)][string]$Manifest,[Parameter(Mandatory)][string]$Code,
 [Parameter(Mandatory)][string]$Receipt,[Parameter(Mandatory)][string]$Skills,[string]$Confirmation)
$ErrorActionPreference='Stop'
if($Operation -eq 'Apply' -and $Confirmation -cne 'confirm'){throw 'Confirm the removal.'}
if($PSVersionTable.PSEdition -eq 'Core'){
 & powershell.exe -NoProfile -NonInteractive -File $PSCommandPath $Operation $Manifest $Code $Receipt $Skills $Confirmation
 if($LASTEXITCODE){throw "$Operation stopped for $Code."}
 return
}
if($Code -cnotmatch '^[A-Z]{3,4}$'){throw 'Expected one application code.'}
. "$Skills/k2-builder/scripts/case-connection.ps1"
foreach($l in 'SmartObjects.Management','Forms.Management','Workflow.Management','Categories.Client','Security.UserRoleManager.Management'){
 [void][Reflection.Assembly]::LoadFrom("$bin\SourceCode.$l.dll")
}
$dot="$Code.";$scope="K2 Skills\$dot"
$fm=New-Object SourceCode.Forms.Management.FormsManager
$so=New-Object SourceCode.SmartObjects.Management.SmartObjectManagementServer
$wm=New-Object SourceCode.Workflow.Management.WorkflowManagementServer
$cs=New-Object SourceCode.Categories.Client.CategoryServer
$rm=New-Object SourceCode.Security.UserRoleManager.Management.UserRoleManager
function Get-Path($cat){
 $n=if($cat.Metadata -and $cat.Metadata.DisplayName){$cat.Metadata.DisplayName}else{$cat.Name}
 if($cat.Path){$cat.Path.TrimEnd('\')+'\'+$n}else{$n}
}
# An agent may host from its own run folder. Then only the IIS entry goes and its files stay as evidence.
$hosted="^[A-Z]:\\inetpub\\[^\\]*$Code[^\\]*$"
$runWork=[IO.Path]::GetFullPath("$(Split-Path (Split-Path $Manifest))\work").TrimEnd('\')+'\'
function Test-RunFolder($folder){[IO.Path]::GetFullPath($folder).StartsWith($runWork,[StringComparison]::OrdinalIgnoreCase)}
# A misspelled folder still belongs to the run when its own style manifest names it and it is newer than the run.
function Test-MadeByRun($folder){
 if($folder -notmatch '^[A-Z]:\\inetpub\\[^\\]+$' -or !(Test-Path -LiteralPath $folder)){return $false}
 if((Get-Item -LiteralPath $folder).CreationTime -lt (Get-Item -LiteralPath "$(Split-Path $Manifest)/before.json").LastWriteTime){return $false}
 foreach($file in Get-ChildItem -LiteralPath $runWork -Recurse -File -Filter '*profile*.json'){
  try{if((Get-Content -LiteralPath $file.FullName -Raw|ConvertFrom-Json).hosting.physicalPath -eq $folder){return $true}}catch{}
 }
 return $false
}
function Get-Owned{
 $items=@();$problems=@()
 $forms=@($fm.GetForms().Forms|Where-Object {$_.Name.StartsWith($dot)})
 $views=@($fm.GetViews().Views|Where-Object {$_.Name.StartsWith($dot)})
 foreach($f in $forms){$items+=[ordered]@{kind='Form';name=$f.Name;id="$($f.Guid)"};if(!"$($f.CategoryPath)\".StartsWith($scope)){$problems+="Form elsewhere: $($f.Name)"}}
 foreach($v in $views){
  $items+=[ordered]@{kind='View';name=$v.Name;id="$($v.Guid)"}
  if(!"$($v.CategoryPath)\".StartsWith($scope)){$problems+="View elsewhere: $($v.Name)"}
  foreach($f in $fm.GetFormsForView($v.Guid).Forms){if(!$f.Name.StartsWith($dot)){$problems+="View $($v.Name) is used by $($f.Name)"}}
 }
 foreach($p in $fm.GetStyleProfiles().StyleProfiles|Where-Object {"$($_.DisplayName) $($_.Name)" -cmatch "\b$Code\b"}){
  $items+=[ordered]@{kind='StyleProfile';name="$($p.DisplayName)";id="$($p.Guid)"}
 }
 foreach($o in $so.GetSmartObjects().SmartObjectList|Where-Object {$_.Name.StartsWith($Code+'_')}){$items+=[ordered]@{kind='SmartObject';name=$o.Name;id="$($o.Guid)"}}
 foreach($p in $wm.GetProcSets()){if($p.FullName.StartsWith($dot)){
  $items+=[ordered]@{kind='Workflow';name=$p.FullName;id="$($p.ProcSetID)"}
 }}
 $script:categories=@($cs.GetCategoryManager(1,$true,$true).Categories|Where-Object {!$_.IsRoot -and "$(Get-Path $_)\".StartsWith($scope)})
 foreach($k in $script:categories){$items+=[ordered]@{kind='Category';name=(Get-Path $k);id="$($k.Id)"}}
 foreach($r in $rm.GetRoleNameList()){if($r.StartsWith($dot)){$items+=[ordered]@{kind='Role';name=$r;id="$($rm.GetRole($r).Guid)"}}}
 Import-Module WebAdministration
 foreach($d in Get-WebVirtualDirectory|Where-Object {$_.path -match "^/$Code"}){
  $where=[Environment]::ExpandEnvironmentVariables($d.physicalPath)
  $items+=[ordered]@{kind='IIS';name=$d.path;id=$where}
  if($where -notmatch $hosted -and !(Test-RunFolder $where) -and !(Test-MadeByRun $where)){$problems+="Unexpected IIS folder: $where"}
 }
 return @{items=@($items|Sort-Object {$_.kind},{$_.name});problems=$problems}
}
function Format-List($items){($items|ForEach-Object {"$($_.kind)|$($_.name)|$($_.id)"}) -join "`n"}
try{
 foreach($s in $fm,$so,$wm,$cs,$rm){Open-K2Service $s}
 $now=Get-Owned
 if($Operation -eq 'Plan'){
  @{code=$Code;utc=[datetime]::UtcNow.ToString('o');items=$now.items;problems=$now.problems}|ConvertTo-Json -Depth 5|Out-File -LiteralPath $Receipt -Encoding utf8
  Format-List $now.items;$now.problems|ForEach-Object {"PROBLEM $_"};return
 }
 $plan=Get-Content -LiteralPath $Receipt -Raw -Encoding UTF8|ConvertFrom-Json
 if($plan.code -cne $Code -or $now.problems.Count -or (Format-List $plan.items) -cne (Format-List $now.items)){throw 'The application changed since Plan, or has items elsewhere. Plan again and read the list.'}
 foreach($w in $now.items|Where-Object {$_.kind -eq 'Workflow'}){
  foreach($i in @($wm.GetProcessInstancesAll($w.name,'',''))){
   $n=if($i.ProcInstID){[int]$i.ProcInstID}else{[int]$i.ID}
   if(!$wm.DeleteProcessInstances($n,$true)){throw "Could not remove instance $n."}
  }
  # k2wf removes the Designer draft and every runtime version. It only needs a valid manifest with this name.
  $folder=Join-Path ([IO.Path]::GetTempPath()) ('K2Remove-'+[guid]::NewGuid().ToString('N'));[void][IO.Directory]::CreateDirectory($folder)
  try{
   $sample="$PSScriptRoot/sample"
   $parts=$w.name.Split('\')
   $spec=(Get-Content -LiteralPath "$sample/workflow.json" -Raw -Encoding UTF8).Replace('EQP',$Code)|ConvertFrom-Json
   $spec.name=$parts[1];$spec.workflow.name=$parts[1]
   $home1=@($script:categories|Where-Object {(Get-Path $_) -like "*\$($parts[0])"})
   if($home1.Count -ne 1){throw "Expected one category for $($w.name)."}
   $spec.application.workflowCategoryName=$parts[0];$spec.application.rootCategoryPath=(Get-Path $home1[0]) -replace '\\[^\\]+$',''
   $m.k2|Add-Member -Force workflowPort 5252;$m.k2|Add-Member -Force designerHost 'smartforms';$spec.k2=$m.k2
   $spec.PSObject.Properties.Remove('dataAccessManifest')
   [IO.File]::WriteAllText("$folder/workflow.json",($spec|ConvertTo-Json -Depth 30))
   & "$Skills/k2-workflows/scripts/k2wf.ps1" cleanup "$folder/workflow.json" --confirm --delete-deployed
   if($LASTEXITCODE){throw "Could not remove $($w.name)."}
  }finally{Remove-Item -LiteralPath $folder -Recurse}
 }
 foreach($i in $now.items|Where-Object {$_.kind -eq 'Form'}){$fm.DeleteForm([guid]$i.id)}
 foreach($i in $now.items|Where-Object {$_.kind -eq 'View'}){$fm.DeleteView([guid]$i.id)}
 foreach($i in $now.items|Where-Object {$_.kind -eq 'StyleProfile'}){$fm.DeleteStyleProfiles([guid[]]@($i.id))}
 # Queries first: they read the stored objects. Only a stored object takes its SmartBox table with it.
 $stored=@{}
 foreach($i in $now.items|Where-Object {$_.kind -eq 'SmartObject'}){$stored[$i.id]=$so.GetSmartObjectDefinition([guid]$i.id) -match 'name="Create"'}
 $left=@($now.items|Where-Object {$_.kind -eq 'SmartObject'}|Sort-Object {$stored[$_.id]})
 for($pass=0;$pass -lt 3 -and $left.Count;$pass++){
  $left=@(foreach($i in $left){try{$so.DeleteSmartObject([guid]$i.id,[bool]$stored[$i.id])}catch{$last=$_.Exception.Message;$i}})
 }
 if($left.Count){throw "SmartObjects still in use: $($left.name -join ', '). $last"}
 foreach($i in $now.items|Where-Object {$_.kind -eq 'Role'}){$rm.DeleteRole([guid]$i.id,$i.name)}
 foreach($i in $now.items|Where-Object {$_.kind -eq 'IIS'}){
  $dir=Get-WebVirtualDirectory|Where-Object {$_.path -eq $i.name}
  $site=[regex]::Match($dir.ItemXPath,"site\[@name='([^']+)'").Groups[1].Value
  # The IIS cmdlet prompts here. appcmd removes only this entry.
  & "$env:windir/System32/inetsrv/appcmd.exe" delete vdir "$site$($i.name)"
  if($LASTEXITCODE){throw "Could not remove $($i.name)."}
  if(($i.id -match $hosted -or (Test-MadeByRun $i.id)) -and (Test-Path -LiteralPath $i.id)){Remove-Item -LiteralPath $i.id -Recurse}
 }
 $now=Get-Owned
 foreach($k in $script:categories|Sort-Object {(Get-Path $_).Length} -Descending){
  $fresh=$cs.GetCategoryManager(1,$true,$true).Categories|Where-Object {$_.Id -eq $k.Id}
  if(!$fresh.HasLoadedData){$cs.LoadCategoryData($fresh)}
  if($fresh.ChildCategoryIds.Count -or $fresh.DataList.Count){"Kept category that is not empty: $(Get-Path $k)"}else{$cs.DeleteCategory($fresh)}
 }
 $now=Get-Owned
 if($now.items.Count){throw "Still present:`n$(Format-List $now.items)"}
 "Removed every item of $Code."
}finally{foreach($s in $fm,$so,$wm,$cs,$rm){if($s.Connection){$s.Connection.Close()}}}
