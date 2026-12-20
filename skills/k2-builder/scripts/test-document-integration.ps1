#requires -Version 7.2
# Local model of a repository separate from the record store. Entirely in memory.
[CmdletBinding()]
param([string]$Manifest,[string]$Proof,[string]$Receipt)
$ErrorActionPreference='Stop'
$one='first';$two='second';$name='Sample.txt';$providers=@()
if($Manifest -or $Proof -or $Receipt){
 if(!$Manifest -or !$Receipt -or !$Proof -or (Test-Path -LiteralPath $Receipt)){throw 'Provide a project, browser proof and new receipt together.'}
 $browser=Get-Content -LiteralPath $Proof -Raw -Encoding utf8|ConvertFrom-Json
 $run=Get-Content -LiteralPath (Join-Path (Split-Path $Proof) scenario.json) -Raw|ConvertFrom-Json
 . "$PSScriptRoot/record-database.ps1"
 try{
  if(!$browser.complete -or $browser.code -cne $code -or $browser.journey -cne $trial.kind -or
    $run.code -cne $code -or $run.id -cnotmatch '^[a-f0-9]{8}$'){throw 'Expected authenticated file checks for this application.'}
  foreach($key in 'owner identity','peer identity','authenticated synthetic file digests','former reviewer record absent',
    'simulated sharepoint host, keyboard message and denied origin','simulated custom host, keyboard message and denied origin'){
   if(@($browser.passed|Where-Object event -ceq $key).Count -ne 1){throw "Missing $key"}
  }
  $digests=($browser.passed|Where-Object event -ceq 'authenticated synthetic file digests').versions
  $name="Note-$($run.id).txt"
  $rows=Read-TrialTable "SELECT v.FileValue FROM __APP__.DocumentVersion v JOIN __APP__.Document d ON d.DocumentId=v.DocumentId WHERE d.RecordId=1 AND d.DocumentId=1 AND d.FileName=@name AND d.Withdrawn=0 ORDER BY v.VersionNo" @{name=$name}
  if($rows.Rows.Count -ne 2 -or $digests.Count -ne 2){throw 'Expected two real versions.'}
  $texts=@()
  for($idx=0;$idx -lt 2;$idx++){
   [xml]$doc=$rows.Rows[$idx].FileValue
   $bytes=[Convert]::FromBase64String($doc.file.content)
   $text=[Text.Encoding]::UTF8.GetString($bytes)
   $expected=@('Receipt ','Revised receipt ')[$idx]+$run.id+[char]10
   if($text -cne $expected -or $doc.file.name -cne $name -or $digests[$idx].bytes -ne $bytes.Length -or
    $digests[$idx].sha256 -ne [Convert]::ToHexString([Security.Cryptography.SHA256]::HashData($bytes))){throw 'Stored and downloaded synthetic versions differ.'}
   $texts+=$text
  }
  $one=$texts[0];$two=$texts[1]
 }finally{$db.Dispose()}
}
Set-StrictMode -Version Latest
function Expect-Rejection([scriptblock]$attempt,[string]$reason){
 try{& $attempt}catch{if($_.Exception.Message -ceq $reason){return};throw}
 throw "Missing rejection: $reason"
}
function Require-Access($record,$user){
 if($user -cnotin $records[$record]){throw 'Record denied'}
 if($user -cnotin $members){throw 'Repository denied'}
}
function Save-External($record,$user,[guid]$operation,[string]$content,[string]$id='',[int]$expected=0,[switch]$LoseReply){
 Require-Access $record $user
 $digest=[Convert]::ToHexString([Security.Cryptography.SHA256]::HashData([Text.Encoding]::UTF8.GetBytes($content)))
 $key="$record/$user/$id/$expected/$digest"
 if($operations.ContainsKey($operation)){
  $prior=$operations[$operation]
  if($prior.key -cne $key){throw 'Conflicting operation'}
  $item=$repository[$prior.id]
  if(!$item -or $item.version -ne $prior.version){throw 'Superseded'}
 }else{
  if($id){
   $item=$repository[$id]
   if(!$item -or $item.record -ne $record){throw 'Foreign item'}
   if($item.version -ne $expected){throw 'Stale version'}
  }else{
   $id=[guid]::NewGuid().ToString()
   $item=@{id=$id;record=$record;version=0;name=$name}
  }
  $item.version++
  $item.bytes=[Text.Encoding]::UTF8.GetBytes($content)
  $repository[$id]=$item
  $operations[$operation]=@{key=$key;id=$id;version=$item.version}
 }
 if($LoseReply){throw 'Timeout'}
 $links[$item.id]=@{record=$record;repository=$provider;externalId=$item.id;versionToken=$item.version;operationId=$operation;name=$item.name}
 $item.id
}
function Read-External($record,$user,$id){
 Require-Access $record $user
 $item=$repository[$id]
 if(!$item -or $item.record -ne $record -or !$links.ContainsKey($id) -or $links[$id].record -ne $record){throw 'Foreign item'}
 if($item.version -ne $links[$id].versionToken){throw 'Refresh required'}
 [Text.Encoding]::UTF8.GetString($item.bytes)
}
function Check-Host([uri]$origin){
 if($origin.Scheme -cne 'https' -or $origin.UserInfo -or $origin.GetLeftPart([UriPartial]::Authority) -cne $allowed){throw 'Host denied'}
}
foreach($provider in 'sharepoint','custom'){
 $repository=@{};$links=@{};$operations=@{}
 $records=@{1=@('Alice');2=@('Bob')};$members=@('Alice','Bob')
 $operation=[guid]::NewGuid()
 Expect-Rejection {Save-External 1 Alice $operation $one -LoseReply} Timeout
 if($links.Count -or $repository.Count -ne 1){throw 'Timeout state'}
 $id=Save-External 1 Alice $operation $one
 if((Read-External 1 Alice $id) -cne $one -or $repository.Count -ne 1 -or $links[$id].ContainsKey('bytes')){throw 'Reconciliation failed'}
 Expect-Rejection {Save-External 1 Alice $operation 'other'} 'Conflicting operation'
 Expect-Rejection {Read-External 1 Bob $id} 'Record denied'
 Expect-Rejection {Read-External 2 Bob $id} 'Foreign item'
 Expect-Rejection {Save-External 2 Bob ([guid]::NewGuid()) 'other' $id 1} 'Foreign item'
 $versionOperation=[guid]::NewGuid()
 $updated=Save-External 1 Alice $versionOperation $two $id 1
 if($updated -ne $id -or (Read-External 1 Alice $id) -cne $two){throw 'Version change failed'}
 Expect-Rejection {Save-External 1 Alice ([guid]::NewGuid()) 'third' $id 1} 'Stale version'
 Expect-Rejection {Save-External 1 Alice $operation $one} 'Superseded'
 $originalName=$name;$name='Renamed.txt';$repository[$id].name=$name
 if((Read-External 1 Alice $id) -cne $two -or $repository[$id].id -cne $links[$id].externalId){throw 'Rename changed identity'}
 $other=Save-External 1 Alice ([guid]::NewGuid()) $one
 if($other -eq $id -or (Read-External 1 Alice $other) -cne $one -or (Read-External 1 Alice $id) -cne $two){throw 'Filename collision'}
 $name=$originalName
 $members=@('Bob')
 Expect-Rejection {Read-External 1 Alice $id} 'Repository denied'
 Expect-Rejection {Save-External 1 Alice $versionOperation $two $id 1} 'Repository denied'
 $members+=@('Alice')
 $records[1]=@()
 Expect-Rejection {Save-External 1 Alice $operation $one} 'Record denied'
 $allowed="https://$provider.example.test"
 Check-Host "$allowed/intranet"
 Expect-Rejection {Check-Host "$allowed.invalid/"} 'Host denied'
 Expect-Rejection {Check-Host "$allowed@other.example.test/"} 'Host denied'
 Expect-Rejection {Check-Host "$allowed`:8443/"} 'Host denied'
 $providers+=@([ordered]@{provider=$provider;mode='simulation';lostReplyReconciled=$true;version=2;distinctItems=$repository.Count
    rejects=@('conflicting request','foreign item','stale version','superseded reply','repository revocation','record revocation','untrusted host')})
 "PASS simulated $provider repository, replay, version, revocation and host origin"
}
if($Receipt){
 [ordered]@{code=$code;scenario=$run.id;mode='simulation';checkedUtc=[datetime]::UtcNow.ToString('o')
   realVersionsCompared=2;providers=$providers;externalRequests=0
 }|ConvertTo-Json -Depth 12|Out-File -LiteralPath $Receipt -Encoding utf8 -NoClobber
}
