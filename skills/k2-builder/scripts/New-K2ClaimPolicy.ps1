param($Code,$Directory,$Connection,$Members,$Application,[switch]$Adaptive,[switch]$DraftEditor)
$ErrorActionPreference='Stop'
$roles='Requester','Reviewer','Manager','Administrator'
$prefix=$Code+'_ClaimSql_'+$Code+'_'
$acl=@()
$entries=@()
$source=Get-Content -LiteralPath $Members -Raw|ConvertFrom-Json -AsHashtable
if($source.Count -ne 4){throw 'Specify four role arrays.'}
foreach($role in $roles){
    $names=$source[$role]
    if($names -isnot [array] -or !$names.Count -or @($names|Sort-Object -Unique).Count -ne $names.Count){throw "Supply distinct users in $role"}
    foreach($user in $names){
        if($user -isnot [string] -or $user.Length -gt 200 -or $user -cne $user.Trim() -or $user -notmatch '^[^\s:]+:[^:\r\n]+$'){throw 'Use qualified K2 identities.'}
    }
    $entries+=@{name="$Code.$role";description="Claims $role";Users=$names}
}
"CREATE TABLE claims.Entitlement(Fqn nvarchar(200) NOT NULL, RoleName varchar(32) NOT NULL, PRIMARY KEY(Fqn,RoleName));
GO"|Add-Content "$Directory/claims.sql"
$sql=Get-Content "$Directory/facade.sql" -Raw
$sql+="
CREATE PROCEDURE $Code.MyAccess @Caller nvarchar(200) AS
BEGIN
 SET NOCOUNT ON;
 SELECT RoleName FROM [$Code.ClaimStore].claims.Entitlement WHERE Fqn=@Caller ORDER BY RoleName;
END;
GO
CREATE PROCEDURE $Code.ManagerTotals @Caller nvarchar(200) AS
BEGIN
 SET NOCOUNT ON;
 SELECT Stage,COUNT(*) AS ClaimCount,CAST(SUM(Amount) AS decimal(18,2)) AS TotalAmount FROM [$Code.ClaimStore].claims.Claim GROUP BY Stage;
END;
GO
CREATE PROCEDURE $Code.AccessCounts @Caller nvarchar(200) AS
BEGIN
 SET NOCOUNT ON;
 SELECT RoleName,COUNT(*) AS MemberCount FROM [$Code.ClaimStore].claims.Entitlement GROUP BY RoleName;
END;
GO
"
$plan=@(
    'Requester|My expenses|My claims|ClaimId,Stage,Amount,Revision|MyClaims,SaveDraft,MyLines,MyFiles,Attach,ReadFile,RemoveFile'
    'Reviewer|Review expenses|Review queue|ClaimId,Route,Amount,Revision|ReviewQueue,Decision'
    'Manager|Expense totals|Stage totals|Stage,ClaimCount,TotalAmount|ManagerTotals'
    'Administrator|Access report|Role counts|RoleName,MemberCount|AccessCounts'
)
function New-ClaimList($name,$method,$fields){
    [pscustomobject]@{name="$Code.$name";smartObject=$prefix+$method;type='list';properties=@($fields.Split(','));options=@('toolbar');methods=@();defaultListMethod='List'}
}
function New-ClaimPage($name,$view){
    [pscustomobject]@{name="$Code.$name";views=@("$Code.$view");options=@('no-tabs');useLegacyTheme=$false;useStyleProfile=$false;useCommonFooter=$false
        preFill=@{enabled=$false;disabledReason='Read-only workspace'}}
}
$Application.forms=@()
$Application.views=@(
    [pscustomobject]@{name="$Code.Application Header";type='capture';smartObject=$prefix+'MyAccess';properties=@('RoleName');projectTitle='Expense claims';options=@();methods=@()}
    New-ClaimList 'My roles' 'MyAccess' 'RoleName'
)
$acl+=@{kind='SmartObject';name=$prefix+'MyAccess';roles=$roles}
foreach($view in 'Application Header','My roles'){$acl+=@{kind='View';name="$Code.$view";roles=$roles}}
foreach($item in $plan){
    $role,$page,$view,$fields,$names=$item.Split('|')
    $methods=$names.Split(',')
    $menu=New-ClaimPage "$role home" 'My roles'
    $menu|Add-Member -NotePropertyName navigateToForm -NotePropertyValue "$Code.$page"
    $Application.forms+=@($menu;(New-ClaimPage $page $view))
    $Application.views+=@(New-ClaimList $view $methods[0] $fields)
    foreach($name in "$role home",$page){$acl+=@{kind='Form';name="$Code.$name";roles=@($role)}}
    $acl+=@{kind='View';name="$Code.$view";roles=@($role)}
    foreach($method in $methods){
        $acl+=@{kind='SmartObject';name=$prefix+$method;roles=@($role)}
        $pattern="(?is)(CREATE PROCEDURE $Code\.$method\s+@Caller\b.*?\bBEGIN\s+SET NOCOUNT ON;)"
        if([regex]::Matches($sql,$pattern).Count -ne 1){throw "Check facade template $method"}
        $sql=[regex]::Replace($sql,$pattern,('$1'+" IF NOT EXISTS(SELECT 1 FROM [$Code.ClaimStore].claims.Entitlement WHERE Fqn=@Caller AND RoleName='$role') THROW 51201,'Role required',1;"))
    }
}
if($Adaptive){
    "CREATE TABLE claims.PersonalNote(Fqn nvarchar(200) PRIMARY KEY,NoteText nvarchar(200) NOT NULL,Revision int NOT NULL);
GO"|Add-Content "$Directory/claims.sql"
    $sql+=[Environment]::NewLine+(Get-Content "$PSScriptRoot/../assets/claims/workspace.sql" -Raw).Replace('XCL',$Code)
    $Application.forms+=@(New-ClaimPage 'Workspace' 'My workspace')
    $Application.views+=@([pscustomobject]@{name="$Code.My workspace";type='capture';smartObject=$prefix+'Workspace'
        properties=@('CanRequester','CanReviewer','CanManager','CanAdministrator','NoteText','Revision','Notice')
        methods=@();options=@();defaultListMethod='List'
        roleMenu=@{Requester="$Code.My expenses";Reviewer="$Code.Review expenses";Manager="$Code.Expense totals";Administrator="$Code.Access report"}})
    $acl+=@{kind='SmartObject';name=$prefix+'Workspace';roles=$roles}
    $acl+=@{kind='View';name="$Code.My workspace";roles=$roles}
    $acl+=@{kind='Form';name="$Code.Workspace";roles=$roles}
}
if($DraftEditor){
    Get-Content "$PSScriptRoot/../assets/claims/draft-store.sql" -Raw|Add-Content "$Directory/claims.sql"
    $sql=[regex]::Replace($sql,"(?is)CREATE PROCEDURE $Code\.SaveDraft\s.*?END;\s*GO","")
    $sql+=[Environment]::NewLine+(Get-Content "$PSScriptRoot/../assets/claims/draft-api.sql" -Raw).Replace('XCL',$Code)
    ($acl|Where-Object name -eq ($prefix+'SaveDraft')).name=$prefix+'DraftEditor'
    $acl+=@{kind='View';name="$Code.Draft editor";roles=@('Requester')}
    $Application.views+=@([pscustomobject]@{name="$Code.Draft editor";type='capture';smartObject=$prefix+'DraftEditor'
        properties=@('DraftState');methods=@();options=@();defaultListMethod='List';batchEditor=$true})
    $page=$Application.forms|Where-Object name -eq "$Code.My expenses"
    $page.views=@("$Code.Draft editor")+$page.views
    $page.preFill.disabledReason='Start with a blank draft or open a saved revision'
}
$sql|Set-Content "$Directory/facade.sql"
@{k2=$Connection;code=$Code;roles=$entries;targets=$acl}|ConvertTo-Json -Depth 12|Set-Content "$Directory/policy.json"
foreach($entry in $entries){
    @{k2=$Connection;role=$entry}|ConvertTo-Json -Depth 8|Set-Content "$Directory/$($entry.name).json"
}
