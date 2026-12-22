#requires -Version 7.5
# Parse the reader, never dot-source it. Emit only literal input member names.
param([Parameter(Mandatory)][string]$Path)
$ErrorActionPreference='Stop'
$tokens=$null
$errors=$null
$ast=[System.Management.Automation.Language.Parser]::ParseFile($Path,[ref]$tokens,[ref]$errors)
if($errors.Count){throw "Cannot inspect $Path at line $($errors[0].Extent.StartLineNumber)."}
$reads=foreach($node in $ast.FindAll({param($n)
    $n -is [Management.Automation.Language.CommandAst] -or
    ($n -is [Management.Automation.Language.MemberExpressionAst] -and
     $n -isnot [Management.Automation.Language.InvokeMemberExpressionAst])
},$true)){
    if($node -is [Management.Automation.Language.CommandAst]){
        if($node.GetCommandName() -notin 'Get-OptionalValue','Get-PropertyValue'){continue}
        $parts=$node.CommandElements
        if($parts.Count -lt 3){continue}
        $kind='get'
        $target=$parts[1]
        $member=$parts[2]
    }else{
        $kind='members'
        $target=$node.Expression
        $member=$node.Member
    }
    if($member -isnot [Management.Automation.Language.StringConstantExpressionAst]){continue}
    if($kind -eq 'members' -and $member.Value -in 'PSObject','PSBase','Count','Length'){continue}
    if($target.Extent.Text -notmatch '^\$([A-Za-z][A-Za-z0-9_.]*)$'){continue}
    [ordered]@{kind=$kind;variable=$Matches[1];field=$member.Value;line=$node.Extent.StartLineNumber}
}
ConvertTo-Json -InputObject @($reads) -Compress -EscapeHandling EscapeNonAscii
