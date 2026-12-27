# Dot-source. Finds approver roles that cannot open their task list or their task Form.
# K2 refuses a Form when the person lacks Execute on the Form or on any View it shows.
function Get-K2TaskAccessIssue($Policy,[string]$Directory){
    $allow=@{}
    foreach($t in $Policy.targets){if($t.kind -in 'Form','View'){$allow[$t.name]=@($t.roles)}}
    $forms=@();$tasks=@()
    foreach($file in Get-ChildItem -LiteralPath $Directory -Filter *.json -File){
        try{$doc=Get-Content -LiteralPath $file.FullName -Raw -Encoding UTF8|ConvertFrom-Json}catch{continue}
        if($doc.application.solutionCode -ceq $Policy.code){$forms+=@($doc.application.forms|Where-Object {$_})}
        foreach($step in $doc.workflow.smartBoxFlow.steps){if($step.task){$tasks+=$step.task}}
        if($doc.workflow.userTask){$tasks+=$doc.workflow.userTask}
    }
    function Test-Open($form,$role){
        foreach($name in @($form.name)+@($form.views|Where-Object {$_})){
            if($allow.ContainsKey($name) -and $role -cnotin $allow[$name]){return $name}
        }
    }
    $lists=@($forms|Where-Object {@($_.tabs|Where-Object worklist).Count})
    $prefix='$role:'+$Policy.code+'.'
    $seen=@{}
    foreach($task in $tasks){
        foreach($who in $task.assignees){
            if(!"$who".StartsWith($prefix)){continue}
            $role="$who".Substring($prefix.Length)
            $target=$forms|Where-Object {$task.formUrl -and "$($task.formUrl)/" -match ('/Form/'+[regex]::Escape($_.name)+'[/?]')}|Select-Object -First 1
            if($target){
                $block=Test-Open $target $role
                if($block){"$role cannot open the task Form $($target.name). Give the role $block."}
            }
            if($seen[$role] -or !$lists.Count){continue}
            $seen[$role]=$true
            $blocked=@(foreach($form in $lists){$block=Test-Open $form $role;if($block){"$($form.name) (blocked by $block)"}})
            if($blocked.Count -eq $lists.Count){"$role receives tasks but cannot open a page with the task list: $($blocked -join ', '). Give the role that Form and every View on it, or put the task list on its own Form."}
        }
    }
}
