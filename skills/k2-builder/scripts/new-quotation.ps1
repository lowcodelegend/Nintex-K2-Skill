#requires -Version 7.2
[CmdletBinding()]
param(
 [Parameter(Mandatory)][ValidatePattern('^[A-Z]{3,4}$')][string]$Code,
 [Parameter(Mandatory)][string]$Directory,
 [Parameter(Mandatory)][string]$EnvironmentName,
 [ValidateSet('Generate','Deploy','Verify','Exercise','Reconcile')][string]$Mode='Generate',
 [switch]$MultiLine,
 [string]$StyleProfile,
 [ValidateSet('attended-dev','attended-peer')][string]$SessionName='attended-dev',
 [switch]$Confirm
)
$ErrorActionPreference='Stop'
if($Mode -in 'Deploy','Exercise' -and !$Confirm){throw 'Specify -Confirm for a disposable deployment or synthetic exercise.'}
$Code=$Code.ToUpperInvariant()
if($Code -cnotmatch '^[A-Z]{3,4}$'){throw 'Use an ASCII project code.'}
$name="$Code.Quotations"
$dir=$ExecutionContext.SessionState.Path.GetUnresolvedProviderPathFromPSPath($Directory)
$envTool="$PSScriptRoot/k2env.ps1"
$forms=(Resolve-Path "$PSScriptRoot/../../k2-smartforms").Path
$sql=(Resolve-Path "$PSScriptRoot/../../k2-sql-smartobjects/scripts/k2sql.ps1").Path
$profile=& $envTool show --name $EnvironmentName --summary --output json|ConvertFrom-Json
$k=$profile.k2
if(!$profile.lastValidatedUtc -or $k.host -notin 'localhost','127.0.0.1',$env:COMPUTERNAME){throw 'Validate the local development profile first.'}
if($Mode -in 'Generate','Deploy'){
    if(Test-Path -LiteralPath $dir){throw 'Choose a fresh project directory. Inspect partial deployments before continuing.'}
    [void](New-Item -ItemType Directory -Path $dir)
    $template="$forms/assets/quotation"
    if(!$MultiLine){(Get-Content "$template/schema.sql" -Raw).Replace('QLX',$Code)|Set-Content -LiteralPath "$dir/schema.sql"}
    foreach($file in 'quote-sql.json','quote-forms.json'){
        $m=(Get-Content "$template/$file" -Raw).Replace('QLX',$Code)|ConvertFrom-Json
        $m.k2.host=$k.Host;$m.k2.port=$k.ManagementPort;$m.k2.integrated=$k.IntegratedAuthentication
        $m.k2.userName=$k.UserName;$m.k2.securityLabel=$k.SecurityLabel
        if($k.Domain){$m.k2|Add-Member domain $k.Domain}
        if($file -eq 'quote-forms.json'){$m.verification.runtimeBaseUrl=$profile.urls.Runtime}
        else{$m.k2.smartObjects.updateExisting=$false}
        $m|ConvertTo-Json -Depth 40|Set-Content -LiteralPath "$dir/$file"
    }
    if($MultiLine){
        & "$PSScriptRoot/New-K2QuoteBasket.ps1" -Data (Get-Content "$dir/quote-sql.json" -Raw|ConvertFrom-Json) -Screen (Get-Content "$dir/quote-forms.json" -Raw|ConvertFrom-Json) -Code $Code -Directory $dir -Template $template
    }
    if($StyleProfile){
        $screen=Get-Content "$dir/quote-forms.json" -Raw|ConvertFrom-Json
        $screen.application|Add-Member styleProfile $StyleProfile -Force
        foreach($page in $screen.application.forms){$page|Add-Member useStyleProfile $true -Force}
        $screen|ConvertTo-Json -Depth 40|Set-Content "$dir/quote-forms.json"
    }
    if($Mode -eq 'Generate'){Write-Output "Generated $name";return}
}
$data=Get-Content -LiteralPath "$dir/quote-sql.json" -Raw|ConvertFrom-Json
$screen=Get-Content -LiteralPath "$dir/quote-forms.json" -Raw|ConvertFrom-Json
if($data.database.name -cne $name -or $data.database.server -ne 'localhost' -or $screen.name -cne $name -or
    $screen.verification.runtimeBaseUrl -ne $profile.urls.Runtime -or $screen.k2.host -ne $k.host -or $data.k2.host -ne $k.host){throw 'Project or profile mismatch'}
function Invoke-QuoteTool($tool,$manifest,$action){
    $arguments=@($action,'--manifest',"$dir/$manifest")
    if($action -eq 'deploy'){$arguments+='--confirm'}
    & $envTool invoke --name $EnvironmentName --command $tool @arguments
    if($LASTEXITCODE){throw "Failed $action for $manifest. Reconcile before continuing."}
}
function Read-QuoteStore([string]$query){
    $db=[Data.SqlClient.SqlConnection]::new('Server=localhost;Database=master;Integrated Security=true;Pooling=false')
    try{
        $db.Open()
        $cmd=$db.CreateCommand();$cmd.CommandText=$query
        return $cmd.ExecuteScalar()
    }finally{$db.Dispose()}
}
$identity="SELECT CONVERT(varchar(36),service_broker_guid) FROM sys.databases WHERE name='$name'"
if($Mode -eq 'Deploy'){
    if($MultiLine -and (Read-QuoteStore "SELECT COUNT(*) FROM sys.databases WHERE name='$Code.QuoteStore'")){throw 'Quote store already exists.'}
    if(Read-QuoteStore $identity){throw 'Database already exists'}
    & $envTool reserve-short-code --name $EnvironmentName --code $Code --solution $name --live
    if($LASTEXITCODE){throw 'Code unavailable'}
    Invoke-QuoteTool $sql quote-sql.json plan
    if($MultiLine){
        $db=[Data.SqlClient.SqlConnection]::new('Server=localhost;Database=master;Integrated Security=True;Pooling=False')
        try{
            $db.Open()
            $cmd=$db.CreateCommand()
            $cmd.CommandText="CREATE DATABASE [$Code.QuoteStore]"
            [void]$cmd.ExecuteNonQuery()
            $db.ChangeDatabase("$Code.QuoteStore")
            $cmd.CommandText='SELECT CONVERT(varchar(36),service_broker_guid) FROM sys.databases WHERE name=DB_NAME()'
            $cmd.ExecuteScalar()|Set-Content "$dir/private-id.txt"
            foreach($batch in ((Get-Content "$dir/store.sql" -Raw) -split '(?im)^GO\s*$')){
                if($batch.Trim()){$cmd.CommandText=$batch;[void]$cmd.ExecuteNonQuery()}
            }
        }finally{$db.Dispose()}
    }
    Invoke-QuoteTool $sql quote-sql.json deploy
    [guid]$token=Read-QuoteStore $identity
    if($token -eq [guid]::Empty){throw 'Store identity missing'}
    $token.ToString()|Set-Content -LiteralPath "$dir/store-id.txt"
    Invoke-QuoteTool "$forms/scripts/k2forms.ps1" quote-forms.json plan
    Invoke-QuoteTool "$forms/scripts/k2forms.ps1" quote-forms.json deploy
}
$marker=(Get-Content -LiteralPath "$dir/store-id.txt" -Raw).Trim()
if(!$marker -or (Read-QuoteStore $identity) -ne $marker){throw 'Unexpected database identity'}
$isBasket=[bool]$screen.application.forms[0].quoteBasket
if($MultiLine -and !$isBasket){throw 'Existing quotation does not have multi-line rules.'}
if($isBasket){
    $store="$Code.QuoteStore"
    $privateId=(Get-Content "$dir/private-id.txt" -Raw).Trim()
    if(!$privateId -or (Read-QuoteStore "SELECT CONVERT(varchar(36),service_broker_guid) FROM sys.databases WHERE name='$store'") -ne $privateId){throw 'Private store mismatch.'}
    $schema="[$store].[$Code]"
    if($Mode -eq 'Reconcile'){
        $db=[Data.SqlClient.SqlConnection]::new('Server=localhost;Database=master;Integrated Security=True;Pooling=False')
        try{
            $db.Open();$cmd=$db.CreateCommand()
            $cmd.CommandText="SELECT q.QuoteId,q.Revision,q.Stage,q.Total,
                (SELECT COUNT(*) FROM $schema.Line l WHERE l.QuoteId=q.QuoteId) AS Lines,
                (SELECT COUNT(*) FROM $schema.Receipt r WHERE r.QuoteId=q.QuoteId) AS Receipts,
                (SELECT COALESCE(SUM(l.Units*l.Price),0) FROM $schema.Line l WHERE l.QuoteId=q.QuoteId) AS Computed
                FROM $schema.Quote q ORDER BY q.QuoteId"
            $table=[Data.DataTable]::new()
            $table.Load($cmd.ExecuteReader())
            if(!$table.Rows.Count){Write-Output 'No committed quote. Check outstanding calls before any new action.'}
            foreach($row in $table.Rows){
                $row|Select-Object QuoteId,Revision,Stage,Total,Lines,Receipts
                if($row.Total -ne $row.Computed -or $row.Revision -ne $row.Receipts){throw 'Inconsistent receipt or totals. Stop for review.'}
            }
        }finally{$db.Dispose()}
        return
    }
}elseif($Mode -eq 'Reconcile'){throw 'Reconcile requires a multi-line quote project.'}
Invoke-QuoteTool $sql quote-sql.json verify
Invoke-QuoteTool "$forms/scripts/k2forms.ps1" quote-forms.json verify
if($Mode -eq 'Exercise'){
    if($isBasket){
        if((Read-QuoteStore "SELECT COUNT_BIG(*) FROM $schema.Quote") -ne 0){throw 'Exercise requires an empty private store. Use Reconcile instead.'}
        & "$forms/scripts/Test-K2Runtime.ps1" -Manifest "$dir/quote-forms.json" -Journey basket -Code $Code -SessionName $SessionName -Confirm
        $result=Read-QuoteStore "SELECT COUNT(*) FROM $schema.Quote q WHERE Stage='Submitted' AND Revision=6 AND Total=139.80
          AND Justification='Synthetic approval for two teams' AND (SELECT COUNT(*) FROM $schema.Quote)=1
          AND (SELECT COUNT(*) FROM $schema.Line)=2 AND (SELECT COUNT(*) FROM $schema.Receipt)=6
          AND EXISTS(SELECT 1 FROM $schema.Line WHERE VariantCode='Wifi' AND Units=4 AND Price=12.35 AND DeliverySite='Synthetic office')
          AND EXISTS(SELECT 1 FROM $schema.Line WHERE VariantCode='Mesh' AND Units=2 AND Price=45.20 AND DeliverySite IS NULL)"
        if($result -ne 1){throw 'Unexpected quote state. Reconcile without repeating the submit.'}
        Write-Output 'PASS single submitted quote, two lines, six revisions and receipts, total 139.80'
        return
    }
    $table="[$name].[$Code].Quotation"
    if((Read-QuoteStore "SELECT COUNT_BIG(*) FROM $table") -ne 0){throw 'Exercise requires a fresh empty fixture. Reconcile existing rows instead of repeating Create.'}
    & "$forms/scripts/Test-K2Runtime.ps1" -Manifest "$dir/quote-forms.json" -Journey quotation -Code $Code -Confirm
    $count=Read-QuoteStore "SELECT COUNT_BIG(*) FROM $table"
    $key=Read-QuoteStore "SELECT q.QuoteId FROM $table q JOIN [$name].[$Code].QuotedTotals t ON q.QuoteId=t.QuoteId
        WHERE q.FamilyCode='Mobile' AND q.ItemCode='Tablet' AND q.VariantCode='Wifi' AND q.DeliverySite='Synthetic site'
        AND q.Units=3 AND q.UnitCost=12.35 AND t.Total=37.05"
    if($count -ne 1 -or !$key){throw 'Saved quotation mismatch. Inspect existing data before retry.'}
    Invoke-QuoteTool $sql quote-sql.json verify
    Write-Output "PASS one verified quotation $key with SQL total 37.05"
}
