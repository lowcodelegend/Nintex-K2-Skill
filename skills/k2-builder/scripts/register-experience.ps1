# Native shared SmartBox register. Variants are opt-in and share the same object and project header.
function Set-RegisterExperience($spec,$app,$index,$landing,$editor,$summary,$props,$cap){
 $code=$spec.shortCode
 $option=$spec.listExperience
 if($spec.PSObject.Properties['listExperience'] -and $option -isnot [pscustomobject]){throw 'Use an object for listExperience.'}
 foreach($key in 'presets','columns','tasks'){
  if($option -and $option.PSObject.Properties[$key] -and ($option.$key -isnot [array] -or @($option.$key|Where-Object {$_ -isnot [string] -or !$_.Trim() -or $_.Trim() -cne $_}).Count -or
    @($option.$key|Sort-Object -Unique).Count -ne $option.$key.Count)){throw "Use a distinct list of plain names for $key."}
 }
 if('Find' -in $option.presets -or 'All records' -in $option.presets){throw 'Presets must be distinct from the search actions.'}
 if($option -and @($option.PSObject.Properties.Name|Where-Object {$_ -cnotin 'search','field','presets','tasks','focus','summaryPaging','columns'}).Count){throw 'Unknown listExperience option.'}
 $mode=if($null -ne $option.search){$option.search}elseif('search' -in $cap){'purpose'}else{'none'}
 if($mode -cnotin 'purpose','native','none' -or ($mode -eq 'none' -and 'search' -in $cap)){throw 'Choose purpose or native for searchable lists.'}
 if($mode -ne 'purpose' -and ($option.field -or $option.presets)){throw 'Set field and presets on a purpose-built search.'}
 $tasks=@($option.tasks|Where-Object {$_})
 if(($tasks.Count -and !$editor) -or @($tasks|Where-Object {$_ -cnotin 'savedFilters','inline','subform'}).Count -or
     $tasks.Count -ne @($tasks|Sort-Object -Unique).Count -or ($mode -eq 'native' -and 'savedFilters' -in $tasks)){throw 'Use distinct savedFilters, inline or subform tasks on an editable register. Avoid duplicate native searches.'}
 $header=$app.views|Where-Object projectTitle
 $allFields=$index.properties
 foreach($chart in @($app.views|Where-Object {$_.charts.title})){
  $landing.viewTitles.Remove($chart.name)
  $landing.untitledViews[$chart.name]='The chart already has a heading.'
 }
 $target=$null
 $index.listSettings=@{filtering=($mode -eq 'native');paging=$true;pageSize=10;multiSelect=$false}
 if($mode -eq 'purpose'){
  $target=if($option.field){$option.field}elseif($spec.reportGroup){$spec.reportGroup}else{'Title'}
  if($target -cnotin $index.properties -or $target -cnotin @($props|Where-Object type -eq 'Text').name){throw 'Select a visible text field to search.'}
  $lower=Get-RegisterCaption $target
  $label=$lower.Substring(0,1).ToUpperInvariant()+$lower.Substring(1)
  $index.listSearch=@{buttonText='Find';autoLoad=$true;inputs=@(@{target=$target;label=$label});presets=@()}
  foreach($value in $option.presets){
   if($value -isnot [string] -or !$value.Trim() -or $value.Length -gt 40 -or $value -match '[<>\p{Cc}]'){throw 'Use short plain preset labels.'}
   $index.listSearch.presets+=@{text=$value;values=@{($target)=$value}}
  }
  $index.listSearch.presets+=@{text='All records';values=@{}}
 }
 if($null -ne $option.columns -and ($option.columns -is [string] -or @($option.columns|Where-Object {$_ -cnotin $allFields}).Count)){throw 'Choose additional visible columns by field name.'}
 # These are displayed columns. They do not alter the method, returned properties or access.
 if($editor -or $option.columns){
  $index.properties=@(@('RecordId','Title',$spec.reportGroup,$target)+@($option.columns)|Where-Object {$_}|Select-Object -Unique)
 }
 if($summary){
  if($null -ne $option.summaryPaging -and $option.summaryPaging -isnot [bool]){throw 'Use a boolean for summaryPaging.'}
  if($mode -eq 'none'){
   $index.listSearch=@{autoLoad=$true;inputs=@();presets=@(@{text='All records';values=@{}})}
  }
  if($option.summaryPaging -eq $false -or ($null -eq $option.summaryPaging -and $editor)){
   $summary.listSettings.paging=$false
   $summary.listSettings.Remove('pageSize')
  }
  $summary.listSettings.toolbarLabel=$landing.viewTitles[$summary.name]
  $landing.viewTitles.Remove($summary.name)
  $landing.untitledViews[$summary.name]='The summary toolbar names this grouped list.'
 }
 if($null -ne $option.focus -and $option.focus -isnot [bool]){throw 'focus must be a boolean.'}
 if($editor -and $option.focus -ne $false){
  $landing.viewSettings[$index.name]=@{collapsible=$true}
  $landing.viewSettings[$editor.name]=@{collapsible=$true;collapsed=$false}
  if(!$landing.connections){$landing.connections=@()}
  $landing.connections+=@{source=$index.name;event='ListClick';actions=@(@{view=$editor.name;panel='expand'},@{view=$index.name;panel='collapse'})}
  foreach($verb in 'Create','Save','Delete'){
   $binding=$landing.connections|Where-Object {$_.source -ceq $editor.name -and $_.event -ceq $verb}
   if(!$binding){$binding=@{source=$editor.name;event=$verb;actions=@()};$landing.connections+=@($binding)}
   $binding.actions+=@(@{view=$index.name;panel='expand'})
  }
 }
 if($summary){
  $graph=$app.views|Where-Object {$_.charts -and $_.charts[0].categoryProperty -ceq $spec.reportGroup}
  $groupLink=$landing.connections|Where-Object {$_.source -ceq $summary.name -and $_.event -ceq 'ListClick'}
  if(!$groupLink -or @($graph).Count -ne 1){throw 'Group totals and chart must use the same grouping field.'}
  if($mode -eq 'purpose'){
   $groupLink.actions+=@(@{view=$index.name;clearSearch="Search property $target"})
  }
  if($editor -and $option.focus -ne $false){$groupLink.actions+=@(@{view=$index.name;panel='expand'})}
  $landing.connections+=@(@{source=$graph.name;event='ChartClick';chart=$graph.charts[0].name;actions=$groupLink.actions})
 }
 if(!$tasks){return}
 $header.projectLinks=[ordered]@{Home=$landing.name}
 foreach($task in $tasks){
  $list=@{type='list';smartObject=$index.smartObject;properties=$index.properties;methods=@();defaultListMethod='GetList';options=@('toolbar')
    listSettings=@{filtering=$false;paging=$true;pageSize=10;multiSelect=$false}}
  $page=@{views=@($header.name);options=@('no-tabs');behaviors=@();viewTitles=@{};viewSettings=@{}
    untitledViews=@{($header.name)='The header includes the title.'};preFill=@{enabled=$false;disabledReason='Edit existing records only.'}}
  switch($task){
   savedFilters {
    $caption='Saved filters';$page.name="$code.Filters";$list.name="$code.Saved searches"
    $list.listSettings.filtering=$true
    $list.properties=$allFields
    $list.listSettings.toolbarLabel='Personal filters and quick search'
    $page.untitledViews[$list.name]='Native search is named in the toolbar.'
   }
   inline {
    if(@($props|Where-Object type -notin 'Text','AutoNumber','Number','Decimal').Count){throw 'Use a focused editor or subform for complex fields.'}
    $caption='Quick corrections';$page.name="$code.Corrections";$list.name="$code.Corrections list"
    $list.type='capture-list';$list.options=@('editable','toolbar');$list.methods=@('GetList','Save')
    $list.properties=$editor.properties;$list.readOnlyProperties=$editor.readOnlyProperties
    $list.requiredProperties=$editor.requiredProperties;$list.validations=$editor.validations
    $list.listSettings.editOnDoubleClick=$true
    $page.viewTitles[$list.name]='Edit or double-click a row, press Enter, then Save'
    $page.viewSettings[$list.name]=@{collapsible=$false}
   }
   subform {
    $caption='Full details';$page.name="$code.Details";$list.name="$code.Select an item";$target="$code.Item editor"
    $detail=$editor|ConvertTo-Json -Depth 48|ConvertFrom-Json -AsHashtable
    $detail.Remove('recordEditorKey')
    $detail.name="$code.Item fields";$detail.methods=@('Load','Save')
    $app.views+=@($detail)
    $app.forms+=@(@{name=$target;views=@($detail.name);options=@('no-tabs');behaviors=@()
     useCommonHeader=$false;useCommonFooter=$false;untitledViews=@{($detail.name)='The subform supplies its own heading.'}
     preFill=@{enabled=$false;disabledReason='Receive the selected record.'}})
    $list.listSettings.toolbarLabel='Select a record to edit its details'
    $page.untitledViews[$list.name]='Toolbar supplies the instruction.'
    $page.subformEditor=@{source=$list.name;target=$target;key='RecordId';heading='Edit record'}
   }
  }
  $header.projectLinks[$caption]=$page.name
  $app.views+=@($list);$page.views+=@($list.name);$app.forms+=@($page)
 }
}
