# The native Start View has one session/navigation row above the work actions.
# Keep the same page keys for links, Forms and the walkthrough. Manager access
# also requires K2 Execute on the target and a trusted check on every mutation.
$pagesByKey=[ordered]@{}
if($expense -and $spec.spendingReport){
 $pagesByKey.Insights=@{caption='Spending report';gate=$null}
}
if($spec.applicationDesign.capabilities -contains 'timeline' -or $spec.applicationDesign.capabilities -contains 'gantt'){
 $pagesByKey.Schedule=@{caption='Stage deadlines';gate=$null}
}
if(!$expense){
 $pagesByKey.Setup=@{caption='Settings';gate='CanManage'}
}
