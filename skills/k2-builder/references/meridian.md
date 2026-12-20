# Meridian operations benchmark

This fixture mirrors role membership into SQL. For new role-sensitive applications use [K2-managed access](native-access.md). SmartObject ACL readback does not prove direct method protection.

Use this integrated development fixture for the [four-paragraph challenge](../assets/meridian/prompt.md). It composes service cases, multi-line quotations and adaptive expense drafts. It uses the local SQL service account and the validated Runtime and Workflow Importer. Supply two distinct approved Runtime FQNs. Do not infer them from browser data. The peer should have ordinary rights. Use a fresh two-letter prefix and a new private directory. MR is already used on the reference VM.

```powershell
$a=@{Prefix='XY';Directory=$absoluteNewFolder;EnvironmentName=$profileName}
& ./scripts/new-meridian.ps1 @a -Owner $ownerFqn -Peer $peerFqn -Mode Deploy -Confirm
& ./scripts/Test-Meridian.ps1 @a -Confirm
```

Generate is offline with respect to deployment and needs a separate fresh folder. Deploy creates three category trees, five databases, three services, SQL mappings, five roles, one published workflow and one shared profile with IIS assets. Verify is read-only on K2. Inspect partial writes before continuing. Never restart Deploy against existing data. Service Resume uses checkpoints. Invoke the individual remaining generators only after verifying all predecessors and checking for existing stores. The two other modules use the service profile by exact name. Preserve it while any consumer exists.

Use dedicated attended-dev (owner) and attended-peer (peer) sessions. Test-Meridian requires empty transaction stores and consumes the peer's one quotation. It verifies all modules, reconciles local package plans and runs the signed-in journeys. After an interruption inspect start.log, the SQL stage, live worklist and receipts. Resume only a known pending decision. Use quotation Reconcile before considering another mutation. For repeated checks run Verify, Test-MeridianSql -Confirm (parameterized procedure tests in a rolled-back transaction, which can consume identity numbers), Test-MeridianPlan and test-meridian-offline.cjs with playwright-core, axe-core and Edge. Run test-claims, test-quote-basket and test-draft-editor with -Confirm for isolated SQL regressions.

The service desk is a shared synthetic sandbox. Only the claims module applies the adaptive four-role ACL matrix. Its requester editor uses the DraftState capture contract, server-derived caller, stable line GUIDs and an optimistic revision per claim. Limit to 50 personal drafts, 25 lines, three centres and 32 KiB per PDF. The editor needs the managed JS. Quarantine is not scanning. Keep real documents out. No claims dispatch, Gantt registration or cross-environment promotion in this benchmark. For those capabilities use the specialist recipes. Manual browser Designer checks are separate from FormsManager round trips.
