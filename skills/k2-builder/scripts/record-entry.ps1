# Loaded by Invoke-K2RecordTrial on a fresh owned project, before business writes.
function Get-TrialEntryShape([xml]$definition,[string]$id,[string]$expected){
 $root=$definition.SelectSingleNode('/SourceCode.Forms/Views/View')
 $controls=$root.SelectNodes("Controls/Control[Name='txtSubject' and @Type='TextBox']")
 $hint=$controls[0].SelectSingleNode("Properties/Property[Name='WaterMarkText']/Value").InnerText
 if($root.ID -cne $id -or $controls.Count -ne 1 -or $hint -cne $expected){throw 'Check the live entry View and its subject prompt.'}
 $named=@($root.SelectNodes("Controls/Control[Name and @Type!='Cell' and @Type!='Row']")|
  Where-Object { $_.Name -in $view.commandPanel.rows.cells.name -or $_.Name -in $view.hiddenVariables.name }|
  ForEach-Object {"$($_.Name)/$($_.Type)/$($_.ID)"}|Sort-Object)
 if($named.Count -lt $view.commandPanel.rows.cells.Count){throw 'Expected entry controls and state fields.'}
 $source=$root.SelectSingleNode("Sources/Source[@ContextType='Primary']")
 if(!$source.SourceID -or $source.SourceName -cne $view.smartObject){throw 'Unexpected entry SmartObject.'}
 [pscustomobject]@{id=$id;subject=$controls[0].ID;hint=$hint;source=$source.SourceID;controls=$named}
}
function Update-TrialEntry {
 $target=($spec.application.forms|Where-Object name -ceq "$code.Home").commandFlow.view
 $view=$spec.application.views|Where-Object name -ceq $target
 $control=@($view.commandPanel.rows.cells|Where-Object name -ceq 'txtSubject')
 $expected=$design.revisedSubjectHint
 $live=Read-Artifact $deployed
 $record=$live.artifacts|Where-Object {$_.kind -ceq 'View' -and $_.name -ceq $target}
 $homeId=($live.artifacts|Where-Object {$_.kind -ceq 'Form' -and $_.name -ceq "$code.Home"}).id
 if(!$expected -or $expected -eq 'Short summary' -or !$homeId -or !$record.id -or $record.version -ne 1 -or
    ($record.consumers -join ',') -cne $homeId -or $control.Count -ne 1 -or $control[0].hint -cne 'Short summary'){
  throw 'Review the owner, version, prompt and consuming Forms before changing the entry View.'
 }
 Invoke-UIPhase 'entry-before'
 $draft="$dir/reviewed-forms.json"
 $backup="$ev/entry-backup.xml"
 Copy-Item -LiteralPath $deployed -Destination "$ev/entry-original.json"
 Copy-Item -LiteralPath $forms -Destination "$ev/entry-original-forms.json"
 $control[0].hint=$expected
 Save-Artifact "$ev/entry-proposal.json" $view
 & "$b/Update-K2ViewDraft.ps1" -Manifest $forms -Replacement "$ev/entry-proposal.json" -Destination $draft
 & "$f/k2forms.ps1" validate --manifest $draft
 if($LASTEXITCODE){throw 'Check the proposed change before deploying.'}
 Invoke-Bound "$f/k2forms.ps1" @('repair-view','--manifest',$draft,'--view',$target,'--expected-id',$record.id,'--backup',$backup,'--confirm')
 Invoke-Bound "$b/Get-K2ApplicationIdentity.ps1" @($draft,"$ev/entry-current.json")
 Compare-Inventory $deployed "$ev/entry-current.json" $target
 Invoke-Bound "$f/k2forms.ps1" @('verify','--manifest',$draft)
 $text=@(Invoke-Bound "$f/k2forms.ps1" @('view-definition','--manifest',$draft,'--view',$record.id)) -join [Environment]::NewLine
 $before=Get-TrialEntryShape ([xml](Get-Content -LiteralPath $backup -Raw -Encoding utf8)) $record.id 'Short summary'
 $after=Get-TrialEntryShape ([xml]$text) $record.id $expected
 if($before.subject -cne $after.subject -or $before.source -cne $after.source -or
    ($before.controls -join '|') -cne ($after.controls -join '|')){throw 'Entry binding changed. Inspect the targeted update.'}
 Save-Artifact "$ev/entry-revision.json" ([ordered]@{name=$target;parent=$homeId;before=$before;after=$after})
 Copy-Item -LiteralPath $draft -Destination $forms
 Copy-Item -LiteralPath "$ev/entry-current.json" -Destination $deployed
 "PASS revised the native entry prompt with the same View and $($before.controls.Count) stable controls."
}
