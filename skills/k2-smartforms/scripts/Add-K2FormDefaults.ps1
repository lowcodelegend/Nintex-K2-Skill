#requires -Version 7.2
[CmdletBinding()]
param(
    [Parameter(Mandatory)]$Manifest,
    [Parameter(Mandatory)][ValidatePattern('^[A-Z][A-Z0-9]+$')] [string]$Code,
    [Parameter(Mandatory)][ValidateNotNullOrEmpty()][string]$Title,
    [switch]$DisableDiagnostics
)
$ErrorActionPreference='Stop'
$a=$Manifest.application
if(!$a.views -or !$a.forms){throw 'Expected application.views and forms.'}
if($DisableDiagnostics -or !$a.PSObject.Properties['debugTables']){
    $a|Add-Member debugTables (!$DisableDiagnostics) -Force
}
foreach($v in $a.views){
    if($v.type -eq 'capture' -and !$v.projectTitle -and !$v.PSObject.Properties['semanticButtons']){
        $v|Add-Member semanticButtons $true
    }
}
$header="$Code.Application Header"
$eligible=@($a.forms|Where-Object {
    if($_.noHeaderReason -and !([string]$_.noHeaderReason).Trim()){throw 'Explain the header opt-out.'}
    if($_.noHeaderReason){$_|Add-Member useCommonHeader $false -Force;return $false}
    !($_.useCommonHeader ?? $a.commonHeader.enabled)
})
if(!$eligible.Count){return $Manifest}
$existing=@($a.views|Where-Object name -eq $header)
if($existing.Count){
    if($existing.Count -ne 1 -or $existing[0].projectTitle -ne $Title){throw "Review existing header $header before migration."}
}else{
    $shell=$a.views|Where-Object {$_.type -eq 'capture' -and $_.properties -and !$_.projectTitle}|Select-Object -First 1
    if(!$shell){throw 'Provide a capture shell for the project header.'}
    $a.views+=@([pscustomobject]@{name=$header;type='capture';smartObject=$shell.smartObject
        properties=@($shell.properties[0]);projectTitle=$Title;options=@();methods=@()})
    if($Manifest.verification.expectedViews){$Manifest.verification.expectedViews+=@($header)}
}
foreach($f in $eligible){
    if($f.views -contains $header){
        if($f.views[0] -ne $header){throw "Review header placement in $($f.name)."}
        continue
    }
    if($f.tabs -and !$f.tabs[0].views){throw "Choose a first tab with Views for $($f.name)."}
    $f.views=@($header)+$f.views
    if($f.tabs){$f.tabs[0].views=@($header)+$f.tabs[0].views}
    if(!$f.viewTitles){$f|Add-Member viewTitles ([pscustomobject]@{}) -Force}
    $f.viewTitles|Add-Member -NotePropertyName $header -NotePropertyValue ($f.name -replace '^[^.]+\.','')
}
return $Manifest
