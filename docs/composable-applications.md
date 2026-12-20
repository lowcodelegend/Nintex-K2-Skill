# Composable K2 applications

Original design and baseline · 20 December 2026 · suite 1.2.0

The verification and limitations below describe the 1.2.0 baseline. Later work uses the [eight-phase acceptance criteria](l5-delivery.md) and [independent business prompts](qualification-prompts.md). See the [current phase table](phase-status.md), [independent results for 1.3.1](l5-results.md) and [1.4.0 styling change](profile-delivery.md).

## Goal

A short business request should yield an appropriate application with maintainable Designer artifacts. Select capabilities from the business process. Do not install a universal runtime framework. Build the simplest native slice first, including when the final experience calls for a Gantt chart. Preserve business decisions and manual work across iterations.

## Decisions agreed

- Lead with native Package and Deployment candidates. Analyse actual package contents and dependencies. Handle target permissions, connections, configuration data and external assets separately.
- Treat record storage, document repository and UI host as independent choices. Choose SmartBox for suitable new data. Respect existing systems of record.
- Use targeted discovery. A data-only request starts with the future application question unless already answered. Offer discovery now while delivering only the requested layer.
- Generate a stable Form structure with independently replaceable business Views. Forms coordinate. Views own local behaviour. SmartObjects and services enforce data operations. Workflows own tasks. Prefer designer-exposed semantics before visual styling.
- Native SmartForms without a Style Profile are wave one. Optional Style Profile and reviewed JS/CSS are wave two. Custom controls are wave three. Verify every applied wave. Always deliver a requested enhancement, or identify the blocker explicitly.
- Add runtime stages only when required. Defer a universal workflow engine, automatic running-instance migration, framework-wide versioning, reconciliation services and automatic designer merge.

## Reference investigation

Read-only inspection found separate stage definitions and instances, assignment, workflow, SLA and progress metadata, generic intake, detail, task and reporting Forms, a header, reusable actions, templates, a master workflow and task children. A separate service exposed reporting procedures. These are observations about a local reference implementation. No artifacts or framework dependencies are copied. Workflow metadata showed initialization, repeated stage selection, child dispatch, decision outcomes and independently correlated ad-hoc work. Only the public generator service contract was inspected. No legacy broker implementation is required.

## Storage architectures

| Option | Use | Deployment consequences |
|---|---|---|
| A. SmartBox | Native application-owned data and simple access | Verify standard CRUD, grants and data packaging |
| B. SmartBox with reporting SmartObjects | Independent queries over List results | Package Query method dependencies and confirm effective caller scope |
| C. SmartBox plus an external SQL extension | Cross-object projections that need additional calculation | Document supported data path, SQL grants, connection and deployment. No direct K2 database changes |
| D. SQL-owned data | Required relational constraints, transactions or protected procedures | Version schema and privilege changes separately |
| E. Hybrid documents | Combine any record model with K2 files, SharePoint libraries or another repository | Store references, validate repository ACLs and map integration and host dependencies separately |

An existing system of record is also a valid source. SharePoint as DMS does not imply SharePoint as intranet host. See the [document runbook](../skills/k2-builder/references/documents-and-hosts.md).

## Implementation sequence and acceptance

| Phase | Deliverable and acceptance | Evidence so far |
|---|---|---|
| 1. Investigate | Identify reusable concepts | Read-only review of catalog, Form events, public contracts and parent/child workflow metadata |
| 2. Discover | Select scope, storage, host and waves | Resolver and Builder tests cover data-first decisions, nine repository/host pairs, roles and wave ordering |
| 3. Data and queries | Publish a real reporting method | Native Query service discovery, source and type checks, SDK publish/readback, identity receipt and guarded removal |
| 4. Composition | Substitute a business View | Two live in-place View revisions retained GUIDs and consumers. Chart title and type verified in Runtime. Reordered properties did not change the generated grid order |
| 5. Dashboards | Bind chart and metric | Direct Query to native chart, category totals, empty results and a separate scalar count verified. Claims queues rendered. Interactive chart drill-through remains unverified |
| 6. Capabilities | Compose related features | Real participant, comment, File, event and task-link records. Claims service tested transaction and denial paths. External providers simulated, outbound notifications disabled |
| 7. Stages | Insert a stage during active work | Two live sequences with four child processes each. Single-writer coordinator with checkpoint checks. Distributed concurrency remains outside this fixture |
| 8. Benchmarks | Run three applications | Three bounded live slices and local package plans. See limitations below. The longer prompts are acceptance targets |

## Local verification on 20 December 2026

See [reproduction steps](../skills/k2-builder/references/benchmarks.md). No production release or second-environment import was attempted.

- Register. Created a reference Query in Designer and inspected its XML. Published a distinct native reporting SmartObject via SDK. Two devices and one furniture item matched three source rows, the scalar count returned three and deleting test rows returned zero groups. Signed-in Runtime rendered the chart and replacement. The next build used only the register brief and validated environment, passing all three deployment and verification checkpoints. This reference is read-only. The full maintenance editor and contextual drill-through remain separate work.
- Claims. The transactional SQL fixture used a private store, a procedure facade and an originator review task. A two-line claim totalled 51.00 at approval, revision two. Interrupted dispatch, recovery, stale changes, quarantine, file operations and denied approval were exercised. The signed-in desk rendered empty queues for a different identity. Browser entry through finance, correction and resubmission were not covered together.
- Investigations. The generated shared sandbox used eight SmartBox objects, one reporting object, ten Views, two Forms and four published processes. The coordinator inserted Advice while Review stayed active, completed Followup independently, then advanced through Advice and Close. Both runs ended at revision six. Verified a local nine-byte File round trip, chart, case state, history and stale request rejection. Signed-in Runtime showed the case and related data. This fixture uses one coordinator, local K2 Forms and documents. It does not exercise a protected multi-user case, an embedded site, branding or the optional Gantt wave.
- Integration. The local repository model covers lost upload responses, replay conflicts, stable identifiers, version changes, record and repository denial, revocation and allowed host origins. No live SharePoint site or custom provider was used. Package plans covered all three categories and identified the native reporting dependencies. Target grants, ACLs, packaging and promotion need target tests.

## Release checks and limits

Installed Builder 0.43.0, SmartForms 0.69.0 and Package Deployment 0.1.6 with backups. The installed tools passed three register and seven investigation checkpoints. Composition, data access, role policy, repository simulations and saved sign-in safety tests passed. The measured default application context was 4,713 o200k_base tokens. The largest individual reference was 1,940 tokens.

An earlier authenticated session rendered all three benchmarks. On the repeat deployment, Keycloak rejected saved Owner sign-in. The helper stopped after one submission. No fresh authenticated repeat or successful automatic sign-in is claimed. Use the [dedicated sign-in procedure](../skills/k2-smartforms/references/saved-sign-in.md) and confirm identity separately before testing writes.

Removed tracked synthetic data, retired the three deployments and verified QBR, QEX and QIV are available. SQL Server reported zero remaining fixture databases. No application from this run is left deployed. The release archive and checksums are in dist/native/1.2.0 in the local source repository.

## Reproduce

Use PowerShell 7.2+ from the repository root.

```powershell
$b = './skills/k2-builder/scripts'
& "$b/test-composition.ps1"
& "$b/Resolve-K2Application.ps1" -Design "$b/../assets/patterns/investigations.json" -Json
& "$b/New-K2Pattern.ps1" -Brief "$b/../assets/patterns/register.json" -Directory ./register-draft
& "$b/k2build.ps1" plan -Manifest ./register-draft/solution.json
```

Run with a fresh output directory. Configure the target through a validated profile. Confirm a unique short code and root before deployment. An open design or a successful offline plan does not prove enforcement. See [skill operating guidance](../skills/k2-builder/references/composition.md).

## Benchmark prompts

**Asset register.** Build a departmental equipment register with category, location, asset number and responsible team. Include search, maintenance and a compact overview. Prefer portable K2 artifacts.

**Expenses.** Build expense claims with multiple lines, receipts in SharePoint and standalone K2 Forms. Allow correction, approval and finance handling. Show authorised totals and a personal work queue. Keep the expense entry View replaceable.

**Investigations.** Build an investigation application hosted in SharePoint with library-backed evidence, controlled participation, optional legal review inserted into a running case and a Gantt schedule. Show the native schedule first, then branding and the interactive control.

Record questions asked, assumptions, manual fixes, unsupported operations, time to first working slice, evidence per wave and dependencies outside P&D. A passing design test is only the first benchmark checkpoint.
