# One command for a SmartBox application. Write short design files; this fills in the K2 wiring and runs the specialist tools.
#   k2app.ps1 check                 offline: build .k2app from your files and validate everything
#   k2app.ps1 show [-Live]          the application as people see it, page by page. -Live adds stored rows
#   k2app.ps1 deploy [-AllowIis]    everything that is new or changed, in the right order
#   k2app.ps1 rows OBJECT [Field=Value]
#   k2app.ps1 start KEY             start the workflow for one record, then show the record and the task page
#   k2app.ps1 remove CODE           everything this folder deployed
[CmdletBinding()]
param([Parameter(Position=0)][ValidateSet('check','show','deploy','rows','start','remove')][string]$Command='check',
 [Parameter(Position=1)][string]$Target,[Parameter(Position=2)][string]$Filter,
 [string]$Path='.',[string]$Name,[string]$Workflow,[switch]$Live,[switch]$AllowIis)
$ErrorActionPreference='Stop'
if($PSVersionTable.PSVersion -lt [version]'7.3'){
 $pwsh=(Get-Command pwsh.exe -ErrorAction Ignore).Source
 if(!$pwsh){throw 'Install PowerShell 7.5 or later. This command needs it.'}
 $pass=@('-NoProfile','-File',$PSCommandPath)
 foreach($p in $PSBoundParameters.GetEnumerator()){if($p.Value -is [switch]){if($p.Value){$pass+="-$($p.Key)"}}else{$pass+="-$($p.Key)",[string]$p.Value}}
 & $pwsh @pass;$global:LASTEXITCODE=$LASTEXITCODE
 if($LASTEXITCODE){exit $LASTEXITCODE};return
}
$skills=(Resolve-Path "$PSScriptRoot/../..").Path
$dir=(Resolve-Path -LiteralPath $Path).Path
$out=Join-Path $dir '.k2app'
# A model or a person reads this. Say what is wrong without the script position.
trap{"STOPPED: $($_.Exception.Message)";if($_.FullyQualifiedErrorId -cne $_.Exception.Message){"This is a fault in k2app or a file it did not expect: $(Split-Path $_.InvocationInfo.ScriptName -Leaf), line $($_.InvocationInfo.ScriptLineNumber)."};if($env:K2APP_DEBUG){$_.ScriptStackTrace};exit 1}
$tools=@{data="$skills/k2-smartbox-smartobjects/scripts/k2smartbox.ps1";forms="$skills/k2-smartforms/scripts/k2forms.ps1"
 flow="$skills/k2-workflows/scripts/k2wf.ps1";style="$skills/k2-style-profiles/scripts/k2style.ps1"}
. "$PSScriptRoot/app-compile.ps1"
. "$PSScriptRoot/flow-review.ps1"
function Save-Json($file,$value){[IO.File]::WriteAllText($file,($value|ConvertTo-Json -Depth 60),[Text.UTF8Encoding]::new($false))}
# Key order can differ between runs, so compare sorted content.
function Get-Sorted($v){if($v -is [Collections.IDictionary]){$r=[ordered]@{};foreach($k in @($v.Keys|Sort-Object)){$r[$k]=Get-Sorted $v[$k]};$r}elseif($v -is [Collections.IList]){,@(foreach($i in $v){Get-Sorted $i})}else{$v}}
function Get-Digest($item){
 if(!(Test-Path -LiteralPath $item)){return ''}
 $text=if($item -like '*.json'){Get-Sorted (Get-Content -LiteralPath $item -Raw|ConvertFrom-Json -AsHashtable)|ConvertTo-Json -Depth 60 -Compress}else{Get-Content -LiteralPath $item -Raw}
 [Convert]::ToHexString([Security.Cryptography.SHA256]::HashData([Text.Encoding]::UTF8.GetBytes($text)))
}
$told=[Collections.Generic.HashSet[string]]::new()
# Keep the full output in a log. Show warnings, and the end of a failure.
function Invoke-Step($step,[string]$script,[object[]]$arguments,[switch]$Native,[switch]$Quiet){
 [void][IO.Directory]::CreateDirectory("$out\logs")
 $line=if($Native){@('-NoProfile','-File',"$PSScriptRoot/k2env.ps1",'invoke','--name',$profileName,'--command',$script)+$arguments}else{@('-NoProfile','-File',$script)+$arguments}
 $text=@(& pwsh.exe @line 2>&1|ForEach-Object {([string]$_) -replace "`e\[[0-9;]*m",''})
 $code=$LASTEXITCODE
 [IO.File]::WriteAllLines("$out\logs/$step.log",[string[]]$text)
 if($code){
  # Drop the script position that PowerShell prints around a message.
  $useful=@($text|Where-Object {$_ -notmatch '^\s*(\d+ \||At |\+ |Line \||PASS )|~~~|failed with exit code|The task Form needs|CategoryInfo|FullyQualified|^(\w*Error|\w*Exception|Write-Error): .*\.ps1:\d+$|^\s*ception\b'}|
   ForEach-Object {$_ -replace '^\s*\|\s?'}|Where-Object {$_.Trim()})
  throw "$step stopped.`n$((@($useful|Select-Object -Last 14)) -join "`n")`nFull output: .k2app/logs/$step.log"
 }
 if(!$Quiet){$text|Where-Object {$_ -match '^\s*(WARNING|NOTE|CHECK)\b'}|ForEach-Object {$_.Trim()}|Where-Object {$told.Add(($_ -replace '[\d.]+ GB'))}}
}
# The environment profile is one shared file. Two projects that reserve a code at once would lose one of them.
function Use-Profile([scriptblock]$work){
 $gate=[Threading.Mutex]::new($false,'k2app-environment-profile')
 try{[void]$gate.WaitOne([timespan]::FromMinutes(3))}catch [Threading.AbandonedMutexException]{}
 try{& $work}finally{$gate.ReleaseMutex()}
}
function Read-Live($asks){
 Save-Json "$out\ask.json" @{asks=@($asks)}
 Invoke-Step 'read' "$PSScriptRoot/Read-K2Rows.ps1" @("$out\data.json","$out\ask.json","$out\answer.json") -Native|Out-Null
 (Get-Content -LiteralPath "$out\answer.json" -Raw|ConvertFrom-Json -AsHashtable).answers
}

[void][IO.Directory]::CreateDirectory($out)
# Agents run commands side by side. Two in one folder would read each other's files, so the second one waits.
$turn=[Threading.Mutex]::new($false,'k2app-'+[Convert]::ToHexString([Security.Cryptography.SHA256]::HashData([Text.Encoding]::UTF8.GetBytes($dir.ToLowerInvariant()))).Substring(0,24))
try{if(!$turn.WaitOne([timespan]::FromMinutes(15))){throw 'Another k2app command is still running in this folder.'}}catch [Threading.AbandonedMutexException]{}
$stateFile="$out\state.json"
$state=if(Test-Path -LiteralPath $stateFile){Get-Content -LiteralPath $stateFile -Raw|ConvertFrom-Json -AsHashtable}else{[ordered]@{done=[ordered]@{}}}
$profileName=if($Name){$Name}elseif($state.environment){$state.environment}
$envArgs=@(if($profileName){'--name',$profileName})
$summary=@(try{& "$PSScriptRoot/k2env.ps1" show --summary --output json @envArgs 2>$null}catch{$global:LASTEXITCODE=1})
if(!$LASTEXITCODE -and $summary){$environment=($summary -join "`n")|ConvertFrom-Json -AsHashtable}
elseif($Live -or $Command -notin 'check','show'){throw 'No K2 environment profile. See references/environment-profiles.md.'}
else{
 # Designing works without a server. Nothing made here can be deployed.
 'NOTE: No K2 environment profile, so example addresses are used.'
 $environment=@{name='none';k2=@{Host='localhost';ManagementPort=5555;WorkflowPort=5252;IntegratedAuthentication=$true;SecurityLabel='K2'};urls=@{Runtime='https://k2.example.test/Runtime'}}
}
$profileName=$environment.name
$app=Read-K2App $dir $environment
$styled=Test-Path -LiteralPath "$dir/style"
foreach($file in $app.files.Keys){Save-Json "$out\$file" $app.files[$file]}
$workflows=@($app.files.Keys|Where-Object {$_ -like 'workflow*'})
$roles=@($app.files.Keys|Where-Object {$_ -like 'role-*'})
$rights=@($app.files.Keys|Where-Object {$_ -like 'rights-*'})
$has={param($n)$app.files.Contains($n)}
$replace={param($step)[bool]$state.done[$step]}

function New-Style($folder){
 if(Test-Path -LiteralPath $folder){Remove-Item -LiteralPath $folder -Recurse -Force}
 Save-Json "$out\palette.json" $app.palette;Save-Json "$out\shell.json" $app.shell
 if($app.shell.logo){Copy-Item -LiteralPath "$dir/style/$($app.shell.logo)" -Destination $out -Force}
 $site=$app.site
 Invoke-Step 'style-build' "$skills/k2-style-profiles/scripts/New-K2WorkspaceProfile.ps1" @('-Forms',"$out\forms.json",'-Output',$folder,'-Layout','Shell','-Shell',"$out\shell.json",
  '-Palette',"$out\palette.json",'-Design',"$dir/style/design.css",'-Delivery','Iis','-SiteName',$site.name,'-AssetRoot',$site.folder)
}
function Test-App {
 $problems=[Collections.Generic.List[string]]::new()
 function Try-Step([scriptblock]$run){try{& $run}catch{$problems.Add($_.Exception.Message)}}
 Try-Step {Invoke-Step 'data' $tools.data @('validate','--manifest',"$out\data.json")}
 if(& $has 'queries.json'){Try-Step {Invoke-Step 'queries' "$PSScriptRoot/Resolve-K2ProjectQueries.ps1" @('-Manifest',"$out\data.json")}}
 if(& $has 'seed.json'){Try-Step {Invoke-Step 'seed' "$PSScriptRoot/Invoke-K2SmartBoxSeed.ps1" @('Plan',"$out\data.json","$out\seed.json")}}
 if(& $has 'forms.json'){Try-Step {Invoke-Step 'forms' $tools.forms @('validate','--manifest',"$out\forms.json")}}
 foreach($file in $workflows){Try-Step {Invoke-Step ($file -replace '\.json$') $tools.flow @('validate',"$out\$file")}}
 if((& $has 'forms.json') -and $styled -and !$problems.Count){Try-Step {New-Style "$out\style-check"}}
 $app.notes|ForEach-Object {"NOTE: $_"}
 if((& $has 'forms.json') -and $workflows){
  $flows=@{};foreach($file in $workflows){$w=(Get-Content "$out\$file" -Raw|ConvertFrom-Json).workflow;$flows[$w.name]=$w}
  Get-FlowWarning (Get-Content "$out\forms.json" -Raw|ConvertFrom-Json).application $flows|ForEach-Object {"NOTE: $_"}
 }
 if($problems.Count){throw ($problems -join "`n`n")}
}
# Run a step when its file changed since it last succeeded.
# The names here differ from the caller's loop variables, which the block still has to see.
function Publish-Step($part,$made,[scriptblock]$run){
 $digest=Get-Digest $made
 if($state.done[$part] -ceq $digest){"  same      $part";return}
 & $run
 $state.done[$part]=$digest
 Save-Json $stateFile $state
 "  deployed  $part"
}

switch($Command){
'check'{
 Test-App
 "Checked $($app.full): $((@($app.files.Keys)|Where-Object {$_ -ne 'trial.json'}) -join ', ')$(if($styled){', style'}). Nothing was deployed."
}
'show'{
 $answers=@()
 if($Live){$asks=@(Get-ShownData $app);$answers=@(if($asks){Read-Live $asks})}
 Show-K2App $app $answers
}
'deploy'{
 if($styled -and !$AllowIis -and !$state.done.style){throw 'The style files need a virtual directory in IIS. If the request or project notes allow that, add -AllowIis. Otherwise ask, or move the style folder away to deploy without it.'}
 Test-App
 if(!$state.environment){
  $reserve=@('reserve-short-code','--name',$profileName,'--code',$app.code,'--solution',$app.full,'--root-category',$app.root,'--live','--new-only')
  $said=@(Use-Profile {& pwsh.exe -NoProfile -File "$PSScriptRoot/k2env.ps1" @reserve 2>&1|ForEach-Object {[string]$_}})
  if($LASTEXITCODE){throw "The code $($app.code) cannot be used here. Choose another, or work in the folder that made it.`n$((@($said|Select-Object -Last 3)) -join "`n")"}
  $state.environment=$profileName;$state.code=$app.code;$state.name=$app.full;Save-Json $stateFile $state
 }elseif($state.code -cne $app.code -or $state.name -cne $app.full){throw "This folder deployed $($state.name). Keep that name, or remove $($state.code) first."}
 "Deploying $($app.full) to $profileName"
 Publish-Step 'data' "$out\data.json" {
  if(& $replace 'data'){$app.files['data.json'].deployment.updateExisting=$true;Save-Json "$out\data.live.json" $app.files['data.json'];$source="$out\data.live.json"}else{$source="$out\data.json"}
  Invoke-Step 'data' $tools.data @('deploy','--manifest',$source,'--confirm') -Native -Quiet
 }
 if(& $has 'queries.json'){Publish-Step 'queries' "$out\queries.json" {Invoke-Step 'queries' "$PSScriptRoot/Invoke-K2SmartBoxQueries.ps1" @('Update',"$out\data.json",'confirm') -Native -Quiet}}
 if(& $has 'seed.json'){Publish-Step 'seed' "$out\seed.json" {Invoke-Step 'seed' "$PSScriptRoot/Invoke-K2SmartBoxSeed.ps1" @('Apply',"$out\data.json","$out\seed.json",'confirm') -Native -Quiet}}
 if(& $has 'forms.json'){
  if($styled){
   # A rebuilt profile keeps its name, so the pages keep their link.
   Save-Json "$out\style-inputs.json" @((Get-Digest "$out\style-check/workspace.css"),(Get-Digest "$out\style-check/workspace.js"),(Get-Digest "$out\style-check/colours.min.css"))
   Publish-Step 'style' "$out\style-inputs.json" {
    New-Style "$out\style"
    if(& $replace 'style'){$p=Get-Content "$out\style/profile.json" -Raw|ConvertFrom-Json -AsHashtable;$p.styleProfile.replaceExisting=$true;Save-Json "$out\style/profile.json" $p}
    Invoke-Step 'style' $tools.style (@('deploy','--manifest',"$out\style/profile.json",'--confirm')+@(if($AllowIis){'--allow-iis'})) -Native -Quiet
   }
  }
  Publish-Step 'forms' "$out\forms.json" {
   if(& $replace 'forms'){$app.files['forms.json'].application.replaceExisting=$true}
   Save-Json "$out\forms.live.json" $app.files['forms.json']
   Invoke-Step 'forms' $tools.forms @('deploy','--manifest',"$out\forms.live.json",'--confirm') -Native -Quiet
  }
 }
 foreach($file in $roles){Publish-Step ($file -replace '\.json$') "$out\$file" {Invoke-Step 'roles' "$PSScriptRoot/k2access.ps1" @('ensure-role',"$out\$file",'confirm') -Native -Quiet}}
 foreach($file in $workflows){
  $step=$file -replace '\.json$'
  Publish-Step $step "$out\$file" {
   if(& $replace $step){$app.files[$file].workflow.replaceExisting=$true}
   Save-Json "$out\$step.live.json" $app.files[$file]
   Invoke-Step $step $tools.flow @('deploy',"$out\$step.live.json",'--activate','--confirm') -Native -Quiet
   # K2 drops the right to start a workflow when it is replaced. Grant it again below.
   $state.done.Remove("rights-$step")
  }
 }
 foreach($file in $rights){Publish-Step ($file -replace '\.json$') "$out\$file" {Invoke-Step 'rights' "$PSScriptRoot/k2access.ps1" @('deploy',"$out\$file",'confirm') -Native -Quiet}}
 'Deployed. Pages:'
 foreach($form in $app.files['forms.json'].application.forms){"  $($form.name)  $($app.runtime)/Form/$([uri]::EscapeDataString($form.name))/"}
}
'rows'{
 if(!$Target){throw 'Name a SmartObject or query, for example: k2app.ps1 rows LAB_Order Status=Draft'}
 $field,$value=if($Filter){$Filter.Split('=',2)}else{$null,$null}
 $answer=@(Read-Live @(@{object=$Target;field=$field;value=$value;top=50}))[0]
 "$($answer.total) row(s) in $Target$(if($Filter){" with $Filter"})"
 foreach($row in $answer.rows){'  '+((@($row.Keys)|ForEach-Object {"$_=$($row[$_])"}) -join ' | ')}
}
'start'{
 if(!$Target){throw 'Give the key of a stored record: k2app.ps1 start 12'}
 $file=if($Workflow){@($workflows|Where-Object {$app.files[$_].workflow.name -ceq $Workflow})[0]}elseif(@($workflows).Count -eq 1){@($workflows)[0]}
 if(!$file){throw "Name the workflow with -Workflow, one of: $(($workflows|ForEach-Object {$app.files[$_].workflow.name}) -join ', ')."}
 $w=$app.files[$file].workflow
 $first=@($w.smartBoxFlow.steps|Where-Object {$_.call -like '*.Load' -and @($_.inputs.Values) -ccontains 'LaunchRef'})[0]
 $object,$key=if($first){$first.call.Split('.')[0];@($first.inputs.Keys|Where-Object {$first.inputs[$_] -ceq 'LaunchRef'})[0]}
 Invoke-Step 'start' $tools.flow @('start',"$out\$file",'--data',"LaunchRef=$Target",'--confirm') -Native
 if($object){
  $ask=@{object=$object;field=$key;value=$Target;top=1};$last=$null
  # The workflow writes after the start returns. Wait until the record stops changing.
  foreach($n in 1..8){Start-Sleep -Seconds 3;$row=@(Read-Live @($ask))[0].rows|Select-Object -First 1;$text=$row|ConvertTo-Json -Compress;if($n -gt 1 -and $text -ceq $last){break};$last=$text}
  "$object $Target after the start:";'  '+((@($row.Keys)|ForEach-Object {"$_=$($row[$_])"}) -join ' | ')
 }
 foreach($step in @($w.smartBoxFlow.steps|Where-Object task)){
  $page=[uri]::UnescapeDataString(($step.task.formUrl.TrimEnd('/') -split '/')[-1])
  try{Invoke-Step 'task-page' "$PSScriptRoot/Test-K2ApprovalRecord.ps1" @("$out\forms.json",$page,$Target) -Native -Quiet}catch{}
  Get-Content "$out\logs/task-page.log"|Where-Object {$_ -match '^(What|  |CHECK|NOTE)' -and $_ -notmatch '^\s*\d*\s*\|'}
 }
}
'remove'{
 if($Target -cne $app.code -or $state.code -cne $app.code){throw "Name the code to remove everything this folder deployed: k2app.ps1 remove $($state.code)"}
 $hadStyle=$state.done.Contains('style')
 $undo=@(foreach($file in $workflows){,@(($file -replace '\.json$'),$tools.flow,@('cleanup',"$out\$file",'--confirm','--delete-deployed'))})
 $undo+=,@('forms',$tools.forms,@('cleanup','--manifest',"$out\forms.json",'--confirm','--manifest-only'))
 $undo+=,@('style',$tools.style,@('cleanup','--manifest',"$out\style\profile.json",'--confirm','--assets'))
 foreach($file in $roles){$undo+=,@(($file -replace '\.json$'),"$PSScriptRoot/k2access.ps1",@('remove-role',"$out\$file",'confirm'))}
 $undo+=,@('queries',"$PSScriptRoot/Invoke-K2SmartBoxQueries.ps1",@('Cleanup',"$out\data.json",'confirm'))
 $undo+=,@('data',$tools.data,@('cleanup','--manifest',"$out\data.json",'--confirm','--delete-root-category'))
 foreach($u in $undo){if($state.done.Contains($u[0])){Invoke-Step $u[0] $u[1] $u[2] -Native;$state.done.Remove($u[0]);Save-Json $stateFile $state;"  removed   $($u[0])"}}
 # The style tool deletes its files and leaves the folder and its IIS entry.
 if($hadStyle){
  $hosting=(Get-Content -LiteralPath "$out/style/profile.json" -Raw|ConvertFrom-Json).hosting
  if("$($hosting.virtualPath)" -cmatch "^/$($app.code)\w*$" -and (Test-Path -LiteralPath $hosting.physicalPath) -and !(Get-ChildItem -LiteralPath $hosting.physicalPath -Force)){
   $said=& "$env:windir/System32/inetsrv/appcmd.exe" delete vdir "$($hosting.siteName)$($hosting.virtualPath)"
   if($LASTEXITCODE){"NOTE: The empty IIS folder $($hosting.virtualPath) is still there. $said"}else{Remove-Item -LiteralPath $hosting.physicalPath;"  removed   IIS folder $($hosting.virtualPath)"}
  }
 }
 Use-Profile {
  $said=@(& pwsh.exe -NoProfile -File "$PSScriptRoot/k2env.ps1" release-short-code --name $profileName --code $app.code --solution $app.full --confirm 2>&1)-join ' '
  if($LASTEXITCODE -and $said -notmatch 'is not reserved'){throw 'The application is removed, but its code is still reserved.'}
 }
 Remove-Item -LiteralPath $stateFile
 "Removed $($app.full). Your design files are unchanged."
}
}
$global:LASTEXITCODE=0
