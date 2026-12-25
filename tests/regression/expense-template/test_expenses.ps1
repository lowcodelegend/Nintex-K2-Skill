#requires -Version 7.2
# Offline. All inputs are from test_expenses.py in an ephemeral folder.
param([Parameter(Mandatory)][string]$Project)
$ErrorActionPreference='Stop'
$base=(Resolve-Path "$PSScriptRoot/../../../skills/k2-builder/scripts").Path
$brief=Get-Content "$Project/brief.json" -Raw -Encoding utf8|ConvertFrom-Json
function Assert-Check($value,$message){if(!$value){throw $message}}
function Assert-Rejected([scriptblock]$action){
 $failed=$false
 try{$null=& $action}catch{$failed=$true}
 if(!$failed){throw 'An invalid input was accepted.'}
}
$accept=& "$base/Resolve-K2SmartBoxClaims.ps1" -Brief $brief
Assert-Check ($accept.matrix.category -ceq 'Meals' -and $accept.matrix.temporary -ceq '120.00' -and $accept.matrix.standard -ceq 'Travel') 'Wrong policy.'
foreach($mutation in @(
 { $case.workflow.notify=$true },{ $case.applicationDesign.storage='sql' },
 { $case.model.Line.Receipt='Text' },{ $case.model.Claim.ClaimId='Number' },
 { $case.methods.edit='Update' },{ $case.shortCode='CPR' },{ $case.report.source='Policy' },
 { $case.approvalMatrix[1].category="Unsafe'" },{ $case.approvalMatrix[1].category='meals' },
 { $case.approvalMatrix[0].financeFrom='500.01' },{ $case.approvalMatrix[1].financeFrom='-100' },
 { $case.title='a\b' },{ $case.requireDocument='false' },{ $case.accounting.postingDays=@(1,32) },{ $case.accounting.mode='live' },
 { $case.model.Line|Add-Member -NotePropertyName FilePath -NotePropertyValue 'no' }
)){
 $case=$brief|ConvertTo-Json -Depth 10|ConvertFrom-Json
 . $mutation
 Assert-Rejected {& "$base/Resolve-K2SmartBoxClaims.ps1" -Brief $case}
}
foreach($required in $true,$false){
 $case=$brief|ConvertTo-Json -Depth 10|ConvertFrom-Json
 $case.requireDocument=$required
 $d=& "$base/Resolve-K2SmartBoxClaims.ps1" -Brief $case
 $spec=$d.spec;$matrix=$d.matrix;$code=$spec.shortCode;$methods=$spec.methods
 . "$base/../assets/expenses/queries.ps1"
 $made=$queries
 foreach($name in 'TST_Preview','TST_Evaluate'){
  $sql=($made|Where-Object name -CEQ $name).query
  Assert-Check ($sql.Contains('[Receipt] IS NULL') -eq $required -and $sql.Contains('[Amount]<=0')) 'Receipt rule does not match requireDocument.'
 }
}
$claim=[pscustomobject]@{ClaimId=2;RoundId=3;CostCentre='0001';Total='0.12';Status='Approved';Stage='Complete'}
$lines=@(foreach($item in 1,2){
 [pscustomobject]@{ClaimId=2;RoundId=3;LineId=$item;Amount=@('0.03','0.09')[$item-1];Category='Travel';Receipt=@{sha256=('f'*64)}}
})
function Invoke-LocalOutput([string]$when){
 & "$base/New-K2ExpenseFile.ps1" -Brief $brief -Claim $claim -Lines $lines -Completed $when
}
foreach($example in @(@('2026-12-09','2026-12-10'),@('2026-12-10','2026-12-25'),@('2026-12-25','2027-01-10'))){
 $result=Invoke-LocalOutput $example[0]
 Assert-Check ($result.due -ceq $example[1] -and $result.vat -ceq '0.02' -and $result.net -ceq '0.10') 'Check payment days or rounding.'
 $data=$result.content.TrimEnd() -split '\r\n'
 Assert-Check ($data.Count -eq 3 -and !@($data|Where-Object {($_ -split ',').Count -ne 54}).Count -and
   ($data[1] -split ',')[15] -ceq '0.00' -and ($data[2] -split ',')[15] -ceq '0.02') 'Check bank rounding at the two half cents.'
}
$brief.accounting.postingDays=@(15,31)
Assert-Check ((Invoke-LocalOutput '2028-02-16').due -ceq '2028-02-29') 'Leap day.'
Assert-Check ((Invoke-LocalOutput '2027-02-16').due -ceq '2027-02-28') 'Short month.'
$claim.Total='0.11'
Assert-Rejected {Invoke-LocalOutput '2026-11-30'}
$claim.Total='0.12'
$claim.Status='Declined'
Assert-Rejected {Invoke-LocalOutput '2026-11-30'}
$claim.Status='Approved'
$lines[1].LineId=1
Assert-Rejected {Invoke-LocalOutput '2026-11-30'}
$lines[1].LineId=2
$lines[0].RoundId=4
Assert-Rejected {Invoke-LocalOutput '2026-11-30'}
$lines[0].RoundId=3
$claim.CostCentre='=formula'
Assert-Rejected {Invoke-LocalOutput '2026-11-30'}
'Passed the native contract, inclusive VAT, rollover, duplicate and approval checks.'

# Exercise the installed runner's receipt format against a disposable, offline fixture only.
$fixture=Get-Item -LiteralPath $Project
if($fixture.Name -cne 'TST' -or $fixture.Parent.Name -cnotlike 'native-expenses-*' -or
   $fixture.Parent.Parent.FullName -ine (Get-Item -LiteralPath ([IO.Path]::GetTempPath())).FullName.TrimEnd('\','/') -or
   $fixture.LinkType -or $fixture.Parent.LinkType -or $brief.shortCode -cne 'TST'){throw 'Use the ephemeral Python fixture.'}
$build=& "$base/Get-K2ApplicationBuild.ps1"
foreach($name in 'run','run-result'){
 $file=Join-Path $Project "$name.json"
 $record=Get-Content -LiteralPath $file -Raw|ConvertFrom-Json -Depth 40
 $record.build=$build
 $record|ConvertTo-Json -Depth 40|Set-Content -LiteralPath $file -Encoding utf8
}
foreach($name in 'solution','screens','queries','methods-granted'){
 @{code='TST'}|ConvertTo-Json|Out-File -LiteralPath "$Project/$name.json" -NoClobber
}
$receipt=& "$base/Test-K2SmartBoxEvidence.ps1" -Directory $Project
$prior=$receipt|ConvertTo-Json -Depth 25|ConvertFrom-Json -Depth 25
Assert-Check ($receipt.local -eq 5 -and $receipt.simulated -eq 2 -and
 ($receipt|ConvertTo-Json -Compress -Depth 25) -ceq ($prior|ConvertTo-Json -Compress -Depth 25)) 'Receipt round trip.'
Add-Content -LiteralPath "$Project/evidence/TST-11.csv" -Value 'altered'
Assert-Rejected {& "$base/Test-K2SmartBoxEvidence.ps1" -Directory $Project}
