# Offline design and handoff check. Runs without SDKs, credentials or deployed artifacts.
[CmdletBinding()]
param(
 [Parameter(Mandatory)][string]$Path,
 [ValidateSet('Design','SQL','SmartBox','Forms','Workflow','Policy')][string]$Stage='Design',
 [string]$Manifest,[switch]$RequireResolved,[switch]$Quiet
)
$ErrorActionPreference='Stop'
. "$PSScriptRoot/demo-personas.ps1"
# Input documents use optional JSON members, including on Windows PowerShell 5.1.
Set-StrictMode -Off
function Read-Document($file){Get-Content -LiteralPath $file -Raw -Encoding UTF8|ConvertFrom-Json -ErrorAction Stop}
$accessStores = @("SQL","SmartBox")
$accessScopes = @("all","owner","parent","partition")
$accessBoundaries = @("ProtectedService","SmartBoxDataAccess","SmartBoxMethods","Shared","OpenDemo")
$accessActions = @("read","create","update","delete","approve")
$ruleKinds = @("different","same","exclude")
$ruleUses = @("view","assign","act")
$ruleSpans = @("record","round")
$ruleRepeats = @("allow","block")
$noneEligible = @("hold","fallback")
# @schema data-access data-access.example.json
# @schema-read {"members":{"c":"","o":"objects","op":"objects.operations","report":"reports","group":"participation","rule":"participation.rules","demo":"demoPersonas","person":"demoPersonas.people"}}
# @schema {"properties":{"syntheticSharedEdits":{"type":"boolean"},"objects":{"type":"array","items":{"type":"object","properties":{"nativeRoles":{"type":"object","additionalProperties":{"type":"string"}}}}}}}
# @schema {"required":["schemaVersion","code","roles","objects"],"properties":{"schemaVersion":{"const":1},"code":{"pattern":"^[A-Z]{3,4}$"},"roles":{"uniqueItems":true},"singleClaimantPilot":{"type":"boolean"},"objects":{"minItems":1,"items":{"required":["name","key","store","scope","boundary","operations"],"properties":{"store":{"enum":{"$ps":"accessStores"}},"scope":{"enum":{"$ps":"accessScopes"}},"facade":{"type":"string"},"boundary":{"enum":{"$ps":"accessBoundaries"}},"operations":{"minItems":1,"items":{"required":["method","action","allow"],"properties":{"action":{"enum":{"$ps":"accessActions"}},"allow":{"minItems":1}}}}}}}}}
# @schema {"properties":{"reports":{"type":"array","items":{"type":"object","required":["name","method","source","sourceMethod"],"properties":{"name":{"type":"string"},"source":{"type":"string"},"method":{"type":"string"},"sourceMethod":{"type":"string"}}}}}}
# @schema {"properties":{"objects":{"items":{"properties":{"boundary":{"description":"SmartBoxMethods grants whole-object access per method. Requires singleClaimantPilot=true and scope=all."},"scope":{"description":"Row access. Use parent and foreignKey only for inherited row authorization."},"parent":{"description":"Required only with scope=parent. Keep ordinary relationships in the data model."},"foreignKey":{"description":"Access inheritance only. Omit unless scope=parent."}}}}}}
# @schema {"properties":{"participation":{"type":"array","description":"Optional rules on who may view, receive or act on work for a protected record.","items":{"type":"object","required":["object","steps","rules"],"properties":{"object":{"type":"string"},"steps":{"type":"array","minItems":1,"uniqueItems":true,"items":{"type":"string"}},"relations":{"type":"object","description":"Named links from a record to people. Each value is Object.Field maintained by the server.","additionalProperties":{"type":"string"}},"whenNoneEligible":{"enum":{"$ps":"noneEligible"},"description":"Default hold."},"fallback":{"type":"string","description":"Declared role to try when whenNoneEligible=fallback."},"rules":{"type":"array","minItems":1,"items":{"type":"object","required":["name","kind"],"properties":{"name":{"type":"string"},"kind":{"enum":{"$ps":"ruleKinds"}},"steps":{"type":"array","items":{"type":"string"}},"relations":{"type":"array","items":{"type":"string"}},"applies":{"type":"array","uniqueItems":true,"description":"Default assign and act. Use view only with exclude.","items":{"enum":{"$ps":"ruleUses"}}},"span":{"enum":{"$ps":"ruleSpans"},"description":"Compare across the whole record or only the current round. Default record."},"repeat":{"enum":{"$ps":"ruleRepeats"},"description":"Whether one person may do the same step in a later round. Default allow."}}}}}}}}}
# @schema {"properties":{"demoPersonas":{"type":"object","description":"Demo only. Let every signed-in user switch role. Omit people for one stand-in per business role.","required":["operators"],"properties":{"operators":{"type":"string","description":"Declared K2 role, used only when everyone is false. Its members may then switch. It grants no business access."},"everyone":{"type":"boolean","description":"Every signed-in K2 user may switch role. Default true. Set false to limit it to operators."},"startAs":{"type":"string","description":"First choice, as a shown role name or a persona key. Default is the first one."},"labels":{"type":"object","description":"Optional shown name per role.","additionalProperties":{"type":"string"}},"second":{"type":"array","uniqueItems":true,"description":"Roles that need a second stand-in, such as another reviewer.","items":{"type":"string"}},"includeSelf":{"type":"boolean","description":"Also offer the signed-in user, who holds every role. Default false."},"filterBy":{"type":"object","description":"Native SmartBox only. Object name to the Text field holding the shown role or persona name. Screens filter on it.","additionalProperties":{"type":"string"}},"people":{"type":"array","minItems":1,"description":"Optional named characters in place of roles.","items":{"type":"object","required":["key","name","title","roles"],"properties":{"key":{"type":"string"},"name":{"type":"string"},"title":{"type":"string"},"roles":{"type":"array","items":{"type":"string"}}}}}}}}}
$c=Read-Document $Path
if($c.schemaVersion -ne 1 -or $c.code -cnotmatch '^[A-Z]{3,4}$' -or $c.objects -isnot [array] -or !$c.objects.Count -or $c.roles -isnot [array]){
 throw 'Expected v1 data access contract with project code, roles array and objects.'
}
if($c.deferred -and $c.deferred -isnot [array]){throw 'Use an array for deferred decisions.'}
$actors=@('Authenticated','Owner','Workflow')
foreach($role in $c.roles){
 if($role -isnot [string] -or $role -cnotmatch '^[A-Za-z][A-Za-z0-9 -]+$' -or $role.Trim() -cne $role -or $role -in $actors){throw 'Use unique logical K2 role names without members or GUIDs.'}
 $actors+=$role
}
$index=@{}
foreach($o in $c.objects){
 if($o.name -cnotmatch ('^'+$c.code+'[._].+') -or $index.ContainsKey($o.name) -or $o.store -cnotin $accessStores -or !$o.key){throw 'Invalid data object, key, store or duplicate name.'}
 $index[$o.name]=$o
}
function Find-Object([string]$name){
 if(!$index.ContainsKey($name) -or $index[$name].name -cne $name){throw "Unclassified SmartObject $name"}
 $index[$name]
}
function Find-Method($object,[string]$method){
 $matchesForName=@($object.operations|Where-Object {$_.method -ceq $method})
 if($matchesForName.Count -ne 1){throw "Undeclared method $($object.name).$method in $([IO.Path]::GetFileName($Path)). Check the binding and limit grants to intended roles."}
 $matchesForName[0]
}
function Find-Endpoint([string]$name){
 $facades=@($c.objects|Where-Object {$_.facade -and $_.facade -ceq $name})
 if($facades.Count -eq 1){return $facades[0]}
 $o=Find-Object $name
 if($o.facade){throw "Raw SmartBox binding on $name"}
 $o
}
function Stop-InvalidAccessGroup($objects,[string]$diagnosis){
 if(!$objects.Count){return}
 $affected=($objects|Select-Object -First 12 -ExpandProperty name) -join ', '
 $suffix=if($objects.Count -gt 12){" and $($objects.Count-12) more"}else{''}
 throw "$([IO.Path]::GetFileName($Path)) objects ($affected$suffix): $diagnosis"
}
$methodErrors=@($c.objects|Where-Object {
 $_.boundary -ceq 'SmartBoxMethods' -and ($_.store -cne 'SmartBox' -or $_.scope -cne 'all' -or
  $_.owner -or $_.state -or $_.partition -or $_.parent -or $_.foreignKey -or
  $c.singleClaimantPilot -isnot [bool] -or !$c.singleClaimantPilot)
})
Stop-InvalidAccessGroup $methodErrors 'SmartBoxMethods grants whole-object access only. In a singleClaimantPilot=true SmartBox pilot, use scope=all with independent grants per child. Omit parent, foreignKey, owner, state and partition in this file. Keep relationship keys in the data model. For private rows, transitions or inherited authorization (scope=parent), require a protected service.'
$inheritanceErrors=@($c.objects|Where-Object {$_.scope -cne 'parent' -and ($_.parent -or $_.foreignKey)})
Stop-InvalidAccessGroup $inheritanceErrors 'Use parent and foreignKey only for inherited row authorization (scope=parent). For ordinary relationships keep the keys in the data model and omit both access fields.'
$endpoints=@{}
foreach($o in $c.objects){
 $name=$o.name
 if($o.store -eq 'SmartBox' -and $o.boundary -eq 'ProtectedService'){
  if($o.facade -cnotmatch ('^'+$c.code+'[._].+') -or $index.ContainsKey($o.facade) -or $endpoints.ContainsKey($o.facade)){throw "Missing or ambiguous SmartBox facade on $name"}
  $endpoints[$o.facade]=$true
 }elseif($o.facade){throw 'Unexpected facade.'}
 $scope=$o.scope
 if($scope -cnotin $accessScopes -or $o.operations -isnot [array] -or !$o.operations.Count){throw "Specify scope and allowed operations for $name"}
 if($scope -ceq 'owner' -and !$o.owner){throw "Missing owner field for $name"}
 if($scope -ceq 'partition' -and !$o.partition){throw "Missing partition property for $name"}
 if($scope -ceq 'parent' -and (!$o.parent -or !$o.foreignKey -or $o.owner)){throw "Specify parent and foreignKey without duplicate owner on $name"}
 if($scope -ceq 'parent' -and $o.store -eq 'SmartBox' -and $o.boundary -ne 'ProtectedService'){throw 'Child SmartBox scope needs protected service.'}
 $root=$o
 $seen=@{}
 while($root.scope -ceq 'parent'){
  if($seen.ContainsKey($root.name)){throw "Parent cycle at $name"}
  $seen[$root.name]=$true
  $root=Find-Object $root.parent
 }
 if($o.boundary -cnotin $accessBoundaries){throw "Missing enforcement boundary for $name"}
 if($o.boundary -ceq 'OpenDemo' -and ($o.store -cne 'SmartBox' -or $scope -cne 'all' -or $c.syntheticSharedEdits -isnot [bool] -or !$c.syntheticSharedEdits -or $o.owner -or $o.state -or $c.roles.Count)){throw 'OpenDemo requires explicit public synthetic SmartBox edits without roles or protected fields.'}
 if($o.boundary -ceq 'Shared' -and $scope -cne 'all'){throw "Shared requires all rows on $name"}
 if($o.boundary -ceq 'SmartBoxDataAccess' -and ($o.store -cne 'SmartBox' -or $scope -cnotin 'partition','all')){throw "Native SmartBox cannot prove this scope on $name"}
 if($o.store -ceq 'SQL' -and !$o.serviceObject){throw "Specify SQL serviceObject on $name"}
 $methods=@()
 foreach($op in $o.operations){
  if(!$op.method -or $op.method -in $methods -or $op.allow -isnot [array] -or !$op.allow.Count -or $op.action -cnotin $accessActions){throw "Invalid operation for $name"}
  $standard=@{List='read';Read='read';GetList='read';Load='read';Save='update';Update='update';Delete='delete';Create='create';Approve='approve'}
  if($standard[$op.method] -and $standard[$op.method] -cne $op.action){throw "Mislabeled standard operation on $name"}
  $methods+=$op.method
  foreach($a in $op.allow){
   if($a -cnotin $actors -or ($a -ceq 'Owner' -and $root.scope -cne 'owner')){throw "Invalid principal on $name.$($op.method)"}
  }
  if($op.allow.Count -gt 1 -and 'Authenticated' -in $op.allow){throw "Ambiguous unrestricted grant on $name"}
  if($o.boundary -ceq 'OpenDemo' -and ($op.allow.Count -ne 1 -or $op.allow[0] -cne 'Authenticated' -or $op.method -cnotin 'GetList','Load','Save','Create','Delete')){throw 'Restrict OpenDemo to standard CRUD.'}
  if($o.boundary -ceq 'Shared' -and ($op.action -cne 'read' -or $op.allow[0] -cne 'Authenticated')){throw "Shared is for authenticated reference reads only on $name"}
  if($o.boundary -ceq 'SmartBoxMethods' -and ($op.method -cnotin 'Load','GetList','Save','Create','Delete' -or @($op.allow|Where-Object {$_ -cnotin $c.roles}).Count)){
   throw "Require native SmartBox methods and named roles on $name"
  }
  if($o.boundary -ceq 'SmartBoxDataAccess' -and ($op.action -cne 'read' -or @($op.allow|Where-Object {$_ -cnotin $c.roles}).Count)){throw "Use named roles for native SmartBox reads and protected services for writes on $name"}
  if($o.boundary -ceq 'ProtectedService' -and (!$op.caller -or $op.caller -isnot [string] -or !$op.caller.Trim())){throw "Specify trusted caller input for $name.$($op.method)"}
  if($op.states -and !($o.state -or $root.state)){throw "Missing state property for $name"}
  if($op.action -in 'update','delete','approve' -and ($o.state -or $root.state -or $op.action -eq 'approve')){
   if(!($o.state -or $root.state) -or $op.states -isnot [array] -or !$op.states.Count -or @($op.states|Where-Object {!$_ -or $_ -eq '*'}).Count){throw "Require explicit source states for $name.$($op.method)"}
  }
 }
}
$reports=@{}
foreach($report in $c.reports){
 $at="Report '$($report.name)'"
 if($report.name -cnotmatch ('^'+$c.code+'_[A-Za-z0-9_]+$')){throw "$at needs a name like $($c.code)_LineTotal, with letters, digits and underscores only. Dots and spaces are not allowed."}
 if(!$report.method){throw "$at needs method. A project Query uses List."}
 if($index.ContainsKey($report.name) -or $endpoints.ContainsKey($report.name)){throw "$at has the same name as a data object. Rename the report."}
 if($reports.ContainsKey($report.name)){throw "$at is declared twice."}
 $source=Find-Endpoint $report.source
 $op=Find-Method $source $report.sourceMethod
 if($op.action -cne 'read'){throw "$at reads $($report.source).$($report.sourceMethod), which is declared as $($op.action). Use a read method such as GetList."}
 $reports[$report.name]=$report
}
if($c.PSObject.Properties['demoPersonas']){
 $demo=$c.demoPersonas
 if($demo -isnot [pscustomobject] -or $demo.operators -cnotin $c.roles -or $demo.operators -cin 'Engine','Workflow'){throw 'demoPersonas needs a declared operators role.'}
 if($demo.PSObject.Properties['people']){
  if($demo.people -isnot [array] -or !$demo.people.Count){throw 'Add people to demoPersonas, or omit people to switch by role.'}
  if($demo.labels -or $demo.second){throw 'labels and second apply only when switching by role. Omit them with people.'}
 }else{
  $business=@($c.roles|Where-Object {$_ -cne $demo.operators -and $_ -cnotin 'Engine','Workflow'})
  if(!$business.Count){throw 'Declare at least one business role to switch by role.'}
  if($null -ne $demo.labels -and ($demo.labels -isnot [pscustomobject] -or @($demo.labels.PSObject.Properties|Where-Object {$_.Name -cnotin $business -or $_.Value -isnot [string]}).Count)){throw 'Map labels from declared business roles to shown names.'}
  if($null -ne $demo.second -and ($demo.second -isnot [array] -or @($demo.second|Where-Object {$_ -cnotin $business}).Count -or @($demo.second|Sort-Object -Unique).Count -ne $demo.second.Count)){throw 'List each role that needs a second stand-in once.'}
 }
 if($null -ne $demo.everyone -and $demo.everyone -isnot [bool]){throw 'Use true or false for everyone.'}
 if($null -ne $demo.includeSelf -and $demo.includeSelf -isnot [bool]){throw 'Use true or false for includeSelf.'}
 $choices=@(Get-K2DemoChoices $c)
 $personKeys=@()
 $personNames=@()
 foreach($person in $choices){
  if($person.key -isnot [string] -or $person.key -cnotmatch '^[a-z][a-z0-9-]{0,39}\z' -or $person.key -cin $personKeys){throw 'Use unique lowercase demo persona keys.'}
  $personKeys+=$person.key
  foreach($text in $person.name,$person.title){if($text -isnot [string] -or !$text.Trim() -or $text.Length -gt 80){throw "Add a short name and title for demo persona $($person.key)"}}
  if($person.name -in $personNames){throw 'Give demo personas different names.'}
  $personNames+=$person.name
  if($person.roles -isnot [array] -or @($person.roles|Where-Object {$_ -cnotin $c.roles -or $_ -ceq $demo.operators -or $_ -cin 'Engine','Workflow'}).Count -or
     @($person.roles|Sort-Object -Unique).Count -ne $person.roles.Count){throw "Give demo persona $($person.key) distinct business roles only. Operator and workflow rights stay with real accounts."}
 }
 if(!$Quiet -and $demo.second){Write-Warning "The switcher offers a second person for $($demo.second -join ', '). Offer roles, not individuals, unless the user asked for this. Test rules about two people in SQL."}
 if(!$Quiet -and $choices.Count -gt 5){Write-Warning "The switcher offers $($choices.Count) choices. Three to five is clearer. Merge roles that see the same pages."}
 if($demo.PSObject.Properties['startAs'] -and !(Get-K2DemoStart $c $choices)){throw 'startAs must name a role or persona in the switcher.'}
 # Native SmartBox grants follow the signed-in operator. Screens filter by persona there, which is allowed and reported.
 $native=@($c.objects|Where-Object {$_.boundary -cnotin 'ProtectedService','Shared'})
 $filterNames=@()
 if($null -ne $demo.filterBy){
  if($demo.filterBy -isnot [pscustomobject]){throw 'Map each filterBy object to its persona field.'}
  foreach($entry in $demo.filterBy.PSObject.Properties){
   if($entry.Name -cnotin $native.name -or [string]$entry.Value -cnotmatch '^[A-Za-z][A-Za-z0-9_]*\z'){throw "filterBy maps a declared native SmartBox object to its persona field. Check $($entry.Name). Protected services use ResolveActor."}
   $filterNames+=$entry.Name
  }
 }
 if($native.Count){
  $open=@($native.name|Where-Object {$_ -cnotin $filterNames})
  $note="The demo switcher on native SmartBox filters screens. K2 permissions follow the signed-in operator for $($native.name -join ', ')."
  if($open.Count){$note+=" Every role sees all rows of $($open -join ', '). Add filterBy for role or personal records."}
  Write-Warning $note
 }
}
if($null -ne $c.participation -and $c.participation -isnot [array]){throw 'Use an array for participation.'}
$governed=@{}
foreach($group in $c.participation){
 $o=Find-Object $group.object
 $label="participation on $($o.name)"
 if($governed.ContainsKey($o.name)){throw "Combine duplicate $label"}
 $governed[$o.name]=$true
 if($o.boundary -cne 'ProtectedService'){throw "Enforce $label through a ProtectedService. Form rules and whole-object grants cannot check individuals."}
 $steps=@($group.steps)
 if($group.steps -isnot [array] -or !$steps.Count -or @($steps|Where-Object {$_ -isnot [string] -or $_ -cnotmatch '^[A-Za-z][A-Za-z0-9 -]{0,59}\z' -or $_.Trim() -cne $_}).Count -or
    @($steps|ForEach-Object {$_.ToLowerInvariant()}|Sort-Object -Unique).Count -ne $steps.Count){throw "Declare unique business steps for $label"}
 $links=@{}
 if($group.relations){
  foreach($link in $group.relations.PSObject.Properties){
   if($link.Name -cnotmatch '^[A-Za-z][A-Za-z0-9]{0,59}\z' -or [string]$link.Value -cnotmatch '^([^.]+(?:\.[^.]+)?)\.([A-Za-z][A-Za-z0-9_]*)\z'){throw "Map each relation to Object.Field for $label"}
   $source=Find-Object $Matches[1]
   if($source.boundary -cne 'ProtectedService'){throw "Relation $($link.Name) needs a server-maintained source for $label"}
   $links[$link.Name]=$true
  }
 }
 $when=if($group.whenNoneEligible){$group.whenNoneEligible}else{'hold'}
 if($when -cnotin $noneEligible -or ($when -ceq 'fallback' -and $group.fallback -cnotin $c.roles) -or ($when -ceq 'hold' -and $group.fallback)){throw "Choose hold, or fallback with a declared role, for $label"}
 if($group.rules -isnot [array] -or !$group.rules.Count){throw "Add rules for $label"}
 $names=@()
 $pairs=@{}
 $used=@()
 foreach($rule in $group.rules){
  if($rule.name -isnot [string] -or $rule.name -cnotmatch '^[a-z][a-z0-9-]{0,59}\z' -or $rule.name -cin $names){throw "Use unique lowercase rule names for $label"}
  $names+=$rule.name
  $at="$($rule.name) in $label"
  if($rule.kind -cnotin $ruleKinds){throw "Choose different, same or exclude for $at"}
  foreach($field in 'steps','relations','applies'){
   if($rule.PSObject.Properties[$field] -and ($rule.$field -isnot [array] -or !$rule.$field.Count -or @($rule.$field|Sort-Object -Unique).Count -ne $rule.$field.Count)){throw "Use a non-empty array of distinct $field for $at"}
  }
  if(($rule.PSObject.Properties['span'] -and $rule.span -cnotin $ruleSpans) -or ($rule.PSObject.Properties['repeat'] -and $rule.repeat -cnotin $ruleRepeats)){throw "Unknown span or repeat for $at"}
  $uses=if($rule.applies){@($rule.applies)}else{@('assign','act')}
  if(@($uses|Where-Object {$_ -cnotin $ruleUses}).Count){throw "Unknown use for $at"}
  if('assign' -cin $uses -and 'act' -cnotin $uses){throw "Check action as well as assignment for $at. A task can outlive the facts that allowed it."}
  $ruleSteps=@($rule.steps|Where-Object {$_})
  if(@($ruleSteps|Where-Object {$_ -cnotin $steps}).Count){throw "Undeclared step for $at"}
  if($rule.kind -ceq 'exclude'){
   if($rule.span -or $rule.repeat){throw "Omit span and repeat for exclusion $at"}
   if(!$rule.relations.Count -or @($rule.relations|Where-Object {!$links.ContainsKey($_)}).Count){throw "Name declared relations for $at"}
   $used+=@($rule.relations)
   if('act' -cin $uses -and !$ruleSteps.Count){throw "Name the excluded steps for $at"}
   if('act' -cnotin $uses -and $ruleSteps.Count){throw "A view exclusion covers the whole record. Omit steps for $at"}
  }else{
   if($rule.relations){throw "Relations belong to exclude rules, not $at"}
   if('view' -cin $uses){throw "Only exclude rules can restrict viewing. Check $at"}
   $block=$rule.repeat -ceq 'block'
   if($block -and ($rule.kind -cne 'different' -or $rule.span -ceq 'round')){throw "repeat=block needs a different rule across the record for $at"}
   if($ruleSteps.Count -lt 2 -and !($block -and $ruleSteps.Count -eq 1)){throw "Compare at least two steps for $at"}
   for($i=0;$i -lt $ruleSteps.Count;$i++){for($j=$i+1;$j -lt $ruleSteps.Count;$j++){
    $pair=(@($ruleSteps[$i],$ruleSteps[$j])|Sort-Object) -join '|'
    if($pairs.ContainsKey($pair) -and $pairs[$pair] -cne $rule.kind){throw "Contradictory same and different rules for $at"}
    $pairs[$pair]=$rule.kind
   }}
  }
 }
 $spare=@($links.Keys|Where-Object {$_ -cnotin $used})
 if($spare.Count){throw "Remove unused relations or add their rules for $label ($($spare -join ', '))"}
}
if($c.deferred.Count){
 if($RequireResolved -or $Stage -eq 'Policy'){throw 'Resolve deferred security decisions before deployment or role binding.'}
 Write-Warning "Open access decisions: $($c.deferred -join ', ')"
}
if($Stage -ne 'Design'){
 if(!$Manifest){throw 'Supply the consuming manifest.'}
 $m=Read-Document $Manifest
 if(($m.code -and $m.code -cne $c.code) -or ($m.application.rootCategoryPath -and ($m.application.rootCategoryPath -split '\\')[-1] -cnotmatch ('^'+$c.code+'\.'))){throw 'Access contract project mismatch.'}
}
# Where a native SmartBox project has a sibling schema, check required method inputs before deployment.
$localSchema=@{}
if($Stage -in 'Workflow','Forms' -and ($m.workflow.kind -ceq 'smartbox-flow' -or $m.application.forms.commandFlow.smartBox -contains $true)){
 $schemaPath=Join-Path (Split-Path (Resolve-Path -LiteralPath $Path).Path -Parent) 'data.json'
 if(Test-Path -LiteralPath $schemaPath -PathType Leaf){
  $s=Read-Document $schemaPath
  if($s.smartObjects -and $s.application.rootCategoryPath -ceq $m.application.rootCategoryPath){
   foreach($localObject in $s.smartObjects){$localSchema[$localObject.systemName]=$localObject.properties}
  }
 }
}
function Test-BoxArguments($name,$method,$values,$label){
 if(!$localSchema.ContainsKey($name)){return}
 foreach($property in $localSchema[$name]){
  if($property.systemValue -and $property.name -cin $values.PSObject.Properties.Name){
   throw "Omit caller-bound input $($property.name) for $name.$method at $label. K2 supplies the executing identity."
  }
  $generated=$property.type -in 'AutoNumber','AutoGuid'
  $need=($property.key -and ($method -in 'Save','Load','Delete' -or ($method -eq 'Create' -and !$generated))) -or
   ($method -in 'Create','Save' -and $property.required -and !$generated)
  if($need -and ($property.name -cnotin $values.PSObject.Properties.Name -or $values.($property.name) -ceq '#')){
   throw "Missing required input $($property.name) for $name.$method at $label."
  }
 }
}
switch($Stage){
 'SQL' {
  $sql=@($c.objects|Where-Object store -ceq SQL)
  if(!$sql.Count -or !$m.verification.smartObjectServiceObjects.Count){throw 'Inventory SQL verification.smartObjectServiceObjects first.'}
  $guarded=@($m.k2.smartObjects.nativeRoleMethods|Where-Object {$_})
  $policyMethods=@($sql|Where-Object {$_.nativeRoles})
  if($guarded.Count -or $policyMethods.Count -or $m.k2.smartObjects.protectedService){
   if($m.k2.smartObjects.protectedService -isnot [bool] -or !$m.k2.smartObjects.protectedService -or
      $guarded.Count -ne $sql.Count -or $guarded.Count -ne $policyMethods.Count){throw 'Protected SQL requires an exhaustive native role method and policy inventory.'}
   foreach($o in $sql){
    $match=@($guarded|Where-Object {$_.smartObject -ceq $o.name -and $_.serviceObject -ceq $o.serviceObject})
    if($match.Count -ne 1 -or $o.operations.Count -ne 1 -or $o.boundary -cne 'ProtectedService' -or
      $match[0].method -cne $o.operations[0].method){throw "Missing protected binding on $($o.name)"}
    $mapping=$match[0].roles
    $names=@($o.nativeRoles.PSObject.Properties.Name)
    if(!$names.Count -or $names.Count -ne @($mapping.PSObject.Properties.Name).Count){throw 'Unexpected role binding count.'}
    foreach($key in $names){
     $suffix=$o.nativeRoles.$key
     if($key -cnotmatch '^Access[A-Z][A-Za-z0-9]*$' -or $suffix -cnotin $c.roles -or
        $mapping.$key -cne ($c.code+'.'+$suffix)){throw "Unexpected role binding at $key"}
    }
    $permitted=@($o.operations[0].allow)
    if('Workflow' -in $permitted -and ($permitted.Count -ne 1 -or $o.nativeRoles.AccessEngine -cne 'Engine')){throw 'Isolate the workflow execution identity.'}
    foreach($principal in $permitted|Where-Object {$_ -cnotin 'Workflow','Owner'}){
     if($principal -cnotin @($o.nativeRoles.PSObject.Properties.Value)){throw "Missing K2 role read for $principal"}
    }
   }
  }
  foreach($service in $m.verification.smartObjectServiceObjects){
   if(@($sql|Where-Object serviceObject -ceq $service).Count -ne 1){throw "Unclassified SQL service object $service"}
  }
  foreach($o in $sql){
   if($o.serviceObject -cnotin $m.verification.smartObjectServiceObjects){throw "Missing SQL service object $($o.serviceObject)"}
   foreach($op in $o.operations){
    if($o.boundary -cne 'ProtectedService'){continue}
    $binding=@($m.k2.smartObjects.systemValueMappings|Where-Object {$_.smartObject -ceq $o.name -and $_.method -ceq $op.method -and $_.target -ceq $op.caller})
    if($binding.Count -ne 1 -or $binding[0].value -cne 'ConnectedUserFQN'){throw "Expected ConnectedUserFQN on $($o.name).$($op.method)"}
   }
  }
 }
 'SmartBox' {
  $box=@($c.objects|Where-Object store -ceq SmartBox)
  if(!$box.Count -or $box.Count -ne $m.smartObjects.Count){throw 'SmartBox inventory mismatch.'}
  foreach($o in $box){
   $actual=@($m.smartObjects|Where-Object systemName -ceq $o.name)
   if($actual.Count -ne 1){throw "Missing SmartBox object $($o.name)"}
   if(@($actual[0].properties|Where-Object {$_.key -eq $true -and $_.name -ceq $o.key}).Count -ne 1){throw 'SmartBox key mismatch.'}
   foreach($field in @($o.key,$o.partition,$o.owner,$o.state,$o.foreignKey,$c.demoPersonas.filterBy.($o.name))){
    if($field -and $field -cnotin $actual[0].properties.name){throw "Missing SmartBox field $field on $($o.name)"}
   }
   if($o.boundary -ceq 'ProtectedService' -and (!$o.facade -or $o.facade -eq $o.name)){throw 'SmartBox protected access requires a separate trusted facade.'}
  }
 }
 'Forms' {
  $formFailures=[Collections.Generic.List[string]]::new()
  $roleAccess=$m.application.roleAccess
  if($c.roles.Count -and !$roleAccess -and !$Quiet){Write-Warning 'These Forms do not check roles when they open. Add application.roleAccess and allowedRoles, or rely on native Execute rights with separate users.'}
  if($roleAccess){
   # K2 role lookups return CODE.Role. A per-user choice object stores the shown name instead.
   $known=@($c.roles|ForEach-Object {"$($c.code).$_"})
   if($roleAccess.userProperty){$known=@($c.roles)+@(if($c.demoPersonas){(Get-K2DemoChoices $c).name})}
   foreach($form in $m.application.forms){
    foreach($name in @($form.allowedRoles|Where-Object {$_ -and $_ -cne '*' -and $_ -cnotin $known})){$formFailures.Add("$($form.name) allows unknown role '$name'. Use a role from the access contract.")}
   }
  }
  foreach($form in $m.application.forms){
   if(!$form.commandFlow.smartBox){continue}
   foreach($step in @($form.commandFlow.rules.steps|Where-Object {$_})){
    try{
    $v=@($m.application.views|Where-Object name -ceq $step.view)
    if($v.Count -ne 1){throw 'Set step.view to one declared View on this Form.'}
    if($step.method -cin 'SaveLines','LoadLines'){
     if($v[0].type -cne 'capture-list'){throw "$($step.method) needs an editable capture-list."}
     $object=Find-Endpoint $v[0].smartObject
     if($object.boundary -cne 'SmartBoxMethods'){throw 'Use staged lines only with explicit SmartBox method grants.'}
     foreach($called in $(if($step.method -ceq 'SaveLines'){@('Create','Save','Delete')}else{@('GetList')})){
      $op=Find-Method $object $called
      if(!@($op.allow|Where-Object {$_ -notin 'Workflow','Engine'}).Count){throw 'Unexpected native write in a consumer Form.'}
     }
     continue
    }
    if($v[0].commandPanel.method -cne 'Load'){
     throw 'Each SmartBox step needs a hosted responsive capture View with methods=[] and commandPanel.method=Load. Give it a real panel row, even for a secondary write. Check Load and the called method in the access manifest.'
    }
    $object=Find-Endpoint $v[0].smartObject
    $op=Find-Method $object $step.method
    Test-BoxArguments $object.name $step.method $step.inputs $step.view
    if($object.boundary -cne 'SmartBoxMethods' -or !@($op.allow|Where-Object {$_ -notin 'Workflow','Engine'}).Count){throw 'Unexpected native write in a consumer Form.'}
    }catch{$formFailures.Add("$($form.name) / $($step.view) $($_.Exception.Message)")}
   }
  }
  foreach($v in $m.application.views){
   try{
   if(!$v.smartObject){continue}
   if('all-methods' -in $v.options){throw "Explicit methods required on $($v.name)"}
   if($v.smartObject -ceq ($c.code+'_CurrentRoles') -and $c.roles.Count -and $v.type -eq 'list' -and
       (!$v.defaultListMethod -or $v.defaultListMethod -ceq 'List') -and !@($v.methods|Where-Object {$_ -cne 'List'}).Count){continue}
   if($reports.ContainsKey($v.smartObject)){
    $r=$reports[$v.smartObject]
    if($r.name -cne $v.smartObject -or $r.method -cne $v.defaultListMethod -or $v.methods.Count){
     throw "Report View '$($v.name)' must use $($r.name), defaultListMethod '$($r.method)' and methods []."
    }
    if(!($v.charts.Count -or $v.metricCards.Count -or $v.type -eq 'list')){
     throw "Report View '$($v.name)' uses unsupported type '$($v.type)'. Choose a list View or a capture View with charts or metricCards."
    }
    continue
   }
   $o=Find-Endpoint $v.smartObject
   if($o.owner -and $o.owner -in $v.properties -and $v.type -notin 'list','content' -and $o.owner -notin $v.readOnlyProperties){throw "Owner must be server-owned on $($v.name)"}
   $selected=@($v.methods|Where-Object {$_})
   if($v.commandPanel){
    if($v.commandPanel.method -cnotin 'Execute','List','Toolbar','Load' -or @($v.properties|Where-Object {$_ -match '^(Access|Mask|Caller$)'}).Count){throw 'Command View cannot expose privileged fields.'}
    if($v.commandPanel.method -ceq 'Load' -and $o.boundary -cne 'SmartBoxMethods'){throw 'Use SmartBox panels only with explicit method grants.'}
    if($v.commandPanel.method -ceq 'List' -and ($v.defaultListMethod -cne 'List' -or @($v.commandPanel.rows.cells|Where-Object kind -cne Label).Count)){
     throw 'Read-only list information panels may only display labels.'
    }
    if($v.commandPanel.method -ceq 'Toolbar'){
     if($v.type -cne 'list' -or $v.defaultListMethod -cne 'List' -or @($v.commandPanel.rows.cells|Where-Object {$_.kind -cne 'FilePostBack' -or !$_.allowedTypes -or !$_.maxFileKiB}).Count){throw 'Expected restricted upload controls on a list.'}
    }else{$selected+=$v.commandPanel.method}
   }
   foreach($component in $v.webComponents){
    if($component.dataBinding.method){$selected+=$component.dataBinding.method}
   }
   $viewType=([string]$v.type).Trim()
   if($viewType -in 'list','content'){
    $read=if($v.defaultListMethod){$v.defaultListMethod}else{'List'}
    if($read -ceq 'List' -and $o.boundary -ceq 'SmartBoxMethods' -and
       'List' -cnotin $o.operations.method -and 'GetList' -cin $o.operations.method){
     throw "Undeclared method $($o.name).List. Set defaultListMethod to GetList to use its declared SmartBox read."
    }
    $selected+=$read
   }
   if($viewType -eq 'capture-list' -and $v.defaultListMethod){$selected+=$v.defaultListMethod}
   foreach($method in $selected){
    $op=Find-Method $o $method
    if(!@($op.allow|Where-Object {$_ -ne 'Workflow' -and ($o.boundary -cne 'SmartBoxMethods' -or $_ -ne 'Engine')}).Count){throw "Workflow-only method on $($v.name)"}
   }
   }catch{$formFailures.Add("$($v.name) $($_.Exception.Message)")}
  }
  if($formFailures.Count){throw (($formFailures|Select-Object -Unique -First 12) -join ([Environment]::NewLine+'- '))}
 }
 'Workflow' {
  if($m.workflow.kind -ceq 'smartbox-flow'){
   if($m.workflow.smartBoxFlow.code -cne $c.code){throw 'Workflow and data access codes disagree.'}
   $missingEngine=[Collections.Generic.List[string]]::new()
   foreach($step in $m.workflow.smartBoxFlow.steps){
    if($step.task){
     foreach($actor in $step.task.assignees){
      if($actor -ceq '$originator'){continue}
      $prefix='$role:'+$c.code+'.'
      if(!$actor.StartsWith($prefix) -or $actor.Substring($prefix.Length) -cnotin $c.roles){throw "Task '$($step.id)' has assignee '$actor'. Use `$originator or `$role:$($c.code).ROLE with a role from the access file: $($c.roles -join ', ')."}
     }
    }
    if(!$step.call){continue}
    $objectName,$methodName=$step.call.Split('.')
    if($reports.ContainsKey($objectName)){
     $report=$reports[$objectName]
     if($report.method -cne $methodName){throw "Undeclared Query method on $($step.id)."}
     $op=Find-Method (Find-Endpoint $report.source) $report.sourceMethod
    }else{
     $op=Find-Method (Find-Endpoint $objectName) $methodName
     Test-BoxArguments $objectName $methodName $step.inputs $step.id
    }
    if('Engine' -cnotin $op.allow){
     $requiredMethod=if($reports.ContainsKey($objectName)){
      "$($report.source).$($report.sourceMethod) for Query $($step.call)"
     }else{$step.call}
     $missingEngine.Add("k2-data-access.json Engine lacks $requiredMethod on $($step.id). Check the method's allow list or change the call.")
    }
   }
   if($missingEngine.Count){throw (($missingEngine|Select-Object -Unique -First 12) -join ([Environment]::NewLine+'- '))}
  }
  if($m.workflow.smartForms.primarySmartObject){$null=Find-Endpoint $m.workflow.smartForms.primarySmartObject}
  if($m.workflow.dispatch){
   $dispatch=$m.workflow.dispatch
   $o=Find-Endpoint $dispatch.smartObject
   $op=Find-Method $o $dispatch.method
   if($op.allow.Count -ne 1 -or $op.allow[0] -cne 'Workflow' -or $op.caller -cne 'Caller' -or $o.nativeRoles.AccessEngine -cne 'Engine'){throw 'Invalid dispatch boundary.'}
  }
  $life=$m.workflow.caseLifecycle
  $matrix=$m.workflow.approvalMatrix
  foreach($binding in @(@($life.resolverSmartObject,$life.resolverMethod),@($life.stateSmartObject,$life.stateMethod),@($matrix.smartObject,$matrix.method))){
   if(!$binding[0]){continue}
   $op=Find-Method (Find-Endpoint $binding[0]) $binding[1]
   if('Workflow' -cnotin $op.allow){throw 'Workflow resolver or state method is outside the contract.'}
  }
  $u=$m.workflow.requestStatusUpdate
  if($u){
   $o=Find-Endpoint $u.smartObject
   $op=Find-Method $o $u.method
   if($o.key -cne $u.identifierProperty -or !$o.state -or $o.state -cne $u.statusProperty -or 'Workflow' -cnotin $op.allow -or $op.action -cnotin 'update','approve'){throw 'Workflow key, state or execution principal mismatch.'}
  }
 }
 'Policy' {
  if($m.code -cne $c.code -or $m.roleSource -cne 'K2'){throw 'Require same-project native policy.'}
  foreach($t in $m.targets|Where-Object enforcement -ceq 'SmartBoxQuery'){
   $report=$reports[$t.name]
   if(!$report -or $report.source -cne $t.source -or $c.singleClaimantPilot -ne $true){throw 'Unknown Query security inventory.'}
   $op=Find-Method (Find-Endpoint $report.source) $report.sourceMethod
   if($t.roles.Count -ne $op.allow.Count -or @($op.allow|Where-Object {$_ -cnotin $t.roles}).Count){throw 'Query source read grants differ.'}
  }
  foreach($r in $c.roles){if(($c.code+'.'+$r) -cnotin $m.roles.name){throw "Missing K2 role $r"}}
  foreach($o in $c.objects){
   $t=@($m.targets|Where-Object {$_.kind -ceq 'SmartObject' -and $_.name -ceq $o.name})
   $rows=if($o.scope -eq 'all'){'all'}elseif($o.boundary -eq 'SmartBoxDataAccess'){'limited'}else{'caller'}
   if($t.Count -ne 1 -or $t[0].store -cne $o.store -or $t[0].rows -cne $rows -or ($o.boundary -ne 'Shared' -and $t[0].enforcement -cne $o.boundary)){throw "Access policy drift on $($o.name)"}
   $t=$t[0]
   $roles=@($o.operations.allow|Where-Object {$_ -cin $c.roles}|Sort-Object -Unique)
   if($roles.Count -and ($roles.Count -ne $t.roles.Count -or @($roles|Where-Object {$_ -cnotin $t.roles}).Count)){throw "Role drift on $($o.name)"}
   if($rows -eq 'limited' -and @($t.grants|Where-Object {$_.access -eq 'Limited' -and $_.property -cne $o.partition}).Count){throw 'SmartBox partition mismatch.'}
   if($o.store -eq 'SQL' -and $rows -eq 'caller'){
    foreach($op in $o.operations){
     if(!@($t.bindings|Where-Object {$_.method -ceq $op.method -and $_.target -ceq $op.caller}).Count){throw "Missing policy binding on $($o.name)"}
    }
   }
  }
 }
}
if(!$Quiet){"PASS $Stage access checks for $($c.code), $($c.objects.Count) objects. Live enforcement unverified."}
