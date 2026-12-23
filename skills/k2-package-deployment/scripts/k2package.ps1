param(
    [Parameter(Mandatory = $true, Position = 0)]
    [ValidateSet('version', 'doctor', 'plan', 'package', 'plan-deploy', 'deploy')]
    [string]$Action,
    [Parameter(Position = 1)][string]$Manifest,
    [string]$PackageFile,
    [string]$ConfigFile,
    [switch]$Confirm,
    [switch]$Force
)

$ErrorActionPreference = 'Stop'
Set-StrictMode -Version 2.0

# @schema k2package package-manifest.template.json
# @schema-read {"members":{"package":"package"},"get":{"model":"","context.model":"","context.model.package":"package","settings":["source","deployment.target"],"package":"package","artifact":"package.artifacts","entry":"package.smartObjectData","deployment":"deployment","resolution":"deployment.resolutions","paths.deployment":"deployment"}}
# @schema {"properties":{"source":{"type":"object","properties":{"domain":{"type":"string"},"userName":{"type":"string"},"passwordEnvironmentVariable":{"type":"string","description":"Name of an environment variable. Keep its value outside the manifest."}}},"deployment":{"type":"object","properties":{"target":{"type":"object","properties":{"domain":{"type":"string"},"userName":{"type":"string"},"passwordEnvironmentVariable":{"type":"string","description":"Name of an environment variable. Keep its value outside the manifest."}}}}}}}
# @schema {"properties":{"package":{"type":"object","properties":{"catalogScope":{"type":"string","enum":{"$ps":"catalogScopes"}},"artifacts":{"type":"array","items":{"type":"object","required":["name","type"],"properties":{"name":{"type":"string"},"type":{"type":"string","enum":{"$ps":"artifactTypes"}}}}},"excludeTypes":{"type":"array","items":{"type":"string"}}}}}}
# @schema {"properties":{"package":{"type":"object","properties":{"smartObjectData":{"type":"array","items":{"type":"object","required":["smartObject"],"properties":{"classification":{"enum":{"$ps":"datasetClasses"}},"action":{"enum":{"$ps":"dataActions"}}}}}}}}}
# @schema {"properties":{"deployment":{"type":"object","properties":{"resolutions":{"type":"array","items":{"type":"object","required":["name","namespace","action"],"properties":{"name":{"type":"string"},"namespace":{"type":"string"},"targetName":{"type":"string"},"targetNamespace":{"type":"string"},"action":{"type":"string","enum":{"$ps":"resolutionActions"}}}}}}}}}
$catalogScopes = @("environment","project")
$artifactTypes = @("SmartObject", "View", "Form", "Workflow", "StyleProfile", "Control")
$datasetClasses = @("reference", "transactional", "environment", "unknown")
$dataActions = @("auto", "include", "exclude")
$resolutionActions = @("Default", "Deploy", "Exclude", "UseExisting")
# @schema {"required":["schemaVersion","name","package"],"properties":{"schemaVersion":{"const":1}}}
$script:ToolVersion = '0.4.1'
$script:SmartBoxServiceClass = 'SourceCode.SmartObjects.Services.SmartBox.SBService'
$script:SqlServiceClass = 'SourceCode.SmartObjects.Services.SQL.SqlServerService'
$script:SmartBoxServiceTypeGuid = [Guid]'bb835c3f-aecb-4182-9ab3-26724c3a8860'
$script:ServiceCache = @{}

if ($Action -eq 'version') {
    Write-Output ('k2package ' + $script:ToolVersion)
    return
}

if ($PSVersionTable.PSEdition -eq 'Core') {
    $windowsPowerShell = Join-Path $env:SystemRoot 'System32\WindowsPowerShell\v1.0\powershell.exe'
    if (-not (Test-Path -LiteralPath $windowsPowerShell -PathType Leaf)) {
        throw 'Windows PowerShell 5.1 is required for SourceCode.Deployment.PowerShell.'
    }
    $forward = @('-NoProfile', '-NonInteractive', '-ExecutionPolicy', 'Bypass', '-File', $PSCommandPath, $Action)
    if (-not [string]::IsNullOrWhiteSpace($Manifest)) { $forward += @('-Manifest', $Manifest) }
    if (-not [string]::IsNullOrWhiteSpace($PackageFile)) { $forward += @('-PackageFile', $PackageFile) }
    if (-not [string]::IsNullOrWhiteSpace($ConfigFile)) { $forward += @('-ConfigFile', $ConfigFile) }
    if ($Confirm) { $forward += '-Confirm' }
    if ($Force) { $forward += '-Force' }
    & $windowsPowerShell @forward
    exit $LASTEXITCODE
}

function Get-OptionalValue {
    param($Object, [string]$Name, $DefaultValue = $null)
    if ($null -eq $Object) { return $DefaultValue }
    $property = $Object.PSObject.Properties[$Name]
    if ($null -eq $property -or $null -eq $property.Value) { return $DefaultValue }
    return $property.Value
}

function Resolve-K2InstallDirectory {
    $configured = [Environment]::GetEnvironmentVariable('K2_INSTALL_DIR')
    if (-not [string]::IsNullOrWhiteSpace($configured) -and (Test-Path -LiteralPath $configured -PathType Container)) {
        return [IO.Path]::GetFullPath($configured)
    }
    foreach ($keyName in @(
        'HKLM:\SOFTWARE\SourceCode\blackpearl\blackpearl Core',
        'HKLM:\SOFTWARE\WOW6432Node\SourceCode\blackpearl\blackpearl Core'
    )) {
        if (Test-Path -LiteralPath $keyName) {
            $value = (Get-ItemProperty -LiteralPath $keyName -Name InstallDir -ErrorAction SilentlyContinue).InstallDir
            if (-not [string]::IsNullOrWhiteSpace($value) -and (Test-Path -LiteralPath $value -PathType Container)) {
                return [IO.Path]::GetFullPath($value)
            }
        }
    }
    $fallback = 'C:\Program Files\K2'
    if (Test-Path -LiteralPath $fallback -PathType Container) { return $fallback }
    throw 'K2 installation not found. Set K2_INSTALL_DIR.'
}

function Import-K2Runtime {
    $install = Resolve-K2InstallDirectory
    $bin = Join-Path $install 'Bin'
    foreach ($assembly in @(
        'SourceCode.Framework.dll',
        'SourceCode.HostClientAPI.dll',
        'SourceCode.Categories.Client.dll',
        'SourceCode.SmartObjects.Client.dll',
        'SourceCode.SmartObjects.Management.dll',
        'SourceCode.SmartObjects.Services.Management.dll'
    )) {
        $path = Join-Path $bin $assembly
        if (-not (Test-Path -LiteralPath $path -PathType Leaf)) { throw "Required K2 assembly not found: $path" }
        [Reflection.Assembly]::LoadFrom($path) | Out-Null
    }
    return $install
}

function Import-DeploymentSnapIn {
    $registered = Get-PSSnapin -Registered -ErrorAction SilentlyContinue |
        Where-Object { $_.Name -eq 'SourceCode.Deployment.PowerShell' }
    if ($null -eq $registered) { throw 'SourceCode.Deployment.PowerShell is not registered.' }
    if ($null -eq (Get-PSSnapin -Name SourceCode.Deployment.PowerShell -ErrorAction SilentlyContinue)) {
        Add-PSSnapin SourceCode.Deployment.PowerShell
    }
}

function Read-Manifest {
    if ([string]::IsNullOrWhiteSpace($Manifest)) { throw "-Manifest is required for action '$Action'." }
    $fullPath = [IO.Path]::GetFullPath($Manifest)
    if (-not (Test-Path -LiteralPath $fullPath -PathType Leaf)) { throw "Manifest not found: $fullPath" }
    $model = Get-Content -LiteralPath $fullPath -Raw | ConvertFrom-Json
    if ([int](Get-OptionalValue $model 'schemaVersion' 0) -ne 1) { throw 'schemaVersion must be 1.' }
    if ([string]::IsNullOrWhiteSpace([string](Get-OptionalValue $model 'name' ''))) { throw 'Manifest name is required.' }
    if ($null -eq (Get-OptionalValue $model 'package')) { throw 'Manifest package section is required.' }
    $root = [IO.Path]::GetDirectoryName($fullPath)
    return [pscustomobject]@{ Path = $fullPath; Root = $root; Model = $model }
}

function Resolve-ManifestFile {
    param([string]$Value, [string]$Root)
    if ([string]::IsNullOrWhiteSpace($Value)) { return $null }
    if ([IO.Path]::IsPathRooted($Value)) { return [IO.Path]::GetFullPath($Value) }
    return [IO.Path]::GetFullPath((Join-Path $Root $Value))
}

function New-K2ConnectionString {
    param($Settings)
    $hostName = [string](Get-OptionalValue $Settings 'host' 'localhost')
    $port = [uint32](Get-OptionalValue $Settings 'port' 5555)
    $integrated = [bool](Get-OptionalValue $Settings 'integrated' $true)
    $securityLabel = [string](Get-OptionalValue $Settings 'securityLabel' 'K2')
    $builder = New-Object SourceCode.Hosting.Client.BaseAPI.SCConnectionStringBuilder
    $builder.Authenticate = $true
    $builder.Host = $hostName
    $builder.Port = $port
    $builder.Integrated = $integrated
    $builder.IsPrimaryLogin = $true
    $builder.SecurityLabelName = $securityLabel
    if (-not $integrated) {
        $builder.WindowsDomain = [string](Get-OptionalValue $Settings 'domain' '')
        $builder.UserID = [string](Get-OptionalValue $Settings 'userName' '')
        $passwordVariable = [string](Get-OptionalValue $Settings 'passwordEnvironmentVariable' '')
        if ([string]::IsNullOrWhiteSpace($builder.UserID) -or [string]::IsNullOrWhiteSpace($passwordVariable)) {
            throw 'Non-integrated connections require userName and passwordEnvironmentVariable.'
        }
        $password = [Environment]::GetEnvironmentVariable($passwordVariable)
        if ([string]::IsNullOrWhiteSpace($password)) { throw "Required environment variable is empty: $passwordVariable" }
        $builder.Password = $password
        $builder.CachePassword = $false
    }
    return $builder.ConnectionString
}

function Open-SmartObjectManagement {
    param([string]$ConnectionString)
    $server = New-Object SourceCode.SmartObjects.Management.SmartObjectManagementServer
    $null = $server.CreateConnection()
    $null = $server.Connection.Open($ConnectionString)
    return $server
}

function Open-ServiceManagement {
    param([string]$ConnectionString)
    $server = New-Object SourceCode.SmartObjects.Services.Management.ServiceManagementServer
    $null = $server.CreateConnection()
    $null = $server.Connection.Open($ConnectionString)
    return $server
}

function Open-CategoryManagement {
    param([string]$ConnectionString)
    $server = New-Object SourceCode.Categories.Client.CategoryServer
    $null = $server.CreateConnection()
    $null = $server.Connection.Open($ConnectionString)
    return $server
}

function Close-K2Server {
    param($Server)
    if ($null -eq $Server) { return }
    if ($null -ne $Server.Connection) { $Server.Connection.Close() }
    $Server.DeleteConnection()
}

function Get-ServiceDescriptor {
    param($ServiceServer, [Guid]$Guid)
    $key = $Guid.ToString('D')
    if ($script:ServiceCache.ContainsKey($key)) { return $script:ServiceCache[$key] }
    [xml]$xml = $ServiceServer.GetServiceInstanceCompact($Guid)
    $root = $xml.DocumentElement
    if ($null -eq $root) { throw "Service Instance metadata is empty: $Guid" }
    $item = [pscustomobject]@{
        Guid = $Guid
        Name = [string]$root.GetAttribute('name')
        Type = [string]$root.GetAttribute('type')
    }
    $script:ServiceCache[$key] = $item
    return $item
}

function Get-SmartObjectDescriptor {
    param($SmartObjectServer, $ServiceServer, [string]$Name)
    try {
        [xml]$xml = $SmartObjectServer.GetSmartObjectDefinition($Name)
    } catch {
        return [pscustomobject]@{
            Name = $Name; DisplayName = $Name; StorageProvider = 'missing'; PackageDataEligible = $false
            ServiceInstances = @(); Methods = @(); HasUniqueKey = $false; Advanced = $false
        }
    }
    $root = $xml.DocumentElement
    $serviceKeys = @($xml.SelectNodes("//*[local-name()='key' and @name='serviceinstance']") |
        ForEach-Object { [string]$_.InnerText } |
        Where-Object { $_ -match '^[0-9a-fA-F-]{36}$' } |
        Select-Object -Unique)
    $services = @($serviceKeys | ForEach-Object { Get-ServiceDescriptor $ServiceServer ([Guid]$_) })
    $types = @($services | ForEach-Object { $_.Type } | Select-Object -Unique)
    $advancedMarker = $null -ne $xml.SelectSingleNode("//*[local-name()='types']/*[local-name()='type' and translate(@name,'ABCDEFGHIJKLMNOPQRSTUVWXYZ','abcdefghijklmnopqrstuvwxyz')='advanced']")
    $advanced = $advancedMarker -or $services.Count -ne 1
    $provider = 'external'
    if ($advanced) {
        $provider = 'advanced'
    } elseif ($types.Count -eq 1 -and $types[0] -eq $script:SmartBoxServiceClass) {
        $provider = 'smartbox'
    } elseif ($types.Count -eq 1 -and $types[0] -eq $script:SqlServiceClass) {
        $provider = 'sql'
    }
    $methods = @($xml.SelectNodes("/*[local-name()='smartobjectroot']/*[local-name()='methods']/*[local-name()='method']") |
        ForEach-Object { [string]$_.GetAttribute('name') })
    $methodTypes = @($xml.SelectNodes("/*[local-name()='smartobjectroot']/*[local-name()='methods']/*[local-name()='method']") |
        ForEach-Object { [string]$_.GetAttribute('type') })
    $querySources = @()
    $queryService = 'SourceCode.SmartObjects.Services.SmartObjectQuery.SmartObjectQueryBroker'
    $bindings = @($xml.SelectNodes('/smartobjectroot/methods/method/serviceinstances/serviceinstance'))
    if ($methods.Count -gt 0 -and $bindings.Count -eq $methods.Count -and
        @($bindings|Where-Object {$_.GetAttribute('type') -cne $queryService}).Count -eq 0) {
        $querySources = @(foreach ($binding in $bindings) {
            $dep=$binding.SelectSingleNode('.//key[@name="dependentSmartObjects"]')
            if (!$dep) { throw "Query source metadata missing on $Name." }
            foreach($source in ($dep.InnerText|ConvertFrom-Json)){
                if(!$source.Name){throw "Empty query dependency on $Name."}
                $source.Name
            }
        })
        $provider='query'
    }
    $hasCreate = ($methods -contains 'Create') -or ($methodTypes -contains 'create')
    $hasRead = ($methods -contains 'Load') -or ($methods -contains 'Read') -or ($methodTypes -contains 'read')
    $hasUpdate = ($methods -contains 'Save') -or ($methods -contains 'Update') -or ($methodTypes -contains 'update')
    $hasDelete = ($methods -contains 'Delete') -or ($methodTypes -contains 'delete')
    $hasList = ($methods -contains 'GetList') -or ($methods -contains 'List') -or ($methodTypes -contains 'list')
    $unique = $null -ne $xml.SelectSingleNode("/*[local-name()='smartobjectroot']/*[local-name()='properties']/*[local-name()='property' and translate(@unique,'TRUE','true')='true']")
    $displayNode = $xml.SelectSingleNode("/*[local-name()='smartobjectroot']/*[local-name()='metadata']/*[local-name()='display']/*[local-name()='displayname']")
    return [pscustomobject]@{
        Name = [string]$root.GetAttribute('name')
        Guid = [string]$root.GetAttribute('guid')
        DisplayName = if ($null -eq $displayNode) { $Name } else { [string]$displayNode.InnerText }
        QuerySources = $querySources
        StorageProvider = $provider
        PackageDataEligible = ($provider -eq 'smartbox' -and -not $advanced -and $hasCreate -and $hasRead -and $hasUpdate -and $hasDelete -and $hasList -and $unique)
        ServiceInstances = $services
        Methods = $methods
        HasUniqueKey = $unique
        Advanced = $advanced
    }
}

function Get-CategoryPath {
    param($Category)
    if ([string]::IsNullOrWhiteSpace([string]$Category.Path)) { return [string]$Category.Name }
    return ([string]$Category.Path).TrimEnd('\', '/') + '\' + [string]$Category.Name
}

function Get-CatalogScope($Package) {
    if (!$Package.PSObject.Properties['catalogScope']) { return 'environment' }
    $mode = $Package.catalogScope
    if ($mode -isnot [string] -or $mode -cnotin $catalogScopes) {
        throw 'Use package.catalogScope project or environment.'
    }
    return $mode
}

function Set-ProjectSmartObjectNames {
    param([object[]]$Artifacts, $SmartObjectServer)
    # Category metadata exposes display names. Resolve only the matching GUIDs to stable system names.
    $items = @($Artifacts | Where-Object Type -eq 'SmartObject')
    if (!$items.Count) { return }
    $ids = @($items | ForEach-Object { ([guid]$_.Guid).ToString('D') } | Sort-Object -Unique)
    if ([guid]::Empty.ToString('D') -in $ids) { throw 'Missing project SmartObject GUID.' }
    $names = @{}
    $used = @{}
    for ($start=0; $start -lt $ids.Count; $start+=64) {
        $end = [Math]::Min($ids.Count - 1, $start + 63)
        $chunk = [guid[]]@($ids[$start..$end])
        $list = $SmartObjectServer.GetSmartObjects($chunk)
        foreach ($item in $list.SmartObjectList) {
            $id = ([guid]$item.Guid).ToString('D')
            $name = [string]$item.Name
            if ([guid]$item.Guid -notin $chunk -or [string]::IsNullOrWhiteSpace($name) -or
                $names.ContainsKey($id) -or $used.ContainsKey($name)) {
                throw 'Unexpected or ambiguous SmartObject identity in the project category.'
            }
            $names[$id] = $name
            $used[$name] = $id
        }
    }
    foreach ($artifact in $items) {
        $key = ([guid]$artifact.Guid).ToString('D')
        if (!$names.ContainsKey($key)) { throw "Cannot resolve visible SmartObject $key in the selected project." }
        $artifact.Name = $names[$key]
    }
}

function Get-ProjectDescriptor {
    param([string]$Name, [object[]]$Artifacts, $SmartObjectServer, $ServiceServer)
    $entries = @($Artifacts | Where-Object { $_.Type -eq 'SmartObject' -and $_.Name -ceq $Name })
    if ($entries.Count -ne 1) { throw "Select an unambiguous definition for the project SmartObject $Name." }
    $descriptor = Get-SmartObjectDescriptor $SmartObjectServer $ServiceServer $Name
    $id = [guid]::Empty
    if (!$descriptor -or $descriptor.StorageProvider -eq 'missing' -or $descriptor.Name -cne $Name -or
        ![guid]::TryParse([string]$descriptor.Guid, [ref]$id) -or $id -eq [guid]::Empty -or
        ($entries[0].Guid -and [guid]$entries[0].Guid -ne $id)) {
        throw "The project SmartObject $Name is unavailable or changed. Check the connection and project inventory."
    }
    return $descriptor
}

function ConvertTo-WorkflowArtifacts {
    param([object[]]$Artifacts)
    # K2 lists an HTML5 workflow twice: HTML5Process with the full process name and Workflow with
    # the short name. A package needs the full name once. Classic workflows have only one entry.
    $html = @($Artifacts | Where-Object { $_.Type -eq 'HTML5Process' })
    foreach ($item in $Artifacts) {
        if ($item.Type -eq 'Workflow' -and @($html | Where-Object {
            $_.Category -eq $item.Category -and $_.Name -ne $item.Name -and $_.Name.Split('\')[-1] -eq $item.Name
        }).Count) { continue }
        if ($item.Type -eq 'HTML5Process') { $item.Type = 'Workflow' }
        $item
    }
}

function Get-CategoryArtifacts {
    param($CategoryServer, [string]$RootCategoryPath, $SmartObjectServer, [string]$CatalogScope)
    if ([string]::IsNullOrWhiteSpace($RootCategoryPath)) { return @() }
    $manager = $CategoryServer.GetCategoryManager(1, $true, $true)
    $wanted = $RootCategoryPath.Trim('\', '/')
    $smartNames = @{}
    if ($CatalogScope -eq 'environment') {
        foreach ($item in $SmartObjectServer.GetSmartObjects().SmartObjectList) { $smartNames[$item.Guid.ToString('D')] = [string]$item.Name }
    }
    $results = New-Object Collections.Generic.List[object]
    foreach ($category in $manager.Categories) {
        if ($null -eq $category) { continue }
        $path = (Get-CategoryPath $category).Trim('\', '/')
        if ($path -ne $wanted -and -not $path.StartsWith($wanted + '\', [StringComparison]::OrdinalIgnoreCase)) { continue }
        if (-not $category.HasLoadedData) { $CategoryServer.LoadCategoryData($category) }
        if ($null -eq $category.DataList) { continue }
        foreach ($data in $category.DataList) {
            $type = [string]$data.DataType
            $name = [string]$data.Name
            if ($type -eq 'SmartObject' -and $smartNames.ContainsKey($data.Guid.ToString('D'))) {
                $name = $smartNames[$data.Guid.ToString('D')]
            }
            $results.Add([pscustomobject]@{
                Type = $type
                Name = $name
                Guid = $data.Guid
                Category = $path
                Source = 'category'
            })
        }
    }
    if ($CatalogScope -eq 'project') { Set-ProjectSmartObjectNames -Artifacts $results.ToArray() -SmartObjectServer $SmartObjectServer }
    return @(ConvertTo-WorkflowArtifacts $results.ToArray() | Sort-Object Type, Name -Unique)
}

function Get-ExplicitArtifacts {
    param($Package)
    $items = @()
    foreach ($artifact in @(Get-OptionalValue $Package 'artifacts' @())) {
        $name = [string](Get-OptionalValue $artifact 'name' '')
        $type = [string](Get-OptionalValue $artifact 'type' '')
        if ($type -eq 'Control' -and ($name -cnotmatch '^[a-z][a-z0-9]*(?:-[a-z0-9]+)+$' -or $name.Length -gt 128)) {
            throw 'Use the registered modern control tag for an explicit Control.'
        }
        if ([string]::IsNullOrWhiteSpace($name) -or $name -match '[\x00-\x1F]' -or $type -notin $artifactTypes) {
            throw 'Each explicit artifact requires name and type SmartObject, View, Form, Workflow, StyleProfile or Control.'
        }
        $items += [pscustomobject]@{ Type = $type; Name = $name; Guid = $null; Category = 'explicit'; Source = 'explicit' }
    }
    return $items
}

function Get-PackagePlan {
    param($Context)
    $model = $Context.Model
    $package = $model.package
    $source = Get-OptionalValue $model 'source' $null
    $connectionString = New-K2ConnectionString $source
    $smartServer = $null
    $serviceServer = $null
    $categoryServer = $null
    try {
        $smartServer = Open-SmartObjectManagement $connectionString
        $serviceServer = Open-ServiceManagement $connectionString
        $categoryServer = Open-CategoryManagement $connectionString
        $scope = Get-CatalogScope $package
        $rootCategory = [string](Get-OptionalValue $package 'rootCategoryPath' '')
        if ([string]::IsNullOrWhiteSpace($rootCategory)) {
            throw 'package.rootCategoryPath is required. Rootless explicit-item package creation is not reliable on this installed K2 build.'
        }
        $artifacts = @(Get-CategoryArtifacts $categoryServer $rootCategory $smartServer $scope) + @(Get-ExplicitArtifacts $package)
        $artifacts = @($artifacts | Sort-Object Type, Name -Unique)
        if ($artifacts.Count -eq 0) { throw 'No package artifacts were discovered. Check rootCategoryPath or artifacts.' }

        $smartObjectNames = @($artifacts | Where-Object { $_.Type -eq 'SmartObject' } | ForEach-Object { $_.Name } | Sort-Object -Unique)
        $declaredData = @{}
        foreach ($entry in @(Get-OptionalValue $package 'smartObjectData' @())) {
            $name = [string](Get-OptionalValue $entry 'smartObject' '')
            $classification = ([string](Get-OptionalValue $entry 'classification' 'unknown')).ToLowerInvariant()
            $requested = ([string](Get-OptionalValue $entry 'action' 'auto')).ToLowerInvariant()
            if ([string]::IsNullOrWhiteSpace($name)) { throw 'smartObjectData.smartObject is required.' }
            if ($classification -notin $datasetClasses) {
                throw "Invalid data classification for ${name}: $classification"
            }
            if ($requested -notin $dataActions) { throw "Invalid data action for ${name}: $requested" }
            if ($declaredData.ContainsKey($name)) { throw "Duplicate smartObjectData entry: $name" }
            $declaredData[$name] = $entry
            if ($smartObjectNames -notcontains $name) { $smartObjectNames += $name }
        }

        $descriptors = @{}
        foreach ($name in $smartObjectNames) {
            if ($scope -eq 'project') {
                $descriptors[$name] = Get-ProjectDescriptor $name $artifacts $smartServer $serviceServer
            } else {
                $descriptors[$name] = Get-SmartObjectDescriptor $smartServer $serviceServer $name
            }
        }
        $dataDecisions = New-Object Collections.Generic.List[object]
        foreach ($name in ($smartObjectNames | Sort-Object -Unique)) {
            $descriptor = $descriptors[$name]
            $entry = if ($declaredData.ContainsKey($name)) { $declaredData[$name] } else { $null }
            $classification = if ($null -eq $entry) { 'unknown' } else { ([string](Get-OptionalValue $entry 'classification' 'unknown')).ToLowerInvariant() }
            $requested = if ($null -eq $entry) { 'auto' } else { ([string](Get-OptionalValue $entry 'action' 'auto')).ToLowerInvariant() }
            $include = $false
            $reason = [string](Get-OptionalValue $entry 'reason' '')
            if ($requested -eq 'include') {
                if (-not $descriptor.PackageDataEligible) {
                    throw "Package Data was explicitly requested for '$name', but live storage is '$($descriptor.StorageProvider)' or the SmartBox CRUD/key contract is incomplete."
                }
                $include = $true
            } elseif ($requested -eq 'auto' -and $classification -eq 'reference' -and $descriptor.PackageDataEligible) {
                $include = $true
            }
            if ([string]::IsNullOrWhiteSpace($reason)) {
                if ($include) { $reason = 'Reference data on packageable native SmartBox.' }
                elseif ($descriptor.StorageProvider -eq 'query') {
                    $reason = 'Native Query definition only. Verify source definitions, Query service and target access for ' + ($descriptor.QuerySources -join ', ')
                }
                elseif ($descriptor.StorageProvider -ne 'smartbox') { $reason = 'Data is external to SmartBox Package Data.' }
                else { $reason = "Classification '$classification' defaults to exclusion." }
            }
            $dataDecisions.Add([pscustomobject]@{
                SmartObject = $name
                StorageProvider = $descriptor.StorageProvider
                Classification = $classification
                RequestedAction = $requested
                PackageData = $include
                PackageDataEligible = $descriptor.PackageDataEligible
                Reason = $reason
                Services = @($descriptor.ServiceInstances | ForEach-Object { $_.Name + ' [' + $_.Type + ']' })
            })
        }
        return [pscustomobject]@{
            Name = [string]$model.name
            ConnectionString = $connectionString
            RootCategoryPath = $rootCategory
            Artifacts = $artifacts
            DataDecisions = $dataDecisions.ToArray()
            IncludeDependencies = [bool](Get-OptionalValue $package 'includeDependencies' $true)
            Validate = [bool](Get-OptionalValue $package 'validate' $true)
            OutputFile = Resolve-ManifestFile ([string](Get-OptionalValue $package 'outputFile' '')) $Context.Root
            ConfigFile = Resolve-ManifestFile ([string](Get-OptionalValue $package 'configFile' '')) $Context.Root
            Description = [string](Get-OptionalValue $package 'description' $model.name)
            ExcludeTypes = @((Get-OptionalValue $package 'excludeTypes' @()) | ForEach-Object { [string]$_ })
        }
    } finally {
        Close-K2Server $categoryServer
        Close-K2Server $serviceServer
        Close-K2Server $smartServer
    }
}

function Write-PackagePlan {
    param($Plan)
    Write-Output ('PACKAGE PLAN: ' + $Plan.Name)
    Write-Output ('  Root category: ' + $(if ([string]::IsNullOrWhiteSpace($Plan.RootCategoryPath)) { '<explicit artifacts>' } else { $Plan.RootCategoryPath }))
    Write-Output ('  Dependencies: ' + $(if ($Plan.IncludeDependencies) { 'include and validate' } else { 'excluded by explicit policy' }))
    Write-Output ('  Package validation: ' + $Plan.Validate)
    Write-Output 'WILL PACKAGE DEFINITIONS:'
    foreach ($item in $Plan.Artifacts) {
        Write-Output ('  - {0}: {1}{2}' -f $item.Type, $item.Name, $(if ([string]::IsNullOrWhiteSpace($item.Category)) { '' } else { ' [' + $item.Category + ']' }))
    }
    Write-Output 'WILL PACKAGE BY REFERENCE / REQUIRE TARGET RESOLUTION:'
    $serviceLines = @($Plan.DataDecisions | ForEach-Object { $_.Services } | Select-Object -Unique)
    if ($serviceLines.Count -eq 0) { Write-Output '  - None discovered from SmartObjects.' }
    else { foreach ($line in $serviceLines) { Write-Output ('  - Service Instance: ' + $line) } }
    Write-Output 'SMARTOBJECT DATA INCLUDED:'
    $included = @($Plan.DataDecisions | Where-Object { $_.PackageData })
    if ($included.Count -eq 0) { Write-Output '  - None.' }
    foreach ($item in $included) {
        Write-Output ('  - {0}: ALL ROWS; storage={1}; classification={2}; reason={3}' -f $item.SmartObject, $item.StorageProvider, $item.Classification, $item.Reason)
    }
    Write-Output 'SMARTOBJECT DATA NOT PACKAGED:'
    foreach ($item in @($Plan.DataDecisions | Where-Object { -not $_.PackageData })) {
        Write-Output ('  - {0}: storage={1}; classification={2}; reason={3}' -f $item.SmartObject, $item.StorageProvider, $item.Classification, $item.Reason)
    }
    Write-Output 'EXTERNAL / POST-DEPLOYMENT OBLIGATIONS:'
    $external = @($Plan.DataDecisions | Where-Object { $_.StorageProvider -in @('sql', 'external', 'advanced', 'missing') })
    if ($external.Count -eq 0) { Write-Output '  - No data obligations discovered from selected SmartObjects.' }
    foreach ($item in $external) {
        Write-Output ('  - {0} data: deploy separately ({1}).' -f $item.SmartObject, $item.StorageProvider)
    }
    Write-Output '  - Workflow permissions and role memberships are not packaged.'
    Write-Output 'CONFIRMATION REQUIRED: review every definition, reference, exclusion, and ALL ROWS data decision before running package -Confirm.'
}

function Get-ArtifactNamespace {
    param([string]$Type)
    switch ($Type) {
        'SmartObject' { return 'urn:SourceCode/SmartObjects/SmartObject' }
        'View' { return 'urn:SourceCode/SmartForms/View' }
        'Form' { return 'urn:SourceCode/SmartForms/Form' }
        'StyleProfile' { return 'urn:SourceCode/SmartForms/StyleProfile' }
        'Control' { return 'urn:SourceCode/SmartForms/Control' }
        'Workflow' { return 'urn:SourceCode/Workflows' }
        default { throw "Unsupported artifact type: $Type" }
    }
}

function Get-ExcludeNamespace {
    param([string]$Type)
    switch ($Type) {
        'SmartObject' { return 'urn:SourceCode/SmartObjects' }
        'View' { return 'urn:SourceCode/SmartForms' }
        'Form' { return 'urn:SourceCode/SmartForms' }
        'StyleProfile' { return 'urn:SourceCode/SmartForms' }
        'Control' { return 'urn:SourceCode/SmartForms' }
        'Workflow' { return 'urn:SourceCode/Workflow' }
        default { throw "Unsupported exclude type: $Type" }
    }
}

function Get-SelectedPackageArtifacts {
    param($Plan)
    # A category root does not reliably select its descendants once explicit
    # includes are present. Export every artifact shown in the reviewed plan.
    @($Plan.Artifacts | Where-Object { $_.Type -notin $Plan.ExcludeTypes } | Sort-Object Type, Name -Unique)
}

function Assert-PackageInventory {
    param($Plan, [xml]$Inventory)
    $namespaces = [Xml.XmlNamespaceManager]::new($Inventory.NameTable)
    $namespaces.AddNamespace('package', 'http://schemas.k2.com/Package')
    $members = @($Inventory.SelectNodes('/package:c/package:p/package:incs/package:i', $namespaces))
    if ($members.Count -eq 0) { throw 'K2 created a package without any reported members. Review the category and the package configuration.' }
    foreach ($item in @(Get-SelectedPackageArtifacts $Plan)) {
        $namespace = Get-ArtifactNamespace $item.Type
        if (-not @($members | Where-Object { $_.GetAttribute('n') -eq $item.Name -and $_.GetAttribute('ns') -eq $namespace }).Count) {
            throw ('Created package omits a reviewed artifact: {0}: {1}' -f $item.Type, $item.Name)
        }
    }
    foreach ($item in @($Plan.DataDecisions | Where-Object { $_.PackageData })) {
        $namespace = 'urn:SourceCode/SmartObjects/SmartObjectData?' + $item.SmartObject
        $name = $item.SmartObject + ' Data'
        if (-not @($members | Where-Object { $_.GetAttribute('n') -eq $name -and $_.GetAttribute('ns') -eq $namespace }).Count) {
            throw ('Created package omits reviewed SmartBox data: ' + $item.SmartObject)
        }
    }
}

function Write-PackageConfiguration {
    param($Plan, [string]$Path)
    $settings = New-Object Xml.XmlWriterSettings
    $settings.Indent = $true
    $settings.Encoding = New-Object Text.UTF8Encoding($false)
    $writer = [Xml.XmlWriter]::Create($Path, $settings)
    try {
        $writer.WriteStartDocument()
        $writer.WriteStartElement('c', 'http://schemas.k2.com/Package')
        $writer.WriteStartElement('p')
        $writer.WriteAttributeString('validate', $Plan.Validate.ToString().ToLowerInvariant())
        if (-not [string]::IsNullOrWhiteSpace($Plan.RootCategoryPath)) { $writer.WriteAttributeString('cat', $Plan.RootCategoryPath) }
        if ($Plan.ExcludeTypes.Count -gt 0) {
            $writer.WriteStartElement('exs')
            foreach ($type in $Plan.ExcludeTypes) {
                $writer.WriteStartElement('e')
                $writer.WriteAttributeString('n', $type)
                $writer.WriteAttributeString('ns', (Get-ExcludeNamespace $type))
                $writer.WriteEndElement()
            }
            $writer.WriteEndElement()
        }
        $selected = @(Get-SelectedPackageArtifacts $Plan)
        $data = @($Plan.DataDecisions | Where-Object { $_.PackageData })
        if ($selected.Count -gt 0 -or $data.Count -gt 0) {
            $writer.WriteStartElement('incs')
            foreach ($item in $selected) {
                $writer.WriteStartElement('i')
                $writer.WriteAttributeString('n', $item.Name)
                $writer.WriteAttributeString('ns', (Get-ArtifactNamespace $item.Type))
                $writer.WriteAttributeString('includeDependencies', $Plan.IncludeDependencies.ToString().ToLowerInvariant())
                $writer.WriteEndElement()
            }
            foreach ($item in $data) {
                $writer.WriteStartElement('i')
                $writer.WriteAttributeString('n', $item.SmartObject)
                $writer.WriteAttributeString('ns', ('urn:SourceCode/SmartObjects/SmartObjectData?' + $item.SmartObject))
                $writer.WriteAttributeString('includeDependencies', 'true')
                $writer.WriteEndElement()
            }
            $writer.WriteEndElement()
        }
        $writer.WriteEndElement()
        $writer.WriteEndElement()
        $writer.WriteEndDocument()
    } finally { $writer.Dispose() }
}

function Assert-OutputPath {
    param([string]$Path, [bool]$AllowReplace)
    if ([string]::IsNullOrWhiteSpace($Path)) { throw 'The required output path is missing from the manifest.' }
    $parent = [IO.Path]::GetDirectoryName($Path)
    if (-not (Test-Path -LiteralPath $parent -PathType Container)) { New-Item -ItemType Directory -Path $parent -Force | Out-Null }
    if ((Test-Path -LiteralPath $Path) -and -not $AllowReplace) { throw "Output already exists; use -Force to replace it: $Path" }
}

function Invoke-Package {
    param($Context, $Plan)
    if (-not $Confirm) { throw 'Package creation requires the reviewed plan and explicit -Confirm.' }
    Assert-OutputPath $Plan.OutputFile $Force
    Assert-OutputPath $Plan.ConfigFile $Force
    Write-PackageConfiguration $Plan $Plan.ConfigFile
    $parameters = @{
        FileName = $Plan.OutputFile
        InputFileName = $Plan.ConfigFile
        Description = $Plan.Description
        ConnectionString = $Plan.ConnectionString
        OutputLog = $true
    }
    if (-not $Plan.IncludeDependencies) { $parameters.ExcludeDependencies = $true }
    New-Package @parameters
    if (-not (Test-Path -LiteralPath $Plan.OutputFile -PathType Leaf)) { throw "K2 did not create the package: $($Plan.OutputFile)" }
    $packageItem = Get-Item -LiteralPath $Plan.OutputFile
    if ($packageItem.Length -gt 5MB) {
        Write-Warning ("Package size is $($packageItem.Length) bytes. Nintex's published performance considerations state a 5 MB maximum, but this is not a universal native-engine rejection. Retain the size warning and validate the package against the intended target; do not shrink or omit reviewed artifacts to satisfy a wrapper-only size gate.")
    }
    $inventoryPath = Join-Path ([IO.Path]::GetTempPath()) ('k2-package-inventory-' + [guid]::NewGuid().ToString('N') + '.xml')
    try {
        try {
            Write-PackageConfig -InputFile $Plan.OutputFile -OutputFile $inventoryPath -ConnectionString $Plan.ConnectionString | Out-Null
        } catch {
            throw "K2 could not verify the created package through Write-PackageConfig. Review the category and package log. $($_.Exception.Message)"
        }

        [xml]$inventory = Get-Content -LiteralPath $inventoryPath -Raw
        Assert-PackageInventory $Plan $inventory
    } finally {
        if (Test-Path -LiteralPath $inventoryPath -PathType Leaf) { Remove-Item -LiteralPath $inventoryPath }
    }
    $hash = (Get-FileHash -LiteralPath $Plan.OutputFile -Algorithm SHA256).Hash.ToLowerInvariant()
    Write-Output ('PACKAGE CREATED: ' + $Plan.OutputFile)
    Write-Output ('SHA-256: ' + $hash)
    Write-Output ('Package config: ' + $Plan.ConfigFile)
}

function Resolve-DeploymentPaths {
    param($Context)
    $deployment = Get-OptionalValue $Context.Model 'deployment' $null
    if ($null -eq $deployment) { throw 'Manifest deployment section is required.' }
    $packagePath = if (-not [string]::IsNullOrWhiteSpace($PackageFile)) {
        [IO.Path]::GetFullPath($PackageFile)
    } else {
        Resolve-ManifestFile ([string](Get-OptionalValue $deployment 'packageFile' (Get-OptionalValue $Context.Model.package 'outputFile' ''))) $Context.Root
    }
    $configPath = if (-not [string]::IsNullOrWhiteSpace($ConfigFile)) {
        [IO.Path]::GetFullPath($ConfigFile)
    } else {
        Resolve-ManifestFile ([string](Get-OptionalValue $deployment 'configFile' '')) $Context.Root
    }
    if (-not (Test-Path -LiteralPath $packagePath -PathType Leaf)) { throw "Deployment package not found: $packagePath" }
    if ([string]::IsNullOrWhiteSpace($configPath)) { throw 'Deployment configFile is required.' }
    return [pscustomobject]@{ Deployment = $deployment; PackageFile = $packagePath; ConfigFile = $configPath }
}

function Set-DeploymentResolutions {
    param([string]$Path, $Resolutions)
    [xml]$xml = Get-Content -LiteralPath $Path -Raw
    foreach ($node in @($xml.SelectNodes("//*[local-name()='resolve']"))) {
        $name = $node.GetAttribute('name')
        if ($name -in @('Service Instance', 'Field')) { $node.SetAttribute('action', 'UseExisting') }
        if ($name -eq 'SmartObjectData') { $node.SetAttribute('action', 'Exclude') }
    }
    foreach ($resolution in @($Resolutions)) {
        if ($null -eq $resolution) { continue }
        $name = [string](Get-OptionalValue $resolution 'name' '')
        $namespace = [string](Get-OptionalValue $resolution 'namespace' '')
        $actionValue = [string](Get-OptionalValue $resolution 'action' '')
        if ([string]::IsNullOrWhiteSpace($name) -or [string]::IsNullOrWhiteSpace($namespace) -or
            $actionValue -notin $resolutionActions) {
            throw 'Each deployment resolution requires name, namespace, and action Default, Deploy, Exclude, or UseExisting.'
        }
        $node = @($xml.SelectNodes("//*[local-name()='resolve']") | Where-Object {
            $_.GetAttribute('name') -eq $name -and $_.GetAttribute('namespace') -eq $namespace
        })
        if ($node.Count -ne 1) { throw "Deployment resolution did not match exactly one item: $namespace :: $name" }
        $node[0].SetAttribute('action', $actionValue)
        foreach ($attribute in @('targetName', 'targetNamespace')) {
            $value = [string](Get-OptionalValue $resolution $attribute '')
            if (-not [string]::IsNullOrWhiteSpace($value)) { $node[0].SetAttribute($attribute, $value) }
        }
    }
    $settings = New-Object Xml.XmlWriterSettings
    $settings.Indent = $true
    $settings.Encoding = New-Object Text.UTF8Encoding($false)
    $writer = [Xml.XmlWriter]::Create($Path, $settings)
    try { $xml.Save($writer) } finally { $writer.Dispose() }
}

function Get-DeploymentPlan {
    param($Context)
    $paths = Resolve-DeploymentPaths $Context
    Assert-OutputPath $paths.ConfigFile $Force
    $target = Get-OptionalValue $paths.Deployment 'target' $null
    $connectionString = New-K2ConnectionString $target
    Write-DeploymentConfig -InputFile $paths.PackageFile -OutputFile $paths.ConfigFile -ConnectionString $connectionString
    Set-DeploymentResolutions $paths.ConfigFile (Get-OptionalValue $paths.Deployment 'resolutions' @())
    [xml]$xml = Get-Content -LiteralPath $paths.ConfigFile -Raw
    $items = @($xml.SelectNodes("//*[local-name()='resolve']") | ForEach-Object {
        [pscustomobject]@{
            Name = $_.GetAttribute('name')
            Namespace = $_.GetAttribute('namespace')
            Action = $_.GetAttribute('action')
            TargetName = $_.GetAttribute('targetName')
            TargetNamespace = $_.GetAttribute('targetNamespace')
            IsData = $_.GetAttribute('namespace') -match 'SmartObjectData' -or $_.GetAttribute('name') -eq 'SmartObjectData'
            IsSharePoint = $_.GetAttribute('namespace') -match 'SharePoint'
        }
    })
    return [pscustomobject]@{
        PackageFile = $paths.PackageFile
        ConfigFile = $paths.ConfigFile
        ConnectionString = $connectionString
        Items = $items
        HasSharePoint = @($items | Where-Object IsSharePoint).Count -gt 0
    }
}

function Write-DeploymentPlan {
    param($Plan)
    Write-Output ('DEPLOYMENT PLAN: ' + $Plan.PackageFile)
    Write-Output ('  Config: ' + $Plan.ConfigFile)
    foreach ($group in @($Plan.Items | Group-Object Action | Sort-Object Name)) {
        Write-Output ('ACTION {0} ({1}):' -f $(if ([string]::IsNullOrWhiteSpace($group.Name)) { '<empty>' } else { $group.Name }), $group.Count)
        foreach ($item in $group.Group) {
            $target = if ([string]::IsNullOrWhiteSpace($item.TargetName)) { '' } else { ' -> ' + $item.TargetNamespace + ' :: ' + $item.TargetName }
            Write-Output ('  - {0} :: {1}{2}' -f $item.Namespace, $item.Name, $target)
        }
    }
    Write-Output 'SMARTOBJECT DATA DEPLOYMENT DECISIONS:'
    $data = @($Plan.Items | Where-Object IsData)
    if ($data.Count -eq 0) { Write-Output '  - None.' }
    foreach ($item in $data) { Write-Output ('  - {0}: {1}' -f $item.Name, $item.Action) }
    if ($Plan.HasSharePoint) { Write-Output 'BLOCKED: SharePoint artifacts require the K2 Package and Deployment UI.' }
    Write-Output 'CONFIRMATION REQUIRED: review all resolutions and data actions before running deploy -Confirm.'
}

try {
    $install = Import-K2Runtime
    Import-DeploymentSnapIn
    if ($Action -eq 'doctor') {
        $context = if ([string]::IsNullOrWhiteSpace($Manifest)) { $null } else { Read-Manifest }
        $settings = if ($null -eq $context) { $null } else { Get-OptionalValue $context.Model 'source' $null }
        $connectionString = New-K2ConnectionString $settings
        $smart = $null
        $services = $null
        try {
            $smart = Open-SmartObjectManagement $connectionString
            $services = Open-ServiceManagement $connectionString
            $project = ($null -ne $context -and (Get-CatalogScope $context.Model.package) -ceq 'project')
            if ($project) {
                $category = $null
                try {
                    $category = Open-CategoryManagement $connectionString
                    $name = Get-OptionalValue $context.Model.package 'rootCategoryPath' ''
                    $entries = @(Get-CategoryArtifacts $category $name $smart 'project')
                    if (!$entries.Count) { throw 'Check access and the root of the selected project.' }
                    $count = @($entries | Where-Object Type -eq 'SmartObject').Count
                } finally { Close-K2Server $category }
            } else {
                $count = @($smart.GetSmartObjects().SmartObjectList).Count
            }
            [xml]$smartBox = $services.GetServiceInstancesCompact($script:SmartBoxServiceTypeGuid)
            $smartBoxCount = @($smartBox.SelectNodes("//*[local-name()='serviceinstance']")).Count
            Write-Output ('K2 install: ' + $install)
            Write-Output ('Windows PowerShell: ' + $PSVersionTable.PSVersion)
            Write-Output 'Deployment snap-in: SourceCode.Deployment.PowerShell'
            if ($project) { Write-Output ('Project SmartObjects verified: ' + $count) }
            else { Write-Output ('SmartObjects visible: ' + $count) }
            Write-Output ('SmartBox Service Instances: ' + $smartBoxCount)
            foreach ($name in @('New-Package', 'Refresh-Package', 'Write-PackageConfig', 'Write-DeploymentConfig', 'Deploy-Package')) {
                Write-Output ((Get-Command $name -Syntax | Out-String).Trim())
            }
            Write-Output 'DOCTOR SUCCEEDED'
        } finally {
            Close-K2Server $services
            Close-K2Server $smart
        }
        return
    }

    $context = Read-Manifest
    if ($Action -in @('plan', 'package')) {
        $plan = Get-PackagePlan $context
        Write-PackagePlan $plan
        if ($Action -eq 'package') { Invoke-Package $context $plan }
        return
    }
    if ($Action -in @('plan-deploy', 'deploy')) {
        $plan = Get-DeploymentPlan $context
        Write-DeploymentPlan $plan
        if ($Action -eq 'deploy') {
            if (-not $Confirm) { throw 'Deployment requires the reviewed deployment plan and explicit -Confirm.' }
            if ($plan.HasSharePoint) { throw 'PowerShell deployment of SharePoint artifacts is unsupported; use the K2 Package and Deployment UI.' }
            Deploy-Package -FileName $plan.PackageFile -ConfigFile $plan.ConfigFile -ConnectionString $plan.ConnectionString
            Write-Output ('DEPLOYMENT COMPLETED: ' + $plan.PackageFile)
        }
        return
    }
} catch {
    Write-Error ($_.Exception.Message + [Environment]::NewLine + $_.ScriptStackTrace)
    exit 1
}
