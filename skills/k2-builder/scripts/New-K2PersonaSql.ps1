# Render demo personas from a data access contract as reviewable SQL. Makes no connection. Personas start disabled.
[CmdletBinding()]
param(
 [Parameter(Mandatory)][string]$Access,
 [string]$OutFile,
 # Defaults to the project schema. A leading # renders session-only objects for tests.
 [ValidatePattern('^(#{1,2}[A-Za-z0-9_]*|\[[A-Z]{3,4}\]\.)\z')][string]$Prefix
)
$ErrorActionPreference='Stop'
Set-StrictMode -Off
. "$PSScriptRoot/demo-personas.ps1"
& "$PSScriptRoot/Test-K2DataAccess.ps1" $Access -Quiet
$contract=Get-Content -LiteralPath $Access -Raw -Encoding UTF8|ConvertFrom-Json
$demo=$contract.demoPersonas
if(!$demo){throw 'The contract declares no demoPersonas.'}
if(!@($contract.objects|Where-Object boundary -ceq 'ProtectedService').Count){throw 'This native SmartBox project needs no persona SQL. Use the screen filter in references/demo-personas.md.'}
if(!$Prefix){$Prefix="[$($contract.code)]."}
function Quote($value){"N'"+([string]$value).Replace("'","''")+"'"}
$rows=[Collections.Generic.List[string]]::new()
$choices=@(Get-K2DemoChoices $contract)
$start=Quote (Get-K2DemoStart $contract $choices).key
$rows.Add("INSERT {{p}}DemoSetting VALUES(1,0,NULL,$start,$([int][bool]$demo.includeSelf));")
$i=0
foreach($person in $choices){
 $i++
 $rows.Add("INSERT {{p}}DemoPersona VALUES($(Quote $person.key),$i,$(Quote $person.name),$(Quote $person.title));")
 foreach($role in $person.roles){$rows.Add("INSERT {{p}}DemoPersonaRole VALUES($(Quote $person.key),$(Quote $role));")}
}
$core=[IO.File]::ReadAllText((Join-Path $PSScriptRoot '../assets/demo-personas.sql')).Replace("`r`n","`n")
$sql=($core+($rows -join "`n")+"`nGO`n").Replace('{{p}}',$Prefix)
if($OutFile){
 if(Test-Path -LiteralPath $OutFile){throw 'Choose a new output file.'}
 [IO.File]::WriteAllText([IO.Path]::GetFullPath($OutFile,$PWD.Path),$sql)
 "Wrote $i switcher choices, disabled"
}else{$sql}
