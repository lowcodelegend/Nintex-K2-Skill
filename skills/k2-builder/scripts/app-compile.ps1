# Turn the short design files of k2app.ps1 into full specialist manifests. Explicit values always win over a default.
function Read-Part($dir,$file){
 if(!(Test-Path -LiteralPath "$dir/$file")){return $null}
 try{Get-Content -LiteralPath "$dir/$file" -Raw -Encoding utf8|ConvertFrom-Json -AsHashtable}catch{throw "$file is not valid JSON. $($_.Exception.Message)"}
}
function Set-Default($map,[Collections.IDictionary]$defaults){foreach($key in $defaults.Keys){if(!$map.Contains($key)){$map[$key]=$defaults[$key]}}}
function Get-Keys($map){if($map){$map.Keys|ForEach-Object {$_}}}
function Get-Cells($view){@($view.commandPanel.rows|Where-Object {$_}|ForEach-Object {$_.cells})}
function Get-Names($list){@($list|Where-Object {$_}|ForEach-Object {$_.name})}
function Get-Rules($form){@($form.commandFlow.rules|Where-Object {$_})}
# A view needs every field that its steps read or write.
function Add-Field($view,$field){if($field -and $field -cnotin $view.properties){$view.properties=@($view.properties)+$field}}

function Read-K2App($dir,$environment){
 $about=Read-Part $dir 'app.json'
 if(!$about){throw "Add app.json with at least a code and a name, for example {`"code`":`"LAB`",`"name`":`"Supply orders`"}."}
 $allowed='code','name','category','menu','roles','start','lookups','shell','site'
 foreach($key in $about.Keys){if($key -cnotin $allowed){throw "app.json has an unknown setting '$key'. Use $($allowed -join ', ')."}}
 $code=$about.code
 if($code -cnotmatch '^[A-Z]{3,4}$'){throw 'app.json needs a code of 3 or 4 capital letters.'}
 if($about.name -notmatch '^[A-Za-z][A-Za-z0-9 -]{1,44}$'){throw 'app.json needs a name of letters, digits, spaces and hyphens, without the code.'}
 $full="$code.$($about.name)";$root="$(if($about.category){$about.category}else{'K2 Skills'})\$full"
 $k=$environment.k2
 $link=[ordered]@{host=$k.Host;port=$k.ManagementPort;integrated=$k.IntegratedAuthentication;securityLabel=$k.SecurityLabel}
 if(!$k.IntegratedAuthentication){$link.userName=$k.UserName;$link.passwordEnvironmentVariable=$k.PasswordEnvironmentVariable;if($k.Domain){$link.domain=$k.Domain}}
 $runtime=$environment.urls.Runtime.TrimEnd('/')
 $files=[ordered]@{};$notes=[Collections.Generic.List[string]]::new()
 $app=@{code=$code;name=$about.name;full=$full;root=$root;runtime=$runtime;files=$files;notes=$notes;menu=$about.menu;titles=@{}}

 # Data
 $data=Read-Part $dir 'data.json'
 if(!$data.smartObjects){throw 'Add data.json with a smartObjects list.'}
 Set-Default $data ([ordered]@{schemaVersion=1;name=$full;application=@{rootCategoryPath=$root};k2=$link;deployment=@{updateExisting=$false}})
 foreach($o in $data.smartObjects){Set-Default $o @{displayName=([string]$o.systemName) -replace '^([A-Z]+)_','$1.'}}
 $objects=@{};$keys=@{}
 foreach($o in $data.smartObjects){$objects[$o.systemName]=$o;$keys[$o.systemName]=@($o.properties|Where-Object {$_.key})[0].name}
 $files['data.json']=$data
 $files['trial.json']=@{schemaVersion=1;code=$code;synthetic=$true;kind='smartbox-project'}
 $queries=@{}
 $bundle=Read-Part $dir 'queries.json'
 if($bundle){
  Set-Default $bundle @{code=$code}
  foreach($q in $bundle.queries){Set-Default $q @{parameters=@{}};$queries[$q.name]=$q}
  $files['queries.json']=$bundle
 }
 $seed=Read-Part $dir 'seed.json'
 if($seed){Set-Default $seed @{code=$code};$files['seed.json']=$seed}
 # K2 cannot join. An object that others point to is chosen and listed, so it needs the names behind its own keys.
 foreach($o in $data.smartObjects){
  $mine=$keys[$o.systemName]
  if(!@($data.smartObjects|Where-Object {$_ -ne $o -and $mine -cin @($_.properties.name)})){continue}
  foreach($other in $data.smartObjects){
   $key=$keys[$other.systemName]
   if($other -eq $o -or $key -cnotin @($o.properties.name) -or $key -ceq $mine){continue}
   $word=($other.systemName -split '_',2)[1]
   if(@($o.properties|Where-Object {$_.name -cne $key -and $_.type -in 'Text','Memo' -and ($_.name -match [regex]::Escape($word) -or ($_.name -like '*Name' -and $_.name -cin @($other.properties.name)))})){continue}
   $notes.Add("$($o.systemName) stores $key but no text that says which $word it is. Pages, lists and drop-downs of $($o.systemName) can then show only the key, because K2 reads one object at a time. Store the name too, such as $($word)Name, and fill it where $key is chosen.")
  }
 }

 # Workflows
 $pages=@{};$processes=@()
 $folder="$full WFs"
 foreach($item in @(Get-ChildItem -LiteralPath $dir -Filter 'workflow*.json'|Sort-Object Name)){
  $flow=Read-Part $dir $item.Name
  if(!$flow.workflow){
   if(!$flow.name -or !$flow.steps){throw "$($item.Name) needs a name and steps."}
   $flow=[ordered]@{name=$flow.name;workflow=[ordered]@{name=$flow.name;kind='smartbox-flow';smartBoxFlow=[ordered]@{code=$code;start=$flow.start;steps=$flow.steps}}}
   if(!$flow.workflow.smartBoxFlow.start){$flow.workflow.smartBoxFlow.start=$flow.workflow.smartBoxFlow.steps[0].id}
  }
  # K2 refuses most punctuation in a diagram caption. It carries no meaning there.
  foreach($step in @($flow.workflow.smartBoxFlow.steps|Where-Object {$_.label})){$step.label=(($step.label -replace '[^A-Za-z0-9 ._()-]',' ' -replace ' +',' ').Trim(' .-_') -replace '^\W+')}
  $wired=[ordered]@{}+$link;$wired.workflowPort=$k.WorkflowPort
  Set-Default $flow ([ordered]@{schemaVersion=1;application=@{rootCategoryPath=$root;workflowCategoryName=$folder};k2=$wired})
  Set-Default $flow.workflow ([ordered]@{publish=$true;replaceExisting=$false})
  $process="$folder\$($flow.workflow.name)";$processes+=$process
  foreach($step in @($flow.workflow.smartBoxFlow.steps|Where-Object {$_.task})){
   $t=$step.task
   if($t.form){
    if($pages.ContainsKey($t.form)){throw "Two tasks open $($t.form). Give each task its own page."}
    $pages[$t.form]=@{process=$process;activity=$t.name}
    $t.formUrl="$runtime/Form/$([uri]::EscapeDataString($t.form))/"
    $t.Remove('form')
   }
   Set-Default $t ([ordered]@{requestIdParameter='WorkId';actions=@(Get-Keys $step.routes);notification=@{enabled=$false}})
  }
  $files[$item.Name]=$flow
  $files["rights-$($item.BaseName).json"]=[ordered]@{k2=$link;process=$process;startUser=$(if($about.start){$about.start}else{'Everyone'});viewParticipate=$true}
 }
 foreach($name in @(Get-Keys $about.roles)){
  $files["role-$($name -replace '[^A-Za-z0-9]','-').json"]=[ordered]@{k2=$link;role=[ordered]@{name=$name;description="$($about.name): $($name -replace '^[A-Z]+\.')";users=@($about.roles[$name]);groups=@()}}
 }
 foreach($flow in $files.Keys|Where-Object {$_ -like 'workflow*'}){
  foreach($who in @($files[$flow].workflow.smartBoxFlow.steps.task.assignees|Where-Object {$_ -like '$role:*'})){
   if($who.Substring(6) -cnotin @(Get-Keys $about.roles)){throw "The task in $flow goes to $who, but app.json has no such role. Add `"roles`":{`"$($who.Substring(6))`":[`"K2:user`"]}."}
  }
 }


 # K2 finds a wrong field name only while deploying. Compare the names here.
 $fields=@{}
 foreach($o in $data.smartObjects){$fields[$o.systemName]=@($o.properties.name)}
 foreach($q in $queries.Values){$fields[$q.name]=@(Get-Keys $q.columns)}
 $unknown=[Collections.Generic.List[string]]::new()
 function Test-Names($where,$object,$names){
  if(!$fields.ContainsKey($object)){return}
  foreach($name in @($names|Where-Object {$_ -and $_ -cnotin $fields[$object]})){$unknown.Add("$where`: $object has no field $name. It has $($fields[$object] -join ', ').")}
 }
 # One record is read or changed by its own key. Anything else fails only when a person gets there.
 function Test-Key($where,$object,$method,$inputs){
  if($method -cin 'Load','Save','Update','Delete' -and $keys[$object] -and $keys[$object] -cnotin @(Get-Keys $inputs)){
   $unknown.Add("$where`: $method on $object needs $($keys[$object]), the key of the record. To read a related record, call the object that holds it.")}
 }
 foreach($file in @($files.Keys|Where-Object {$_ -like 'workflow*'})){
  foreach($step in @($files[$file].workflow.smartBoxFlow.steps|Where-Object {$_.call})){
   $on=$step.call.Split('.')[0]
   if(!$fields.ContainsKey($on)){$unknown.Add("$file, step $($step.id): data.json and queries.json have no $on.");continue}
   Test-Names "$file, step $($step.id)" $on @(Get-Keys $step.outputs)
   Test-Key "$file, step $($step.id)" $on $step.call.Split('.')[1] $step.inputs
   if($queries[$on]){
    $takes=@(Get-Keys $queries[$on].parameters)
    foreach($name in @(Get-Keys $step.inputs)){if($name -cnotin $takes){$unknown.Add("$file, step $($step.id): query $on takes $(if($takes){$takes -join ', '}else{'no input'}), not $name.")}}
   }else{Test-Names "$file, step $($step.id)" $on @(Get-Keys $step.inputs)}
  }
 }

 # Pages
 $forms=Read-Part $dir 'forms.json'
 $styled=Test-Path -LiteralPath "$dir/style"
 $shell=[ordered]@{};if($about.shell){$shell=$about.shell}
 foreach($key in 'pills','wide','narrow'){if($shell[$key] -is [Collections.IDictionary]){throw "app.json, shell.$key is a list of field names, such as [`"Status`"].$(if($key -eq 'pills'){' Colours for words go in tones.'})"}}
 Set-Default $shell ([ordered]@{mark=$code.Substring(0,2);pages=[ordered]@{};views=[ordered]@{}})
 if($forms){
  $body=if($forms.application){$forms.application}else{[ordered]@{lookups=$forms.lookups;views=$forms.views;forms=$forms.forms}}
  if(!$body.views -or !$body.forms){throw 'forms.json needs views and forms.'}
  if(!$body.lookups){$body.Remove('lookups')}
  foreach($l in $body.lookups){Test-Names "lookup $($l.name)" $l.smartObject @($l.valueProperty,$l.displayProperty)};foreach($l in $body.lookups){Set-Default $l @{method=$(if($queries[$l.smartObject]){'List'}else{'GetList'})}}
  Set-Default $body ([ordered]@{rootCategoryPath=$root;solutionCode=$code;theme='Lithium';debugTables=$true;initialization='server';replaceExisting=$false;checkIn=$true})
  if($styled){Set-Default $body @{styleProfile="$code.Workspace"}}
  $views=[ordered]@{}
  foreach($v in $body.views){
   if(!$v.name -or !$v.smartObject){throw "Every view needs a name and a smartObject. Check '$($v.name)'."}
   if($v.commandPanel -or $v.rows){if($v.rows){$v.commandPanel=[ordered]@{rows=$v.rows};$v.Remove('rows')};Set-Default $v.commandPanel @{method='Load'};Set-Default $v @{type='capture'}}
   Set-Default $v @{type='list'}
   if(!$fields.ContainsKey($v.smartObject)){$unknown.Add("$($v.name): data.json and queries.json have no $($v.smartObject).")}
   Test-Names $v.name $v.smartObject (@($v.properties)+@(Get-Keys $v.propertyLabels)+@($v.selectionOnly))
   if($v.title){$app.titles[$v.name]=$v.title;$v.Remove('title')}
   if($v.empty){$shell.views[$v.name]=[ordered]@{empty=$v.empty};$v.Remove('empty')}
   $views[$v.name]=$v
  }
  $buttons=[ordered]@{}
  $header="$code.Header"
  if($about.menu -and !$views.Contains($header)){
   $n=0;$row=@();$rows=@(@{cells=@([ordered]@{name='dlbApplicationTitle';kind='Label';label=$about.name})})
   foreach($label in @(Get-Keys $about.menu)){$n++;$buttons["btnMenu$n"]=$about.menu[$label];$row+=[ordered]@{name="btnMenu$n";kind='Button';style='normal';label=$label}
    if($row.Count -eq 2){$rows+=@{cells=$row};$row=@()}}
   if($row){$rows+=@{cells=$row}}
   foreach($to in $about.menu.Values){if($to -cnotin @($body.forms.name)){throw "The menu opens '$to', but forms.json has no such page."}}
   $views[$header]=[ordered]@{name=$header;type='capture';smartObject=$data.smartObjects[0].systemName;properties=@();commandPanel=@{method='Load';rows=$rows}}
  }elseif($styled -and !$views.Contains($header)){throw 'app.json needs a menu, such as {"Orders":"LAB.Home"}. The styled layout shows it on every page.'}
  $body.views=@($views.Values)
  foreach($v in $views.Values){
   $listing=$v.type -ceq 'list'
   Set-Default $v @{properties=@()}
   if($listing){
    $query=$queries[$v.smartObject]
    Set-Default $v ([ordered]@{methods=@();options=@('toolbar');defaultListMethod=$(if($query){'List'}else{'GetList'})})
    if(!$v.listSettings){$v.listSettings=[ordered]@{}}
    Set-Default $v.listSettings ([ordered]@{toolbarLabel=$(if($app.titles[$v.name]){$app.titles[$v.name]}else{$v.name -replace '^[A-Z]+\.'});filtering=$false;paging=$true;pageSize=10;multiSelect=$false})
   }elseif($v.type -ceq 'capture-list'){
    Set-Default $v ([ordered]@{methods=@('Create','Save','Delete');defaultListMethod='GetList';options=@('editable','toolbar')})
    $key=$keys[$v.smartObject]
    if($key){Add-Field $v $key;if($key -cnotin $v.readOnlyProperties){$v.hiddenProperties=@(@($v.hiddenProperties)+$key|Where-Object {$_}|Select-Object -Unique)}}
   }else{
    Set-Default $v ([ordered]@{methods=@();options=@();responsive=$true;semanticButtons=$true})
    $flags=@(Get-Cells $v|ForEach-Object {$_.visibleWhen;$_.enabledWhen}|Where-Object {$_})
    $v.hiddenVariables=@(@($v.hiddenVariables)|Where-Object {$_}|ForEach-Object {if($_ -is [string]){[ordered]@{name=$_;dataType=$(if($_ -cin $flags){'Boolean'}else{'Text'})}}else{$_}})
   }
  }
  foreach($f in $body.forms){
   $tasks=[bool]$f.tasks;$f.Remove('tasks')
   Set-Default $f @{views=@()}
   $f.views=@($f.views)
   if($f.title -or $f.intro){$page=[ordered]@{title=$(if($f.title){$f.title}else{$f.name -replace '^[A-Z]+\.'})};if($f.intro){$page.intro=$f.intro};$shell.pages[$f.name]=$page;$app.titles[$f.name]=$page.title;$f.Remove('title');$f.Remove('intro')}
   if($tasks -and !$f.tabs){$f.tabs=@([ordered]@{name='Tasks';worklist=@{}})+@(if($f.views){[ordered]@{name='Overview';views=@($f.views)}})}
   if(!$f.views -and !$f.tabs){throw "$($f.name) shows nothing. Give it views, or `"tasks`":true for the tasks of the person signed in."}
   $bar=$f.header -isnot [bool] -or $f.header;$f.Remove('header')
   if($bar -and $views.Contains($header) -and $header -cnotin $f.views){
    $f.views=@($header)+$f.views
    if($f.tabs){
     $with=@($f.tabs|Where-Object {$_.views})[0]
     if($with){$with.views=@($header)+@($with.views);$f.views=@($f.tabs|ForEach-Object {$_.views}|Where-Object {$_})}
     else{
      $f.tabs=@($f.tabs)+[ordered]@{name='Menu';views=@($header)}
      if(!$shell.pages[$f.name]){$shell.pages[$f.name]=[ordered]@{title=$f.name -replace '^[A-Z]+\.'}}
      $shell.pages[$f.name].tabs=$false
     }
    }
   }
   foreach($tab in @($f.tabs|Where-Object {$_ -and $_.Contains('worklist')})){
    Set-Default $tab.worklist ([ordered]@{processFolder=$folder;rows=20;refreshIntervalSeconds=300;openTaskInNewWindow=$false;showToolbar=$true;enableSearch=$true})
    if(!$tab.views){$tab.Remove('views')}
   }
   Set-Default $f ([ordered]@{options=@(if(!$f.tabs){'no-tabs'});behaviors=@();preFill=[ordered]@{enabled=$false;disabledReason='The rules fill this page.'};viewTitles=[ordered]@{};untitledViews=[ordered]@{};viewSettings=[ordered]@{}})
   if($styled){Set-Default $f ([ordered]@{useLegacyTheme=$false;useStyleProfile=$true})}
   foreach($name in $f.views){
    if(!$views.Contains($name)){throw "$($f.name) shows '$name', which is not in views."}
    $v=$views[$name]
    if(!$f.viewSettings.Contains($name)){$f.viewSettings[$name]=@{collapsible=$false}}
    if($f.viewTitles.Contains($name) -or $f.untitledViews.Contains($name)){continue}
    if($v.type -ceq 'list'){$f.untitledViews[$name]='Its toolbar shows the title.'}
    elseif($app.titles[$name]){$f.viewTitles[$name]=$app.titles[$name]}
    else{$f.untitledViews[$name]='The page title covers it.'}
   }
   # Rules
   if($f.rules){$f.commandFlow=[ordered]@{rules=$f.rules};$f.Remove('rules')}
   foreach($part in 'outputs','process'){if($f[$part]){if(!$f.commandFlow){$f.commandFlow=[ordered]@{}};$f.commandFlow[$part]=$f[$part];$f.Remove($part)}}
   if(!$f.commandFlow){if(!$buttons.Count -or !$bar){continue};$f.commandFlow=[ordered]@{}}
   $c=$f.commandFlow
   $panels=@($f.views|Where-Object {$_ -cne $header -and $views[$_].type -ceq 'capture'})
   # The record being sent lives on the panel that holds its key.
   $own=@($panels|Where-Object {$c.outputs.LaunchTicket -and $c.outputs.LaunchTicket -cin @($views[$_].hiddenVariables|ForEach-Object {$_.name})})
   Set-Default $c ([ordered]@{smartBox=$true;view=$(if($own){$own[0]}elseif($panels){$panels[0]}else{$header});outputs=[ordered]@{};rules=@()})
   $c.rules=@(if('Init' -cnotin @($c.rules|ForEach-Object {$_.source})){[ordered]@{source='Init'}})+@($c.rules)
   if($bar -and $views.Contains($header)){foreach($b in $buttons.Keys){$c.rules+=[ordered]@{source=$b;navigate=$buttons[$b]}}}
   $task=$pages[$f.name]
   if($task){
    Set-Default $c ([ordered]@{task=$true;process=$task.process;activity=$task.activity})
    $main=$views[$c.view]
    if('dlbWorkflowWork' -cnotin @($main.hiddenVariables|ForEach-Object {$_.name})){$main.hiddenVariables=@($main.hiddenVariables)+[ordered]@{name='dlbWorkflowWork';dataType='Text'}}
   }elseif(@($c.rules|Where-Object {$_.start})){
    if(!$c.process -and $processes.Count -eq 1){$c.process=$processes[0]}
    if($c.process -and !$c.process.Contains('\')){$c.process="$folder\$($c.process)"}
    if($c.process -cnotin $processes){throw "$($f.name) starts a workflow, but does not say which. Add `"process`" beside its rules, one of: $(($processes|ForEach-Object {$_.Split('\')[-1]}) -join ', ')."}
   }
   # K2 opens a task page with the record that started the workflow, also when the decision is about another one.
   if($task){
    $flow=@($files.Keys|Where-Object {$_ -like 'workflow*'}|ForEach-Object {$files[$_].workflow.smartBoxFlow.steps})
    $asks=@($flow|Where-Object {$_.task.name -ceq $task.activity})[0]
    $decided=@($flow|Where-Object {$_.call -like '*.Save' -and $_.id -cin @($asks.routes.Values)})
    $others=@(foreach($d in $decided){$id=$keys[$d.call.Split('.')[0]];if($id -and $d.inputs[$id] -and $d.inputs[$id] -cne 'LaunchRef'){$d.inputs[$id]}})
    $loads=@($c.rules|Where-Object {$_.source -ceq 'Init'}|ForEach-Object {$_.steps}|Where-Object {$_.method -ceq 'Load'}|ForEach-Object {$_.inputs.Values})
    if($others -and $decided.Count -eq @($decided|Where-Object {$_.inputs.Values -ccontains $others[0]}).Count -and !@($loads|Where-Object {$_ -cne 'dlbWorkflowWork'})){
     $notes.Add("$($f.name) shows the record that started the workflow, but its decision changes the record in $($others[0]). People then decide about a record they do not see. Before the task, store that key on the starting record. In Init load the starting record first, then the other one with that key.")
    }
   }
   foreach($rule in $c.rules){
    foreach($step in @($rule.steps|Where-Object {$_})){
     $v=$views[$step.view];if(!$v){throw "$($f.name), rule $($rule.source): '$($step.view)' is not in views."}
     Test-Names "$($f.name), rule $($rule.source)" $v.smartObject (@(Get-Keys $step.inputs)+@(Get-Keys $step.outputs))
     Test-Key "$($f.name), rule $($rule.source)" $v.smartObject $step.method $step.inputs
     if($step.method -notin 'LoadLines','SaveLines'){foreach($field in @(Get-Keys $step.inputs)+@(Get-Keys $step.outputs)){Add-Field $v $field};Add-Field $v $keys[$v.smartObject]}
     else{foreach($field in @(Get-Keys $step.inputs)){Add-Field $v $field;$v.hiddenProperties=@(@($v.hiddenProperties)+$field|Where-Object {$_}|Select-Object -Unique)}}
    }
    # A date copied from a row becomes a UTC text.
    if($rule.source -and $views.Contains($rule.source)){
     $list=$views[$rule.source];$query=$queries[$list.smartObject];$made=$objects[$(if($query){$query.source}else{$list.smartObject})]
     foreach($map in @($rule.transfers)+@($rule.steps|Where-Object {$_}|ForEach-Object {$_.inputs})){foreach($to in @(Get-Keys $map)){
     $column=if("$($map[$to])".StartsWith('@')){$map[$to].Substring(1)}
     if($column -and $query -and $query.columns[$column] -match '^\[(\w+)\]$'){$column=$Matches[1]}
     if($column -and @($made.properties|Where-Object {$_.name -ceq $column -and $_.type -in 'Date','DateTime'})){$notes.Add("$($f.name) copies the date $column of '$($rule.source)' into $to. K2 hands it over in UTC, so it can name the day before. Keep the date as text too, such as 2027-03-14, and copy that.")}
    }}}
    foreach($name in @(Get-Keys $rule.refresh)){
     $v=$views[$name]
     if($v -and $v.type -ceq 'list' -and $rule.refresh[$name] -match '^(\w+)='){
      $v.formDrivenList=$true
      if($queries[$v.smartObject]){$v.formListParameter=$Matches[1]}
     }
    }
   }
  }
  foreach($name in $pages.Keys){if($name -cnotin @($body.forms.name)){throw "A task opens '$name', but forms.json has no such page."}}
  $full2=if($forms.application){$forms}else{[ordered]@{application=$body}}
  Set-Default $full2 ([ordered]@{schemaVersion=1;name=$full;k2=$link;verification=@{runtimeBaseUrl=$runtime}})
  $files['forms.json']=$full2
 }
 $site=[ordered]@{name='K2';folder='C:\inetpub'};foreach($key in @(Get-Keys $about.site)){$site[$key]=$about.site[$key]}
 if($pages.Count -and $body.forms -and !@($body.forms|Where-Object {@($_.tabs|Where-Object {$_ -and $_.Contains('worklist')})})){$notes.Add('No page lists the tasks people have to decide. Give one page "tasks":true, unless they use K2''s own task list.')}
 $app.site=$site;$app.shell=$shell
 if($styled){
  foreach($file in 'palette.json','design.css'){if(!(Test-Path -LiteralPath "$dir/style/$file")){throw "The style folder needs $file. See the k2-style-profiles skill."}}
  $base=Get-Content "$PSScriptRoot/../../k2-style-profiles/assets/shell/palette.json" -Raw|ConvertFrom-Json -AsHashtable
  $own=Read-Part "$dir/style" 'palette.json'
  foreach($key in $own.Keys){$base[$key]=$own[$key]}
  if(!$own.schemeName){$base.schemeName="$code colours"}
  $app.palette=$base
 }
 if($unknown.Count){throw (@($unknown|Select-Object -Unique) -join "`n")}
 $app
}

# The lists and drop-downs that show stored rows without a selection first.
function Get-ShownData($app){
 $body=$app.files['forms.json'].application
 $seen=@{}
 foreach($v in @($body.views|Where-Object {$_.type -ceq 'list'})){if(!$seen[$v.smartObject]){$seen[$v.smartObject]=$true;@{object=$v.smartObject;top=3}}}
 foreach($l in @($body.lookups|Where-Object {$_})){if(!$seen[$l.smartObject]){$seen[$l.smartObject]=$true;@{object=$l.smartObject;top=3}}}
}
# Plain text, so the finished application can be compared with the request.
function Show-K2App($app,$answers){
 $body=$app.files['forms.json'].application
 if(!$body){return 'No pages yet. Write forms.json.'}
 $rows=@{};foreach($a in $answers){$rows[$a.object]=$a}
 $views=@{};foreach($v in $body.views){$views[$v.name]=$v}
 $lookups=@{};foreach($l in $body.lookups){$lookups[$l.name]=$l}
 $menu=@($app.menu.Keys|ForEach-Object {$_})
 "$($app.name)$(if($menu){"   menu: $($menu -join ' | ')"})"
 # Pages come last, because people and agents often read only the end.
 foreach($file in @($app.files.Keys|Where-Object {$_ -like 'workflow*'})){
  $w=$app.files[$file].workflow
  '';"WORKFLOW $($w.name)"
  foreach($s in $w.smartBoxFlow.steps){
   if($s.task){"  $($s.id): ask $($s.task.assignees -join ', ') -> $((@($s.routes.Keys|ForEach-Object {"$_`: $($s.routes[$_])"})) -join ', ')"}
   elseif($s.when){"  $($s.id): if $($s.when) is '$($s.equals)' -> $($s.yes), otherwise -> $($s.no)"}
   else{$set=@($s.inputs.Keys|Where-Object {"$($s.inputs[$_])".StartsWith('#')}|ForEach-Object {"$_=$($s.inputs[$_].Substring(1))"});"  $($s.id): $($s.call)$(if($set){" ($($set -join ', '))"}) -> $($s.next)"}
  }
 }
 foreach($f in $body.forms){
  $c=$f.commandFlow
  ''
  $way=@($app.menu.Keys|Where-Object {$app.menu[$_] -ceq $f.name})
  $from=@($body.forms|Where-Object {$_ -ne $f -and @(Get-Rules $_|Where-Object {$_.navigate -ceq $f.name -and $_.source -notlike 'btnMenu*'})}|ForEach-Object name)
  $how=if($c.task){"opens from the task '$($c.activity)'"}elseif($way){"menu: $($way -join ', ')"}elseif($from){"opens from $($from -join ', ')"}else{'NO LINK LEADS HERE'}
  "PAGE $($f.name)   $how"
  foreach($tab in @($f.tabs|Where-Object {$_ -and $_.Contains('worklist')})){"  [tab $($tab.name)] tasks of the person signed in"}
  foreach($name in $f.views){
   if($name -ceq "$($app.code).Header"){continue}
   $v=$views[$name]
   $title=if($app.titles[$name]){$app.titles[$name]}elseif($v.listSettings.toolbarLabel){$v.listSettings.toolbarLabel}else{$name}
   $hidden=@($v.selectionOnly)+@($v.hiddenProperties)
   $columns=@($v.properties|Where-Object {$_ -cnotin $hidden})
   $heads=@($columns|ForEach-Object {if($v.propertyLabels.$_){$v.propertyLabels.$_}else{$_}})
   if($v.type -ceq 'list'){
    $only=@(Get-Rules $f|Where-Object {$_.refresh}|ForEach-Object {$_.refresh[$name]}|Where-Object {$_})|Select-Object -First 1
    "  LIST $title$(if($v.formDrivenList){" (filtered by $(($only -split '=')[0]))"}): $($heads -join ' | ')"
    $a=$rows[$v.smartObject]
    if($a -and $a.total -eq 0){'       (no rows stored)'}
    foreach($r in @($a.rows|Where-Object {$_})){"       $((@($columns|ForEach-Object {$r[$_]})) -join ' | ')"}
   }elseif($v.type -ceq 'capture-list'){"  ROWS TO FILL IN $title`: $($heads -join ' | ')"}
   else{"  PANEL $title"}
   foreach($cell in Get-Cells $v){
    $rule=@(Get-Rules $f|Where-Object {$_.source -ceq $cell.name})[0]
    switch($cell.kind){
     'Button'{
      $does=@(foreach($s in @($rule.steps|Where-Object {$_})){if($s.method -notin 'Load','LoadLines'){"$($s.method) $($views[$s.view].smartObject)"}})
      if($rule.start){$does+='start the workflow'};if($rule.decision){$does+="decide $($rule.decision)"};if($rule.navigate){$does+="open $($rule.navigate)"}
      "    [$($cell.label)] $(if($does){$does -join ', then '}elseif($rule){'changes this page'}else{'DOES NOTHING'})"
     }
     'DropDown'{
      if($cell.lookup){$l=$lookups[$cell.lookup];$a=$rows[$l.smartObject];"    $($cell.label): choose from $($l.smartObject).$($l.displayProperty)$(if($a){" -> $((@($a.rows|ForEach-Object {$_[$l.displayProperty]})) -join ' / ')"})"}
      else{"    $($cell.label): choose from $($cell.choices -join ' / ')"}
     }
     'DataLabel'{"    $($cell.label): shown"}
     'Label'{"    `"$($cell.label)`""}
     default{"    $($cell.label): enter"}
    }
   }
  }
 }
}
