# Optional companion contract. Check before invoking SDK tools and retain legacy behavior when absent.
param([string]$Stage,[string]$Manifest,[string]$Operation,[switch]$ReturnPath)
$ErrorActionPreference='Stop'
Set-StrictMode -Off
if(!$Manifest -or $Operation -notin 'validate','plan','deploy','verify','activate','integrate','import-draft','render','apply','audit'){return}
$file=(Resolve-Path -LiteralPath $Manifest).Path
$dir=Split-Path $file
$raw=Get-Content -LiteralPath $file -Raw -Encoding UTF8
if($raw -notmatch '"dataAccessManifest"\s*:' -and !(Test-Path -LiteralPath (Join-Path $dir 'k2-data-access.json'))){return}
$document=$raw|ConvertFrom-Json
$reference=$document.dataAccessManifest
if($document.PSObject.Properties['dataAccessManifest'] -and ($reference -isnot [string] -or !$reference.Trim())){throw 'Specify a dataAccessManifest path.'}
if(!$reference){$reference='k2-data-access.json';if(!(Test-Path -LiteralPath (Join-Path $dir $reference))){return}}
$contract=if([IO.Path]::IsPathRooted($reference)){$reference}else{Join-Path $dir $reference}
if($ReturnPath){return (Resolve-Path -LiteralPath $contract).Path}
$strict=$Operation -notin 'plan','validate','render'
& "$PSScriptRoot/Test-K2DataAccess.ps1" -Path $contract -Stage $Stage -Manifest $file -RequireResolved:$strict -Quiet
