# Generates native Designer query text and the matching SmartForms View.
[CmdletBinding()]
param([Parameter(Mandatory)][string]$Report,[string]$Manifest,[ValidateSet('Draft','Validate','Read')][string]$Mode='Draft')
$ErrorActionPreference='Stop'
Set-StrictMode -Off
if(($Mode -ne 'Draft') -and $PSVersionTable.PSEdition -eq 'Core'){
 & powershell.exe -NoProfile -NonInteractive -File $PSCommandPath $Report $Manifest $Mode
 if($LASTEXITCODE){throw 'Query check failed.'}
 return
}
$r=Get-Content -LiteralPath $Report -Raw -Encoding UTF8|ConvertFrom-Json
foreach($id in @($r.source,$r.method,$r.output,$r.reportingObject)){
 if($id -isnot [string] -or $id -cnotmatch '^[A-Za-z][A-Za-z0-9_]*$'){throw 'Expected a single SmartObject and simple field and method names.'}
}
if($r.aggregate -cnotin 'COUNT','SUM','MIN','MAX','AVG' -or !$r.title -or $r.filter -or $r.join -or $r.sql){throw 'Use a supported aggregate on a pre-scoped source.'}
$field='*'
if($r.field -or $r.aggregate -ne 'COUNT'){
 if($r.field -isnot [string] -or $r.field -cnotmatch '^[A-Za-z][A-Za-z0-9_]*$'){throw 'Specify a single value property.'}
 $field="[$($r.field)]"
}
$select="$($r.aggregate)($field) AS [$($r.output)] FROM [$($r.source)]"
$v=[ordered]@{name=$r.view;type='capture';smartObject=$r.reportingObject;methods=@();defaultListMethod=$r.method;options=@()}
if(!$v.name){throw 'Specify a project View name.'}
if($r.group){
 if($r.group -isnot [string] -or $r.group -cnotmatch '^[A-Za-z][A-Za-z0-9_]*$' -or $r.group -eq $r.output){throw 'Invalid group property.'}
 $query="SELECT [$($r.group)], $select GROUP BY [$($r.group)]"
 $v.properties=@($r.group,$r.output)
 $v.charts=@(@{name='cht'+$r.method;title=$r.title;type='column';categoryProperty=$r.group;valueProperty=$r.output;height=260;showLabels=$true;emptyState='No matching records.'})
}else{
 $query="SELECT $select"
 $v.properties=@($r.output)
 $v.metricCards=@(@{property=$r.output;label=$r.title;tone='neutral';explanation=$r.title})
}
$status='Draft'
$rows=$null
if($Mode -ne 'Draft'){
 if(!$Manifest){throw 'Pass an absolute application manifest through k2env.'}
 . "$PSScriptRoot/case-connection.ps1"
 [void][Reflection.Assembly]::LoadFrom("$bin/SourceCode.SmartObjects.Client.dll")
 $client=New-Object SourceCode.SmartObjects.Client.SmartObjectClientServer
 try{
  Open-K2Service $client
  $meta=$client.GetSmartObjectQueryMetadata($query,(New-Object SourceCode.SmartObjects.Client.SmartObjectQueryUserParameterCollection))
  if($meta.Messages.Count -or $meta.Dependencies.Count -ne 1 -or $meta.ReturnProperties.Count -ne $v.properties.Count){throw 'K2 did not validate the expected single source and output shape.'}
  foreach($property in $v.properties){if($property -cnotin @($meta.ReturnProperties|ForEach-Object {$_.Name})){throw 'Query output mismatch.'}}
  $status='Metadata validated'
  if($Mode -eq 'Read'){
   $table=$client.ExecuteSQLQueryDataTable($query)
   foreach($property in $v.properties){if(!$table.Columns.Contains($property)){throw 'Result column mismatch.'}}
   $rows=$table.Rows.Count
   $status='SDK read verified'
  }
 }finally{if($client.Connection){$client.Connection.Close()}}
}
[pscustomobject]@{query=$query;method=$r.method;view=$v;status=$status;resultRows=$rows;published=$false}|ConvertTo-Json -Depth 10
