#requires -Version 7.2
# Local model of a repository separate from the record store. Entirely in memory.
[CmdletBinding()]
param()
$ErrorActionPreference='Stop'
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
   $item=@{id=$id;record=$record;version=0}
  }
  $item.version++
  $item.bytes=[Text.Encoding]::UTF8.GetBytes($content)
  $repository[$id]=$item
  $operations[$operation]=@{key=$key;id=$id;version=$item.version}
 }
 if($LoseReply){throw 'Timeout'}
 $links[$item.id]=@{record=$record;repository=$provider;externalId=$item.id;versionToken=$item.version;operationId=$operation}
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
 Expect-Rejection {Save-External 1 Alice $operation 'first' -LoseReply} Timeout
 if($links.Count -or $repository.Count -ne 1){throw 'Timeout state'}
 $id=Save-External 1 Alice $operation 'first'
 if((Read-External 1 Alice $id) -cne 'first' -or $repository.Count -ne 1 -or $links[$id].ContainsKey('bytes')){throw 'Reconciliation failed'}
 Expect-Rejection {Save-External 1 Alice $operation 'other'} 'Conflicting operation'
 Expect-Rejection {Read-External 1 Bob $id} 'Record denied'
 Expect-Rejection {Read-External 2 Bob $id} 'Foreign item'
 Expect-Rejection {Save-External 2 Bob ([guid]::NewGuid()) 'other' $id 1} 'Foreign item'
 $updated=Save-External 1 Alice ([guid]::NewGuid()) 'second' $id 1
 if($updated -ne $id -or (Read-External 1 Alice $id) -cne 'second'){throw 'Version change failed'}
 Expect-Rejection {Save-External 1 Alice ([guid]::NewGuid()) 'third' $id 1} 'Stale version'
 $members=@('Bob')
 Expect-Rejection {Read-External 1 Alice $id} 'Repository denied'
 $allowed="https://$provider.example.test"
 Check-Host "$allowed/intranet"
 Expect-Rejection {Check-Host "$allowed.invalid/"} 'Host denied'
 Expect-Rejection {Check-Host "$allowed@other.example.test/"} 'Host denied'
 Expect-Rejection {Check-Host "$allowed`:8443/"} 'Host denied'
 "PASS simulated $provider repository, replay, version, revocation and host origin"
}
