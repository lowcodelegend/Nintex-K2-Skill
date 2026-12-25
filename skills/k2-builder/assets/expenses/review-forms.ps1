# The approval matrix is an admin destination with separate Form, View and SmartBox grants.
Add-List Matrix 'Approval matrix' Policy @('Category','ManagerRule','FinanceFrom') 'PolicyAdmins' -compact -labels @{ManagerRule='Manager';FinanceFrom="Finance from ($units)"}
Add-Panel Limits 'Change a category limit' Policy @(
 New-Row (New-Field lblScope Label "Every claim goes to a manager. Any category can trigger Finance before the $units $($spec.financeFrom) overall limit. Zero means always. Select a row to edit.")
 New-Row (New-Field lblCategory DataLabel 'Category' dlbChosen) (New-Field txtNewLimit TextBox "Finance from ($units)" dlbChosen)
 New-Row (New-Field txtReason TextBox 'Why is the limit changing?' dlbChosen)
 New-Row (New-Button Back 'Back to home' '' quietaction) (New-Button SaveLimit 'Save limit' dlbChosen mainaction)
 New-Row (New-Field lblChange DataLabel 'Policy')
) 'dlbBefore' 'dlbChosen' 'PolicyAdmins'
Add-Panel Rationale 'When changes apply' Change @(
 New-Row (New-Field lblVersion Label 'Changes apply to new claims. Claims already submitted keep their original limits, including when a claimant replies with corrections.')
) -users PolicyAdmins
Add-List Changes 'Change history' Change @('ChangeId','Category','BeforeLimit','AfterLimit','Reason') PolicyAdmins -labels @{ChangeId='Change';BeforeLimit='Previous';AfterLimit='New'}
Add-Rule Init -sets @{dlbChosen='#false';lblChange='#Select a row to change the Finance limit.'}
Add-Rule btnBack -go Home
Add-Rule "$code.Matrix" -sets @{lblCategory='@Category';txtNewLimit='@FinanceFrom';dlbBefore='@FinanceFrom';dlbChosen='#true';txtReason='#';lblChange='#Changes affect future submissions.'}
Add-Rule btnSaveLimit -steps @(
 New-Step Limits $methods.edit @{Category='lblCategory';FinanceFrom='txtNewLimit';Reason='txtReason';ManagerRule='#Always'}
 New-Step Rationale $methods.add @{Category='lblCategory';BeforeLimit='dlbBefore';AfterLimit='txtNewLimit';Reason='txtReason'}
) -required 'lblCategory txtNewLimit txtReason' -message 'Select a row, enter a limit and give a reason.' -sets @{dlbChosen='#false';lblChange='#Approval rule saved.'} -refresh @{"$code.Matrix"='';"$code.Changes"=''}
Add-Form Setup @('Application Header','Matrix','Limits','Rationale','Changes') PolicyAdmins Limits
Add-List Payments 'Local payment register' Posting @('ClaimId','CompletedOn','Total','Net','VAT','DueOn','FileName') Finance -labels @{ClaimId='Reference';CompletedOn='Completed';DueOn='Due on'}
Add-Panel FinanceDesk 'Review work' Review @(
 New-Row (New-Button Register 'Payment register' '' quietaction)
) -users Finance
Add-Rule Init -refresh @{"$code.History"=''}
Add-Rule btnRegister -go Reconcile
Add-Form Desk @() 'Managers Finance' Filters @(
 New-Tab History @('Application Header','FinanceDesk','Status','Status totals','Filters','History')
 New-Worklist
 New-Tab About @('Guide')
)
Add-Form Reconcile @('Application Header','Payments') Finance ''
Add-Panel Overview 'Submitted claim' Review @(
 New-Row (New-Field outPurpose DataLabel 'Purpose') (New-Field outCostCentre DataLabel 'Cost centre')
 New-Row (New-Field outTotal DataLabel "Claim total ($units)") (New-Field outBasis DataLabel 'Finance rule') (New-Field outStage DataLabel 'Stage')
 New-Row (New-Field outDue DataLabel 'Review due')
) 'dlbWorkflowWork dlbRound dlbSelectedLine' -users 'Managers Finance Claimants'
Add-List Submitted 'Submitted items' Entry @('EntryId','RoundId','LineId','Category','Description','ExpenseDate','Amount') 'Managers Finance Claimants' -hidden @('EntryId','RoundId') -filtered -labels @{ExpenseDate='Date';LineId='No.';Category='Type';Description='Item';Amount=$units}
Add-Panel Document 'Receipt' Entry @(
 New-Row (New-Field lblInstruction Label $(if($spec.requireDocument){'Select a submitted item above to open its saved receipt.'}else{'Select a submitted item above. If it has a receipt, the file opens here.'}))
 New-Row (New-Field outReceipt DataLabel 'Receipt number' dlbFile) (New-Field filCopy FilePostBack 'Receipt file' dlbFile)
) '' 'dlbFile' 'Managers Finance Claimants'
Add-List Questions 'Reviewer questions' Question @('QuestionId','ClaimId','LineId','Stage','Body') 'Managers Finance Claimants' -hidden @('QuestionId','ClaimId') -filtered -labels @{LineId='Receipt';Body='Question'}
Add-List Replies 'Claimant replies' Reply @('ReplyId','ClaimId','Body') 'Managers Finance Claimants' -hidden @('ClaimId') -filtered -labels @{ReplyId='Reply';Body='Response'}
Add-Panel Decision 'Review' Question @(
 New-Row (New-Field txtQuestion TextBox 'Question about the selected receipt' dlbAction)
 New-Row (New-Button Decline 'Decline' dlbAction destructiveaction) (New-Button Query 'Ask for a correction' dlbAction) (New-Button Approve 'Approve' dlbAction mainaction)
 New-Row (New-Field lblDecision DataLabel 'Task')
) '' 'dlbAction' 'Managers Finance'
Add-Panel Response 'Answer the reviewer' Reply @(
 New-Row (New-Field lblHow Label 'Open your saved trip in Home to amend an item. Return here and explain your changes. A reply starts a new review round.')
 New-Row (New-Field txtReply TextBox 'Your reply' dlbAction)
 New-Row (New-Button Withdraw 'Withdraw claim' dlbAction destructiveaction) (New-Button Respond 'Send back to manager' dlbAction mainaction)
 New-Row (New-Field lblDecision DataLabel 'Task')
) '' 'dlbAction' Claimants
$slot=0
foreach($page in 'Manager','Finance','Correction'){
 $slot++
 $action=if($page -eq 'Correction'){'Response'}else{'Decision'}
 $role=(@{Manager='Managers';Finance='Finance';Correction='Claimants'})[$page]
 $read=@{Purpose='outPurpose';CostCentre='outCostCentre';Total='outTotal';RoundId='dlbRound';Basis='outBasis';Stage='outStage';ReviewBy='outDue'}
 $lists=@{"$code.Submitted"='RoundId=dlbRound';"$code.Questions"='ClaimId=dlbWorkflowWork';"$code.Replies"='ClaimId=dlbWorkflowWork'}
 Add-Rule Init -steps @((New-Step Overview $methods.open @{ClaimId='dlbWorkflowWork'} $read)) -refresh $lists -sets @{dlbFile='#false';dlbAction='#true';lblDecision='#Awaiting your response.'}
 Add-Rule "$code.Submitted" -steps @((New-Step Document $methods.open @{EntryId='@EntryId'} @{Receipt='filCopy';LineId='outReceipt'})) -sets @{dlbFile='#true';dlbSelectedLine='@LineId'}
 $done=@{dlbAction='#false';lblDecision='#Sent to K2. You can close this task.'}
 $related=@{RoundId='dlbRound';ClaimId='dlbWorkflowWork'}
 if($action -eq 'Response'){
  Add-Rule btnRespond -steps @((New-Step Response $methods.add ($related+@{Body='txtReply'}))) -decision Respond -required 'dlbWorkflowWork txtReply' -message 'Explain what changed before replying.' -sets $done
  Add-Rule btnWithdraw -decision Withdraw -sets $done
 }else{
  Add-Rule btnQuery -steps @((New-Step Decision $methods.add ($related+@{Body='txtQuestion';Stage=('#'+$page);LineId='dlbSelectedLine'}))) -decision Query -required 'dlbWorkflowWork dlbSelectedLine txtQuestion' -message 'Select the receipt and enter a question.' -sets $done
  Add-Rule btnApprove -decision Approve -sets $done
  Add-Rule btnDecline -decision Decline -sets $done
 }
 Add-Form $page @('Application Header','Overview','Submitted','Document','Questions','Replies',$action) $role Overview @() "Task $slot"
}
