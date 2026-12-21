# The service account can see the database. Each report starts from the same authorized rows.
$dimensions=@(& "$PSScriptRoot/dashboard.ps1")
$inputs=@()
$matchesByField=@()
foreach($dim in $dimensions){
 if($dim.field -cnotmatch '^[A-Za-z][A-Za-z0-9_]{0,62}$' -or $dim.input -cnotmatch '^[A-Za-z][A-Za-z0-9_]{0,62}$' -or
    $dim.input -match '^(Caller|Access|Mask|Owner|Actor|User|Role|SearchIn$)'){throw 'Expected an ordinary record filter.'}
 $inputs+="@$($dim.input) nvarchar(60)=NULL"
 $matchesByField+="(NULLIF(@$($dim.input),N'') IS NULL OR r.$($dim.field)=@$($dim.input))"
}
# Keep the existing optional inputs at their original positions.
$boardArgs=@($inputs[0],'@SearchIn nvarchar(125)=NULL')+@($inputs|Select-Object -Skip 1)
$boardQuery=@'
SELECT __MASKS__,r.RecordId,CONVERT(nvarchar(20),CONCAT('__APP__-',RIGHT('000000'+CONVERT(varchar(10),r.RecordId),IIF(r.RecordId<1000000,6,LEN(r.RecordId))))) AS Reference,r.Subject,r.OwnerFqn AS SubmittedBy,r.Department,r.Priority,r.Amount,active.Caption AS CurrentStage,
 CONVERT(nvarchar(10),active.DueDate,23) AS DueDate,r.Status,r.UpdatedAt
FROM __VISIBLE__ r
OUTER APPLY(SELECT TOP(1) s.Caption,s.DueDate FROM __APP__.Stage s WHERE s.RecordId=r.RecordId AND s.Cycle=r.Cycle AND s.Status='Active' AND s.Independent=0 ORDER BY s.SortOrder) active
WHERE __BREAKDOWNS__
 AND (NULLIF(TRIM(@SearchIn),N'') IS NULL OR CHARINDEX(TRIM(@SearchIn),r.Subject)>0
   OR CHARINDEX(TRIM(@SearchIn),r.Department)>0 OR CONVERT(nvarchar(20),CONCAT('__APP__-',RIGHT('000000'+CONVERT(varchar(10),r.RecordId),IIF(r.RecordId<1000000,6,LEN(r.RecordId)))))=TRIM(@SearchIn) OR r.RecordId=TRY_CONVERT(int,TRIM(@SearchIn)))
ORDER BY r.UpdatedAt DESC,r.RecordId DESC;
'@
Add-Projection Board RecordId ($boardQuery.Replace('__BREAKDOWNS__',($matchesByField -join " AND "))) -Argument ($boardArgs -join ', ')
if($expense -and $spec.spendingReport){
 Add-Projection ByState Status @'
SELECT __MASKS__,r.Status,COUNT(*) AS Total,SUM(r.Amount) AS Amount
 FROM __VISIBLE__ r GROUP BY r.Status ORDER BY r.Status;
'@
 Add-Projection Indicators MetricId @'
SELECT __MASKS__,1 AS MetricId,COUNT(*) AS ClaimCount,COUNT(CASE WHEN r.Status='Approved' THEN 1 END) AS ApprovedCount,
 CONVERT(nvarchar(42),ISNULL(SUM(r.Amount),0)) AS TotalAmount,
 CONVERT(nvarchar(42),ISNULL(SUM(CASE WHEN r.Status='Approved' THEN r.Amount END),0)) AS ApprovedAmount
 FROM __VISIBLE__ r
 HAVING @own=1 OR @review=1 OR @finance=1 OR @manage=1;
'@
}
foreach($dim in $dimensions){
 if($dim.report -ceq 'ByState' -and $expense -and $spec.spendingReport){continue}
 $group=$dim.field
 Add-Projection $dim.report $group "SELECT __MASKS__,r.$group,COUNT(*) AS Total FROM __VISIBLE__ r GROUP BY r.$group ORDER BY r.$group;"
}
Add-Projection Inbox NoticeId @'
SELECT __MASKS__,n.NoticeId,n.RecordId,CONVERT(nvarchar(20),CONCAT('__APP__-',RIGHT('000000'+CONVERT(varchar(10),r.RecordId),IIF(r.RecordId<1000000,6,LEN(r.RecordId))))) AS Reference,r.Subject,n.EventType,n.Message,n.CreatedAt FROM __VISIBLE__ r
 JOIN __APP__.Notice n ON r.RecordId=n.RecordId WHERE n.Recipient=@Caller ORDER BY n.NoticeId DESC;
'@
Add-Projection Audit EventId @'
SELECT __MASKS__,h.EventId,h.Cycle AS RoundNumber,h.Revision,h.ActionName,h.ActorFqn,h.Note,h.OccurredAt
 FROM __VISIBLE__ r JOIN __APP__.History h ON r.RecordId=h.RecordId WHERE r.RecordId=@Parent ORDER BY h.EventId DESC;
'@ -Parent
Add-Projection Files DocumentId @'
SELECT __MASKS__,d.DocumentId,d.FileName,d.Label,d.VersionNo,v.ByteCount,v.UploadedAt FROM __VISIBLE__ r
 JOIN __APP__.Document d ON r.RecordId=d.RecordId JOIN __APP__.DocumentVersion v ON d.DocumentId=v.DocumentId AND d.VersionNo=v.VersionNo
 WHERE r.RecordId=@Parent AND d.Withdrawn=0 ORDER BY d.DocumentId DESC;
'@ -Parent
Add-Projection Progress StageId @'
SELECT __MASKS__,s.StageId,s.Caption,s.SortOrder,
 CONVERT(nvarchar(18),CASE WHEN s.Independent=1 THEN N'Parallel' ELSE CONVERT(nvarchar(12),ROW_NUMBER() OVER(PARTITION BY s.Independent ORDER BY s.SortOrder,s.StageId)) END) AS Sequence,
 CONVERT(bit,IIF(@manage=1 AND r.Status='In progress' AND s.Status='Active' AND w.WorkId IS NOT NULL,1,0)) AS ActiveSelection,
 CONVERT(bit,IIF(@manage=1 AND r.Status='In progress' AND s.Status='Pending' AND s.Skippable=1,1,0)) AS OptionalSelection,
 CONVERT(bit,IIF(@manage=1 AND r.Status='In progress' AND s.Status='Pending' AND s.Independent=0 AND s.SortOrder<90000,1,0)) AS PendingSelection,s.Status,s.Routing,s.Assignee,s.Skippable,s.Independent,
 s.ActivatedAt,s.DueDate,s.EndedAt,s.Escalated,s.DurationDays,s.DefinitionRevision,ISNULL(CONVERT(nvarchar(20),w.WorkId),N'') AS WorkId
 FROM __VISIBLE__ r JOIN __APP__.Stage s ON s.RecordId=r.RecordId AND s.Cycle=r.Cycle
 LEFT JOIN __APP__.Work w ON w.StageId=s.StageId AND w.ClosedAt IS NULL WHERE r.RecordId=@Parent ORDER BY s.SortOrder;
'@ -Parent
if($expense){
 Add-Projection Lines LineId @'
SELECT __MASKS__,l.LineId,CONVERT(nvarchar(10),l.SpentOn,23) AS SpentOn,l.Category,l.Description,l.Amount
 FROM __VISIBLE__ r JOIN __APP__.ExpenseLine l ON r.RecordId=l.RecordId WHERE r.RecordId=@Parent ORDER BY l.LineId;
'@ -Parent
}else{
 Add-Projection People Principal @'
DECLARE @roster xml=TRY_CONVERT(xml,@AccessReview),@owners xml=TRY_CONVERT(xml,@AccessOwn);
;WITH Eligible AS (
 SELECT n.value('(text())[1]','nvarchar(256)') Principal FROM @roster.nodes('/values/value') r(n) WHERE @manage=1
 UNION SELECT n.value('(text())[1]','nvarchar(256)') FROM @owners.nodes('/values/value') r(n) WHERE @manage=1
 UNION SELECT MemberFqn FROM __APP__.Participant WHERE RecordId=@Parent AND (@manage=1 OR MemberFqn=@Caller)
)
SELECT __MASKS__,p.Principal,CONVERT(nvarchar(40),CONCAT_WS(N', ',IIF(__APP__.InRole(p.Principal,@AccessReview)=1,'Reviewer',NULL),IIF(__APP__.InRole(p.Principal,@AccessOwn)=1,'Submitter',NULL))) AS ProjectRoles,
 CAST(IIF(m.MemberFqn IS NULL,'Eligible','Participant') AS nvarchar(20)) AS CaseRole,
 CONVERT(bit,IIF(@manage=1 AND m.MemberFqn IS NULL,1,0)) AS InviteSelection,
 CONVERT(bit,IIF(@manage=1 AND m.MemberFqn IS NOT NULL,1,0)) AS RevokeSelection
 FROM Eligible p CROSS JOIN __VISIBLE__ r
 LEFT JOIN __APP__.Participant m ON m.RecordId=r.RecordId AND m.MemberFqn=p.Principal
 WHERE r.RecordId=@Parent AND r.OwnerFqn<>p.Principal AND p.Principal LIKE '_%:_%'
 ORDER BY RevokeSelection DESC,p.Principal;
'@ -Parent
 Add-Projection Templates DefinitionId @'
SELECT __MASKS__,d.DefinitionId,d.Caption,d.DurationDays,d.Routing,d.SortOrder,
 CAST(IIF(d.Skippable=1,'Optional','Required') AS nvarchar(15)) AS StageType,p.DefinitionRevision,d.Skippable AS Retirable
 FROM __APP__.StageDefinition d CROSS JOIN __APP__.Policy p WHERE @manage=1 AND d.Active=1 ORDER BY d.SortOrder;
'@
}
if($spec.applicationDesign.capabilities -contains 'timeline' -or $spec.applicationDesign.capabilities -contains 'gantt'){
 # Keep the authorized, scheduled window identical in the list and optional visualization.
 Add-Projection Agenda ActivityId @'
SELECT TOP(60) __MASKS__,s.StageId AS ActivityId,s.RecordId AS CaseId,
 CAST(CONCAT(s.Caption,N' (',s.Status,N', round ',s.Cycle,N')') AS nvarchar(180)) AS TaskName,
 CONVERT(nvarchar(10),s.ActivatedAt,23) AS StartDate,CONVERT(nvarchar(10),s.DueDate,23) AS EndDate,
 CAST(CASE WHEN s.Status='Completed' THEN 100 ELSE 0 END AS int) AS Progress,
 s.Status AS StageStatus,r.Subject,
 CONVERT(nvarchar(10),DATEADD(day,(SELECT DayShift FROM __APP__.Policy WHERE PolicyId=1),SYSUTCDATETIME()),23) AS CalendarDate
 FROM __VISIBLE__ r JOIN __APP__.Stage s ON s.RecordId=r.RecordId
 WHERE s.ActivatedAt IS NOT NULL AND s.DueDate IS NOT NULL
 ORDER BY CASE WHEN s.Status='Active' THEN 0 ELSE 1 END,s.ActivatedAt DESC,s.StageId DESC;
'@
}
