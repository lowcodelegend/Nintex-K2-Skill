# Independent K2 application qualification

Started 20 December 2026. The original [eight phases](composable-applications.md) are the baseline. The existing synthetic slices are regression fixtures. None qualifies for level five merely by passing a deploy or SDK check.

## What counts

- L0 identifies the requirement. L1 documents when to select a pattern.
- L2 supplies an executable implementation, a reusable contract and negative tests.
- L3 deploys to K2 and verifies durable artifacts or observes an operation directly.
- L4 requires a signed-in user journey, a failure or denial at the relevant boundary and independent inspection of the resulting state. A redirect, screenshot, menu flag, successful script exit or synthetic unit test by itself is insufficient.
- L5 requires that journey again on a new namespace and fresh output from a business prompt with the installed release in a separate context. Record every question, repair, intervention and version. Reviewers with no implementation notes run sequentially. Repeat after material fixes. Never average a missing acceptance test out of a score.

For design decisions and research pair each claim with its observable downstream behavior. For infrastructure use the authenticated downstream journey plus failure, recovery and independent inspection. Keep a per-feature record. A planned or intentionally simulated boundary must stay visible.

## Pick the smallest useful check

For development, reproduce a defect on one affected surface. Check the proposed change there, keep a failing example as a regression and recheck a neighboring surface only if it shares that behavior. A narrow-screen label needs a measured header preview. A query change needs results for the affected caller and an unauthorized caller. A workflow change needs a task, its decision and the associated business state. Do not use a full application build for each edit.

Choose one representative application as the confidence check. Move to independent validation only after the relevant risk is resolved. Review the first independent build before running the other two. A clean first build counts as one of the three.

Run the complete signed-in trial at a qualification milestone. One clean run supplies the browser, storage, Designer and package observations for that application. Read the receipts and rerun the offline assertions. Do not replay live actions to recreate evidence. Requalify affected claims when a material change makes the original result inapplicable. A three-application release claim requires three original inputs and a single installed revision. Keep experiments, repaired runs and qualification evidence separate.

## Scope and gates

| Phase | Acceptance |
|---|---|
| 1. Reference investigation | Identify the reusable contract for a native register, a sequential approval and a runtime-routed case. Prove generated content has no reference framework dependency or fixed environment identity. |
| 2. Discovery | Handle ambiguous data-first and complete briefs, record decisions and wave order. Distinguish records, documents, hosting, authorization, existing sources, portability and concurrency. Reject unresolved or contradictory choices. |
| 3. Data | Native SmartBox CRUD, published single-source aggregates, indexed relational parent and child writes, role- and caller-scoped reads, exact totals, input validation and consistency on replay, conflict and denied operations. |
| 4. Composition | Project header, connected browse and edit actions, conditional intake, corrected drafts, replaceable Views, reusable commands, debug inheritance, responsive sections and accessible validation. Verify retained IDs, bindings and neighboring consumers. |
| 5. Dashboard | Personalized bounded lists, worklist, accessible charts, metrics, interactive filtering, drill-through, linked records, search, sorting, paging and saved searches. Exercise empty and populated states and restricted access. |
| 6. Business capabilities | Documents and metadata, file actions, versions, comments, history, participants, role administration and revocation, assignment, conditional notifications, business calendar, SLA, reminders and escalation. Include direct-call checks. |
| 7. Stages | Editor for definitions, snapshot, authorized runtime insertion and ordering, optional work, skip, cancellation, completion and reopening. Real K2 tasks, ad-hoc work, redirection, delegation, returns, resubmission and final decisions. Concurrent requests and uncertain outcomes must reconcile. |
| 8. Independent trials | Register, expenses and investigations. Verify native first, then styling and requested Gantt with separate isolation and accessibility checks. Verify Runtime, Designer, supported local package analysis, clean retirement and one inspectable flagship. |

## Environment agreement

Use the gap between trials to check deployment capacity, especially when sharing a VM with SQL Server. Free commit alone can miss low physical memory or blocked SQL grants. On this server the Forms update stopped after four of five Forms were attached to a new profile. A K2 session was waiting for a larger grant than SQL had available. Use authorized monitoring, wait for active writes to settle, and keep infrastructure recovery separate from an app retry. No universal worker limit follows from this VM.

Use disposable project names. Retain a verified synthetic flagship for inspection. Keep existing applications intact. Use local documents and explicitly simulated external integrations. Exercise notification behavior in an isolated outbox. No external delivery, live malware scanning, cross-environment import or claims about those systems. Test OIDC on two dedicated Edge profiles without reading or storing login data. Use the ordinary account for denial tests. Keep identity maps and receipts outside source control.

See the [short business prompts and joint review](qualification-prompts.md) and the [1.3.1 results](l5-results.md). The development observations below record earlier iterations. Later tests supersede an earlier limitation only where a separate result covers it.

## Development evidence, 20 December

- Register. Two generated SmartBox namespaces used different fields. Two signed-in users tested required inputs, Create, Save, cancel and confirmation, Delete, summary Query, drill-through, quick search, personal filter isolation, two sort directions, debug inheritance and a 375px viewport. Separate SDK inspection matched the amended sample and aggregate. Seeded paging returned 10, 10 and 4 different records. The replacement retained the consumers, changed only the chart View and rendered the new height. Local analysis found eight definitions and excluded datasets. Both registers were retired. Level four on these behaviors.
- Roles. Two signed-in subjects observed a live role move. SDK tests checked protected method inputs, spoofed properties and masked outputs on zero, one and three rows. The separate dispatch test proved the distinction between deployment, originator and engine identities. Level three for the task loop until exercised through authenticated forms.
- Workflow. Two workflow executions traversed native Confirm actions, correlated two different work references per instance and stopped. Only the execution principal could call the protected resolver. A task alone carries no authority to change a business record. The application must independently enforce this at submission and completion.

### Protected application development tests

- An expense submitter created and corrected a draft, added an exact 526.47 GBP line, uploaded a receipt and downloaded the same 16 bytes. A second account returned the claim after a missing reason was declined. The submitter amended and resubmitted. The second account held both approval roles. K2 reported a completed return, approval and finance task across two processes. SQL and the submitter dashboard agreed on the approved total and notices. This does not prove three-person segregation.
- Investigation administration moved to a separate Form. K2 verified 20 grants and three denials for the ordinary reviewer. Manager setup rendered, the direct reviewer link failed and K2 correctly enforced the relevant permissions. A participant could comment. After concurrent edits and removal, the open participant page could no longer write and a fresh dashboard omitted the case and notifications.
- A configured holiday changed the two-day deadline. The active snapshot retained a retired template step. The manager inserted, moved and skipped optional work, then delegated, redirected and escalated three different assignments. Escalation uses a separate, explicit SDK handoff. An early reminder and duplicate reminder failed. One reached the inbox. No email was sent.
- A separate ad-hoc process blocked closure. Direct Confirm without intent reissued work. A stale close required reload. The previous history survived reopening. The next cycle had three template stages and preserved six previous stages. Cancelling the new cycle and confirming its outstanding K2 task completed the process. Both primary and ad-hoc instances were reconciled against native reporting.
- These were development runs with repairs. File handling, missing column metadata, stale setup mappings, ordered refresh and a stage caption defect needed fixes. Fresh runs must test the release without repeating those repairs.

### Repeatable test harness

The first fresh expense deployment passed the unattended application test after sign-in. There were 27 SQL state checks, three reconciled K2 processes and direct denial on nine methods. The new investigation reached escalation. A concurrent browser preflight was mistaken for a worklist popup. After reading committed state, the run resumed at the outstanding task and completed with 32 SQL checks, three K2 processes and direct denial on ten methods. Treat that run as assisted. Subsequent runs use the exact opener. The live reviewer membership change was restored and checked in the original session.
