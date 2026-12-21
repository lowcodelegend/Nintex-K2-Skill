# Shared offline and SDK checks. Role GUIDs bind policy to this environment.
function Assert-K2NativePolicy($Policy,[string]$Root){
    $prefix=$Policy.code
    if($prefix -cnotmatch '^[A-Z]{3,4}$' -or $Policy.roleSource -cne 'K2' -or !$Policy.roles.Count -or !$Policy.targets.Count){throw 'Expected a scoped K2 policy.'}
    $names=@()
    $ids=@()
    foreach($r in $Policy.roles){
        if($r.name -cnotmatch "^$prefix\.([A-Za-z][A-Za-z0-9 -]+)$" -or $r.name.Trim() -cne $r.name -or
            $r.PSObject.Properties['users'] -or $r.PSObject.Properties['groups'] -or
            !([guid]$r.id -ne [guid]::Empty) -or [guid]$r.id -in $ids){throw 'Expected unique role IDs and names only. Manage membership in K2.'}
        $key=$r.name.Substring($prefix.Length+1)
        if($key -in $names){throw 'Repeated role.'}
        $names+=$key
        $ids+=[guid]$r.id
    }
    $seen=@{}
    $sql=$null
    foreach($t in $Policy.targets){
        $key="$($t.kind)/$($t.name)"
        if($t.kind -cnotin 'SmartObject','Form','View' -or $t.name -cnotmatch "^$prefix[._].+" -or $seen.ContainsKey($key) -or
           $t.roles -isnot [array] -or !$t.roles.Count){throw 'Invalid or duplicate target.'}
        $seen[$key]=$true
        foreach($r in $t.roles){if($r -cnotin $names){throw 'Unrecognized role.'}}
        if($t.kind -ne 'SmartObject'){continue}
        if($t.store -ceq 'URM'){
            if($t.name -cne ($prefix+'_CurrentRoles') -or $t.enforcement -cne 'ConnectedUserFQN' -or $t.rows -cne 'caller' -or $Policy.navigation -cne 'RoleMenu'){throw 'Invalid connected-role inventory.'}
            continue
        }
        if($t.store -cnotin 'SQL','SmartBox'){throw 'Classify each data target as SQL or SmartBox.'}
        if($t.store -ceq 'SmartBox'){
            if($t.enforcement -ceq 'SmartBoxQuery' -and $t.rows -ceq 'all' -and $Policy.dataAccessManifest -and $t.source -cmatch "^${prefix}_[a-zA-Z0-9_]+$"){continue}
            if($t.enforcement -ceq 'SmartBoxMethods' -and $t.rows -ceq 'all' -and $Policy.dataAccessManifest){continue}
            if($t.enforcement -ceq 'SmartBoxDataAccess'){
                if($t.rows -ceq 'all' -and !$t.PSObject.Properties['grants']){continue}
                if($t.rows -cne 'limited' -or $t.grants -isnot [array] -or $t.grants.Count -ne $t.roles.Count){throw 'Specify one grant per SmartBox role.'}
                foreach($role in $t.roles){
                    $g=@($t.grants|Where-Object role -CEQ $role)
                    if($g.Count -ne 1){throw 'Missing or repeated SmartBox role grant.'}
                    $g=$g[0]
                    if($g.access -ceq 'Full' -and !$g.PSObject.Properties['property'] -and !$g.PSObject.Properties['values']){continue}
                    if($g.access -cne 'Limited' -or $g.property -cnotmatch '^[A-Za-z][A-Za-z0-9_]*$' -or
                        $g.values -isnot [array] -or !$g.values.Count){throw 'Limited access needs a property and exact values.'}
                    foreach($value in $g.values){if($value -isnot [string] -or !$value.Trim() -or $value.Contains('*')){throw 'Use explicit nonempty SmartBox values.'}}
                }
                if(!@($t.grants|Where-Object access -CEQ Limited).Count){throw 'No limited grant.'}
                continue
            }
            if($t.enforcement -ceq 'ProtectedService' -and $t.rows -cin 'all','caller'){continue}
            throw 'SmartBox needs a native Data Access policy or protected service.'
        }
        if($t.enforcement -cne 'ProtectedService'){throw 'SQL needs an independently authorized service boundary.'}
        if($t.rows -ceq 'all'){continue}
        if($t.rows -cne 'caller' -or !$t.bindings.Count -or !$Policy.sqlManifest){throw 'Specify SQL caller bindings or explicit all-row access.'}
        if(!$sql){
            $sql=Get-Content -LiteralPath (Join-Path $Root $Policy.sqlManifest) -Raw -Encoding UTF8|ConvertFrom-Json
            if($sql.k2.host -ne $Policy.k2.host -or $sql.k2.port -ne $Policy.k2.port){throw 'SQL target mismatch.'}
        }
        $pairs=@{}
        foreach($binding in $t.bindings){
            $pair="$($binding.method)/$($binding.target)"
            if($pairs.ContainsKey($pair)){throw 'Duplicate SQL caller binding.'}
            $pairs[$pair]=$true
            if(!$binding.method -or !$binding.target){throw 'Expected a method and target.'}
            $mapping=@($sql.k2.smartObjects.systemValueMappings|Where-Object {
                $_.smartObject -ceq $t.name -and $_.method -ceq $binding.method -and $_.target -ceq $binding.target
            })
            if($mapping.Count -ne 1 -or $mapping[0].value -cne 'ConnectedUserFQN'){throw "Missing trusted caller mapping for $($t.name)."}
        }
    }
    $users=@()
    $links=@()
    if($Policy.PSObject.Properties['menu'] -and $Policy.menu){$links=@($Policy.menu.PSObject.Properties)}
    if(!$Policy.PSObject.Properties['navigation']){throw 'Specify a navigation strategy.'}
    if($Policy.PSObject.Properties['navigation']){
        if($Policy.navigation -cnotin 'FormOnly','RoleMenu'){throw 'Choose FormOnly or RoleMenu.'}
        $hasLinks=@($links | Where-Object MemberType -eq NoteProperty).Count -gt 0
        if(($Policy.navigation -ceq 'RoleMenu') -ne $hasLinks){throw 'RoleMenu requires links. Omit the menu for FormOnly.'}
    }
    foreach($link in $links){
        if($link.Name -cnotmatch '^[A-Za-z][A-Za-z0-9]*$' -or $link.Value -isnot [string] -or
           !$seen.ContainsKey("Form/$($link.Value)")){throw 'Menu must reference an exact policy Form.'}
    }
    foreach($probe in $Policy.probes){
        if($probe.user -notmatch '^[^:\s]+:[^:\r\n]+$' -or $probe.user -in $users -or $probe.roles -isnot [array]){throw 'Invalid probe.'}
        foreach($r in $probe.roles){if($r -cnotin $names){throw 'Unknown probe role.'}}
        $users+=$probe.user
    }
}

# Derive all button flags from the existing Form grants in one pass.
function Get-K2NavigationFlags($Policy,[string[]]$RoleNames){
    $links=@($Policy.menu.PSObject.Properties)
    $flags=[ordered]@{}
    foreach($link in $links){
        $form=$Policy.targets | Where-Object {$_.kind -ceq 'Form' -and $_.name -ceq $link.Value}
        if(!$form){throw 'Unknown Form destination.'}
        $flags['Can'+$link.Name]=@($form.roles | Where-Object {($Policy.code+'.'+$_) -in $RoleNames}).Count -gt 0
    }
    return $flags
}


# Output a Management checklist, never a receipt for applied grants.
function Get-K2SmartBoxPlan($Policy,[string]$Root){
    Assert-K2NativePolicy $Policy $Root
    foreach($t in $Policy.targets|Where-Object {$_.kind -ceq 'SmartObject' -and $_.store -ceq 'SmartBox' -and $_.enforcement -ceq 'SmartBoxDataAccess'}){
        foreach($role in $t.roles){
            $g=if($t.rows -ceq 'limited'){$t.grants|Where-Object role -CEQ $role}else{[pscustomobject]@{access='Full'}}
            [pscustomobject]@{object=$t.name;role=($Policy.code+'.'+$role);roleId=($Policy.roles|Where-Object name -CEQ ($Policy.code+'.'+$role)).id
                access=$g.access;property=$(if($g.access -ceq 'Limited'){$g.property});values=$(if($g.access -ceq 'Limited'){,$g.values});status='Planned only'}
        }
    }
}
