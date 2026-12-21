# Dot-sourced in the trusted K2 client process after the ownership checks.
$history=Read-TrialFile 'evidence/history'
$source=Get-NativeState
$folder=Join-Path $dir 'evidence'
if($history.code -cne $code -or $history.active -ne 0 -or !$history.instances.Count -or
   $source.tables.Review.Count -ne $history.instances.Count){throw 'Reconcile K2 process history first.'}
function Write-Posting($file,[bool]$inject){
 $dest=Join-Path $folder $file.file
 if($file.file -cne "$code-$($file.claim).csv"){throw 'Wrong output name.'}
 $utf8=New-Object Text.UTF8Encoding($false)
 if(Test-Path -LiteralPath $dest){
  if((Get-Item -LiteralPath $dest).Attributes -band [IO.FileAttributes]::ReparsePoint){throw 'Unexpected export link.'}
  if([Convert]::ToBase64String([IO.File]::ReadAllBytes($dest)) -cne [Convert]::ToBase64String($utf8.GetBytes($file.content))){
   throw 'Existing payment file differs. Never overwrite.'
  }
 }else{
  $tmp=Join-Path $folder ([guid]::NewGuid().ToString('N')+'.partial')
  try{
   $stream=[IO.File]::Open($tmp,'CreateNew','Write','None')
   try{
    $data=$utf8.GetBytes($file.content)
    $stream.Write($data,0,$data.Length)
    $stream.Flush($true)
   }finally{$stream.Dispose()}
   if($inject){throw 'Synthetic interruption before publish'}
   [IO.File]::Move($tmp,$dest)
  }finally{if(Test-Path -LiteralPath $tmp){Remove-Item -LiteralPath $tmp -Force}}
 }
 # A retry after a crash between the local file publish and Create repairs the missing record.
 $saved=@((Get-Table Posting).Rows|Where-Object ClaimId -eq $file.claim)
 if(!$saved.Count){
  Add-Item Posting @{ClaimId=$file.claim;DueOn=$file.due;Total=$file.gross;CompletedOn=$file.completed;FileName=$file.file;Net=$file.net;VAT=$file.vat}
  $saved=@((Get-Table Posting).Rows|Where-Object ClaimId -eq $file.claim)
 }
 $r=$saved[0]
 if($saved.Count -ne 1 -or $r.FileName -cne $file.file -or $r.Total -ne [decimal]$file.gross -or
    $r.Net -ne [decimal]$file.net -or $r.VAT -ne [decimal]$file.vat -or
    ([datetime]$r.CompletedOn).ToString('yyyy-MM-dd',$inv) -cne $file.completed -or
    ([datetime]$r.DueOn).ToString('yyyy-MM-dd',$inv) -cne $file.due){throw 'Wrong or repeated SmartBox posting.'}
 return (Get-FileHash -LiteralPath $dest -Algorithm SHA256).Hash.ToLowerInvariant()
}
$proof=[ordered]@{code=$code;mode='local';postings=@();skipped=@()}
foreach($r in $source.tables.Review){
 $run=@($history.instances|Where-Object {$_.number -eq $r.ProcessId -and $_.claim -eq $r.ClaimId -and $_.state -ceq $r.Status})
 if($run.Count -ne 1){throw 'No matching completed K2 process.'}
 if($r.Status -cne 'Approved'){$proof.skipped+=$r.ClaimId;continue}
 $final=$run[0].decisions[-1]
 if($final.actor -cne 'peer' -or $final.action -cne 'Approve' -or $r.Claimant -cne 'owner' -or
   ($r.NeedsFinance -and $final.task -cne "$code.Finance")){throw 'No independent approval.'}
 $lines=@($source.tables.Entry|Where-Object RoundId -eq $r.RoundId)
 $file=& "$PSScriptRoot/../../scripts/New-K2ExpenseFile.ps1" -Brief $spec -Claim $r -Lines $lines -Completed $run[0].completed
 $failed=$false
 if(!(Test-Path -LiteralPath (Join-Path $folder $file.file))){
  try{[void](Write-Posting $file $true)}catch{
   if($_.Exception.Message -cne 'Synthetic interruption before publish'){throw}
   $failed=$true
  }
  if(!$failed -or (Test-Path -LiteralPath (Join-Path $folder $file.file)) -or
     @((Get-Table Posting).Rows|Where-Object ClaimId -eq $file.claim).Count){throw 'Failed posting left a file or payment.'}
 }
 $first=Write-Posting $file $false
 $again=Write-Posting $file $false
 if($again -cne $first){throw 'Unstable posting file.'}
 $proof.postings+=[ordered]@{claim=$file.claim;file=$file.file;completed=$file.completed;due=$file.due;gross=$file.gross;net=$file.net;
   vat=$file.vat;rows=$file.rows;sha256=$first;retriedHash=$again;interruptedBeforePublish=$failed}
}
if((Get-Table Posting).Rows.Count -ne $proof.postings.Count){throw 'Unexpected posting count.'}
New-Receipt payments $proof
"Verified $($proof.postings.Count) local exports and $($proof.skipped.Count) non-payable claims."
