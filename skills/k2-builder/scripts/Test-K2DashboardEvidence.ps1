# Start with the declared charts. A missing connection must not shrink the test set.
param([Parameter(Mandatory)]$Application,[Parameter(Mandatory)]$Form,[Parameter(Mandatory)]$Evidence)
$ErrorActionPreference='Stop'
$events=@()
foreach($view in $Application.views|Where-Object {$_.name -cin $Form.views}){
 foreach($chart in $view.charts){
  $key=$view.name+'/'+$chart.name
  $routes=@($Form.connections|Where-Object {$_.source -ceq $view.name -and $_.chart -ceq $chart.name -and $_.event -ceq 'ChartClick'})
  if(![string]::IsNullOrWhiteSpace($chart.informationOnlyReason)){
   if($routes.Count){throw "Conflicting chart intent for $key"}
   continue
  }
  if($routes.Count -ne 1){throw "Missing or ambiguous chart route for $key"}
  $total=$null
  foreach($action in 'native chart','keyboard'){
   $label="$action filtered authorized records for $key"
   $matchesForKey=@($Evidence.passed|Where-Object event -ceq $label)
   $proof=$matchesForKey[0]
   if($matchesForKey.Count -ne 1 -or $proof.chart -cne $key -or $proof.field -cne $chart.categoryProperty -or
      ($proof.count -isnot [int] -and $proof.count -isnot [long]) -or $proof.count -lt 1 -or
      ($null -ne $total -and $proof.count -ne $total)){throw "Missing or inconsistent evidence for $label"}
   $events+=$label
   $total=$proof.count
  }
 }
}
if(!$events.Count){throw 'Expected a record dashboard with at least one interactive breakdown.'}
$events
