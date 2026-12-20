# Enable the private snapshot only after K2 permissions are verified.
param([Parameter(Mandatory)][string]$Directory,[switch]$Initialize)
$ErrorActionPreference='Stop'
$p=Get-Content "$Directory/policy.json" -Raw|ConvertFrom-Json
$code=$p.code
if($code -cnotmatch '^[A-Z]{3,4}$' -or !(Test-Path "$Directory/policy.json.acl.json")){throw 'Require verified project ACLs.'}
$proof=Get-Content "$Directory/policy.json.acl.json" -Raw|ConvertFrom-Json
if($proof.hash -ne (Get-FileHash "$Directory/policy.json").Hash){throw 'Policy drift.'}
$db=[Data.SqlClient.SqlConnection]::new("Server=localhost;Database=$code.ClaimStore;Integrated Security=True;Pooling=False")
try{
    $db.Open()
    $cmd=$db.CreateCommand()
    $cmd.CommandText="SELECT CONVERT(varchar(36),service_broker_guid) FROM sys.databases WHERE name=DB_NAME()"
    if($cmd.ExecuteScalar() -ne (Get-Content "$Directory/store-id.txt" -Raw).Trim()){throw 'Wrong private store.'}
    $tx=$db.BeginTransaction([Data.IsolationLevel]::Serializable)
    $cmd.Transaction=$tx
    $cmd.CommandText="CREATE TABLE #Desired(Fqn nvarchar(200) COLLATE DATABASE_DEFAULT, RoleName varchar(32) COLLATE DATABASE_DEFAULT, PRIMARY KEY(Fqn,RoleName))"
    [void]$cmd.ExecuteNonQuery()
    $cmd.CommandText="INSERT #Desired VALUES(@u,@r)"
    [void]$cmd.Parameters.Add('@u',[Data.SqlDbType]::NVarChar,200)
    [void]$cmd.Parameters.Add('@r',[Data.SqlDbType]::VarChar,32)
    foreach($entry in $p.roles){
        $role=$entry.name.Split('.')[1]
        if($role -cnotin 'Requester','Reviewer','Manager','Administrator'){throw 'Unknown role.'}
        foreach($user in $entry.Users){
            $cmd.Parameters['@u'].Value=$user
            $cmd.Parameters['@r'].Value=$role
            [void]$cmd.ExecuteNonQuery()
        }
    }
    $cmd.Parameters.Clear()
    if($Initialize){
        $cmd.CommandText="IF EXISTS(SELECT 1 FROM claims.Entitlement) OR EXISTS(SELECT 1 FROM claims.Reviewer) THROW 51202,'Store already initialized',1;
        INSERT claims.Entitlement SELECT * FROM #Desired;
        INSERT claims.Reviewer SELECT Fqn,0 FROM #Desired WHERE RoleName='Reviewer';"
        [void]$cmd.ExecuteNonQuery()
    }
    $cmd.CommandText="IF EXISTS(SELECT * FROM #Desired EXCEPT SELECT * FROM claims.Entitlement)
       OR EXISTS(SELECT * FROM claims.Entitlement EXCEPT SELECT * FROM #Desired)
       OR EXISTS(SELECT Fqn,0 FROM #Desired WHERE RoleName='Reviewer' EXCEPT SELECT * FROM claims.Reviewer)
       OR EXISTS(SELECT * FROM claims.Reviewer EXCEPT SELECT Fqn,0 FROM #Desired WHERE RoleName='Reviewer')
       THROW 51203,'SQL role or reviewer threshold drift',1;"
    [void]$cmd.ExecuteNonQuery()
    $tx.Commit()
    Write-Output 'Verified private entitlements and standard reviewer scope.'
}finally{$db.Dispose()}
