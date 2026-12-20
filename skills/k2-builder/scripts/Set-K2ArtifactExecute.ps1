# Scope Execute to an explicit user on one application-owned Form or View.
# Supply a trusted, local access manifest through k2env. Never infer rights from a client field.
param([ValidateSet('Inspect','Apply','Verify','Undo')][string]$Operation,
      [Parameter(Mandatory)][string]$Manifest,[string]$Confirmation)
$ErrorActionPreference='Stop'
if($PSVersionTable.PSEdition -eq 'Core'){
    & powershell.exe -NonInteractive -NoProfile -File $PSCommandPath @PSBoundParameters
    if($LASTEXITCODE){throw 'Execute permission check failed.'}
    return
}
if($Operation -in 'Apply','Undo' -and $Confirmation -cne 'confirm'){throw 'Mutation requires confirm'}
. "$PSScriptRoot/case-connection.ps1"
$target=$m.execute
$code=[string]$m.code
if($code -cnotmatch '^[A-Z]{3,4}$' -or $target.kind -notin 'Form','View' -or
   !$target.name.StartsWith("$code.",[StringComparison]::Ordinal) -or
   $target.effect -notin 'Grant','Deny' -or $target.user -notmatch '^[^\s:]+:[^\r\n:]+$'){
   throw 'Require a project code, scoped Form or View, effect and qualified test user.'
}
$id=[guid]$target.id
$receipt=$path+'.execute-receipt'
$dir=Join-Path (Split-Path $bin) 'Host Server\Bin'
foreach($lib in 'Common','Interfaces','Client'){
    [void][Reflection.Assembly]::LoadFrom("$dir\SourceCode.Authorization.$lib.dll")
}
$s=New-Object SourceCode.Authorization.Client.AuthorizationClient
try{
    Open-K2Service $s
    $t=[SourceCode.Hosting.Server.Interfaces.IdentityType]::User
    $exec=[int64][SourceCode.Authorization.Interfaces.GeneralRights]::Execute
    $o=$s.GetObject($id)
    if($o.Name -cne $target.name -or $o.Class.Name -ne $target.kind){throw 'Unexpected object name or kind'}
    $user=$target.user
    $grant=$target.effect -eq 'Grant'
    $ace=$s.GetObjectAce($user,$t,$id)
    $before=[bool]($s.GetObjectRights($user,$t,$id) -band $exec)
    if($Operation -eq 'Inspect'){return [pscustomobject]@{Object=$o.Name;Execute=$before;HasEntry=($null -ne $ace)}}
    $saved=$null
    if(Test-Path -LiteralPath $receipt){
        $saved=Get-Content -LiteralPath $receipt -Raw|ConvertFrom-Json
        if($saved.id -ne $id -or $saved.user -cne $user -or $saved.effect -ne $target.effect -or
           $saved.host -ne $k.host -or $saved.port -ne $k.port){throw 'Review changed permission receipt'}
    }
    if($Operation -eq 'Apply' -and !$saved){
        if($before -eq $grant){Write-Output 'Effective Execute already matches. No change.';return}
        if($ace){throw 'Review existing access entry. Refusing to replace it.'}
        $saved=@{id=$id;user=$user;effect=$target.effect;host=$k.host;port=$k.port;before=$before}
        $saved|ConvertTo-Json|Out-File -FilePath $receipt -NoClobber -Encoding utf8
        if($grant){$s.GrantObjectRights($user,$t,$id,$exec)}else{$s.DenyObjectRights($user,$t,$id,$exec)}
        $ace=$s.GetObjectAce($user,$t,$id)
    }
    if($saved -and (!$ace -or $ace.Granted -ne ([int64]$grant*$exec) -or $ace.Denied -ne ([int64](!$grant)*$exec))){
        throw 'Execute entry changed or write uncertain. Reconcile before retry.'
    }
    if($Operation -eq 'Undo'){
        if(!$saved){throw 'No owned change to undo'}
        $s.RevokeObjectRights($user,$t,$id,$exec)
        if([bool]($s.GetObjectRights($user,$t,$id) -band $exec) -ne $saved.before){throw 'Recheck inherited rights'}
        Remove-Item -LiteralPath $receipt
        Write-Output 'Restored prior Execute access.'
    }else{
        if([bool]($s.GetObjectRights($user,$t,$id) -band $exec) -ne $grant){throw 'Effective Execute mismatch'}
        Write-Output "Verified Execute $($target.effect) on $($o.Name)"
    }
}finally{if($s.Connection){$s.Connection.Close()};$s.Dispose()}
