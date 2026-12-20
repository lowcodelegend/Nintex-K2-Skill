#requires -Version 7.2
$ErrorActionPreference='Stop'
$helper="$PSScriptRoot/../skills/k2-smartforms/scripts/Add-K2FormDefaults.ps1"
$template="$PSScriptRoot/../skills/k2-builder/assets/service-case/case-forms.json"
function Read-DefaultsFixture { Get-Content $template -Raw|ConvertFrom-Json }
$m=Read-DefaultsFixture
$m.application.forms[1]|Add-Member noHeaderReason 'Embedded'
$manifest=& $helper -Manifest $m -Code CSD -Title Cases
$before=ConvertTo-Json $manifest -Depth 60
$second=& $helper -Manifest $manifest -Code CSD -Title Cases
if((ConvertTo-Json $second -Depth 60) -cne $before){throw 'Applying defaults twice changed output'}
$a=$second.application
if(!$a.debugTables -or $a.views.Count -ne 11 -or $a.forms[1].views -contains 'CSD.Application Header' -or
    $a.forms[2].tabs[0].views[0] -ne 'CSD.Application Header'){throw 'Wrong placement'}
$m=Read-DefaultsFixture
$m.application|Add-Member commonHeader ([pscustomobject]@{enabled=$true;environment='fixture'})
$m=& $helper -Manifest $m -Code CSD -Title Cases -DisableDiagnostics
if($m.application.views.Count -ne 10 -or $m.application.debugTables){throw 'Global header or production opt-out ignored'}
'PASS shared header, selected framework, embedding, tabs, diagnostic policy and idempotency'
