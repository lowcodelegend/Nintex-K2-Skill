# Shared by the access check and the SQL generator. Returns the switcher choices in header order.
# With people the contract names each one. Otherwise there is one stand-in per business role.
function Get-K2DemoChoices($Contract){
 $settings=$Contract.demoPersonas
 if($settings.PSObject.Properties['people']){return @($settings.people)}
 foreach($role in $Contract.roles){
  if($role -ceq $settings.operators -or $role -cin 'Engine','Workflow'){continue}
  $label=if($settings.labels.$role){$settings.labels.$role}else{$role}
  $key=($role.ToLowerInvariant() -replace '[^a-z0-9]+','-')
  [pscustomobject]@{key=$key;name=$label;title='Demo role';roles=@($role)}
  if($role -cin @($settings.second)){[pscustomobject]@{key="$key-2";name="$label 2";title='Demo role';roles=@($role)}}
 }
}
# startAs is a persona key with people, or the shown role name.
function Get-K2DemoStart($Contract,$Choices){
 $wanted=$Contract.demoPersonas.startAs
 if(!$wanted){return $Choices[0]}
 $Choices|Where-Object {$_.key -ceq $wanted -or (!$Contract.demoPersonas.PSObject.Properties['people'] -and $_.name -ceq $wanted)}|Select-Object -First 1
}
