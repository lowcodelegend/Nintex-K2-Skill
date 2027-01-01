# Reads the pages and workflows of one solution together. Each finding has valid exceptions, so it is a warning.
function Get-FlowWarning($App,[hashtable]$Flows){
 # Manifests leave out what they do not use. A caller in strict mode must not turn that into an error.
 Set-StrictMode -Off
 $forms=@($App.forms|Where-Object {$_});$views=@($App.views|Where-Object {$_})
 $object={param($name)$views|Where-Object name -eq $name|Select-Object -First 1 -ExpandProperty smartObject -ErrorAction Ignore}
 foreach($name in @($Flows.Keys|Sort-Object)){
  $flow=$Flows[$name]
  if(!$flow -or $flow.kind -notin 'smartbox-flow','smartbox-review' -or $flow.smartForms){continue}
  $starts=@($forms|Where-Object {$_.commandFlow -and !$_.commandFlow.task -and ([string]$_.commandFlow.process).Split('\')[-1] -eq $name -and @($_.commandFlow.rules|Where-Object start).Count})
  if(!$starts.Count){
   # Another workflow can start this one.
   $callers=@($Flows.Keys|Where-Object {$_ -ne $name -and ($Flows[$_]|ConvertTo-Json -Depth 40 -Compress).Contains($name)})
   if($forms.Count -and !$callers.Count){"No page starts '$name', so a saved record never reaches it. Give the page people send from a commandFlow with this process and a button rule with start: true, unless a schedule or another system starts it."}
   continue
  }
  if(!$flow.smartBoxFlow){continue}
  $lines=@(foreach($form in $starts){
   $record=& $object $form.commandFlow.view;$key=$form.commandFlow.outputs.LaunchTicket
   foreach($step in @($form.commandFlow.rules.steps|Where-Object {$_})){
    $made=& $object $step.view
    if($step.method -eq 'SaveLines' -or ($step.method -eq 'Create' -and $key -and $made -ne $record -and @($step.inputs.PSObject.Properties.Value) -ccontains $key)){$made}
   }
  })|Sort-Object -Unique
  if(!$lines -or !(Test-UncountedTask $flow.smartBoxFlow)){continue}
  "'$name' asks a person to decide even when the record has no rows in $($lines -join ', '). A number typed on the page does not prove that rows exist. Before the task, count the rows with a query that takes LaunchRef, test that result, and end the flow when there are none. Ignore this if a record without rows is allowed."
 }
}
# True when a path reaches a task without testing the result of a query on the started record.
function Test-UncountedTask($Flow){
 $steps=@{};foreach($step in $Flow.steps){$steps[$step.id]=$step}
 $counted=@($Flow.steps|Where-Object {$_.call -like '*.List' -and $_.outputs -and @($_.inputs.PSObject.Properties.Value) -ccontains 'LaunchRef'}|ForEach-Object {$_.outputs.PSObject.Properties.Value})
 $uncounted=$guard=$false
 $seen=@{};$queue=[Collections.Generic.Queue[string]]::new();$queue.Enqueue([string]$Flow.start)
 while($queue.Count){
  $id=$queue.Dequeue();if(!$steps.ContainsKey($id) -or $seen[$id]){continue}
  $seen[$id]=$true;$step=$steps[$id]
  if($step.task){$uncounted=$true;continue}
  # Rows are counted before some task. Another task in the same flow can rightly concern a record counted earlier.
  if($step.when -and $counted -ccontains $step.when){$guard=$true;continue}
  foreach($next in $step.next,$step.yes,$step.no){if($next){$queue.Enqueue([string]$next)}}
 }
 [bool]($uncounted -and !$guard)
}
