# Shared read-only application inspection. Caller supplies the generated data manifest.
$trialRoot=Split-Path -Parent (Resolve-Path -LiteralPath $Manifest).Path
function Read-TrialFile([string]$key){Get-Content -LiteralPath "$trialRoot/$key.json" -Raw -Encoding UTF8|ConvertFrom-Json}
$trial=Read-TrialFile trial
$data=Read-TrialFile data
$code=$trial.code
if($code -cnotmatch '^[A-Z]{3,4}$' -or $trial.kind -cnotin 'expense','investigation' -or $trial.synthetic -isnot [bool] -or !$trial.synthetic -or
 $data.database.server -cne 'localhost' -or !$data.database.integratedSecurity -or !$data.k2.smartObjects.protectedService -or
 $data.name -cnotmatch "^$code\.[A-Za-z][A-Za-z0-9 -]{1,44}$" -or $data.name -cne $data.database.name -or
 $data.application.rootCategoryPath -cne "K2 Skills\$($data.name)" -or $trial.process -cne "$($data.name) WFs\$code.Route work"){
 throw 'Expected an owned, generated local project.'
}
$databaseKey=[guid](Get-Content -LiteralPath "$trialRoot/data.json.database-id" -Raw)
function Read-TrialTable([string]$sql,[hashtable]$parameters=@{}){
 $command=$db.CreateCommand()
 try{
  $command.CommandText=$sql.Replace('__APP__',"[$code]")
  $command.CommandTimeout=15
  foreach($name in $parameters.Keys){[void]$command.Parameters.AddWithValue("@$name",$parameters[$name])}
  $table=New-Object System.Data.DataTable
  $reader=$command.ExecuteReader()
  try{$table.Load($reader)}finally{$reader.Dispose()}
  return ,$table
 }finally{$command.Dispose()}
}
function Read-TrialScalar([string]$sql,[hashtable]$parameters=@{}){
 $table=Read-TrialTable $sql $parameters
 if($table.Rows.Count -ne 1 -or $table.Columns.Count -ne 1){throw 'Expected one value.'}
 $table.Rows[0][0]
}
$db=New-Object System.Data.SqlClient.SqlConnection("Server=localhost;Database=$($data.name);Integrated Security=True;Application Name=K2 trial verification;Connect Timeout=12")
try{
 $db.Open()
 if((Read-TrialScalar 'SELECT service_broker_guid FROM sys.databases WHERE name=DB_NAME()') -ne $databaseKey -or
    (Read-TrialScalar 'SELECT Kind FROM __APP__.Policy WHERE Sandbox=1') -cne $trial.kind){throw 'Database identity or trial status changed.'}
}catch{$db.Dispose();throw}
