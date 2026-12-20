#requires -Version 7.2
# Verify the exact carrier archive, its three profile URLs and optional public readback.
[CmdletBinding()]
param([Parameter(Mandatory)][string]$Profile,[Parameter(Mandatory)][ValidatePattern('^[A-Z]{3,4}$')][string]$Code,
 [string]$RuntimeBaseUrl)
$ErrorActionPreference='Stop'
$style=Get-Content -LiteralPath $Profile -Raw -Encoding utf8|ConvertFrom-Json
$base=Split-Path (Resolve-Path -LiteralPath $Profile).Path
$tools=(Resolve-Path "$PSScriptRoot/../../k2-smartforms-web-components/scripts").Path
$expected=& python.exe -I -B -S -X utf8 "$tools/profile_assets.py" verify $Code $base
if($LASTEXITCODE){throw 'Check the reviewed profile sources and the original ZIP.'}
$meta=$expected|ConvertFrom-Json
if($style.styleProfile.systemName -cne "$Code.Workspace" -or $style.styleProfile.displayName -cne "$Code.Workspace" -or
 $style.packaged.tag -cne $meta.tag -or $style.packaged.package -cne $meta.package -or $style.packaged.sha256 -cne $meta.sha256 -or
 $style.hosting.enabled -isnot [bool] -or $style.hosting.enabled -or $style.hosting.configureIis -isnot [bool] -or $style.hosting.configureIis -or
 $style.hosting.physicalPath -or $style.hosting.virtualPath -or $style.hosting.baseUrl -or $style.hosting.additionalFiles.Count -or
 $style.verification.verifyHttp -isnot [bool] -or $style.verification.verifyHttp -or
 $style.verification.requireDesignerIsolation -isnot [bool] -or !$style.verification.requireDesignerIsolation -or
 $style.verification.requireHttps -isnot [bool] -or !$style.verification.requireHttps -or
 $style.styleProfile.files.Count -ne 3 -or $meta.files.Count -ne 3){throw 'Unexpected packaged Style Profile contract.'}
for($i=0;$i -lt $meta.files.Count;$i++){
 $item=$style.styleProfile.files[$i]
 foreach($key in 'source','type','url','target'){
  if($item.$key -isnot [string] -or $item.$key -cne $meta.files[$i].$key){throw "Check the $key of profile file $i."}
 }
}
$verified=@()
if($RuntimeBaseUrl){
 $runtime=[uri]$RuntimeBaseUrl
 if(!$runtime.IsAbsoluteUri -or $runtime.Scheme -cne 'https' -or $runtime.AbsolutePath -cnotmatch '^/Runtime/?$' -or
    $runtime.UserInfo -or $runtime.Query -or $runtime.Fragment){throw 'Expected the plain HTTPS Runtime base.'}
 $handler=[Net.Http.HttpClientHandler]::new()
 $handler.AllowAutoRedirect=$false
 $handler.UseCookies=$false
 $handler.AutomaticDecompression=[Net.DecompressionMethods]::All
 $client=[Net.Http.HttpClient]::new($handler)
 $client.Timeout=[timespan]::FromSeconds(20)
 $client.MaxResponseContentBufferSize=16MB
 try{
  foreach($file in $meta.files){
   $url=[uri]::new($runtime,$file.url)
   $local=[IO.File]::ReadAllBytes((Join-Path $base $file.source))
   $res=$client.GetAsync($url).GetAwaiter().GetResult()
   try{
    $media=$res.Content.Headers.ContentType.MediaType
    if([int]$res.StatusCode -ne 200 -or ($file.type -eq 'css' -and $media -ne 'text/css') -or
       ($file.type -eq 'js' -and $media -notin 'application/javascript','text/javascript')){throw "Unexpected resource response $($file.target)."}
    $bytes=$res.Content.ReadAsByteArrayAsync().GetAwaiter().GetResult()
    # The local K2 handler appends exactly one CRLF to each declared file.
    $end=$bytes.Length-$local.Length
    if($end -notin 0,2 -or ($end -eq 2 -and ($bytes[-2] -ne 13 -or $bytes[-1] -ne 10))){throw "Unexpected file length or terminator $($file.target)."}
    $sha=[Security.Cryptography.SHA256]::Create()
    try{
     $hash=[Convert]::ToHexString($sha.ComputeHash($bytes,0,$local.Length))
     if($hash -cne [Convert]::ToHexString($sha.ComputeHash($local))){throw "Different bytes for $($file.target)."}
    }finally{$sha.Dispose()}
    $verified+=[pscustomobject]@{file=$file.target;sha256=$hash;mime=$media;status=200;trailingCRLF=($end -eq 2)}
   }finally{$res.Dispose()}
  }
 }finally{$client.Dispose()}
}
[pscustomobject]@{tag=$meta.tag;sha256=$meta.sha256;files=$meta.files;responses=$verified}
