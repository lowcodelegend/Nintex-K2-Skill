# Windows K2 SDK bridge. Restrict fresh project objects to explicit project roles.
param([Parameter(Mandatory)][ValidateSet('Plan','Apply','Verify','Undo','Audit')][string]$Operation,[string]$Manifest,[string]$Confirmation)
$ErrorActionPreference='Stop'
if($PSVersionTable.PSEdition -eq 'Core'){
    & powershell.exe -NonInteractive -NoProfile -File $PSCommandPath @PSBoundParameters
    if($LASTEXITCODE){throw 'Role policy operation failed. Inspect the receipt and current rights before continuing.'}
    return
}
if($Operation -in 'Apply','Undo' -and $Confirmation -cne 'confirm'){throw 'Specify confirm for changes.'}
. "$PSScriptRoot/case-connection.ps1"
$code=$m.code
$root=Split-Path $path
if(!$Operation -or $code -cnotmatch '^[A-Z]{3,4}$' -or !$m.roles.Count -or !$m.targets.Count){throw 'Require a scoped policy.'}
$roleNames=@()
$people=@{}
$native=$m.roleSource -ceq 'K2'
if($m.roleSource -and !$native){throw 'Unknown role source.'}
if($native){
    . "$PSScriptRoot/Test-K2NativePolicy.ps1"
    Assert-K2NativePolicy $m $root
    & "$PSScriptRoot/Invoke-K2DataPreflight.ps1" -Stage Policy -Manifest $path -Operation $Operation
    $ns='SourceCode.Security.UserRoleManager.Management'
    [void][Reflection.Assembly]::LoadFrom("$bin\$ns.dll")
    $manager=New-Object "$ns.UserRoleManager"
    try{
        Open-K2Service $manager
        foreach($role in $m.roles){
            $actual=$manager.GetRole($role.name)
            if(!$actual -or $actual.Name -cne $role.name -or $actual.Guid -ne [guid]$role.id){throw 'K2 role identity mismatch.'}
            $roleNames+=$role.name
        }
    }finally{if($manager.Connection){$manager.Connection.Close()}}
    # Assertions only. K2 Management owns all membership.
    foreach($sample in $m.probes){
        $people[$sample.user]=@($sample.roles | ForEach-Object {"$code.$_"})
    }
}else{
foreach($role in $m.roles){
    if($role.name -cnotmatch "^$code\.[A-Za-z][A-Za-z0-9 -]+$" -or $role.name -in $roleNames -or !$role.Users.Count -or $role.Groups){throw 'Use unique project roles with named members.'}
    $roleNames+=$role.name
    $file=Join-Path $root ($role.name+'.json')
    $profile=Get-Content -LiteralPath $file -Raw -Encoding UTF8|ConvertFrom-Json
    if($profile.role.name -cne $role.name -or $profile.k2.host -ne $k.host -or $profile.k2.port -ne $k.port -or
        $profile.role.Groups -or $profile.startUser -or $profile.runtimeStartUser -or
        (Compare-Object @($role.Users) @($profile.role.Users))){throw 'Project membership or environment drift.'}
    & "$PSScriptRoot/k2access.ps1" verify $file
    foreach($user in $role.Users){$people[$user]=@($people[$user])+@($role.name)}
}
# Include the outgoing member even when this was their last role.
$pending=Join-Path $root 'member-change.json'
if($Operation -eq 'Verify' -and (Test-Path -LiteralPath $pending)){
    $change=Get-Content -LiteralPath $pending -Raw -Encoding UTF8|ConvertFrom-Json
    if($change.name -notin $roleNames -or $change.hostName -ne $k.host -or $change.port -ne $k.port -or
       $change.next -ne (Get-FileHash -LiteralPath $path).Hash){throw 'Incomplete membership transition. Inspect the journal.'}
    if(!$people.ContainsKey($change.from)){$people[$change.from]=@()}
}
}
$dir=Join-Path (Split-Path $bin) 'Host Server\Bin'
foreach($dll in 'Common','Interfaces','Client'){[void][Reflection.Assembly]::LoadFrom("$dir\SourceCode.Authorization.$dll.dll")}
$s=New-Object SourceCode.Authorization.Client.AuthorizationClient
$right=[int64][SourceCode.Authorization.Interfaces.GeneralRights]::Execute
$none=[SourceCode.Authorization.Interfaces.InheritanceRightOption]::None
$receipt=$path+'.acl.json'
function Test-Explicit($id){
    foreach($a in $s.GetObjectAcl($id)){
        if($a.Granted -ne $a.InheritedGranted -or $a.Denied -ne $a.InheritedDenied){return $true}
    }
    return $false
}
function Assert-Restricted($item){
    $id=[guid]$item.id
    if($s.GetObject($id).Inherit -or @($s.GetObjectAcl($id)).Count -ne $item.roles.Count){throw "ACL drift on $($item.name)"}
    foreach($role in $item.roles){
        $a=$s.GetObjectAce($role,'Role',$id)
        if(!$a -or $a.Granted -ne $right -or $a.Denied -ne 0){throw "Role grant mismatch on $($item.name)"}
    }
}
try{
    Open-K2Service $s
    $actor=$s.GetCurrentUser()
    $index=@{}
    foreach($kind in 'Form','View','SmartObject'){
        $class=$s.GetClasses()|Where-Object Name -eq $kind
        foreach($o in $s.GetObjects($class)){
            if($o.Name -cmatch "^$code[._]"){
                $key=$kind+'/'+$o.Name
                if($index.ContainsKey($key)){throw 'Ambiguous project names.'}
                $index[$key]=$o
            }
        }
    }
    if($index.Count -ne $m.targets.Count){throw 'Missing or unclassified project artifacts.'}
    $records=@()
    foreach($item in $m.targets){
        $key=$item.kind+'/'+$item.name
        $o=$index[$key]
        if(!$o -or $o.Name -cne $item.name -or !$item.roles.Count){throw 'Unresolved target or empty policy.'}
        $index.Remove($key)
        $roles=@()
        foreach($short in $item.roles){
            $role="$code.$short"
            if($role -cnotin $roleNames -or $role -in $roles){throw 'Unknown or duplicate role.'}
            $roles+=$role
        }
        if($native -and $item.kind -eq 'SmartObject'){continue}
        if($s.GetObjectRights($actor,'User',$o.ID) -ne -1){throw 'Require an existing independent management account to avoid lockout.'}
        $records+=@{name=$item.name;kind=$item.kind;id=$o.ID.ToString();roles=$roles}
    }
    if($native){
        if(!$records.Count){throw 'No Form or View targets.'}
        if($Operation -eq 'Plan'){
            foreach($grant in Get-K2SmartBoxPlan $m $root){
                Write-Output ('SmartBox Management checklist '+($grant|ConvertTo-Json -Compress -Depth 5))
            }
        }
        $data=@($m.targets | Where-Object kind -eq SmartObject)
        Write-Warning "Form/View Execute scope only. $($data.Count) data boundaries inventoried. Direct method and row enforcement require separate verification."
    }
    $digest=(Get-FileHash -LiteralPath $path -Algorithm SHA256).Hash
    if($native){
        # Probe expectations may change when administrators update K2 membership.
        $stable=$m|Select-Object * -ExcludeProperty probes|ConvertTo-Json -Depth 32 -Compress
        $hasher=[Security.Cryptography.SHA256]::Create()
        try{$digest=[BitConverter]::ToString($hasher.ComputeHash([Text.Encoding]::UTF8.GetBytes($stable))).Replace('-','')}
        finally{$hasher.Dispose()}
    }
    $saved=Test-Path -LiteralPath $receipt
    if($Operation -eq 'Audit'){
        foreach($item in $records){Assert-Restricted $item}
    }elseif($saved){
        $proof=Get-Content -LiteralPath $receipt -Raw|ConvertFrom-Json
        if($proof.hash -ne $digest -or $proof.ids.Count -ne $records.Count -or
           (Compare-Object @($proof.ids) @($records|ForEach-Object {$_.id}))){throw 'Changed policy or artifacts. Review before editing.'}
        foreach($item in $records){Assert-Restricted $item}
    }else{
        if($Operation -in 'Undo','Verify'){throw 'Missing receipt.'}
        foreach($item in $records){
            if(!$s.GetObject([guid]$item.id).Inherit -or (Test-Explicit $item.id)){throw "Refusing to replace custom permissions on $($item.name)"}
        }
    }
    if($Operation -in 'Plan','Apply'){
        . "$PSScriptRoot/Test-K2TaskAccess.ps1"
        foreach($issue in Get-K2TaskAccessIssue $m $root){Write-Warning $issue}
    }
    if($Operation -eq 'Plan'){Write-Output "Policy covers $($records.Count) objects with $($roleNames.Count) roles.";return}
    if($Operation -eq 'Undo'){
        foreach($item in $records){
            foreach($role in $item.roles){$s.RevokeObjectRights($role,'Role',[guid]$item.id,$right)}
            $s.RestoreObjectInheritance([guid]$item.id,$none)
            if(!$s.GetObject([guid]$item.id).Inherit -or (Test-Explicit $item.id)){throw 'Inheritance restore incomplete.'}
        }
        Remove-Item -LiteralPath $receipt
        Write-Output "Restored inheritance on $($records.Count) objects."
        return
    }
    if(!$saved -and $Operation -ne 'Audit'){
        @{hash=$digest;ids=@($records|ForEach-Object {$_.id})}|ConvertTo-Json|Out-File -FilePath $receipt -NoClobber -Encoding utf8
        foreach($item in $records|Sort-Object @{Expression={$_.kind -ne 'SmartObject'}}){
            $s.BreakObjectInheritance([guid]$item.id,$none)
            foreach($role in $item.roles){$s.GrantObjectRights($role,'Role',[guid]$item.id,$right)}
            Assert-Restricted $item
        }
    }
    if($native -and $m.navigation -ceq 'RoleMenu' -and $people.Count){
        # Administrative comparison only. Runtime must bind FQN from the system context.
        [void][Reflection.Assembly]::LoadFrom("$bin/SourceCode.SmartObjects.Client.dll")
        $urm=New-Object SourceCode.SmartObjects.Client.SmartObjectClientServer
        try{
            Open-K2Service $urm
            foreach($user in $people.Keys){
                $obj=$urm.GetSmartObject('UMUser')
                $obj.MethodToExecute='Get_Roles_for_User'
                $obj.Properties['FQN'].Value=$user
                $table=$urm.ExecuteListDataTable($obj)
                $names=@($table.Rows | ForEach-Object {$_.Name} | Where-Object {$_ -in $roleNames})
                $flags=Get-K2NavigationFlags $m $names
                foreach($link in $m.menu.PSObject.Properties){
                    $form=$records | Where-Object {$_.kind -eq 'Form' -and $_.name -ceq $link.Value}
                    $effective=$s.GetObjectRights($user,'User',[guid]$form.id)
                    if($effective -lt 0 -or [bool]($effective -band $right) -ne $flags['Can'+$link.Name]){
                        throw "URM and effective Form access diverge on $($link.Name)."
                    }
                }
                Write-Output ("URM menu probe: "+($flags|ConvertTo-Json -Compress))
            }
        }finally{if($urm.Connection){$urm.Connection.Close()}}
    }elseif($native -and $m.menu){
        Add-Type -TypeDefinition (Get-Content "$PSScriptRoot/../assets/examples/native-access/K2AppAccess.cs" -Raw)
        $links=New-Object 'System.Collections.Generic.Dictionary[string,guid]'
        foreach($link in $m.menu.PSObject.Properties){
            $form=$records | Where-Object {$_.kind -eq 'Form' -and $_.name -ceq $link.Value}
            $links.Add($link.Name,[guid]$form.id)
        }
        foreach($user in $people.Keys){
            $resolve=[Func[guid,long]]{param($objectId) $s.GetObjectRights($user,'User',$objectId)}
            $flags=[K2AppAccess]::Menu($links,$resolve,$right)
            Write-Output ("Menu probe: "+($flags|ConvertTo-Json -Compress))
        }
    }
    $allow=0;$deny=0;$bypass=0
    foreach($item in $records){
        foreach($user in $people.Keys){
            $rights=$s.GetObjectRights($user,'User',[guid]$item.id)
            # K2 lets this account run everything, so it cannot prove a denial. The grants themselves were checked above.
            if($rights -eq -1){$bypass++;continue}
            $expected=@($item.roles|Where-Object {$_ -in $people[$user]}).Count -gt 0
            if([bool]($rights -band $right) -ne $expected){throw "Effective Execute mismatch on $($item.name). Inspect identity and role caches."}
            if($expected){$allow++}else{$deny++}
        }
    }
    if($bypass){Write-Warning "$bypass checks skipped: an account with unrestricted K2 rights cannot prove access rules. Add an ordinary account to probes."}
    if($native -and !$people.Count){Write-Warning 'ACL structure only. No ordinary account probes configured.'}
    Write-Output "Verified $($records.Count) ACLs. Execute allowed $allow, denied $deny, unrestricted account checks excluded $bypass."
}finally{if($s.Connection){$s.Connection.Close()};$s.Dispose()}
