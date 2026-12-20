# Two-step review and corrections

Use a fresh dev code and the prerequisites in [service-case](service-case.md). Pick verified K2 identities from the intended environment. Run in PowerShell 7 from k2-builder.

```powershell
$p=@{EnvironmentName='nintex-local';Code='RVA';Directory='C:\K2Apps\RVA'}
& ./scripts/new-service-case.ps1 @p -Mode Deploy -ReviewCycle -WithoutSchedule -NativeLayoutOnly -Confirm
& ./scripts/new-service-case.ps1 @p -Mode Verify
& ./scripts/new-service-case.ps1 @p -Mode Exercise -Confirm
```

Exercise writes three synthetic cases. Both reviewers must be the originator. It checks exact ordered histories, reporter scope, contacts, SLA, timeline and process recovery. Confirm a clean run before repeating any mutation.

| Decision | Next stage | Recipient |
|---|---|---|
| Start or Resubmit | Review | First reviewer |
| Return | Correction | Originator |
| Advance | Final | Final reviewer |
| Approve | Resolved | End |
| Reject or Withdraw | Closed | End |

For a two-account test, replace the deployment above with the following. Supply approved FQNs including their security labels. Do not run Exercise for this variant.

```powershell
& ./scripts/new-service-case.ps1 @p -Mode Deploy -ReviewCycle -NativeLayoutOnly -WithoutSchedule -RuntimeStartUser $submitter -CoordinatorUser $peer -FinalReviewer ('$role:'+$p.Code+'.Case Coordinators') -Confirm
```

FirstReviewer and FinalReviewer accept a qualified user, literal `$originator` or the exact project role. The generator owns a single-member coordinator role and verifies the receipt and membership before deployment. K2 resolves the role at task assignment. Start goes to the deployer and designated submitter. Test role membership with distinct accounts. Choose actual separation of duties explicitly. Self-assignment is for dev.

Tasks display the request and submit a decision. Save corrections in an authorized Case Desk before reopening the task. Task decisions do not persist intake edits. Never expose the desk to untrusted users based only on list filtering. Scope row access, correction rights and transition authority server-side for production. SQL checks transition order. Closed combines withdrawal and rejection, distinguished by the preceding stage. No email or timer is configured.

## Attended proof

Use dedicated sessions from k2-smartforms. Check the synthetic project's queue is empty. Run the following against the deployment above.

```powershell
$t=@{Code=$p.Code;Manifest=(Join-Path $p.Directory 'case-forms.json');Authentication='Attended';Confirm=$true}
$runner='../k2-smartforms/scripts/Test-K2Runtime.ps1'
& $runner @t -Journey review-start
# Set $id and $subject from the recorded key and unique output.
$d=@{Journey='review-task';CaseId=$id;TestSubject=$subject}
& $runner @t @d -Decision Return
& $runner @t @d -Decision Resubmit
& $runner @t @d -Decision Advance
& $runner @t @d -Decision Approve -SessionName attended-peer
```

Stop on any failure. Reconcile SQL StageHistory, active instance, current worklist and exact synthetic key before resuming. Opening a task may allocate it. Never repeat Start on an uncertain result. Check the final SQL state and zero active instances for the isolated process. For a negative test, use a fresh case and Reject instead of Approve.

## One-task handoffs

Use the approved local K2 profile through `k2env.ps1 invoke --name PROFILE --command SCRIPT`. Resolve absolute paths. The following are positional arguments after SCRIPT. Run `Get-K2ReviewTasks.ps1 ACCESS_JSON` for scoped task IDs and ownership flags. Confirm exact process, destination, item and coordinator before replacing plan with confirm.

- `Invoke-K2TaskDelegation.ps1 ACCESS_JSON INSTANCE ITEM Return plan` requires the SDK profile to own this initial review. Grants a single action (Return or Advance) and retains the owner's rights. Verify the allowed action and absence of the other in the delegate's session. Do not impersonate a browser user.
- `Invoke-K2TaskEscalation.ps1 ACCESS_JSON INSTANCE DESTINATION ITEM MINUTES plan` checks the local K2 task start plus a positive minute threshold. Only one unallocated first review assigned to the configured Runtime submitter can move to the coordinator. This is a manual redirect. Check policy before transferring a decision to a later approver.

Run only on reviewed test instances. Neither operation grants broad worklist sharing. Inspect any uncertain response before further changes.
