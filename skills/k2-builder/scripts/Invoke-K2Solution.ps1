#requires -Version 7.2
# Positional bridge for k2env invoke. Activation requires explicit opt-in. No database deletion.
param([Parameter(Mandatory)][ValidateSet('plan','deploy','verify','cleanup')][string]$Action,
 [Parameter(Mandatory)][string]$Solution,[string]$Confirmation,[string]$Activation,[guid]$Importer,[ValidateSet('resume')][string]$Recovery)
$ErrorActionPreference='Stop'
$prior=$env:K2_WORKFLOW_IMPORTER_SMARTOBJECT_ID
try{
 if($Importer -and $Importer -ne [guid]::Empty){$env:K2_WORKFLOW_IMPORTER_SMARTOBJECT_ID=$Importer.ToString()}
 & "$PSScriptRoot/k2build.ps1" $Action -Manifest $Solution -Resume:($Action -eq 'deploy' -and $Recovery -ceq 'resume') -Confirm:($Confirmation -ceq 'confirm') -ActivateWorkflows:($Activation -ceq 'activate')
}finally{$env:K2_WORKFLOW_IMPORTER_SMARTOBJECT_ID=$prior}
