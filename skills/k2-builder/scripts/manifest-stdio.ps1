# Private stdio adapter for k2schema.ps1. One read-only operation, no transport listener or project access.
function Invoke-K2SchemaRequest($request){
 if($request -isnot [Collections.IDictionary] -or $request['jsonrpc'] -cne '2.0' -or
    $request['method'] -isnot [string]){return @{jsonrpc='2.0';id=$null;error=@{code=-32600;message='Invalid request'}}}
 if(!$request.Contains('id')){return}
 $reply=[ordered]@{jsonrpc='2.0';id=$request['id']}
 $params=$request['params']
 switch -CaseSensitive ($request['method']){
  'initialize' {
   $protocol='2025-11-25'
   if($params -is [Collections.IDictionary] -and $params['protocolVersion'] -is [string] -and
      $params['protocolVersion'] -cin '2024-11-05','2025-03-26','2025-06-18','2025-11-25'){
    $protocol=$params['protocolVersion']
   }
   $reply.result=@{protocolVersion=$protocol;capabilities=@{tools=@{listChanged=$false}}
    serverInfo=@{name='k2schema';version='1.2.0'}}
  }
  'ping' {$reply.result=@{}}
  'tools/list' {
   $reply.result=@{tools=@(@{
    name='lookup'
    description="Look up K2 CLI manifest fields. Omit at for root, use types for a model index, or group up to $maxPaths related paths with commas. No file paths."
    inputSchema=@{type='object';additionalProperties=$false;required=@('cli')
     properties=@{cli=@{type='string';enum=$commands}
                  at=@{type='string';maxLength=$maxSelectorLength;description='PanelControl.kind,PanelControl.style'}}}
    annotations=@{readOnlyHint=$true;destructiveHint=$false;openWorldHint=$false;idempotentHint=$true}
   })}
  }
  'tools/call' {
   if($params -isnot [Collections.IDictionary] -or $params['name'] -cne 'lookup' -or
      $params['arguments'] -isnot [Collections.IDictionary]){
    $reply.error=@{code=-32602;message='Expected lookup arguments.'}
    break
   }
   $arg=$params['arguments']
   $failed=$true
   if($arg['cli'] -isnot [string] -or $arg['cli'] -cnotin $commands -or
      ($arg.Contains('at') -and $arg['at'] -isnot [string]) -or
      @($arg.psbase.Keys|Where-Object {$_ -cnotin 'cli','at'}).Count){
    $text='Use cli and optional at. Choose '+($commands -join ', ')+'.'
   }else{
    try{
     $results=Get-K2Lookup $arg['cli'] $arg['at']
     $text=($results|ForEach-Object {Format-K2Contract $_}) -join [Environment]::NewLine
     $failed=$false
    }catch{
     $text=$_.Exception.Message
     if($text -notmatch '^(Check the unresolved manifest selectors\.|Unknown field on |Use a type or |Install the generated |[a-zA-Z0-9_.]+ has no child fields)'){
      $text='Schema unavailable. Check the installed skill.'
     }
    }
   }
   $reply.result=@{isError=$failed;content=@(@{type='text';text=$text})}
  }
  default {$reply.error=@{code=-32601;message='Method not found'}}
 }
 $reply
}
function Start-K2SchemaStdio {
 [Console]::InputEncoding=[Text.UTF8Encoding]::new($false)
 [Console]::OutputEncoding=[Text.UTF8Encoding]::new($false)
 while($null -ne ($line=[Console]::ReadLine())){
  try{
   if($line.Length -gt 32768){throw 'Oversized request'}
   $request=ConvertFrom-Json -InputObject $line -AsHashtable -NoEnumerate -Depth 16 -DateKind String
   $answer=Invoke-K2SchemaRequest $request
  }catch{$answer=@{jsonrpc='2.0';id=$null;error=@{code=-32700;message='Invalid JSON request'}}}
  if($null -ne $answer){
   [Console]::WriteLine((ConvertTo-Json -InputObject $answer -Depth 16 -Compress))
  }
 }
}
