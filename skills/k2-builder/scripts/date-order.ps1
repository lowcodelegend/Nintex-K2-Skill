# The K2 service sends one loaded date as text in its account's format. The website reads it with SmartObject.ExecutionCulture.
# If the two put day and month in a different order, 1 March becomes 3 January. The website account and the browser language do not matter.
# Reads settings only. Returns nothing when K2 runs elsewhere, the settings cannot be read or both agree.
function Get-DateOrder([string]$Pattern) { if ($Pattern -cmatch '[dM]') { if ($Matches[0] -ceq 'd') { 'day first' } else { 'month first' } } }
function Get-DateOrderWarning([hashtable]$Patterns) {
    $service, $site = (Get-DateOrder $Patterns['service']), (Get-DateOrder $Patterns['site'])
    if (!$service -or !$site -or $service -eq $site) { return }
    "WARNING: The K2 service account writes dates $service, but the K2 website reads dates $site (SmartObject.ExecutionCulture in its Web.config). Forms that load a date into a field then swap day and month up to the 12th, and saving stores the wrong date. This is a server setting, not a fault in your Form. Report it. Do not change the server, and do not convert dates in the Form."
}
function Get-K2DatePatterns {
    try {
        $service = (Get-CimInstance Win32_Service -Filter "Name='K2 Server'" -ErrorAction Stop).StartName
        [xml]$iis = Get-Content -LiteralPath "$env:windir\System32\inetsrv\config\applicationHost.config" -Raw -ErrorAction Stop
        $app = $iis.SelectNodes('//site/application') | Where-Object { $_.SelectNodes('virtualDirectory') | Where-Object physicalPath -like '*K2 smartforms Runtime*' } | Select-Object -First 1
        $folder = @($app.SelectNodes('virtualDirectory') | Where-Object physicalPath -like '*K2 smartforms Runtime*')[0].physicalPath
        [xml]$web = Get-Content -LiteralPath (Join-Path ([Environment]::ExpandEnvironmentVariables($folder)) 'Web.config') -Raw -ErrorAction Stop
        $culture = $web.SelectSingleNode("//appSettings/add[@key='SmartObject.ExecutionCulture']").value
        if (!$service -or !$culture) { return @{} }
        $sid = [Security.Principal.NTAccount]::new(($service -replace '^\.\\', "$env:COMPUTERNAME\")).Translate([Security.Principal.SecurityIdentifier]).Value
        @{
            service = [string](Get-ItemProperty -LiteralPath "Registry::HKEY_USERS\$sid\Control Panel\International" -ErrorAction Stop).sShortDate
            site    = [Globalization.CultureInfo]::GetCultureInfo([string]$culture).DateTimeFormat.ShortDatePattern
        }
    }
    catch { @{} }
}
