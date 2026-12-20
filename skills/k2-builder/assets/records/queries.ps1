# The service account can see the database. Each report starts from the same authorized rows.
Add-Projection Board RecordId @'
SELECT __MASKS__,r.RecordId,r.Subject,r.Department,r.Status,r.Priority,r.Amount,active.Caption AS CurrentStage,
 CONVERT(nvarchar(10),active.DueDate,23) AS DueDate,r.UpdatedAt
FROM __VISIBLE__ r
OUTER APPLY(SELECT TOP(1) s.Caption,s.DueDate FROM __APP__.Stage s WHERE s.RecordId=r.RecordId AND s.Cycle=r.Cycle AND s.Status='Active' AND s.Independent=0 ORDER BY s.SortOrder) active
WHERE (NULLIF(@StateIn,N'') IS NULL OR r.Status=@StateIn)
 AND (NULLIF(TRIM(@SearchIn),N'') IS NULL OR CHARINDEX(TRIM(@SearchIn),r.Subject)>0
   OR CHARINDEX(TRIM(@SearchIn),r.Department)>0 OR r.RecordId=TRY_CONVERT(int,TRIM(@SearchIn)))
ORDER BY r.UpdatedAt DESC,r.RecordId DESC;
'@ -Argument '@StateIn nvarchar(60)=NULL, @SearchIn nvarchar(125)=NULL'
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
}else{
 Add-Projection ByState Status @'
SELECT __MASKS__,r.Status,COUNT(*) AS Total FROM __VISIBLE__ r GROUP BY r.Status ORDER BY r.Status;
'@
}
Add-Projection Inbox NoticeId @'
SELECT __MASKS__,n.NoticeId,n.RecordId,n.EventType,n.Message,n.CreatedAt FROM __VISIBLE__ r
 JOIN __APP__.Notice n ON r.RecordId=n.RecordId WHERE n.Recipient=@Caller ORDER BY n.NoticeId DESC;
'@
Add-Projection Audit EventId @'
SELECT __MASKS__,h.EventId,h.Cycle,h.Revision,h.ActionName,h.ActorFqn,h.Note,h.OccurredAt
 FROM __VISIBLE__ r JOIN __APP__.History h ON r.RecordId=h.RecordId WHERE r.RecordId=@Parent ORDER BY h.EventId DESC;
'@ -Parent
Add-Projection Files DocumentId @'
SELECT __MASKS__,d.DocumentId,d.FileName,d.Label,d.VersionNo,v.ByteCount,v.UploadedAt FROM __VISIBLE__ r
 JOIN __APP__.Document d ON r.RecordId=d.RecordId JOIN __APP__.DocumentVersion v ON d.DocumentId=v.DocumentId AND d.VersionNo=v.VersionNo
 WHERE r.RecordId=@Parent AND d.Withdrawn=0 ORDER BY d.DocumentId DESC;
'@ -Parent
Add-Projection Progress StageId @'
SELECT __MASKS__,s.StageId,s.Caption,s.SortOrder,s.Status,s.Routing,s.Assignee,s.Skippable,s.Independent,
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
 Add-Projection Participants MemberFqn @'
SELECT __MASKS__,p.MemberFqn,p.AddedAt,p.AddedBy FROM __VISIBLE__ r JOIN __APP__.Participant p ON r.RecordId=p.RecordId
 WHERE r.RecordId=@Parent AND (@manage=1 OR p.MemberFqn=@Caller) ORDER BY p.MemberFqn;
'@ -Parent
 Add-Projection Templates DefinitionId @'
SELECT __MASKS__,d.DefinitionId,d.Caption,d.DurationDays,d.Routing,d.SortOrder,
 CAST(IIF(d.Skippable=1,'Optional','Required') AS nvarchar(15)) AS StageType,p.DefinitionRevision
 FROM __APP__.StageDefinition d CROSS JOIN __APP__.Policy p WHERE @manage=1 AND d.Active=1 ORDER BY d.SortOrder;
'@
}
if($spec.applicationDesign.capabilities -contains 'timeline' -or $spec.applicationDesign.capabilities -contains 'gantt'){
 # Keep the authorized, scheduled window identical in the list and optional visualization.
 Add-Projection Agenda ActivityId @'
SELECT TOP(60) __MASKS__,s.StageId AS ActivityId,s.RecordId AS CaseId,
 CAST(CONCAT(s.Caption,N' · ',s.Status,N' · cycle ',s.Cycle) AS nvarchar(180)) AS TaskName,
 CONVERT(nvarchar(10),s.ActivatedAt,23) AS StartDate,CONVERT(nvarchar(10),s.DueDate,23) AS EndDate,
 CAST(CASE WHEN s.Status='Completed' THEN 100 ELSE 0 END AS int) AS Progress,
 s.Status AS StageStatus,r.Subject,
 CONVERT(nvarchar(10),DATEADD(day,(SELECT DayShift FROM __APP__.Policy WHERE PolicyId=1),SYSUTCDATETIME()),23) AS CalendarDate
 FROM __VISIBLE__ r JOIN __APP__.Stage s ON s.RecordId=r.RecordId
 WHERE s.ActivatedAt IS NOT NULL AND s.DueDate IS NOT NULL
 ORDER BY CASE WHEN s.Status='Active' THEN 0 ELSE 1 END,s.ActivatedAt DESC,s.StageId DESC;
'@
}
