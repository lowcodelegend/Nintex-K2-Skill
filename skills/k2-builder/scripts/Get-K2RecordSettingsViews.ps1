# Return private View names for the Managers policy. Check this both before
# publishing generated Forms and when binding the actual role IDs.
param([Parameter(Mandatory)]$Application,
      [Parameter(Mandatory)][ValidateSet('expense','investigation')][string]$Kind)
$ErrorActionPreference='Stop'
$code=$Application.solutionCode
$setup="$code.Setup"
$settings=@($Application.forms|Where-Object {$_.name -eq $setup})
if($Kind -eq 'expense'){
 if($settings.Count){throw 'Define a manager settings policy before adding this Form.'}
 return
}
if($settings.Count -ne 1 -or $settings[0].name -cne $setup){throw 'Expected the dedicated manager settings Form.'}
# Only the shared header can also appear in an ordinary Form. Reject case
# variants of private links as K2 can resolve them to the same View.
$restricted=@($settings[0].views|Where-Object {$_ -cne "$code.Application Header"})
$others=@($Application.forms|Where-Object {$_.name -ne $setup}|ForEach-Object {$_.views})
if("$code.Template" -cnotin $restricted -or "$code.Definition" -cnotin $restricted -or
   @($restricted|Where-Object {$_ -in $others -or $_ -cnotin $Application.views.name}).Count){
 throw 'Keep manager settings Views exclusive to the Settings Form.'
}
$restricted
