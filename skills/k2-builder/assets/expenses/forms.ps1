# Native Modern shell. Each Form owns its steps and reuses the appropriate list Views.
$header="$code.Application Header"
$views=@(@{name=$header;type='capture';smartObject=$code+'_Review';properties=@('Purpose');projectTitle=$spec.title;methods=@();options=@()})
$forms=@()
$titles=@{}
$permissions=@{}
$everyone=@('Claimants','Managers','Finance','PolicyAdmins')
$permissions[$header]=$everyone
$units=$spec.currency
function New-Field($key,$kind,$label,$visible,$style){
 $c=[ordered]@{name=$key;kind=$kind;label=$label}
 if($kind -notin 'Label','DataLabel'){$c.accessibleName=$label}
 if($visible){$c.visibleWhen=$visible}
 if($style){$c.style=$style}
 if($kind -eq 'TextBox'){$c.maxLength=if($key -in 'txtAmount','txtNewLimit'){11}elseif($key -eq 'txtExpenseDate'){10}else{200}}
 if($kind -eq 'DropDown'){$c.choices=@($matrix.rows.category)}
 if($kind -eq 'FilePostBack'){
  $c.readOnly=$true
 }
 $c
}
function New-Button($id,$title,$show,$style){New-Field ('btn'+$id) Button $title $show $style}
function New-Row { @{cells=@($args)} }
function Add-Panel($id,$title,$source,$rows,[string]$text='',[string]$flags='',[string]$users='Claimants'){
 $v="$code.$id"
 $hidden=@(foreach($n in $text.Split(' ')){if($n){@{name=$n;dataType='Text'}}})
 $hidden+=@(foreach($n in $flags.Split(' ')){if($n){@{name=$n;dataType='Boolean'}}})
 $script:views+=@{name=$v;type='capture';smartObject=$code+'_'+$source;properties=$properties[$source];methods=@();options=@()
  responsive=$true;semanticButtons=$true;commandPanel=@{method=$methods.open;rows=@($rows)};hiddenVariables=$hidden}
 $script:titles[$v]=$title
 $script:permissions[$v]=@($users.Split(' '))
}
function Add-List($id,$title,$source,[string[]]$fields,[string]$users='Claimants',[string[]]$hidden=@(),[switch]$filtered,[switch]$query,[switch]$compact,[hashtable]$labels=@{}){
 $v="$code.$id"
 $item=[ordered]@{name=$v;type='list';smartObject=$code+'_'+$source;properties=$fields;methods=@();options=@('toolbar')
 defaultListMethod=if($query){'List'}else{$methods.list};formDrivenList=[bool]$filtered
 listSettings=@{multiSelect=$false;filtering=$false;paging=(!$compact);toolbarLabel=$title}}
 if($query -and $filtered){$item.formListParameter='ClaimKey'}
 if(!$compact){$item.listSettings.pageSize=10}
 if($hidden.Count){$item.selectionOnly=$hidden}
 if($labels.Count){$item.propertyLabels=$labels}
 $script:views+=@($item)
 $script:titles[$v]=$title
 $script:permissions[$v]=@($users.Split(' '))
}
function New-Step($id,$method,$map,$outputs=@{},$sets=@{}){
 $step=@{view="$code.$id";method=$method;inputs=$map}
 if($outputs.Count){$step.outputs=$outputs}
 if($sets.Count){$step.transfers=$sets}
 $step
}
$rules=@()
function Add-Rule([string]$on,[object[]]$steps=@(),[hashtable]$sets=@{},[hashtable]$refresh=@{},[string]$required,[string]$message,
 [string]$tab,[string]$go,[switch]$start,[string]$decision){
 $r=[ordered]@{source=$on;steps=@($steps);transfers=$sets;refresh=$refresh}
 if($required){$r.required=@($required.Split(' '));$r.guidance=$message}
 if($tab){$r.showTab=$tab}
 if($go){$r.navigate="$code.$go"}
 if($start){$r.start=$true}
 if($decision){$r.confirm=$true;$r.decision=$decision}
 $script:rules+=@($r)
}
function New-Tab($label,[string[]]$items){@{name=$label;views=@($items|ForEach-Object {"$code.$_"})}}
function New-Worklist {
 @{name='Tasks';views=@();worklist=@{processFolder=$folder;rows=20;refreshIntervalSeconds=300;openTaskInNewWindow=$true;showToolbar=$true;enableSearch=$true;actions=@('viewWorkflow','release')}}
}
function Add-Form($id,[string[]]$members,[string]$users,$anchor,[array]$tabs=@(),[string]$activity){
 $formName="$code.$id"
 $ui=@{name=$formName;views=@($members|ForEach-Object {"$code.$_"});options=@('no-tabs');viewTitles=@{};viewSettings=@{};untitledViews=@{};behaviors=@()
  preFill=@{enabled=$false;disabledReason='Start with real input and a fresh claim reference.'}}
 if($tabs.Count){$ui.tabs=$tabs;$ui.views=@($tabs.views|Where-Object {$_});$ui.options=@()}
 foreach($view in $ui.views){
  $v=$views|Where-Object name -ceq $view
  if(!$v){throw "Unknown expense View $view"}
  if($view -eq $header -or $v.charts -or $v.listSettings.toolbarLabel){
   $ui.untitledViews[$view]='The control or toolbar provides its own heading.'
  }else{$ui.viewTitles[$view]=$titles[$view]}
  $ui.viewSettings[$view]=@{collapsible=$false}
 }
 if($ui.views -contains "$code.Status"){
  $drill=@(@{view="$code.History";method=$methods.list;fields=@{Status='Status'}})
  $ui.connections=@(@{source="$code.Status totals";event='ListClick';actions=$drill},@{source="$code.Status";event='ChartClick';chart='chtStatus';actions=$drill})
  Add-Rule btnResetHistory -refresh @{"$code.History"='';"$code.Status totals"='';"$code.Status"='chart:chtStatus'}
 }
 if($anchor){
  $flow=@{smartBox=$true;view="$code.$anchor";process=$process;outputs=@{};rules=@($script:rules)}
  if($activity){$flow.task=$true;$flow.activity=$activity}
  if($id -eq 'Home'){$flow.outputs=@{LaunchTicket='dlbClaimKey';RecordKey='dlbClaimKey';FolioText='txtPurpose'}}
  $ui.commandFlow=$flow
 }
 $script:rules=@()
 $script:forms+=@($ui)
 $script:permissions[$formName]=@($users.Split(' '))
}

Add-Panel Welcome 'My expenses' Review @(
 New-Row (New-Button New 'New claim' '' mainaction) (New-Button Policy 'Approval settings' '' quietaction)
 New-Row (New-Field lblHome Label 'Open a trip below to finish a draft or correct a queried item. Once submitted, use Tasks to reply and History to check progress.')
)
Add-List Drafts 'My saved trips' Claim @('ClaimId','Purpose','CostCentre') -labels @{ClaimId='Reference';CostCentre='Cost centre'}
Add-Panel Trip 'Trip details' Claim @(
 New-Row (New-Field txtPurpose TextBox 'Purpose') (New-Field txtCostCentre TextBox 'Cost centre')
 New-Row (New-Field lblTrip DataLabel 'Claim')
) 'dlbClaimKey' 'dlbSaved dlbNew dlbCanSubmit dlbDraftOutput'
# Rows stay in the browser until a Form rule saves the trip and then its lines.
$receipt=@{property='Receipt';required=[bool]$spec.requireDocument;allowedTypes='txt,pdf,png';maxFileKiB=512}
$views+=[ordered]@{name="$code.Items";type='capture-list';smartObject=$code+'_Line';options=@('editable','toolbar')
 properties=@('LineId','ClaimId','ExpenseDate','Category','Description','Amount','Receipt');hiddenProperties=@('ClaimId');readOnlyProperties=@('LineId')
 methods=@($methods.add,$methods.edit,$methods.remove);defaultListMethod=$methods.list
 lookupControls=@(@{property='Category';lookup='Expense category';allowEmptySelection=$true})
 propertyLabels=@{LineId='No.';ExpenseDate='Date';Category='Type';Description='Item';Amount="Amount ($units)";Receipt=$(if($spec.requireDocument){'Receipt'}else{'Receipt (optional)'})}
 validations=@(@{property='ExpenseDate';required=$true},@{property='Category';required=$true}
  @{property='Description';required=$true;maxLength=200;message='Describe the expense in up to 200 characters.'}
  @{property='Amount';required=$true;minimum=0;exclusiveMinimum=$true;message='Enter an amount above zero.'},$receipt)}
$titles["$code.Items"]='Expenses'
$permissions["$code.Items"]=@('Claimants')
Add-List Summary "Saved total ($units)" Preview @('Items','Total','Checks') -filtered -query -compact
Add-Panel Filing 'Submit claim' Ticket @(
 New-Row (New-Field lblSend DataLabel 'Next step')
 New-Row (New-Button CreateTrip 'Save draft' dlbNew) (New-Button SubmitNew 'Submit to manager' dlbNew mainaction)
 New-Row (New-Button SaveTrip 'Save changes' dlbSaved) (New-Button Submit 'Submit to manager' dlbCanSubmit mainaction)
)
Add-List History 'Submitted claims' Review @('ClaimId','Purpose','Total','Stage','Status','Basis') 'Claimants Managers Finance' -labels @{ClaimId='Reference';Total="Total ($units)";Basis='Finance rule'}
$views+=@{name="$code.Status";type='capture';smartObject=($code+'_ByStatus');methods=@();defaultListMethod='List';properties=@('Status','Claims');options=@()
 charts=@(@{name='chtStatus';title='Claims by status';type='column';categoryProperty='Status';valueProperty='Claims';height=240;showLabels=$true;emptyState='No claims submitted.'})}
$permissions["$code.Status"]=@('Claimants','Finance','Managers')
Add-List 'Status totals' 'Filter by status' ByStatus @('Status','Claims') 'Claimants Managers Finance' -compact -query
Add-Panel Filters 'Claim history' Review @(
 New-Row (New-Button ResetHistory 'Show all and refresh' '' quietaction)
) -users 'Claimants Managers Finance'
Add-Panel Guide 'How claims are reviewed' Review @(
 New-Row (New-Field lblIntro Label "The pilot counts working days from the day after assignment, Monday to Friday. Enter a trip and add its expenses. Submit it straight away, or save a draft and finish later. $(if($spec.requireDocument){'Attach a receipt to every item.'}else{'Attach a receipt to an item if you have one.'}) Keep its receipt number for queries. Select an item to change or remove it.")
 New-Row (New-Field lblPolicy Label "A manager checks every claim. Finance also checks totals of $units $($spec.financeFrom) or more, or any category that reaches its own limit. Items of the same kind count together.")
 New-Row (New-Field lblQuery Label 'For a question, reopen your saved trip and correct the item. Return to Tasks to reply. Replies always go through your manager again. Withdrawal ends the claim.')
 New-Row (New-Field lblAudit Label 'History shows the last submitted version. Changes to a saved trip do not alter a claim already under review. Only Finance can see the local payment register.')
) -users 'Claimants Managers Finance'
$reset=@{dlbCanSubmit='#false';dlbDraftOutput='#false';dlbClaimKey='#';txtPurpose='#';txtCostCentre='#';dlbNew='#true';dlbSaved='#false'
 lblTrip='#New trip';lblSend='#Add your expenses, then submit. Save a draft if you want to finish later.'}
$recordFields=@{Purpose='txtPurpose';CostCentre='txtCostCentre'}
$recordKey=@{ClaimId='dlbClaimKey'}
$noTotal=@{"$code.Summary"='ClaimKey=#0'}
$saved=@{"$code.Summary"='ClaimKey=dlbClaimKey';"$code.Drafts"=''}
$emptyLines=New-Step Items LoadLines @{ClaimId='#0'}
$loadLines=New-Step Items LoadLines $recordKey
$saveLines=New-Step Items SaveLines $recordKey
# Once the trip exists, later clicks must update it. Switch the buttons before any line can fail.
$createTrip=New-Step Trip $methods.add ($recordFields+@{CanSubmit='#true'}) $recordKey @{dlbNew='#false';dlbSaved='#true';dlbCanSubmit='#true';lblTrip='dlbClaimKey'
 lblSend='#Trip saved, but an expense was not. Correct it, then save or submit again.'}
$updateTrip=New-Step Trip $methods.edit ($recordFields+$recordKey+@{CanSubmit='dlbCanSubmit'})
# Lock and ticket follow the lines. The workflow starts last and checks every saved line itself.
$file=@((New-Step Trip $methods.edit ($recordFields+$recordKey+@{CanSubmit='#false'})),(New-Step Filing $methods.add ($recordKey+@{Purpose='txtPurpose'})))
$sent=@{dlbCanSubmit='#false';dlbSaved='#false';lblSend='#Sent for review. Check History or Tasks for updates.'}
$draftNote='#Draft saved. Check the total, then submit when you are ready.'
$needTrip='Enter a purpose and cost centre.'
Add-Rule Init -steps $emptyLines -sets $reset -refresh $noTotal
Add-Rule btnNew -steps $emptyLines -sets $reset -refresh $noTotal -tab Claim
Add-Rule btnPolicy -go Setup
Add-Rule "$code.Drafts" -steps @((New-Step Trip $methods.open @{ClaimId='@ClaimId'} ($recordFields+$recordKey+@{CanSubmit='dlbDraftOutput'})),$loadLines) -sets @{dlbCanSubmit='dlbDraftOutput';dlbNew='#false';dlbSaved='#true';lblTrip='dlbClaimKey';lblSend='#Review your receipts. Use Tasks to reply to a query on a submitted claim.'} -refresh @{"$code.Summary"='ClaimKey=dlbClaimKey'} -tab Claim
Add-Rule btnCreateTrip -steps @($createTrip,$saveLines,$loadLines) -sets @{lblSend=$draftNote} -refresh $saved -required 'txtPurpose txtCostCentre' -message $needTrip
Add-Rule btnSaveTrip -steps @($updateTrip,$saveLines,$loadLines) -sets @{lblSend='#Changes saved. Use Tasks to reply to a query on a submitted claim.'} -refresh $saved -required 'dlbClaimKey txtPurpose txtCostCentre' -message $needTrip
Add-Rule btnSubmitNew -steps (@($createTrip,$saveLines,$loadLines)+$file) -start -required 'txtPurpose txtCostCentre' -message $needTrip -sets $sent -refresh $saved
Add-Rule btnSubmit -steps (@($updateTrip,$saveLines,$loadLines)+$file) -start -required 'dlbClaimKey txtPurpose txtCostCentre' -message $needTrip -sets $sent -refresh $saved
Add-Form Home @() Claimants Trip @(
 New-Tab Home @('Application Header','Welcome','Drafts')
 New-Tab Claim @('Trip','Items','Summary','Filing')
 New-Tab History @('Status','Status totals','Filters','History')
 New-Worklist
 New-Tab About @('Guide')
)
. "$art/review-forms.ps1"
Write-Project forms @{schemaVersion=1;name=$name;dataAccessManifest='k2-data-access.json';k2=$k
 application=@{rootCategoryPath=$root;theme='Lithium';solutionCode=$code;initialization='server';debugTables=$true;checkIn=$true
 replaceExisting=$false;lookups=@(@{name='Expense category';smartObject=$code+'_Policy';method=$methods.list;valueProperty='Category';displayProperty='Category'})
  views=$views;forms=$forms};verification=@{runtimeBaseUrl=$url}}
Write-Project screens @{code=$code;grants=$permissions}
