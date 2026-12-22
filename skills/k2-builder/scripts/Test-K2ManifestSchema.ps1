#requires -Version 7.5
# Shape diagnostics only. This reads packaged schemas and never follows a manifest's own schema or file references.
[CmdletBinding()]
param([Parameter(Mandatory)][string]$Cli,
 [Parameter(Mandatory)][string]$Manifest)
$ErrorActionPreference='Stop'
. "$PSScriptRoot/manifest-contracts.ps1"
$file=Get-K2ContractFile $Cli
$schema=Get-K2Contract $Cli
function Get-ExpectedShape([string]$pointer){
 $spec=$schema
 $at='root'
 foreach($part in @($pointer.Split('/') |Select-Object -Skip 1)+@($null)){
  if($spec['$ref']){
   $model=$spec['$ref'].Split('/')[-1]
   $spec=$schema['$defs'][$model]
   if($null -ne $part){$at=$model}
  }
  if($null -eq $part){break}
  $key=$part.Replace('~1','/').Replace('~0','~')
  if($spec['items']){$spec=$spec['items']}
  elseif($spec['properties'] -and $spec['properties'].Contains($key)){
   $spec=$spec['properties'][$key]
   $at+=".$key"
  }
  elseif($spec['additionalProperties'] -is [System.Collections.IDictionary]){$spec=$spec['additionalProperties']}
  else{$spec=$null;break}
 }
 # Only installed type and field names may become a lookup. Skip array indexes,
 # object-specific dictionary keys and unknown members supplied in a manifest.
 [pscustomobject]@{shape=$spec;at=$at}
}
$issues=@()
$ok=Test-Json -LiteralPath (Resolve-Path -LiteralPath $Manifest).Path -SchemaFile $file -ErrorAction SilentlyContinue -ErrorVariable +issues
$messages=@(foreach($errorRecord in $issues){
 $msg=$errorRecord.Exception.Message -replace '^The JSON is not valid with the schema: ',''
 $pointer=''
 $unknown=$false
 $at=$null
 if($msg -match " at '(/[^']*|)'$"){
  $pointer=$Matches[1]
  $msg=$msg.Substring(0,$msg.Length-$Matches[0].Length)
  $where=Get-ExpectedShape $pointer
  $spec=$where.shape
  $at=$where.at
  if($null -eq $spec -and $msg -like '*false schema*'){
   $msg='Unrecognized option. The CLI may ignore it.'
   $unknown=$true
  }elseif($spec -and $spec['enum']){
   $msg='Expected one of '+($spec['enum'] -join ', ')+'.'
  }elseif($spec -and $spec['pattern'] -and $msg -match 'regular expression'){
   $msg='Expected a string matching '+$spec['pattern']+'.'
  }
 }
 [pscustomobject]@{pointer=$pointer;message=$msg;unknownOption=$unknown;at=$at}
})
if(!$ok -and !$messages.Count){throw "Unable to evaluate the $Cli schema."}
[pscustomobject]@{cli=$Cli;valid=$ok;issues=$messages}
