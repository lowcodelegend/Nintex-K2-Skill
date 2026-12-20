# Dot-sourced by Test-K2ApplicationEvidence. Match browser keys to separate SmartObject reads.
$homePage=Read-Journey test
$pair=Find-Check $homePage 'two records and live Query chart'
Require-Result ($pair.one -gt 0 -and $pair.two -gt 0 -and $pair.one -ne $pair.two) 'Expected two different record keys'
foreach($item in 'created','paged','edited','restored'){
 if($item -in 'edited','restored' -and !($inline -or $dialog)){continue}
 $store=Read-Proof "evidence/register-$item.json"
 $action=@{created='Check';paged='Restore';edited='CheckEdit';restored='Check'}[$item]
 $title=if($item -eq 'edited'){$trial.samples.edited}else{$trial.samples.saved}
 Require-Result ($store.code -ceq $code -and $store.one -eq $pair.one -and $store.two -eq $pair.two -and
  $store.action -ceq $action -and $store.title -ceq $title -and $store.rowCount -eq 1 -and $store.total -eq 1 -and
  $store.fieldCount -eq $brief.fields.Count -and $store.group -ceq $trial.samples.group) "Register $item readback"
}
Add-Finding 3 'SmartBox create, update, confirmed delete, required fields and aggregate' test @('empty state and blank save rejected','cancel, confirmed delete and reopen','two records and live Query chart') 'register-created.json'
Add-Finding 4 'Shared header, debug propagation and mobile input' test @('debug propagation','narrow-screen input and screenshot') 'native-verify.json'
if($focused){Add-Finding 4 'Focused list and details' test @('selected row loaded before focused edit') 'native-proof.json'}
if($inline -or $dialog){
 foreach($key in 'edit','restore'){
  $j=Read-Journey $key
  $useGrid=($inline -and ($key -eq 'edit' -or !$dialog))
  $checks=if($useGrid){@('inline required field rejected','single selection, Edit, double-click, Escape, Enter and Save')}
          else{@('subform required field rejected','guarded subform, Cancel, re-open, Save and parent refresh')}
  $event=Find-Check $j $checks[1]
  Require-Result ($event.key -eq $pair.one -and $event.edit -eq ($key -eq 'edit')) 'Editor receipt key or action'
  $label=if($useGrid){'Editable list'}else{'Contained subform'}
  $after=if($key -eq 'edit'){'edited'}else{'restored'}
  Add-Finding 4 "$label validation, cancel and saved change ($key)" $key ($checks+@('shared header navigation and second browser read')) "register-$after.json"
 }
}
$debug=Find-Check $homePage 'debug propagation'
Require-Result ($debug.expected -eq $homeForm.views.Count+1) 'Form and every child debug table'
Add-Finding 5 'Native grouped Query, drill-through and sorting' test @('group to record to edit with chart refresh','keyboard summary reached the selected group','native chart category to selected rows','two sort directions') 'register-created.json'
if($grid.listSearch){
 $search=Find-Check $homePage 'dedicated search, empty result, exact match and reset'
 Require-Result ($search.presets -eq @($brief.listExperience.presets|Where-Object {$_}).Count) 'Preset count'
 Add-Finding 5 'Purpose-built search and configured presets' test @($search.event) 'native-proof.json'
}
if($grid.listSettings.filtering -or $savedFilters){
 Add-Finding 5 'Native quick search, personal save and peer isolation' test @('native quick search and reset','personal saved filter and second-user isolation') 'register-created.json'
}
Add-Finding 5 'Three pages, first, last, previous and restoration' pages @('paging 10 + 10 + 4, boundaries, previous and first') 'register-paged.json' -Single
$replaced=Read-Proof 'evidence/appearance.json'
$prior=Read-Proof 'evidence/forms-before.json'
$old=@($prior.application.views|Where-Object name -ceq $replaced.name)
$recheck=Find-Check (Read-Journey pages -Single) 'chart renders at declared height and neighboring edit still loads'
Require-Result ($recheck.lastGroupPage -eq 3) 'Chart drill-through after View replacement'
$height=$recheck.height
Require-Result ($old.Count -eq 1 -and [int]$old[0].charts[0].height+15 -eq $height -and $height -eq $replaced.charts[0].height) 'Runtime chart replacement height'
Compare-Versions (Read-Proof 'evidence/before.json') (Read-Proof 'evidence/after.json') @($replaced.name)
Add-Finding 4 'In-place View change kept consumers and adjacent editor' pages @('chart renders at declared height and neighboring edit still loads') 'after.json' -Single
if('style' -in $waves){
 $checks=@('native list and edit binding without the profile script')
 if($savedFilters){
  foreach($width in 1366,768,375,320){
   $bar=Find-Check (Read-Journey 'style-proof') "saved filter bar at $($width)px"
   Require-Result ($bar.badgeLines -eq 1 -and $bar.cut -eq 0 -and $bar.pages -ge 3 -and $bar.usable -is [bool] -and $bar.usable) "Project badge or saved filter controls at $width"
  }
  $checks+=@('saved filter bar at 1366px','saved filter bar at 768px','column and cell alignment','saved filter bar at 375px','saved filter bar at 320px','empty query, reset, keyboard focus and forced colours')
 }
 Add-Finding 8 'Scoped styling, keyboard and script fallback' style-proof $checks 'style-verify.json'
 $entries=@(Get-ChildItem -LiteralPath "$dir/evidence" -Directory -Filter 'paging-*')
 Require-Result ($entries.Count -eq 1 -and $entries[0].Name -cmatch '^paging-[a-f0-9]{32}$') 'Expected a styled paging test'
 $key=$entries[0].Name+'/pages'
 Add-Finding 5 'Styled pager, reachable controls and boundaries' $key @('enabled styled pager within 375px','paging 10 + 10 + 4, boundaries, previous and first') 'style-verify.json' -Single
}
