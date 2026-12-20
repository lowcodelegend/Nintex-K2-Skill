# Composable K2 applications

Design and delivery plan · 20 December 2026 · suite 1.1.0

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

Read-only inspection found separate stage definitions and instances, assignment, workflow, SLA and progress metadata, generic intake, detail, task and reporting Forms, a header, reusable actions, templates, a master workflow and task children. A separate service exposed reporting procedures. These are observations about a local reference implementation. No artifacts or framework dependencies are copied. The detailed broker internals and end-to-end workflow behaviour still require study.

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
| 1. Investigate | Inspect metadata and evaluate modern replacements without changing the framework | Catalog and stage contracts inspected. Full broker tracing remains open |
| 2. Discover | Resolve proportionate questions, technology choices, scope, dependencies and waves before generation | Resolver, Builder integration and automated decision tests |
| 3. Data and queries | Generate SmartBox schema, validate aggregate and expose an authorised reporting method | Live SmartBox and SDK aggregate reads. Publishing Designer Query methods remains a separate step |
| 4. Composition | Assemble native shell, substitute one business View and retain bindings | Live browse shell, offline draft replacement checks. Manual changes need review |
| 5. Dashboards | Native chart and metric recipes, personal lists, appropriate task queues and drill-through | Query to View generation tested offline. Live native chart rendered from a temporary aggregate snapshot. Direct binding to a published Query remains open |
| 6. Capabilities | Select related records, comments, documents, history, participants, assignment and notifications | Generated data shapes and runbooks. Wire and test each active operation before release |
| 7. Stages | Fixed, tracked, configurable or runtime-inserted stages | Stage schema and offline sequential transition tests. Live dynamic orchestration and concurrency remain open |
| 8. Benchmarks | Register, expense claims and investigations with denied access, Runtime, Designer and package checks | Three planning fixtures and disposable native register deployment. No claim of three complete live apps |

## Live sample evidence

A disposable SmartBox register, two Views and one Form deployed without a Style Profile. Signed-in Runtime displayed the project header and both synthetic records. All three debug tables followed showDebugTables. The SDK validated the single-source grouped COUNT and returned one category containing two records. A separate native Dynamic Chart rendered that value from a temporary SmartBox snapshot of the result. This proves the read and chart layers independently. All seven K2 artifacts, the three synthetic rows, categories and code reservation were removed. No external site, repository or host was provisioned.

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
