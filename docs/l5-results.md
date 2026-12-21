# K2 application qualification

**Three independent builds covered all eight phases** under the agreed local scope. The review found 58 local evidence groups and 4 simulated groups. See the boundary for each feature below.

Run the [three business requests](qualification-prompts.md) using the [qualification criteria](l5-delivery.md). The requests are four short paragraphs in total. Give a new operator its own business paragraph and the common paragraph. Environment selection, private test identities and permission to make synthetic changes come separately.

See [phase status](phase-status.md) and the subsequent [profile delivery change](profile-delivery.md).

## Release and method

- Eight installed application skills came from suite **1.3.1**, commit `55a6a5c1c372ffff94d48dbe729ca5d623049e23`. The two optional broker skills remained unchanged. The test server ran self-hosted K2 Five. There was no custom broker installation.
- Operators in independent contexts translated requests into inputs for the installed generator. Each worked in a distinct directory and namespace. They ran sequentially without access to development notes or previous implementations. The coordinator reviewed the original prompts, inputs and achieved behavior separately from the automated checks.
- Native Forms came first. A scoped Style Profile with hosted CSS and JavaScript followed. Only the investigation requested the final control wave. Each wave had authenticated Runtime observations and separate Designer and local package checks.
- A group can include several assertions. Repeated checks on successive waves count separately. Counts describe what ran. They do not measure overall product coverage.

| Business request | Run time | Local groups | Simulated | Native → styled → control definitions | Retention |
|---|---:|---:|---:|---|---|
| Studio inventory | 3m 31s | 18 | 0 | 16 → 17 | Retired |
| Travel reimbursements | 6m 27s | 16 | 2 | 36 → 37 | Retired |
| Investigation desk | 11m 10s | 24 | 2 | 40 → 41 → 41 | Retired later |

Times cover the installed runner from generation through verification and local analysis. They exclude interpretation, review and cleanup.

| Project | Wave | Form editors | Embedded View instances | Events | Designer CSS changes / nodes | Lowest contrast sample |
|---|---|---:|---:|---:|---:|---:|
| Studio inventory | native | 5 | 12 | 95 | 0 / 697 | 2.46:1 |
| Studio inventory | style | 5 | 12 | 95 | 0 / 697 | 6.67:1 |
| Travel reimbursements | native | 3 | 26 | 100 | 0 / 696 | 2.46:1 |
| Travel reimbursements | style | 3 | 26 | 100 | 0 / 696 | 6.67:1 |
| Investigation desk | native | 4 | 28 | 124 | 0 / 695 | 2.46:1 |
| Investigation desk | style | 4 | 28 | 124 | 0 / 695 | 6.67:1 |
| Investigation desk | control | 4 | 28 | 125 | 0 / 695 | 6.67:1 |

**Three complete builds took five starts. Only expenses passed on the first start.** None of the three accepted runs needed application changes, a replacement input or a rerun of a failed operation. The investigation needed one infrastructure intervention. During a wait for SQL memory grants the coordinator asked Windows to trim the resident pages of the K2 IIS worker. SQL resumed and the same operation finished. This was an independent build with host assistance. It does not establish unattended reliability.

The first register attempt passed the native tests and stopped while attaching its Style Profile. SQL Server reported memory pressure and stalled grants at the same time. The diagnostic log did not preserve the exact CLI cause. There was no replay. The coordinator verified the original identities and profile consumers, backed up the single owned checkout and retired the incomplete project. A fresh independent operator received the identical prompt and release. A scheduling question on the interrupted attempt did not affect the business brief. The first investigation attempt stopped during a browser click. SQL showed the stage move had committed and the skip was still pending. A focused check and an assisted continuation from the pending action completed the three workflows and verified 44 stored checks before cleanup. The click timeout was not traced to a definitive cause. That run is excluded from the independent results.

## What the short prompts produced

### Studio inventory

Six required fields, a shared SmartBox register and a separate native Query were generated together. Units used Number. Replacement cost used Decimal. Category drill-through, the keyboard summary and the Cameras and Lighting buttons led to matching records. Tests covered quick search, private filters under two accounts, sorting and all 24 records across three pages. Row selection opened focused details. Inline editing and a subform covered save, validation and cancellation. An in-place chart edit kept its consumers and neighboring definitions intact.

The 320px filter capture showed the complete four-letter badge, search and paging controls. The grid retained its own horizontal scroll. Native and styled keyboard actions and personal filter isolation were checked. Separate fractional-unit rejection and full mobile editing inside both secondary editors were outside this run. See [list settings, title bars and editor patterns](../skills/k2-smartforms/references/list-experience.md) and [Style Profile guidance](../skills/k2-style-profiles/references/list-controls.md).

### Travel reimbursements

The expense operator chose protected SQL records, K2 roles and tasks, itemised claims, mandatory receipts and a spending report. The review durations defaulted to three and two working days. The hint changed from “Short summary” to “Trip or client visit” after initial publication. One View advanced and 43 named controls retained their identities.

An AED 725.50 claim was returned, corrected, resubmitted and approved by Team lead and Finance check. The AED 725.49 route excluded Finance and the lead rejected that claim with a required reason. SQL matched four decisions and three finished processes. The dashboard showed AED 1,450.99 across two claims and AED 725.50 approved. A former reviewer saw zero claims and zero value. Testing included versioned receipts, denied calls to ten protected methods before and after, and a separate 105-record exercise across 11 pages. Below-threshold approval and a nonmanager submitter were outside the browser test.

### Investigation desk

The retained project uses a native case workflow per cycle with a separate correlated process for independent work. Initial working-day targets were two for Triage, three for optional Site inspection and one for Release decision. The trial changed future definitions, retained the active snapshot, added and moved runtime work, rejected missing reasons, skipped an optional step and used a holiday to calculate the deadline.

The two accounts exercised direct Setup denial, a K2 role change and restoration, participant comments and open-page revocation, competing edits, versioned evidence, delegation, redirection and loss of the former assignment. An early reminder and a duplicate were rejected. The successful reminder reached the local inbox. Independent work blocked early closure. A native confirmation without an authorized business intent reissued work. The completed case reopened with a new snapshot and the second cycle was cancelled.

K2 and SQL reconciled three process instances, seven work records, ten dispatch receipts, nine stage records and 40 history entries. There were 44 stored-state checks and denials on eleven protected methods. The simulated calendar was reset. Two drafts had no workflow, stages or documents. The native schedule remained available after the custom Gantt was added. The assigned account saw the matching dates and progress on six activities. The other account saw an empty schedule. Checks included keyboard selection, refresh, the registered archive hash and Designer isolation.

## Eight phases and their observable results

| Phase | Result checked in the independent runs |
|---|---|
| 1. Reference contracts | Generated identities, bindings and definitions belonged to each project. The apps did not require the reference framework or its example services. |
| 2. Discovery | Each operator converted a short prompt into a checked brief. The resolver exercised incomplete data-first decisions and rejected unresolved storage, ownership, repository, authority and wave choices. |
| 3. Data | SmartBox records and a single-source Query matched. Protected procedure results were checked against application SQL, transaction outcomes and role denials. |
| 4. Composition | The shared header, debug parameter, three editor paths, in-place updates and parent changes were exercised in Forms. Control identity and neighboring consumers were compared. |
| 5. Dashboards | Category and status selection, personal filters, keyboard equivalents, sorting, paging, totals and restricted empty states were checked. |
| 6. Capabilities | The tests covered actual native files, role changes, comments, notices, transfers and a working calendar. Connector and embed results apply only to the simulators. |
| 7. Stages | K2 reporting matched returns, financial routing, an active snapshot, insertion, optional skip, delegation, independent work, closure, reopening and cancellation. |
| 8. Release | Three isolated operators delivered complete results on one release. Native, styled and requested control waves each had Runtime, authoring and package evidence. |

Evidence is attached to specific behaviors. The benchmark does not rate every possible configuration of each skill.

## Where the evidence stops

- The register deliberately permits shared edits. Personal saved filters are user-specific. For confidential records, enforce data access separately from Form visibility. The protected examples use SQL procedures and connected-user SmartObjects. They do not claim the same row protection for unrestricted SmartBox CRUD.
- The two-account expense trial uses one ordinary reviewer for both decision roles. Three-person separation would need a third account. K2 workflow decisions and SQL writes have separate commit boundaries. Match intent and receipts against current work before recovery.
- K2 File upload and download used application-owned SQL storage. SharePoint, custom repositories and embedded hosting used simulations with no external requests. No live provider, outbound email or scanning service was tested. Inbox reminders, clock changes and the escalation handoff were triggered explicitly.
- Designer checks opened the Form editors and inspected rules without saving. CSS comparisons sampled the Designer page. Keyboard checks, small viewports and solid-background contrast samples do not establish full accessibility. The lowest sampled value rose from 2.46:1 on K2 Modern to 6.67:1 with the project profile.
- Local package analysis inventoried native definitions and excluded data. No archive import, promotion, rollback or testing on another target took place. Plan the SQL database and services, execution identities, membership, grants, shared files, workflow publication and control registration separately. Verify actual archive resources at promotion.

## Context and reproduction

Measured with `o200k_base` on the installed suite. The ten core files total 6,359 tokens. The six-file application set totals 4,735. The 90,310 reference tokens are available on demand. The largest reference is 1,940 tokens.

| Skill | SKILL.md | All optional references |
|---|---:|---:|
| k2-builder | 1,007 | 26,094 |
| k2-dotnet-service-brokers | 369 | 484 |
| k2-jssp-service-brokers | 328 | 559 |
| k2-package-deployment | 481 | 2,781 |
| k2-smartbox-smartobjects | 446 | 1,732 |
| k2-smartforms | 1,168 | 26,863 |
| k2-smartforms-web-components | 429 | 3,378 |
| k2-sql-smartobjects | 702 | 7,286 |
| k2-style-profiles | 647 | 11,516 |
| k2-workflows | 782 | 9,617 |

Illustrative five-file reading sets use 4,875 tokens for a register, 4,967 for an expense and 4,997 for an investigation. These are file sizes. Conversation, automatic discovery, commands, tool results and additional references change the actual context. Reproduce with `python build/measure-skills.py --check --trials --root PATH_TO_INSTALLED_SKILLS`.

The [review instructions](qualification-prompts.md#check-all-three-together) describe how to verify the original inputs, compare receipts and generate a local interactive report. The private workspaces keep identity maps, original records, captures and operational logs off Git.

## Earlier work excluded from acceptance

During development, a browser could render a chart while its Designer event still had unresolved bindings. Typed file inputs and native chart data-source bindings are now covered in authoring checks. Separate investigation runs encountered a delayed recipient lookup and a delayed tab change. Recovery followed live assignment and stored-state checks. Runs that needed an application repair, browser continuation or manual task action were excluded. A small-screen project badge wrapped even though its page had no horizontal overflow. The shared Style Profile now protects the code and the test measures it directly.

For subsequent changes, check the affected feature first. Use one representative app to establish confidence, then review the first independent run before commissioning the others. Keep the inputs and acceptance evidence for the same release.
