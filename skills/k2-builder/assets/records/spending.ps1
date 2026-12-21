# Optional, read-only claim overview. All sources apply the live caller policy before aggregation.
$metricName="$code.Claim metrics"
$amountName="$code.Claim values"
$currency=$spec.currency
$cards=@(
 @{property='ClaimCount';label='Visible claims';explanation='All claims you can currently open'}
 @{property='ApprovedCount';label='Approved claims';explanation='Visible claims with final approval'}
 @{property='TotalAmount';label="All amounts ($currency)";explanation='Total across all visible statuses, including rejected claims'}
 @{property='ApprovedAmount';label="Approved amount ($currency)";explanation='Sum of approved claims only'}
)
$views+=@([ordered]@{name=$metricName;type='capture';smartObject=($stem+'Indicators');properties=@($cards.property)
 methods=@();defaultListMethod='List';options=@();responsive=$true;metricCards=$cards})
$titles[$metricName]='At a glance'
$views+=@([ordered]@{name=$amountName;type='capture';smartObject=($stem+'ByState');properties=@('Status','Amount')
 methods=@();defaultListMethod='List';options=@();responsive=$true
 charts=@(@{controlType='DynamicChart';informationOnlyReason='Read-only totals by claim status. The adjacent table shows the same amounts.';name='chtTotals';title="Claim amounts by status ($currency)";type='column'
 categoryProperty='Status';valueProperty='Amount';height=280;showLabels=$true;valueDecimals=2;emptyState='No claim amounts available.'})})
$titles[$amountName]='Claim amounts'
Add-List 'Claim breakdown' "Amounts by status ($currency)" ByState @('Status','Total','Amount')
$outputs=[ordered]@{SessionLabel='lblReportSession';CalendarDate='lblReportDate'}
Add-Panel "$code.Report actions" 'Spending report' @(
 Row-Of (Info lblReportSession 'Signed in with project roles')
 Row-Of (Btn ReportBack 'Back to Home' $null quietaction) (Info lblReportDate 'Business date')
 Row-Of (Cell lblReportGuide Label 'Only claims available to you are included. Totals cover every status, including drafts and rejections. Approval figures count final decisions only.')
)
Add-Rule Init New
Add-Rule btnReportBack -navigate $homeName
$reportViews=@($header,"$code.Report actions",$metricName,$amountName,"$code.Claim breakdown")
$reportTitles=@{}
foreach($name in $reportViews){$reportTitles[$name]=$titles[$name]}
$forms+=@([ordered]@{name="$code.Insights";views=$reportViews;options=@('no-tabs');behaviors=@();viewTitles=$reportTitles
 preFill=@{enabled=$false;disabledReason='Read-only spending report.'}
 commandFlow=(New-Flow "$code.Report actions" $false)})
