# Generated protected work schedule. Require a clean Designer before introducing a new tag.
$controlScripts=(Resolve-Path "$b/../../k2-smartforms-web-components/scripts").Path
$controlCli="$controlScripts/k2controls.ps1"
$controlTag=$code.ToLowerInvariant()+'-case-gantt'
$controlPath="$dir/control"
$controlZip="$controlPath/$controlTag.zip"
function Invoke-ControlCli([string]$action,[string[]]$options=@()){
 $k=$spec.k2
 $cmd=@($action,'--host',$k.host,'--port',[string]$k.port,'--security-label',$k.securityLabel)
 if($k.integrated){$cmd+='--integrated'}else{
  if(!$k.userName -or $k.passwordEnvironmentVariable -cne 'K2_DEPLOYMENT_PASSWORD'){throw 'Check control registration identity.'}
  $cmd+=@('--user',$k.userName,'--password-env','K2_DEPLOYMENT_PASSWORD')
  if($k.domain){$cmd+=@('--domain',$k.domain)}
 }
 Invoke-Bound $controlCli ($cmd+$options)
}
function Assert-CalendarAbsent {
 $listing=@(Invoke-ControlCli list)
 if(!($listing -match '^Registered modern controls: \d+$') -or ($listing -match ('^'+[regex]::Escape($controlTag)+'\s'))){throw 'Control exists or inventory is unknown.'}
}
function Test-CalendarDesigner([switch]$Absent){
 # PowerShell resolves variables in its caller's scope. Resolve the URL here, independent of the previous wave receipt.
 $base=[uri]$spec.verification.runtimeBaseUrl
 $opts=@{DesignerUrl=($base.GetLeftPart('Authority')+'/Designer/')}
 if($Absent){$opts.AbsentTag=$controlTag}else{$opts.Tag=@($controlTag)}
 & "$controlScripts/Test-ControlBrowser.ps1" @opts
}
function Get-CalendarView {
 $all=(Read-Artifact $deployed).artifacts
 $v=@($all|Where-Object {$_.kind -ceq 'View' -and $_.name -ceq "$code.Schedule overview"})
 $hostForm=@($all|Where-Object {$_.kind -ceq 'Form' -and $_.name -ceq "$code.Schedule"})
 if($v.Count -ne 1 -or $hostForm.Count -ne 1 -or !$hostForm[0].id -or $v[0].consumers.Count -ne 1 -or $v[0].consumers[0] -cne $hostForm[0].id){
  throw 'Expected an exclusive Schedule overview View.'
 }
 return $v[0]
}
function Get-CalendarRegistration {
 $owned=Read-Artifact "$controlPath/live.json"
 $v=Get-CalendarView
 if($owned.tag -cne $controlTag -or !$owned.id -or ([guid]$owned.id) -eq [guid]::Empty -or
   $owned.sha256 -cne (Get-FileHash -LiteralPath $controlZip).Hash -or
   $owned.viewId -cne $v.id -or $owned.formId -cne $v.consumers[0]){throw 'Check the original ZIP and control ownership.'}
 return $owned
}
function Test-CalendarComponent {
 $owned=Get-CalendarRegistration
 $target=@('--tag',$controlTag,'--expected-id',$owned.id)
 Invoke-ControlCli verify ($target+@('--package',$controlZip))
 $usage=@(Invoke-ControlCli inspect $target)
 $usage
 if(@($usage -match 'direct dependencies=1$').Count -ne 1 -or @($usage -match '^View ').Count -ne 1 -or
    @($usage -match '^Form ').Count -ne 1 -or
    !($usage -match ('^View '+[regex]::Escape("$code.Schedule overview [$($owned.viewId)]")+' v\d+ checkout=False$')) -or
    !($usage -match ('^Form '+[regex]::Escape("$code.Schedule [$($owned.formId)]")+' v\d+ checkout=False$'))){
  throw 'Unexpected control consumers or checkout.'
 }
}
function Remove-CalendarComponent {
 $owned=Get-CalendarRegistration
 $target=@('--tag',$controlTag,'--expected-id',$owned.id)
 Invoke-ControlCli verify ($target+@('--package',$controlZip))
 Invoke-ControlCli cleanup ($target+@('--backup',"$controlPath/before-removal.zip",'--confirm'))
 Assert-CalendarAbsent
 Test-CalendarDesigner -Absent
}
function Add-CalendarComponent {
 $v=Get-CalendarView
 $source="$controlPath/source"
 $path="$dir/control-forms.json"
 if((Test-Path -LiteralPath $controlPath) -or (Test-Path -LiteralPath $path)){throw 'Inspect existing control assets before continuing.'}
 $draft=Read-Artifact $forms
 $view=$draft.application.views|Where-Object name -ceq $v.name
 if($trial.kind -cne 'investigation' -or $view.type -cne 'capture' -or $view.webComponents -or
   $view.commandPanel.method -cne 'List' -or $view.commandPanel.rows.Count -ne 1 -or
   $view.commandPanel.rows[0].cells.Count -ne 1 -or $view.commandPanel.rows[0].cells[0].name -cne 'lblCalendarGuide' -or
   $view.smartObject -cne "$($code)_Core_$($code)_Agenda" -or ($view.properties -join ',') -cne 'ActivityId,CaseId,TaskName,StartDate,EndDate,Progress,StageStatus,Subject,CalendarDate'){
  throw 'Provide an untouched protected calendar and keep its native list.'
 }
 if(!$Accounts){throw 'Designer validation requires the dedicated owner profile.'}
 & "$f/Test-K2ApplicationSessions.ps1" -Manifest $forms -Accounts $Accounts -Which Owner -UseSavedSignIn:$UseSavedSignIn
 Invoke-ControlCli doctor
 Assert-CalendarAbsent
 Test-CalendarDesigner -Absent
 [void][IO.Directory]::CreateDirectory($source)
 foreach($file in Get-ChildItem "$controlScripts/../assets/case-gantt" -File){
  $name=$file.Name.Replace('service-case-gantt',$controlTag)
  $body=[IO.File]::ReadAllText($file.FullName).Replace('service-case-gantt',$controlTag).Replace('Service Case Gantt',"$code Case Gantt")
  [IO.File]::WriteAllText("$source/$name",$body)
 }
 & "$controlScripts/new-smartforms-placement.ps1" -Source $source -Output "$controlPath/placement.json"
 $placement=Read-Artifact "$controlPath/placement.json"
 $placement.properties|Add-Member -NotePropertyMembers @{Height='400px';Data='[]'}
 $placement|Add-Member -NotePropertyName dataBinding -NotePropertyValue @{property='Data';method='List';serverUserScoped=$true;loadOnVisible=$true}
 $view.PSObject.Properties.Remove('commandPanel')
 $view|Add-Member -NotePropertyName webComponents -NotePropertyValue @($placement)
 Save-Artifact $path $draft
 & "$controlScripts/package-control.ps1" -Source $source -Output $controlZip
 & "$controlScripts/validate-control.ps1" -Package $controlZip -Tag $controlTag -MatchSource $source -Placement $path
 & $controlCli check-package --tag $controlTag --package $controlZip
 if($LASTEXITCODE){throw 'Control ZIP rejected.'}
 & "$controlScripts/Test-ControlBrowser.ps1" -Source $source
 Backup-Workspace control
 $registration=@(Invoke-ControlCli deploy @('--tag',$controlTag,'--package',$controlZip,'--confirm'))
 $registration
 $m=[regex]::Match(($registration -join [Environment]::NewLine),'Registered modern K2 Web Component: '+[regex]::Escape($controlTag)+' \[([a-fA-F0-9-]{36})\]')
 if(!$m.Success){throw 'Check registration in Management. Never repeat a create blindly.'}
 Save-Artifact "$controlPath/live.json" @{tag=$controlTag;id=$m.Groups[1].Value;sha256=(Get-FileHash -LiteralPath $controlZip).Hash;viewId=$v.id;formId=$v.consumers[0]}
 Invoke-ControlCli verify @('--tag',$controlTag,'--expected-id',$m.Groups[1].Value,'--package',$controlZip)
 Test-CalendarDesigner
 Invoke-Bound "$f/k2forms.ps1" @('repair-view','--manifest',$path,'--view',$v.name,'--expected-id',$v.id,'--backup',"$controlPath/view-before.xml",'--confirm')
 Set-WorkspaceWave control @($v.name)
 Test-CalendarComponent
}
