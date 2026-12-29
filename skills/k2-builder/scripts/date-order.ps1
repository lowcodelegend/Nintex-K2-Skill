# K2 passes a stored date as text to its website. If the two accounts read dates in a different order, 1 March becomes 3 January.
# Reads settings only. Returns nothing when K2 runs elsewhere, the settings cannot be read or both agree.
function Get-DateOrder([string]$Pattern) { if ($Pattern -cmatch '[dM]') { if ($Matches[0] -ceq 'd') { 'day first' } else { 'month first' } } }
function Get-DateOrderWarning([hashtable]$Patterns) {
    $service, $site = (Get-DateOrder $Patterns['service']), (Get-DateOrder $Patterns['site'])
    if (!$service -or !$site -or $service -eq $site) { return }
    "WARNING: The K2 service account reads dates $service, but the account of the K2 website reads them $site. Forms that load a date into a field then swap day and month up to the 12th, and saving stores the wrong date. This is a server setting, not a fault in your Form. Report it. Do not change the server, and do not convert dates in the Form."
}
function Get-K2DatePatterns {
    try {
        $service = (Get-CimInstance Win32_Service -Filter "Name='K2 Server'" -ErrorAction Stop).StartName
        [xml]$iis = Get-Content -LiteralPath "$env:windir\System32\inetsrv\config\applicationHost.config" -Raw -ErrorAction Stop
        $app = $iis.SelectNodes('//site/application') | Where-Object { $_.SelectNodes('virtualDirectory') | Where-Object physicalPath -like '*K2 smartforms Runtime*' } | Select-Object -First 1
        $pool = $iis.SelectNodes('//applicationPools/add') | Where-Object name -eq $app.applicationPool
        $found = @{}
        foreach ($who in @{ service = $service; site = [string]$pool.processModel.userName }.GetEnumerator()) {
            if (!$who.Value) { return @{} }
            $sid = [Security.Principal.NTAccount]::new(($who.Value -replace '^\.\\', "$env:COMPUTERNAME\")).Translate([Security.Principal.SecurityIdentifier]).Value
            $found[$who.Key] = [string](Get-ItemProperty -LiteralPath "Registry::HKEY_USERS\$sid\Control Panel\International" -ErrorAction Stop).sShortDate
        }
        $found
    }
    catch { @{} }
}
