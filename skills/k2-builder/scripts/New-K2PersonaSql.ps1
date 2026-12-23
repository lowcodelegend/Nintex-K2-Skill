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
$rows.Add("INSERT {{p}}DemoSetting VALUES(1,0,$([int]($null -eq $demo.everyone -or $demo.everyone)),$start,$([int][bool]$demo.includeSelf));")
$i=0
foreach($person in $choices){
 $i++
 $rows.Add("INSERT {{p}}DemoPersona VALUES($(Quote $person.key),$i,$(Quote $person.name),$(Quote $person.title));")
 foreach($role in $person.roles){$rows.Add("INSERT {{p}}DemoPersonaRole VALUES($(Quote $person.key),$(Quote $role));")}
}
# One native roster per role goes in. The current role names come out, in the same shape as CODE_CurrentRoles.
$inputs=[ordered]@{}
foreach($role in $contract.roles){
 if($role -ceq $demo.operators){continue}
 $name='Access'+($role -replace '[^A-Za-z0-9]','')
 if($name -eq 'Access' -or $name -eq 'AccessOperators' -or $inputs.Contains($name)){throw "Rename role $role. Its letters and digits must be unique."}
 $inputs[$name]=$role
}
$masks=(@('AccessOperators')+@($inputs.Keys)|ForEach-Object {"CAST(N'<values/>' AS nvarchar(16)) AS Mask$_"}) -join ','
$rows.Add('GO')
$rows.Add('-- Replaces the native role lookup for menus and buttons. A switched operator gets only the selected role.')
$rows.Add('CREATE PROCEDURE {{p}}EffectiveRoles @Caller nvarchar(max), @AccessOperators nvarchar(max), '+(($inputs.Keys|ForEach-Object {"@$_ nvarchar(max)"}) -join ', ')+" AS`nBEGIN`n  SET NOCOUNT ON;")
$rows.Add('  DECLARE @Actor nvarchar(256),@Persona nvarchar(40),@IsOperator bit,@Roster nvarchar(max),@People xml;')
$rows.Add('  DECLARE @Held TABLE(Name nvarchar(100) NOT NULL);')
$rows.Add('  EXEC {{p}}ResolveActor @Caller,@AccessOperators,NULL,@Actor OUTPUT,@Persona OUTPUT,@IsOperator OUTPUT;')
foreach($name in $inputs.Keys){
 $rows.Add("  EXEC {{p}}EffectiveRoster @Persona,$(Quote $inputs[$name]),@$name,@Roster OUTPUT; SET @People=TRY_CONVERT(xml,@Roster);")
 $rows.Add("  IF @People.exist('/values/value[text()=sql:variable(`"@Actor`")]')=1 INSERT @Held VALUES($(Quote "$($contract.code).$($inputs[$name])"));")
}
$rows.Add("  SELECT Name,$masks FROM @Held ORDER BY Name;`nEND")
$core=[IO.File]::ReadAllText((Join-Path $PSScriptRoot '../assets/demo-personas.sql')).Replace("`r`n","`n")
$sql=($core+($rows -join "`n")+"`nGO`n").Replace('{{p}}',$Prefix)
if($OutFile){
 if(Test-Path -LiteralPath $OutFile){throw 'Choose a new output file.'}
 [IO.File]::WriteAllText([IO.Path]::GetFullPath($OutFile,$PWD.Path),$sql)
 "Wrote $i switcher choices, disabled"
}else{$sql}
