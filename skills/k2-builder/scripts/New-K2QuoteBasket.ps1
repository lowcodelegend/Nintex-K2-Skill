# Multi-line quotation variant. Called only during generation.
param($Data,$Screen,$Code,$Directory,$Template)
$prefix=$Code+'_QuoteSql_'+$Code+'_'
foreach($part in 'basket','store'){
    (Get-Content "$Template/$part.sql" -Raw).Replace('QLX',$Code)|Set-Content "$Directory/$part.sql"
}
$Data.database.scripts=@('basket.sql')
$Data.verification.smokeTestListMethods=$false
$Data.verification.minimumGeneratedSmartObjects=6
$Data.verification.sqlObjects=@(
    foreach($name in 'Family','Item','Variant','EntryFields'){@{name=$name;schema=$Code;type='view'}}
    foreach($name in 'EditQuote','QuoteLines'){@{name=$name;schema=$Code;type='procedure'}}
)
$Data.k2.smartObjects.systemValueMappings=@(
    foreach($name in 'EditQuote','QuoteLines'){@{smartObject=$prefix+$name;method='List';target='Caller';value='ConnectedUserFQN'}}
)
$a=$Screen.application
$line=$a.views[0]
$line.smartObject=$prefix+'EntryFields'
$line.methods=@()
$line.options=@('editable')
$line.properties=@('FamilyCode','ItemCode','VariantCode','Units','DeliverySite','DeliveryNote','Justification')
$line.requiredProperties=@()
$line.sections[1].properties=@('Units')
$line.sections[1].title='Quantity'
$line.sections[1]|Add-Member subtitle 'Save the same specification again to replace its quantity. Prices come from the catalogue.' -Force
$line.sections[2].subtitle='A site is required. For five or more units enter instructions of at least ten characters.'
$line.sections+=@([pscustomobject]@{title='Submission';properties=@('Justification');subtitle='For quotes of 100 or more, give a reason of at least ten characters.'})
$line.propertyLabels.PSObject.Properties.Remove('UnitCost')
$line.calculatedFields=@()
$a.views[1].smartObject=$line.smartObject
$a.views+=@(
    [pscustomobject]@{name="$Code.Saved lines";type='list';smartObject=$prefix+'QuoteLines';properties=@('ItemName','VariantName','Units','Price','LineTotal','DeliverySite');methods=@();options=@();defaultListMethod='List'}
    [pscustomobject]@{name="$Code.Quote summary";type='capture';smartObject=$prefix+'EditQuote';properties=@('QuoteId','Revision','NextToken','Total','Stage','Notice','Editable','NeedReason');methods=@();options=@();defaultListMethod='List';quoteSummary=$true}
)
$f=$a.forms[0]
$f.viewTitles|Add-Member -NotePropertyName "$Code.Saved lines" -NotePropertyValue 'Saved lines'
$f.viewTitles|Add-Member -NotePropertyName "$Code.Quote summary" -NotePropertyValue 'Quote summary'
$f.views+=@("$Code.Saved lines","$Code.Quote summary")
$f|Add-Member -NotePropertyName quoteBasket -NotePropertyValue @{editor=$line.name;lines="$Code.Saved lines";summary="$Code.Quote summary"}
$Screen|ConvertTo-Json -Depth 40|Set-Content "$Directory/quote-forms.json"
$Data|ConvertTo-Json -Depth 40|Set-Content "$Directory/quote-sql.json"
