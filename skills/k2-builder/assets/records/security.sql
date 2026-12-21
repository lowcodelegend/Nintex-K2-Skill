CREATE FUNCTION __APP__.InRole(@Fqn nvarchar(256),@Roster nvarchar(max)) RETURNS bit AS
BEGIN
 DECLARE @people xml=TRY_CONVERT(xml,@Roster);
 RETURN ISNULL(@people.exist('/values/value[text()=sql:variable("@Fqn")]'),0);
END
GO
CREATE FUNCTION __APP__.Recipient(@Roster nvarchar(max),@Exclude nvarchar(256)) RETURNS nvarchar(256) AS
BEGIN
 DECLARE @people xml=TRY_CONVERT(xml,@Roster),@recipient nvarchar(256);
 SELECT TOP(1) @recipient=p.Principal FROM (SELECT n.value('(text())[1]','nvarchar(256)') Principal
  FROM @people.nodes('/values/value') r(n)) p
 WHERE p.Principal LIKE '_%:_%' AND (@Exclude IS NULL OR p.Principal<>@Exclude) ORDER BY p.Principal;
 RETURN @recipient;
END
GO
CREATE FUNCTION __APP__.BusinessDue(@Start date,@Days int) RETURNS date AS
BEGIN
 DECLARE @d date=@Start;
 WHILE @Days>0
 BEGIN
  SET @d=DATEADD(day,1,@d);
  IF DATEDIFF(day,'19000101',@d)%7<5 AND NOT EXISTS(SELECT 1 FROM __APP__.Holiday WHERE BusinessDate=@d) SET @Days-=1;
 END
 RETURN @d;
END
GO
CREATE FUNCTION __APP__.Visible(@Who nvarchar(256),@Own bit,@Review bit,@Manage bit,@Finance bit)
RETURNS TABLE AS RETURN (
 SELECT r.RecordId,r.Subject,r.Department,r.Priority,r.OwnerFqn,r.Amount,r.Status,r.Revision,r.Cycle,r.CreatedAt,r.UpdatedAt
 FROM __APP__.Record r
 WHERE (@Own=1 AND r.OwnerFqn=@Who)
    OR (r.Cycle>0 AND @Manage=1 AND EXISTS(SELECT 1 FROM __APP__.Policy WHERE Kind='investigation'))
    OR ((@Own=1 OR @Review=1 OR @Manage=1) AND EXISTS(SELECT 1 FROM __APP__.Participant p WHERE p.RecordId=r.RecordId AND p.MemberFqn=@Who))
    OR EXISTS(SELECT 1 FROM __APP__.Stage s JOIN __APP__.Work w ON w.StageId=s.StageId
       WHERE s.RecordId=r.RecordId AND s.Cycle=r.Cycle AND s.Status='Active' AND w.ClosedAt IS NULL AND
       ((w.Assignee=@Who AND ISNULL(w.TransferMode,'')<>'Redirect' AND
          ((s.Routing='Review' AND @Review=1) OR (s.Routing='Finance' AND @Finance=1) OR (s.Routing='Manage' AND @Manage=1)))
       OR (w.Alternate=@Who AND @Manage=1 AND w.TransferMode IS NOT NULL)))
);
GO
CREATE FUNCTION __APP__.CanDecide(@WorkId int,@Who nvarchar(256),@Review bit,@Manage bit,@Finance bit)
RETURNS bit AS
BEGIN
 DECLARE @eligible bit=0;
 SELECT @eligible=1 FROM __APP__.Work w JOIN __APP__.Stage s ON w.StageId=s.StageId
  JOIN __APP__.Record r ON r.RecordId=s.RecordId AND r.Cycle=s.Cycle CROSS JOIN __APP__.Policy p
 WHERE w.WorkId=@WorkId AND w.ClosedAt IS NULL AND s.Status='Active' AND r.Status='In progress'
 AND (p.Kind='investigation' OR r.OwnerFqn<>@Who)
 AND ((w.Assignee=@Who AND ISNULL(w.TransferMode,'')<>'Redirect' AND
       ((s.Routing='Review' AND @Review=1) OR (s.Routing='Finance' AND @Finance=1) OR (s.Routing='Manage' AND @Manage=1)))
   OR (w.Alternate=@Who AND @Manage=1 AND w.TransferMode IS NOT NULL AND p.Kind='investigation'));
 RETURN @eligible;
END
GO

-- Project action matrix. Match the current primary stage, never the selected UI row.
CREATE FUNCTION __APP__.CaseActions(@id int,@isOwner bit,@isManager bit)
RETURNS TABLE AS RETURN (
 SELECT DISTINCT m.Verb FROM __APP__.Record r
 CROSS APPLY (SELECT COALESCE((SELECT TOP(1) s.Routing FROM __APP__.Stage s
  WHERE s.RecordId=r.RecordId AND s.Cycle=r.Cycle AND s.Status='Active' AND s.Independent=0 ORDER BY s.SortOrder),'None') AS Routing) a
 JOIN (VALUES
 ('Cancel','Draft','None','Owner'),('Cancel','Changes requested','None','Owner'),
 ('Cancel','Submitted','None','Owner'),('Cancel','In progress','Review','Owner'),
 ('Cancel','Draft','None','Manager'),('Cancel','Submitted','None','Manager'),
 ('Cancel','In progress','Review','Manager'),('Cancel','In progress','Manage','Manager'),
 ('Reopen','Closed','None','Manager'),('Reopen','Cancelled','None','Manager')
 ) m(Verb,StateName,Routing,AccessRole) ON m.StateName=r.Status AND m.Routing=a.Routing
 WHERE r.RecordId=@id AND ((@isOwner=1 AND m.AccessRole='Owner') OR (@isManager=1 AND m.AccessRole='Manager'))
)
GO
