# Stream a compact console view. Preserve success-stream text for inspection.
[CmdletBinding()]
param(
    [Parameter(ValueFromPipeline=$true)][AllowEmptyString()][string]$Line,
    [Parameter(Mandatory=$true)][string]$Log
)
begin {
    $path=$ExecutionContext.SessionState.Path.GetUnresolvedProviderPathFromPSPath($Log)
    if(Test-Path -LiteralPath $path){throw "Choose a new log path: $path"}
    $null=New-Item -ItemType File -Path $path -ErrorAction Stop
    $counts=[ordered]@{}
    $seen=@{}
}
process {
    Add-Content -LiteralPath $path -Value $Line -Encoding UTF8 -ErrorAction Stop
    if($Line -match '(?i)\b(warn(ing)?|error|fail(ed|ure)?|exception|skipped|denied|refused|blocked|pending|errata|missing|unresolved|unexpected|conflict|invalid|mismatch|partial|timeout)\b'){
        $Line
    }elseif($Line -match '^(Designer authoring hydration|View verification|Form verification|SmartObject input|SmartObject smoke test|SmartObject system-value verification|SmartObject category verification|SQL form constraint verification|SQL master-detail verification|Asset HTTP verification): OK \(' -or
            $Line -match '^(SmartObject category): placed \(' -or
            $Line -match '^(SmartObject): \S+ <= ' -or
            $Line -match '^(View|Form): deployed \(' -or
            $Line -match '^(Validation pattern): created \('){
        $key=$Matches[1]
        $counts[$key]=1+[int]$counts[$key]
    }elseif($Line -match '^Runtime route: reachable-authentication-required \(.+, HTTP 302, \d+ ms; authenticated rendering and interaction not verified\)$'){
        $counts['HTTP 302 (signed-in interaction unverified)']=1+[int]$counts['HTTP 302 (signed-in interaction unverified)']
    }elseif($Line -match '^(Pre-fill: disabled|Verified |User Task |K2 .*: OK|.* SUCCEEDED: )'){
        if(!$seen.ContainsKey($Line)){$seen[$Line]=$true;$Line}
    }else{$Line}
}
end {
    if($counts.Count){
        'Summarized lines — '+(($counts.GetEnumerator()|ForEach-Object {"$($_.Key)=$($_.Value)"}) -join ', ')
    }
    "Full output $path"
}
