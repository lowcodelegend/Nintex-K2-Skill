-- Dedicated application database. Only the declared procedures become SmartObjects.
SET QUOTED_IDENTIFIER ON;
SET ANSI_NULLS ON;
GO
CREATE SCHEMA __APP__ AUTHORIZATION dbo;
GO
CREATE TABLE __APP__.Policy(
 PolicyId int NOT NULL PRIMARY KEY CHECK(PolicyId=1),
 Kind varchar(15) NOT NULL CHECK(Kind IN ('expense','investigation')),
 Currency char(3) NOT NULL, ThresholdAmount decimal(18,2) NOT NULL CHECK(ThresholdAmount>=0),
 Receipts bit NOT NULL, Sandbox bit NOT NULL, DayShift int NOT NULL DEFAULT 0 CHECK(DayShift BETWEEN 0 AND 45),
 DefinitionRevision int NOT NULL DEFAULT 1, CHECK(Sandbox=1 OR DayShift=0)
);
INSERT __APP__.Policy(PolicyId,Kind,Currency,ThresholdAmount,Receipts,Sandbox)
VALUES(1,'__KIND__','__CURRENCY__',__THRESHOLD__,__RECEIPTS__,__DEMO__);
CREATE TABLE __APP__.Holiday(BusinessDate date NOT NULL PRIMARY KEY, Caption nvarchar(80) NOT NULL);
CREATE TABLE __APP__.StageDefinition(
 DefinitionId int IDENTITY PRIMARY KEY, Caption nvarchar(70) NOT NULL, Routing varchar(16) NOT NULL,
 SortOrder int NOT NULL, DurationDays int NOT NULL CHECK(DurationDays BETWEEN 1 AND 30),
 Skippable bit NOT NULL, Active bit NOT NULL DEFAULT 1, MinimumTotal decimal(18,2) NOT NULL DEFAULT 0,
 CHECK(Routing IN ('Review','Finance','Manage')), UNIQUE(SortOrder), UNIQUE(Caption)
);
INSERT __APP__.StageDefinition(Caption,Routing,SortOrder,DurationDays,Skippable,MinimumTotal) VALUES
__DEFINITIONS__;
CREATE TABLE __APP__.Record(
 RecordId int IDENTITY PRIMARY KEY, OwnerFqn nvarchar(256) NOT NULL,
 Subject nvarchar(125) NOT NULL, Department nvarchar(90) NOT NULL, Details nvarchar(1800) NOT NULL,
 Priority nvarchar(15) NOT NULL CHECK(Priority IN ('Normal','High','Critical')), Justification nvarchar(350),
 Amount decimal(18,2) NOT NULL DEFAULT 0 CHECK(Amount>=0),
 Status nvarchar(30) NOT NULL DEFAULT 'Draft' CHECK(Status IN ('Draft','Submitted','In progress','Changes requested','Approved','Rejected','Closed','Cancelled')),
 Revision int NOT NULL DEFAULT 1, Cycle int NOT NULL DEFAULT 0,
 CreatedAt datetime2(0) NOT NULL DEFAULT SYSUTCDATETIME(), UpdatedAt datetime2(0) NOT NULL DEFAULT SYSUTCDATETIME()
);
CREATE INDEX IX_Owner ON __APP__.Record(OwnerFqn,UpdatedAt DESC) INCLUDE(Subject,Status,Revision);
CREATE INDEX IX_Status ON __APP__.Record(Status,UpdatedAt DESC) INCLUDE(Subject,OwnerFqn);
CREATE TABLE __APP__.ExpenseLine(
 LineId int IDENTITY PRIMARY KEY, RecordId int NOT NULL REFERENCES __APP__.Record,
 SpentOn date NOT NULL, Category nvarchar(60) NOT NULL, Description nvarchar(200) NOT NULL,
 Amount decimal(14,2) NOT NULL CHECK(Amount>0 AND Amount<=1000000.00)
);
CREATE INDEX IX_Lines ON __APP__.ExpenseLine(RecordId,LineId) INCLUDE(Amount);
CREATE TABLE __APP__.Participant(
 RecordId int NOT NULL REFERENCES __APP__.Record, MemberFqn nvarchar(256) NOT NULL,
 AddedAt datetime2(0) NOT NULL DEFAULT SYSUTCDATETIME(), AddedBy nvarchar(256) NOT NULL,
 PRIMARY KEY(RecordId,MemberFqn)
);
CREATE TABLE __APP__.Document(
 DocumentId int IDENTITY PRIMARY KEY, RecordId int NOT NULL REFERENCES __APP__.Record,
 FileName nvarchar(120) NOT NULL, Label nvarchar(80) NOT NULL,
 VersionNo int NOT NULL, Withdrawn bit NOT NULL DEFAULT 0, UNIQUE(RecordId,FileName)
);
CREATE TABLE __APP__.DocumentVersion(
 DocumentId int NOT NULL REFERENCES __APP__.Document, VersionNo int NOT NULL, FileValue nvarchar(max) NOT NULL,
 ByteCount int NOT NULL CHECK(ByteCount BETWEEN 1 AND 1048576), CreatedBy nvarchar(256) NOT NULL,
 UploadedAt datetime2(0) NOT NULL DEFAULT SYSUTCDATETIME(), PRIMARY KEY(DocumentId,VersionNo)
);
CREATE TABLE __APP__.Stage(
 StageId int IDENTITY PRIMARY KEY, RecordId int NOT NULL REFERENCES __APP__.Record, Cycle int NOT NULL,
 SourceDefinition int NULL REFERENCES __APP__.StageDefinition, DefinitionRevision int NOT NULL,
 Caption nvarchar(70) NOT NULL, Routing varchar(16) NOT NULL CHECK(Routing IN ('Review','Finance','Manage')),
 SortOrder int NOT NULL, DurationDays int NOT NULL CHECK(DurationDays BETWEEN 1 AND 30),
 Skippable bit NOT NULL, Independent bit NOT NULL DEFAULT 0, Assignee nvarchar(256),
 Status nvarchar(25) NOT NULL DEFAULT 'Pending' CHECK(Status IN ('Pending','Active','Completed','Skipped','Cancelled','Returned','Rejected')),
 ActivatedAt datetime2(0), DueDate date, EndedAt datetime2(0), Escalated bit NOT NULL DEFAULT 0,
 UNIQUE(RecordId,Cycle,SortOrder)
);
CREATE UNIQUE INDEX UX_Active ON __APP__.Stage(RecordId,Cycle) WHERE Independent=0 AND Status='Active';
CREATE INDEX IX_Assignee ON __APP__.Stage(Assignee,Status) INCLUDE(RecordId,Cycle,DueDate);
CREATE TABLE __APP__.DispatchRun(
 LaunchRef uniqueidentifier NOT NULL PRIMARY KEY, RecordId int NOT NULL REFERENCES __APP__.Record, Cycle int NOT NULL,
 IndependentStage int NULL REFERENCES __APP__.Stage, LaunchedBy nvarchar(256) NOT NULL, InstanceNo int NULL,
 State varchar(14) NOT NULL DEFAULT 'Ready' CHECK(State IN ('Ready','Running','Finished','Cancelled')),
 CreatedAt datetime2(0) NOT NULL DEFAULT SYSUTCDATETIME(), UNIQUE(RecordId,Cycle,IndependentStage)
);
CREATE UNIQUE INDEX UX_Process ON __APP__.DispatchRun(InstanceNo) WHERE InstanceNo IS NOT NULL;
CREATE TABLE __APP__.Work(
 WorkId int IDENTITY PRIMARY KEY, LaunchRef uniqueidentifier NOT NULL REFERENCES __APP__.DispatchRun,
 StageId int NOT NULL REFERENCES __APP__.Stage, Assignee nvarchar(256) NOT NULL,
 Decision varchar(14) NULL CHECK(Decision IN ('Approve','Return','Reject','Complete')),
 DecisionNote nvarchar(500), DecidedBy nvarchar(256), Alternate nvarchar(256),
 TransferMode varchar(12) NULL CHECK(TransferMode IN ('Redirect','Delegate','Escalate')),
 DecidedAt datetime2(0), ClosedAt datetime2(0), Outcome varchar(15)
);
CREATE UNIQUE INDEX UX_OpenTask ON __APP__.Work(LaunchRef) WHERE ClosedAt IS NULL;
CREATE INDEX IX_StageWork ON __APP__.Work(StageId,ClosedAt);
CREATE TABLE __APP__.DispatchReceipt(
 InstanceNo int NOT NULL, PriorWork int NOT NULL, LaunchRef uniqueidentifier NOT NULL REFERENCES __APP__.DispatchRun,
 NextWork int NOT NULL, NextAssignee nvarchar(256) NOT NULL, Finished bit NOT NULL, PRIMARY KEY(InstanceNo,PriorWork)
);
CREATE TABLE __APP__.ConfigurationLog(
 DefinitionRevision int PRIMARY KEY,ChangedBy nvarchar(256) NOT NULL,Operation nvarchar(50) NOT NULL,
 Details nvarchar(700) NOT NULL,ChangedAt datetime2(0) NOT NULL DEFAULT SYSUTCDATETIME()
);
CREATE TABLE __APP__.History(
 EventId bigint IDENTITY PRIMARY KEY, RecordId int NOT NULL REFERENCES __APP__.Record, Cycle int NOT NULL, Revision int NOT NULL,
 ActionName nvarchar(50) NOT NULL, ActorFqn nvarchar(256) NOT NULL, Note nvarchar(650) NOT NULL, OccurredAt datetime2(0) NOT NULL DEFAULT SYSUTCDATETIME()
);
CREATE INDEX IX_History ON __APP__.History(RecordId,EventId DESC);
CREATE TABLE __APP__.Notice(
 NoticeId bigint IDENTITY PRIMARY KEY, RecordId int NOT NULL REFERENCES __APP__.Record,
 Recipient nvarchar(256) NOT NULL, EventType nvarchar(40) NOT NULL, Message nvarchar(300) NOT NULL,
 DistinctKey nvarchar(115) NOT NULL, CreatedAt datetime2(0) NOT NULL DEFAULT SYSUTCDATETIME(),
 UNIQUE(DistinctKey,Recipient)
);
CREATE INDEX IX_Inbox ON __APP__.Notice(Recipient,NoticeId DESC);
CREATE TABLE __APP__.OperationReceipt(
 Nonce uniqueidentifier NOT NULL PRIMARY KEY, Caller nvarchar(256) NOT NULL, Verb varchar(24) NOT NULL,
 RequestDigest binary(32) NOT NULL, RecordId int NULL REFERENCES __APP__.Record, LaunchRef uniqueidentifier NULL REFERENCES __APP__.DispatchRun,
 Message nvarchar(250) NOT NULL, CompletedAt datetime2(0) NOT NULL DEFAULT SYSUTCDATETIME()
);
GO
