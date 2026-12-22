# Only installed K2 asset names are addressable. Do not accept file paths, URLs or schema text.
$K2SchemaOwners=Get-Content -LiteralPath "$PSScriptRoot/../assets/schemas/catalog.json" -Raw -Encoding utf8 |
 ConvertFrom-Json -AsHashtable -DateKind String
if($K2SchemaOwners -isnot [Collections.IDictionary] -or !$K2SchemaOwners.psbase.Count){
 throw 'Missing CLI manifest catalog. Reinstall the K2 skills.'
}
foreach($contractEntry in $K2SchemaOwners.psbase.GetEnumerator()){
 if($contractEntry.Key -cnotmatch '^[a-z][a-z0-9-]*\z' -or $contractEntry.Value -isnot [string] -or
    $contractEntry.Value -cnotmatch '^k2-[a-z][a-z0-9-]*\z'){throw 'Invalid CLI manifest catalog.'}
}
function Get-K2ContractFile([string]$Cli){
 if($Cli -cnotin $K2SchemaOwners.psbase.Keys){throw 'Unknown CLI. Use a registered lowercase name.'}
 $file=Join-Path (Split-Path (Split-Path $PSScriptRoot)) "$($K2SchemaOwners[$Cli])/assets/schemas/$Cli.schema.json"
 if(!(Test-Path -LiteralPath $file -PathType Leaf)){throw "Install the generated $Cli schema first."}
 $file
}
function Get-K2Contract([string]$Cli){
 Get-Content -LiteralPath (Get-K2ContractFile $Cli) -Raw -Encoding utf8 |ConvertFrom-Json -AsHashtable -DateKind String
}
