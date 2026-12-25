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
  if($key -eq 'filReceipt'){$c.allowedTypes='txt,pdf,png';$c.maxFileKiB=512}
  else{$c.readOnly=$true}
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
function New-Step($id,$method,$map,$outputs=@{}){
 @{view="$code.$id";method=$method;inputs=$map;outputs=$outputs}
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
 New-Row (New-Field lblTrip DataLabel 'Claim') (New-Button SaveTrip 'Update trip' dlbSaved) (New-Button CreateTrip 'Save trip and add expenses' dlbNew mainaction)
) 'dlbClaimKey' 'dlbSaved dlbNew dlbCanSubmit dlbDraftOutput'
Add-Panel Expense 'Expense details' Line @(
 New-Row (New-Field txtExpenseDate TextBox 'Date (YYYY-MM-DD)' dlbSaved) (New-Field ddlCategory DropDown 'Category' dlbSaved)
 New-Row (New-Field txtDescription TextBox 'Description' dlbSaved) (New-Field txtAmount TextBox "Amount ($units)" dlbSaved)
 New-Row (New-Field filReceipt FilePostBack $(if($spec.requireDocument){'Receipt (PDF, PNG or TXT, up to 512 KB)'}else{'Receipt, optional (PDF, PNG or TXT, up to 512 KB)'}) dlbSaved)
 New-Row (New-Button RemoveLine 'Remove item' dlbSelected destructiveaction) (New-Button CancelLine 'Clear selection' dlbSelected quietaction) (New-Button EditLine 'Update item' dlbSelected mainaction)
 New-Row (New-Field lblLine DataLabel 'Receipt number' dlbSaved) (New-Button AddLine 'Add item' dlbAdding mainaction)
) 'dlbLineKey dlbLastLine' 'dlbSelected dlbAdding'
Add-List Items 'Expenses' Line @('LineId','Category','ExpenseDate','Description','Amount','ClaimId') -hidden @('ClaimId') -filtered -labels @{LineId='No.';ExpenseDate='Date';Category='Type';Description='Item';Amount=$units}
Add-List Summary "Trip total ($units)" Preview @('Items','Total','Checks') -filtered -query -compact
Add-Panel Filing 'Submit claim' Ticket @(
 New-Row (New-Field lblSend DataLabel 'Next step') (New-Button Submit 'Submit to manager' dlbCanSubmit mainaction)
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
 New-Row (New-Field lblIntro Label "The pilot counts working days from the day after assignment, Monday to Friday. Save a trip to start its expense list. $(if($spec.requireDocument){'Attach a receipt to every item.'}else{'Attach a receipt to an item if you have one.'}) Keep its receipt number for queries. Select an item to change or remove it.")
 New-Row (New-Field lblPolicy Label "A manager checks every claim. Finance also checks totals of $units $($spec.financeFrom) or more, or any category that reaches its own limit. Items of the same kind count together.")
 New-Row (New-Field lblQuery Label 'For a question, reopen your saved trip and correct the item. Return to Tasks to reply. Replies always go through your manager again. Withdrawal ends the claim.')
 New-Row (New-Field lblAudit Label 'History shows the last submitted version. Changes to a saved trip do not alter a claim already under review. Only Finance can see the local payment register.')
) -users 'Claimants Managers Finance'
$emptyLine=@{dlbLineKey='#';txtDescription='#';txtAmount='#';txtExpenseDate='#';filReceipt='#';dlbSelected='#false';dlbAdding='#true';lblLine='#'}
$reset=@{dlbCanSubmit='#false';dlbDraftOutput='#false';dlbClaimKey='#';txtPurpose='#';txtCostCentre='#';dlbNew='#true';dlbSaved='#false';dlbLastLine='#';lblTrip='#New trip';lblSend='#Save the trip, then add its expenses.'}+$emptyLine
$reset.dlbAdding='#false'
$freshLists=@{"$code.Items"='ClaimId=#0';"$code.Summary"='ClaimKey=#0'}
$lineLists=@{"$code.Items"='ClaimId=dlbClaimKey';"$code.Summary"='ClaimKey=dlbClaimKey'}
$recordFields=@{Purpose='txtPurpose';CostCentre='txtCostCentre'}
$recordKey=@{ClaimId='dlbClaimKey'}
$afterTrip=@{dlbCanSubmit='#true';dlbNew='#false';dlbSaved='#true';dlbAdding='#true';lblTrip='dlbClaimKey';lblSend=$(if($spec.requireDocument){'#Add at least one expense with a receipt.'}else{'#Add at least one expense.'})}
Add-Rule Init -sets $reset -refresh $freshLists
Add-Rule btnNew -sets $reset -refresh $freshLists -tab Claim
Add-Rule btnPolicy -go Setup
Add-Rule "$code.Drafts" -steps @((New-Step Trip $methods.open @{ClaimId='@ClaimId'} ($recordFields+$recordKey+@{CanSubmit='dlbDraftOutput'}))) -sets ($emptyLine+@{dlbCanSubmit='dlbDraftOutput';dlbNew='#false';dlbSaved='#true';dlbLastLine='#';lblTrip='dlbClaimKey';lblSend='#Review your receipts. Use Tasks to reply to a query on a submitted claim.'}) -refresh $lineLists -tab Claim
Add-Rule btnCreateTrip -steps @((New-Step Trip $methods.add ($recordFields+@{CanSubmit='#true'}) $recordKey)) -sets $afterTrip -refresh ($lineLists+@{"$code.Drafts"=''}) -required 'txtPurpose txtCostCentre' -message 'Enter a purpose and cost centre.'
Add-Rule btnSaveTrip -steps @((New-Step Trip $methods.edit ($recordFields+$recordKey+@{CanSubmit='dlbCanSubmit'}))) -sets @{lblTrip='dlbClaimKey'} -refresh @{"$code.Drafts"=''} -required 'dlbClaimKey txtPurpose txtCostCentre' -message 'Select a trip and fill in the required fields.'
$lineFields=@{ExpenseDate='txtExpenseDate';Description='txtDescription';Amount='txtAmount';Receipt='filReceipt';Category='ddlCategory'}
$lineKey=@{LineId='dlbLineKey'}
$required='dlbClaimKey txtExpenseDate ddlCategory txtDescription txtAmount'
$help='Enter a date, category, description and amount.'
if($spec.requireDocument){$required+=' filReceipt';$help+=' Attach a receipt.'}
$lineDone=$emptyLine.Clone()
$lineDone.lblLine='dlbLastLine'
$lineDone.lblSend='#Check the total and receipts before submitting.'
Add-Rule btnAddLine -steps @((New-Step Expense $methods.add ($lineFields+$recordKey) @{LineId='dlbLastLine'})) -sets $lineDone -refresh $lineLists -required $required -message $help
Add-Rule "$code.Items" -steps @((New-Step Expense $methods.open @{LineId='@LineId'} ($lineFields+$lineKey))) -sets @{dlbSelected='#true';dlbAdding='#false';dlbLastLine='@LineId';lblLine='@LineId'}
Add-Rule btnEditLine -steps @((New-Step Expense $methods.edit ($lineFields+$recordKey+$lineKey))) -sets $lineDone -refresh $lineLists -required "$required dlbLineKey" -message $help
Add-Rule btnRemoveLine -steps @((New-Step Expense $methods.remove $lineKey)) -sets ($emptyLine+@{dlbLastLine='#';lblSend='#Select the remaining item or add a new one.'}) -refresh $lineLists -required 'dlbLineKey' -message 'Choose an item first.'
Add-Rule btnCancelLine -sets $emptyLine
Add-Rule btnSubmit -steps @((New-Step Trip $methods.edit ($recordFields+$recordKey+@{CanSubmit='#false'})),(New-Step Filing $methods.add ($recordKey+@{Purpose='txtPurpose'}))) -start -required 'dlbClaimKey dlbLastLine txtPurpose txtCostCentre' -message $(if($spec.requireDocument){'Add or select an expense with a receipt before submitting.'}else{'Add or select an expense before submitting.'}) -sets @{dlbCanSubmit='#false';dlbSaved='#false';dlbAdding='#false';dlbSelected='#false';lblSend='#Sent for review. Check History or Tasks for updates.'}
Add-Form Home @() Claimants Trip @(
 New-Tab Home @('Application Header','Welcome','Drafts')
 New-Tab Claim @('Trip','Expense','Items','Summary','Filing')
 New-Tab History @('Status','Status totals','Filters','History')
 New-Worklist
 New-Tab About @('Guide')
)
. "$art/review-forms.ps1"
Write-Project forms @{schemaVersion=1;name=$name;dataAccessManifest='k2-data-access.json';k2=$k
 application=@{rootCategoryPath=$root;theme='Lithium';solutionCode=$code;initialization='server';debugTables=$true;checkIn=$true
 replaceExisting=$false;views=$views;forms=$forms};verification=@{runtimeBaseUrl=$url}}
Write-Project screens @{code=$code;grants=$permissions}
