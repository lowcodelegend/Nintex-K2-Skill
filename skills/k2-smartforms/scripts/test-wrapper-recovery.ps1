# Offline. Runs the real wrapper against a stub executable in both PowerShell editions.
[CmdletBinding()]
param([switch]$KeepFiles)
$ErrorActionPreference='Stop'
$dir=Join-Path ([IO.Path]::GetTempPath()) ("k2forms-wrapper-"+[guid]::NewGuid().ToString('N'))
$bin="$dir/k2-smartforms/tool/K2SmartFormsCli/bin/Release"
[void][IO.Directory]::CreateDirectory($bin)
[void][IO.Directory]::CreateDirectory("$dir/k2-smartforms/scripts")
try{
 Copy-Item -LiteralPath "$PSScriptRoot/k2forms.ps1" -Destination "$dir/k2-smartforms/scripts"
 $source=@'
using System;using System.IO;
static class Stub{static int Main(string[] a){
 var log=Environment.GetEnvironmentVariable("K2_STUB_LOG");
 File.AppendAllText(log,string.Join(" ",a)+"\n");
 Console.WriteLine("View: delete ZZZ.Entry");
 if(Array.IndexOf(a,"--resume")>=0){Console.WriteLine("Recovered");return 0;}
 if(Environment.GetEnvironmentVariable("K2_STUB_MODE")=="ok")return 0;
 Console.Error.WriteLine(Environment.GetEnvironmentVariable("K2_STUB_MODE")=="recover"
  ?"ERROR: REPLACEMENT RECOVERY REQUIRED: 2 artifacts":"ERROR: Something else");
 return 3;}}
'@
 [IO.File]::WriteAllText("$dir/stub.cs",$source)
 & "$env:WINDIR/Microsoft.NET/Framework64/v4.0.30319/csc.exe" /nologo "/out:$([IO.Path]::GetFullPath("$bin/k2forms.exe"))" ([IO.Path]::GetFullPath("$dir/stub.cs"))
 if($LASTEXITCODE){throw 'Could not compile the stub.'}
 $editions=@('powershell.exe')
 if(Get-Command pwsh -ErrorAction SilentlyContinue){$editions+='pwsh'}
 # mode, expected exit code, expected calls, text that must appear, text that must not
 $cases=@(
  @{mode='recover';code=0;calls=2;has='Recovered';lacks='NativeCommandError'},
  @{mode='other';code=3;calls=1;has='ERROR: Something else';lacks='NativeCommandError'},
  @{mode='ok';code=0;calls=1;has='View: delete';lacks='ERROR'}
 )
 foreach($shell in $editions){
  foreach($case in $cases){
   $env:K2_STUB_MODE=$case.mode;$env:K2_STUB_LOG="$dir/$shell-$($case.mode).log"
   $ErrorActionPreference='Continue'
   $text=(& $shell -NoProfile -NonInteractive -Command "& '$dir/k2-smartforms/scripts/k2forms.ps1' deploy --confirm; exit `$LASTEXITCODE" 2>&1|ForEach-Object {[string]$_}) -join "`n"
   $code=$LASTEXITCODE
   $ErrorActionPreference='Stop'
   $calls=@(Get-Content -LiteralPath $env:K2_STUB_LOG).Count
   if($code -ne $case.code -or $calls -ne $case.calls -or $text -notmatch $case.has -or $text -match $case.lacks){
    throw "$shell $($case.mode): exit $code, $calls call(s). $text"
   }
  }
 }
 $global:LASTEXITCODE=0
 "Wrapper recovery passed in $($editions -join ' and ')."
}finally{
 Remove-Item Env:K2_STUB_MODE,Env:K2_STUB_LOG -ErrorAction SilentlyContinue
 if(!$KeepFiles){Remove-Item -LiteralPath $dir -Recurse -Force -ErrorAction SilentlyContinue}
}
