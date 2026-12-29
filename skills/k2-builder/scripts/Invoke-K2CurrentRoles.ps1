# Create-only Advanced SmartObject over the installed URM service. No input supplied by Forms.
param([Parameter(Mandatory)][ValidateSet('Plan','Deploy','Verify','Cleanup')][string]$Operation,[string]$Manifest,[string]$Confirmation)
$ErrorActionPreference='Stop'
if($PSVersionTable.PSEdition -eq 'Core'){
    & powershell.exe -NonInteractive -NoProfile -File $PSCommandPath @PSBoundParameters
    if($LASTEXITCODE){throw 'Current roles operation failed.'}
    return
}
if($Operation -in 'Deploy','Cleanup' -and $Confirmation -cne 'confirm'){throw 'Mutation requires confirm.'}
. "$PSScriptRoot/case-connection.ps1"
. "$PSScriptRoot/query-folder.ps1"
if($m.code -cnotmatch '^[A-Z]{3,4}$'){throw 'Specify application code.'}
$name=$m.code+'_CurrentRoles'
$receipt=$path+'.roles-id'
$category=$m.application.rootCategoryPath
if(!$category -or ($category -split '\\')[-1] -cnotmatch ('^'+$m.code+'\.')){throw 'Expected an application-owned category.'}
[void][Reflection.Assembly]::LoadFrom("$bin/SourceCode.SmartObjects.Management.dll")
[void][Reflection.Assembly]::LoadFrom("$bin/SourceCode.SmartObjects.Client.dll")
$so=New-Object SourceCode.SmartObjects.Management.SmartObjectManagementServer
try{
    Open-K2Service $so
    $doc=[xml]$so.GetSmartObjectDefinition('UMUser')
    $root=$doc.DocumentElement
    $method=$root.SelectSingleNode('methods/method[@name="Get_Roles_for_User"]')
    $inner=$method.SelectNodes('serviceinstances/serviceinstance[@name="URMService"]/objects/object[@name="Role"]/methods/method[@name="GetRolesForUser"]')
    if($inner.Count -ne 1 -or $method.SelectNodes('.//serviceinstance').Count -ne 1){throw 'Unexpected URM method.'}
    $inputMap=$inner[0].SelectSingleNode('parameters/parameter[@name="FQN"]/mappings')
    if(!$inputMap -or $inner[0].SelectNodes('parameters/parameter').Count -ne 1){throw 'Unexpected FQN binding.'}
    $inputMap.InnerXml='<mapping type="system"><value>ConnectedUserFQN</value></mapping>'
    foreach($node in @($root.SelectNodes('methods/method[not(@name="Get_Roles_for_User")]|types/type|properties/property[not(@name="Name")]|associations/*'))){[void]$node.ParentNode.RemoveChild($node)}
    foreach($node in @($inner[0].SelectNodes('../../properties/property[@name="Description"]|return/property[@name="Description"]'))){[void]$node.ParentNode.RemoveChild($node)}
    $method.SetAttribute('name','List')
    $method.metadata.display.displayname='List'
    $root.SetAttribute('name',$name)
    $id=[guid]::NewGuid()
    $root.SetAttribute('guid',$id.ToString())
    $root.metadata.display.displayname=$m.code+'.Current Roles'
    $root.metadata.display.description='Roles for the connected K2 identity'
    $root.defaults.InnerXml='<methods><read name=""/><list name="List"/><report name="List"/></methods>'
    if($Operation -eq 'Plan'){Write-Output "URM overlay $name, existing=$($so.CheckSmartObjectExists($name)), List, ConnectedUserFQN, Name only";return}
    if($Operation -eq 'Deploy'){
        if((Test-Path -LiteralPath $receipt) -or $so.CheckSmartObjectExists($name)){throw 'Existing name or receipt. Refusing replacement.'}
        Set-K2QueryFolder $category
        [void]$so.PublishSmartObject($doc.OuterXml,(Get-K2QueryFolder $category))
        $id.ToString()|Out-File -FilePath $receipt -NoClobber -Encoding ascii
        Set-K2QueryFolder $category $id
    }
    $id=[guid](Get-Content $receipt -Raw).Trim()
    $live=[xml]$so.GetSmartObjectDefinition($name)
    if([guid]$live.DocumentElement.guid -ne $id -or $live.SelectNodes('/smartobjectroot/methods/method').Count -ne 1 -or
        $live.SelectNodes('//method[@name="GetRolesForUser"]/parameters/parameter[@name="FQN"]/mappings/mapping[@type="system" and value="ConnectedUserFQN"]').Count -ne 1){throw 'Identity or system mapping mismatch.'}
    if($Operation -eq 'Cleanup'){
        $so.DeleteSmartObject($id,$false)
        if($so.CheckSmartObjectExists($name)){throw 'Still registered.'}
        Remove-K2QueryFolder $category
        Write-Output "Removed $name"
        return
    }
    $client=New-Object SourceCode.SmartObjects.Client.SmartObjectClientServer
    try{
        Open-K2Service $client
        $o=$client.GetSmartObject($name)
        $o.MethodToExecute='List'
        $method=$o.AllMethods|Where-Object Name -eq List
        if(!$method -or $method.InputProperties.Count -or $method.Parameters.Count -or $method.ReturnProperties.Count -ne 1 -or $method.ReturnProperties.Name -ne 'Name'){throw 'Expected only a role name output and no public inputs.'}
        $rows=$client.ExecuteListDataTable($o)
        if(!$k.integrated -and $k.userName){
            $direct=$client.GetSmartObject('UMUser')
            $direct.MethodToExecute='Get_Roles_for_User'
            $account=if($k.domain){$k.domain+'\'+$k.userName}else{$k.userName}
            $direct.Properties['FQN'].Value=$k.securityLabel+':'+$account
            $expected=$client.ExecuteListDataTable($direct)
            $actualNames=[string[]]@($rows.Rows|ForEach-Object {$_.Name}|Sort-Object -Unique)
            $expectedNames=[string[]]@($expected.Rows|ForEach-Object {$_.Name}|Sort-Object -Unique)
            if($actualNames.Count -ne $expectedNames.Count -or @($actualNames|Where-Object {$_ -notin $expectedNames}).Count){throw 'Role set differs from native lookup for profile identity.'}
            Write-Output 'Connected role set matched explicit native profile lookup.'
        }
        Write-Output "Verified $name [$id] List, no caller inputs, Name only, $($rows.Rows.Count) roles for SDK connection."
    }finally{if($client.Connection){$client.Connection.Close()}}
}finally{if($so.Connection){$so.Connection.Close()}}
