# Skill learnings

This project-local log captures reusable evidence for improving the K2 skills that created or maintained this solution. It is a handoff queue, not authorization to edit installed skills.

- Initialized: 2026-10-28
- Last reviewed: 2027-01-02
- Next learning ID: `K2L-0275`
- Active skill owners: $k2-builder, $k2-package-deployment, $k2-smartbox-smartobjects, $k2-smartforms, $k2-smartforms-web-components, $k2-sql-smartobjects, $k2-style-profiles, $k2-workflows

## Status and disposition

Use one status: `observed`, `proposed`, `ready`, `implemented-locally`, `submitted-upstream`, `accepted`, `rejected`, or `superseded`.

Use one disposition: `local-commit`, `upstream-code-pr`, `upstream-docs-pr`, or `undecided`.

IDs are immutable and never reused. Before adding a learning, search for equivalent evidence and update the existing entry instead of creating a duplicate. Increment `Next learning ID` after assigning an ID.

## Review queue

| ID | Status | Priority | Affected skill owners | Disposition | Summary |
|---|---|---|---|---|---|
| K2L-0026 | implemented-locally | high | $k2-smartforms | local-commit | Preserve staged children during master hydration |
| K2L-0027 | implemented-locally | high | $k2-smartforms, $k2-sql-smartobjects | local-commit | Exercise native filters and visible requirements |
| K2L-0029 | implemented-locally | high | $k2-smartforms, $k2-style-profiles | undecided | Check actual focusable controls and generated asset revisions |
| K2L-0028 | implemented-locally | high | $k2-builder, $k2-package-deployment | local-commit | Verify ownership and recovery at each boundary |
| K2L-0030 | implemented-locally | high | $k2-smartforms, $k2-builder | undecided | Guard dependent lookups and group section rules |
| K2L-0031 | implemented-locally | high | $k2-sql-smartobjects, $k2-smartforms | undecided | Exercise decimal readers on populated rows |
| K2L-0001 | implemented-locally | high | $k2-smartbox-smartobjects, $k2-smartforms | local-commit | Native SmartBox financial and Form generation coverage |
| K2L-0002 | implemented-locally | medium | $k2-smartforms | local-commit | Use native text wrapping by default on generated labels |
| K2L-0015 | implemented-locally | high | $k2-smartforms | local-commit | Scope Form validation expression sources and verify embedded View property-action context |
| K2L-0016 | implemented-locally | high | $k2-package-deployment | local-commit | Export every reviewed artifact, verify native inventory and report size as an evidenced warning |
| K2L-0014 | implemented-locally | high | $k2-workflows, $k2-smartforms, $k2-builder | local-commit | Explicit console authoring context, category identity and truthful submission checks |

| K2L-0003 | implemented-locally | high | $k2-workflows | local-commit | Explicit stage-router and arbitrary task outcomes with native IPC returns |

| K2L-0004 | implemented-locally | high | $k2-workflows | local-commit | Native IPC Designer metadata and coupled wait flags |
| K2L-0005 | ready | high | $k2-workflows | local-commit | Semantic workflow placement, native ports and independent layout acceptance |
| K2L-0011 | proposed | high | $k2-builder, $k2-style-profiles, $k2-sql-smartobjects | undecided | Remove demo-environment bindings from reusable examples |
| K2L-0012 | implemented-locally | high | $k2-workflows, $k2-builder | local-commit | Author workflow drafts through the Workflow Import Service |
| K2L-0013 | proposed | high | All ten K2 skills | upstream-docs-pr | Track Nintex API support by operation |

## Learning entries

### K2L-0014 — Separate OS elevation, console authoring and workflow data contracts

- Status: implemented-locally
- Priority: high
- Affected skill owners: $k2-workflows, $k2-smartforms, $k2-builder
- Disposition: local-commit
- Observed behavior: A limited administrator token hid Designer dependencies. After elevation, Integrated console authoring still failed because it used web-context helpers. Category JSON/id assumptions caused a separate null-value error; optional SmartBox date mappings caused a real runtime error.
- Evidence: [Repair report](workflow-console-repair.md), offline regression tests, live Integrated doctor, disposable workflow publication/cleanup, published expense approval and recovered single test instance. The browser-created header lacked child rows and is not recorded as a complete UI pass.
- Implemented change: Explicit authenticated public client in both modes; readable-path preflight; typed category display-path handling; exact request-reference checks; required-only status writes; in-place Submit presentation; invalid-child validation; multi-state/next-day Pre-fill verification; improved skill guidance.
- Acceptance criteria: Authentication guard negatives continue to fail; publication and native integration succeed without changing credentials or deleting the Form; optional values survive status writes; browser and API persistence evidence remain distinct.
- Feedback history:
  - 2026-11-13 — User explicitly requested repair, root-cause/skill-report improvements, commit and push. Implemented and validated in the development repository; installed skills will be refreshed through packaging.

### K2L-0002 - Native label wrapping should default to true

- Status: implemented-locally
- Priority: medium
- Affected skill owners: $k2-smartforms
- Disposition: local-commit
- Observed behavior: Source-derived stage placeholder Forms contain long explanatory captions. Installed native Label metadata exposes WrapText as a Boolean with a false platform default; generation had not overridden it.
- Evidence: Live Label metadata inspection; regression coverage for namespaced View and Form Labels, existing false values, complete Boolean triples, unrelated-control preservation and idempotence; a disposable native Form/View verified fourteen wrapped labels. Seven actual placeholder Views were updated through guarded identity-preserving repair with backups and dependency checks.
- Implemented change: Apply WrapText=true to native Label controls at the end of View and Form generation. Preserve existing data controls and content, use native metadata without CSS, and leave older saved definitions untouched until explicitly regenerated or repaired.
- Acceptance criteria:
  - Every generated Label persists WrapText=true with DisplayValue, NameValue and Value all true.
  - Current placeholder View and Form identities remain stable, their explanatory content is preserved, and all labels wrap in the saved native definitions.
  - SmartForms build/self-tests and the disposable native deployment pass.
- Feedback history:
  - 2026-10-28 - User explicitly requested the default, application update, commit and push. Source changes are in the development repository; installed skills are refreshed through packaging rather than edited in place.

### K2L-0001 — Native SmartBox financial and Form generation coverage

- Status: implemented-locally
- Priority: high
- Affected skill owners: $k2-smartbox-smartobjects, $k2-smartforms
- Disposition: local-commit
- Observed behavior: Native Number rejected fractional loan rates. Native identity DataLabels were rejected by read-only transformations, captioned labels were ambiguous in shared rows, Admin CRUD validation assumed Update, and the SDK reader parsed invariant decimal wire values using the Windows en-DE locale.
- Evidence: Added self-tests for native Decimal generation, explicit non-key type-widening guards, intrinsically read-only AutoGuid DataLabels, captioned unbound labels sharing a row, native Save/SQL Update Admin contracts, and invariant numeric parsing. Live disposable tests preserved an existing record/key through Number-to-Decimal widening and round-tripped 6.25 and 12500.01 through native Create/Load/Save/Delete. A full two-View native test Form passed authoring hydration and verification. The dependent loan project subsequently deployed and verified nineteen Views and ten Forms with fractional fixtures and all lookup sources.
- Implemented change: Native Decimal support with explicit per-property widening opt-in; read-only display-control and caption-aware label handling; Save-aware Admin validation; invariant CLI numeric parsing. Existing bounded lookup sampling and all unrelated update guards remain in place.
- Acceptance criteria:
  - Build self-tests and live fractional CRUD/identity-retention checks pass.
  - Native Forms with hidden AutoGuid keys, controlled lookups and friendly labels deploy and verify without changing source property names.
  - Unapproved property type/key changes remain rejected.
- Feedback history:
  - 2026-10-28 — User explicitly authorized repairs and requested one commit/push containing repairs plus removal of the optional lifecycle-design skill and its direct dependencies. No runtime customization is introduced.

<!--
Copy this block for each learning and remove this comment wrapper.

### K2L-0001 — Concise learning title

- Status: observed
- Priority: high | medium | low
- Affected skill owners: $k2-smartforms, $k2-builder
- Disposition: undecided
- Observed behavior: What happened, including the expected and actual behavior.
- Evidence: Reproducible project paths, commands, build/K2 versions, screenshots, or redacted output. Never include secrets.
- Recommended skill change: The reusable instruction, validator, generator, example, or documentation improvement.
- Acceptance criteria:
  - A measurable result that proves the improvement.
  - A regression or forward-test expectation where appropriate.
- Feedback history:
  - YYYY-MM-DD — Learning created from project evidence.
-->

## Review history

- 2026-11-13 — Reviewed the workflow-repair milestone. The authorized source commit contains the implementation, tests and guidance; attended two-line Submit verification remains explicitly tracked in the demo project. No unrelated working changes are included.

- 2026-10-28 — Feedback loop initialized for $k2-builder, $k2-smartbox-smartobjects, $k2-smartforms; no learnings recorded yet.

- 2026-10-28 — Reviewed the repair milestone; source changes and regression tests are ready for the authorized combined commit. No additional upstream PR is needed for this directly authorized source change.

### K2L-0003 — Native stage routing needs explicit, independent contracts

- Status: implemented-locally
- Priority: high
- Affected skill owners: $k2-workflows
- Disposition: local-commit
- Observed behavior: The legacy lifecycle generator assumes eight stages and a resolver/storage contract. The approval generator assumes two SmartForms decisions. A six-stage NAC process with a third Credit result must not be flattened to fit either template. Existing IPC return generation also incorrectly wrapped an Expression in a SmartObject mapper row, causing a native deployment cast error. A missing workflow category was returned as an empty object, causing a null category-ID cast during first deployment.
- Implemented change: Separate prototype stage-router and stage-task kinds with explicit stages/transitions, one-or-more task actions, native Set Variables results, synchronous scalar IPC, live target-ID/text-field checks, bounded human recovery for unexpected results, and saved-contract verification. Correct native IPC return Expression generation and normalize missing category responses. Resolve sanitized workflow category names by authoritative ID and remove only exact manifest-owned stale Workflow links after runtime/Designer deletion. Existing approval and resolver lifecycle templates remain intact.
- Evidence: Regression self-tests; eight exact disposable LON.Spike workflows on K2 build 5.1021.26292.1; six-stage KYC/bypass/rework/rejection/cancellation paths and mismatched-result recovery. Loan project spikes/workflow-router retains manifests, deployment logs, scenario checkpoints, exports and cleanup records.
- Acceptance criteria: Native compile and execution prove three-action Credit returns, a fresh Credit instance after additional information, preserved request-ID correlation, each terminal branch, and human recovery instead of silent success. Invalid graphs, missing/incorrect child fields/IDs and saved-definition drift must be rejected.
- Boundary: Prototype explicit URLs/scalar text only. Native task-only SmartForms integration, dynamic Settings recipients, business persistence/rules, reminders and external integrations remain unimplemented and explicitly rejected where applicable. No custom runtime components or installed-skill edits.
- Feedback history: 2026-10-29 — User authorized a tooling spike before building the loan workflows. Work isolated on spike/loan-stage-router with prerelease k2wf 0.19.0-spike.1; stable installed packages remain unchanged.

- 2026-10-29 cleanup review — Native deletion left eight Workflow category-data links. Exact type/full-name/leaf matching removed each declared link through CategoryServer; the category was retained while other links remained and deleted only when empty. Loan Data, Forms, Views and Admin category IDs were preserved. Regression tests cover alias IDs and foreign-link retention. No commit, push, stable install or production release was performed for this spike.

### K2L-0004 — Native IPC runtime success does not prove Designer configuration

- Status: implemented-locally
- Priority: high
- Affected skill owners: $k2-workflows
- Disposition: local-commit
- Observed behavior: User review found the subprocess action was incorrectly authored despite runtime success. The supplied Example/Parent-Single and Public Folder/Parent-Multi use wizard 3004 and SubWorkflowStep at event and activity levels, with native folio and mapper metadata. Multiple/All also requires synchronous=true together with waitMode=1; the first new runtime test exposed immediate continuation when synchronous was absent.
- Implemented change: Native IPC widget/activity metadata, selected workflow display title/full-name selection, folio mapping, coupled multiple wait flags, scalar-return guards, read-only export by Designer ID and fixtures captured from the supplied examples. Prepared as 0.19.0-spike.2 on spike/loan-stage-router; stable installed 0.18.4 remains unchanged.
- Evidence: Loan project evidence/workflow-layout-ipc/result.json, embedded DesignerIpcFixtures.json, native fixture self-tests, one/three-child input/folio/wait/result tests and the user's Both look correct confirmation for the Single IPC panel.
- Acceptance criteria: Native widget/configuration opens correctly; the parent waits for one/all children as configured; input, folio and scalar results match; unsupported Multiple/All scalar mappings are rejected.
- Feedback history: 2026-10-29 — User requested iteration using two native examples. Five new LON examples are retained; original supplied definitions were exported read-only. No commit, push or active-skill upgrade was performed.

### K2L-0005 — Place workflow semantics before routing connectors

- Status: proposed
- Priority: high
- Affected skill owners: $k2-workflows
- Disposition: local-commit
- Observed behavior: Assigning every connector a left-side detour created poor canvases. Binary cascades and a shared End placed above task results obscured three-outcome decisions and rework.
- Prepared change: Reviewed native JSON templates with a main spine, side stages, one multi-outcome task decision, local terminal paths, explicit caption offsets and reserved return corridors. Optional Python helper routes an already placed graph around node/caption rectangles and audits exact native port endpoints. The generic C# stage generators still need the approved semantic placement/topology port before a default rollout.
- Evidence: All five saved definitions match plans; geometry checks have zero diagonal/port/node/caption errors; helper tests cover preservation, idempotence and invalid plans. User confirmed the Three Outcomes layout in Designer; the new six-stage router completed its additional-information rework path with a fresh Credit child.
- Acceptance criteria: Preserve business rules and all outcomes; no connector crosses node bodies/captions; original references remain valid; native Designer review and runtime rework tests pass. Require the pending generic generator port before promoting the defaults.
- Recommended next actions: Port the approved task/stage placement into the generator in one focused workflow-skill change; retain native fixtures/geometry checks as regressions; document runtime, authoring and layout acceptance separately.
- Feedback history: 2026-10-29 — Iterated layout twice and retained LON.Example IPC Child/Single/Multiple, Three Outcomes and Loan Router for user review. A local prerelease package is prepared and isolated; rollout is pending.

- 2026-10-29 correction — User rejected the router's direct task links and parent recovery, then rejected a cleaner linear example as the wrong state-machine pattern. Only Three Outcomes layout and IPC Single panel were previously accepted. Current horizontal central-dispatch example is awaiting actual Designer acceptance.

- 2026-10-29 screenshot review — Loan router1.jpeg exposed remaining fit-to-window/readability issues: wide spacing, alternate caption sides and inconsistent child return exits. Current compact comparison ID 52 preserves executable semantics and ID 51's user checkout, reduces action span 30% and route width about 26%, and aligns row/captions/return shapes. The portable state-dispatch template, reference guidance and regressions now encode this layout; source remains uncommitted, generic builder port and actual Designer acceptance pending. Loan compact-result.json contains saved/executable equality, geometry and two runtime scenarios. Recommended source destination: the focused pending layout port; acceptance includes actual Designer readability and preserved contracts. No installed skill, commit or push changed.

### K2L-0006 — User tasks must pass through complete native decisions

- Status: implemented-locally
- Priority: high
- Affected skill owners: $k2-workflows
- Disposition: local-commit
- Observed behavior: One-action task links bypassed decisions despite runtime success. User requires one task decision carrying all actions, including single-action tasks.
- Implemented change: Corrected portable one-action examples and current loan stage/recovery examples; added validate-workflow-structure.py and negative regressions for direct links, missing outcomes, task references and unrouted branches.
- Evidence: Loan docs/workflow-state-router.md, state-result.json and source fixture tests.
- Acceptance criteria: Every task enters its complete decision; saved/live and negative tests pass. Generic builders must adopt it before release.
- Feedback history: 2026-10-29 — Draft source updates authorized; commit/push conditional on user acceptance, not yet given. No installed skill edited.

### K2L-0007 — State-machine stages return destinations to one central dispatcher

- Status: implemented-locally
- Priority: high
- Affected skill owners: $k2-workflows, $k2-builder
- Disposition: local-commit
- Observed behavior: Parent-owned per-stage transition rules and a linear spine do not model arbitrary state jumps. NAC stage logic owns the next-stage choice.
- Implemented change: Native portable state-dispatch templates, one central parent decision, scalar NextStage outputs, direct stage-owned tasks/rules, horizontal ordered dispatch, intentional return corridor and child recovery. Added state-router topology checks and fixture regressions. The generic C# builders remain pending.
- Evidence: Loan state-inventory.json IDs 43–48 version 2 plus State Recovery 50 and State Router 51; ten runtime scenarios with one unchanged parent and all entry stages; exact saved definitions and geometry checks.
- Acceptance criteria: Child→hub→any stage is supported; backward rework, unknown recovery and correlation pass; user accepts actual Designer layout. The 36 possible stage pairs are structurally covered, not individually runtime-tested.
- Feedback history: 2026-10-29 — User supplied NAC screenshot and clarified horizontal central dispatch. Source/native example work remains uncommitted; await specific acceptance before generic generator rollout and commit/push.

### K2L-0008 — Native activity titles have a distinct character contract

- Status: observed
- Priority: medium
- Affected skill owners: $k2-workflows
- Disposition: local-commit
- Observed behavior: Native compile rejected a Set Variables activity caption containing colon; hyphen replacement compiled. Workflow namespace names and action strings must not inherit this restriction without evidence.
- Evidence: Loan state-router generation and first rejected stage compile; current title Next stage - KYC.
- Recommended skill change: Add artifact-specific plan-time activity-title validation and regression fixtures.
- Acceptance criteria: Invalid activity captions are rejected before deployment while allowed workflow namespaces and exact task actions remain unchanged.
- Feedback history: 2026-10-29 — Logged as a focused follow-up, not silently included in global validation.

- 2026-10-29 review — Recommended source actions: task-decision and central-NextStage generator port (K2L-0006/0007), horizontal semantic layout and return-corridor port (K2L-0005), and activity-title validation (K2L-0008). Acceptance requires saved/native/runtime/Designer parity and targeted positive/negative checks. Destination: focused source commits on spike/loan-stage-router after the user's explicit outcome acceptance. No commit/push or release upgrade yet.


### K2L-0009 — Modern custom controls can travel through P&D

- Status: implemented-locally
- Priority: high
- Affected skill owners: $k2-package-deployment, $k2-smartforms-web-components
- Disposition: local-commit
- Last reviewed: 2026-11-11
- Observed behavior: Release planning incorrectly required the LoanPilot modern sidebar ZIP to be installed independently before Forms. Both skill entrypoints/references now distinguish modern K2 5.9+ P&D support from legacy DLL-control guidance and separately hosted assets. Standalone ZIP installation remains an independent/fallback path.
- Evidence: Official Nintex Custom controls documentation, Considerations: https://help.nintex.com/en-US/nintexautomation/userguide/current/Content/Create/K2Designer/Controls/CustomControl/CustomControls.htm . Source checked 2026-11-11. LoanPilot v1 plan requires archive inspection of the actual control definition/resources rather than inferring inclusion from platform capability.
- Acceptance criteria: State modern-control P&D support and target 5.9+ requirement; verify artifact/resources and target conflicts; distinguish P&D deployment access from Control Administrators management permission; preserve external asset obligations and package/deploy approval gates.
- Feedback history: 2026-11-11 — User requested source-skill fixes plus commit/push of recent skill work. Updated entrypoints and linked deployment references; installed skills refreshed through the package installer after source validation. No K2 application/target deployment is authorized by this skill-maintenance task.

### K2L-0010 — Package Data is a first-class demo-data delivery path

- Status: implemented-locally
- Priority: high
- Affected skill owners: $k2-package-deployment
- Disposition: local-commit
- Last reviewed: 2026-11-11
- Observed behavior: Planning selected a separate sample-data loader even though requested examples were native SmartBox datasets. The CLI already supports explicit include independently of data classification; the prose incorrectly restricted recommendations to reference datasets.
- Implemented change: Document Package Data as the preferred path for explicitly selected eligible synthetic demo/sample datasets. Keep truthful transactional classification and action=include, while auto still excludes transactions. Describe whole-dataset export, separate target import decisions and absence of workflow-instance migration. Use a loader for actual subset/merge/remapping requirements, rather than requiring it for every demo.
- Evidence: Existing k2package.ps1 Resolve-SmartObjectDataPlan eligibility logic; LoanPilot plan successfully selects six synthetic transactional datasets plus ten reference datasets. Official SmartObject Data option: https://help.nintex.com/en-US/K2cloud/userguide/current/Content/PackageAndDeploy/Create-a-Package.htm . Source checked 2026-11-11.
- Acceptance criteria: Native provider/CRUD/key eligibility remains mandatory, explicit include preserves classification, whole-dataset semantics are disclosed and no implicit operational-history/configuration inclusion is introduced. Existing transactional auto-exclusion, SQL/external rejection and creation/deployment confirmation gates remain.
- Feedback history: 2026-11-11 — User explicitly authorized this correction and commit/push. No CLI data-selection logic needed changing; fixed the decision guidance and added a manifest example. No application data or packages created by this repository maintenance.

## Review history — 2026-11-11

- Reviewed K2L-0003 through K2L-0010. User now authorizes committing/pushing the pending workflow spike, fixtures and layout tooling; prerelease labels and documented acceptance limitations remain. Workflow self-tests and three Python fixture suites pass. Package policy corrections follow verified primary documentation and the existing explicit-include capability.
- Suggested follow-ups: K2L-0006/0007 generic task-decision/central-dispatch generator port after acceptance; K2L-0005 actual Designer readability validation; K2L-0009 modern-control archive inclusion and clean-target import evidence. These are not silently promoted or claimed complete by the documentation change.

### K2L-0011 — Reusable examples retain demo-environment bindings

- Status: proposed
- Priority: high
- Affected skill owners: $k2-builder, $k2-style-profiles, $k2-sql-smartobjects
- Disposition: undecided
- Observed behavior: A tracked-text audit excluding the repository's spikes directory found demome endpoints in 30 files, including six files under packaged skills. Bundled corporate-workflow and expense-claim examples retain demo Runtime URLs and require a Style Profile named PSF UX v1; three bundled SQL manifests name the demo service account; request-management seeds a fixed demo administrator. The Northstar style example also retains demo asset URLs and a trusted authentication host. copy-example.ps1 copies these values without environment substitution.
- Evidence: skills/k2-builder/assets/examples/{corporate-workflow,expense-claim}/{smartforms-manifest.json,solution-manifest.json}; skills/k2-builder/assets/examples/{corporate-workflow,expense-claim,request-management}/manifest.json; skills/k2-builder/assets/examples/request-management/sql/001_request_model.sql; skills/k2-style-profiles/assets/examples/northstar-native-homepage/{style-profile-manifest.json,runtime-validation.json}. Repository-only examples additionally contain a fixed workflow assignee, IIS paths, deployment identifiers, and local browser evidence paths.
- Recommended skill change: Resolve deployment-specific URLs, SQL service principals, and workflow destinations from the validated environment or explicitly selected inputs; use reserved example hosts in portable templates. Keep recorded deployment evidence distinguishable from reusable inputs. Review fixed IIS/Edge paths separately from intentional localhost and platform defaults.
- Acceptance criteria:
  - Reusable packaged examples contain no demo-environment domain or demo Windows identities.
  - Copying and configuring an example against a different validated environment produces that environment's endpoints and principals without manual searches.
  - Preserve XML namespaces, documentation links, public mock-API examples, and intentional local debugging endpoints.
- Feedback history: 2026-11-12 — User requested an environment-specific-value audit, identified demome as a search keyword, excluded spikes from the audit, and authorized removing the repository spikes directory. Removed that directory and ignored future local spikes. Example remediation remains a proposed follow-up.

## Review history — 2026-11-12

- Reviewed environment portability outside spikes. Recommended next actions: resolve copied builder example endpoints/principals; generalize Northstar asset/authentication settings; separate historical deployment evidence from reusable configuration. Destinations: focused builder/style-profile changes after authorization. Existing workflow acceptance follow-ups remain outstanding.

### K2L-0012 — Author K2 workflow drafts through the Workflow Import Service

- Status: implemented-locally
- Priority: high
- Affected skill owners: $k2-workflows, $k2-builder
- Disposition: local-commit
- Observed behavior: Nintex Product confirmed the JSONata route for custom workflow authoring. On the installed K2 build, the ConvertedWorkflow SmartObject accepts a matching XML schema and JSONata specification. Its save action creates a Designer draft.
- Evidence: The live dedicated service accepted a versioned typed XML attachment via the list method `ConvertWorkflow`. The installed broker required the `smartForms` host value and recognized category metadata extracted from the attachment. Skip rejected a duplicate and Overwrite kept the draft ID.
- Implemented change: Added `import-draft` and dedicated importer setup through `k2env`. Both use existing K2 identities and keep the default service instance available for standard migrations.
- Acceptance criteria:
  - A standard manifest can produce a draft under its exact K2 category and verify the returned identity.
  - Setup is repeatable and the selected environment profile supplies the generated SmartObject GUID.
  - Publishing and native SmartForms integration are tracked separately from draft import.
- Feedback history: 2026-11-18 — Validated registration, re-run, profile execution, import and collision handling on one local K2 server. The current build's draft-only behavior sets the scope of this change.
- Feedback follow-up: 2026-11-19 — Made the importer the sole workflow creation path in both skills and removed the direct Designer save. Live tests verified the default `deploy` command, duplicate rejection, alias overwrite with the same draft ID, and the Builder's pending gate while publication was outstanding. The in-process Designer web assembly was inaccessible on the test host. The authenticated Designer management client verified the draft and correctly reported that the runtime workflow was absent when the manifest requested publication. Removed the disposable drafts, categories, importer instances, and generated SmartObjects.

## Review history — 2026-11-18

- Reviewed pending workflow and portability work at the draft-import milestone. The next workflow source change needs a Nintex-confirmed programmatic publication contract and coverage for native SmartForms integration. The environment-specific example bindings remain a separate builder follow-up.

## Review history — 2026-11-19

- Update $k2-workflows and $k2-builder in the importer branch with the live-verified draft creation path and an explicit Designer handoff. Publication and native SmartForms integration remain candidates for an upstream documentation PR once Nintex confirms the contracts and they pass live feature verification.

## Review history — 2026-11-20

- Consolidated the importer and console-auth branches in the release source. The console learning moved to `K2L-0014` because both branches had used `K2L-0012`. Retained the integrated and explicit authentication checks, required SmartObject input mappings, request-reference validation, and SmartForms Pre-fill checks. Designer applies the declared submission text and rules. The CLI verifies them on the checked-in Form.
- Live K2 verification passed for the normal `deploy` command, duplicate rejection, overwrite retaining draft ID, and reuse of a workflow category whose system name differed from its display name. Builder reported draft publication pending and verification required an actual runtime definition. Attended Designer publication and the two-line SmartForms submission journey need separate acceptance evidence.
- The Windows release build exposed a CRLF owner-line match failure in the Builder's feedback initializer. Corrected the regex and verified it with the existing idempotency test. The full suite built with Node.js 22 selected for broker tests.

### K2L-0013 — Track Nintex API support by operation

- Status: proposed
- Priority: high
- Affected skill owners: $k2-workflows, $k2-builder, $k2-smartforms, $k2-style-profiles, $k2-smartforms-web-components, $k2-package-deployment, $k2-smartbox-smartobjects, $k2-sql-smartobjects, $k2-jssp-service-brokers, $k2-dotnet-service-brokers
- Disposition: upstream-docs-pr
- Evidence: Reviewed all ten skills on source commit 3a5b14c. Published SDKs cover core SmartObject, SmartForms, workflow runtime and Service Broker operations. Nintex Product confirmed the Workflow Importer and JSONata draft route. The remaining automated workflow authoring flow uses Designer implementation classes. Custom-control management SmartObject methods, programmatic Style Profile lifecycle, CategoryServer calls, direct SmartForms and SmartBox definition surgery, direct JSSP file upsert, and raw KSPX archive validation have narrower or unverified public contracts. The 5.9 custom-control guide lists data-binding limitations while also describing rule-based list population. SmartForms writes AssociationSO, AssociationMethod and an initialization rule for its optional Web Component list binding, so the exact generated pattern needs confirmation.
- Acceptance criteria:
  - Mark documented extension points, undocumented implementation dependencies and specific vendor-confirmed operations separately in skill references.
  - Obtain confirmation for supported workflow publish and Start/Task integration, exact Style Profile and custom-control management methods, and the shared category SDK calls.
  - Preserve normal automation while providing a documented-interface path for operations with a validated alternative.
- Feedback history: 2026-11-18 — Reviewed as a source audit. Prioritize the workflow migration and builder propagation first, exact Style Profile and custom-control management confirmation second, and shared category/serialized metadata dependencies third. No live K2 configuration changes.
- Feedback follow-up: Inspected 216 installed built-in SmartObject definitions. Verified Management Category ListByParentCategoryId and GetCategoryById with read-only calls. Its AddCategory method maps to CreateCategory, Read_1 maps to GetCategoryIdByPath, and Read maps to DeleteCategoryAndData. The K2 Management broker is classified as internal by Nintex, so confirm exact methods before treating these as supported replacements. No matching draft publication, Style Profile lifecycle or generic package methods surfaced. JSSP and custom-control registration already use system SmartObjects. No live mutations.
- Feedback follow-up: The installed typed Forms SDK round-tripped tabs and basic event actions. Source changes move generated Form theme properties, plain layouts and list-click tab focus to typed authoring APIs. SmartForms self-tests and an in-memory probe using live View metadata passed. An unmodified existing Workflow Action Form dropped Styles/Style elements on FromXml/ToXml, so a blanket migration could alter existing artifacts. The SmartBox SDK extender generates CRUD, but the same provider metadata, identities and method contracts need parity checks. SQL authoring exposes typed MapParameter/MapProperty methods, with live definition parity pending. No K2 artifacts were changed.
- Feedback follow-up: 2026-11-19 — Replaced package archive inspection with Write-PackageConfig, importer attachment XML with SmartFileProperty, and service key edits across importer onboarding, classic .NET and SQL brokers with ServiceConfigInfo. A package export succeeded, all three SQL authentication modes serialized correctly, and workflow and SQL self-tests passed. The SmartObject SDK produced the system mapping in memory but retained a caller parameter and changed serialized metadata on sampled definitions. Continue with representative typed SmartBox and SQL authoring parity checks and feature-level SmartForms tests before moving the remaining definition writes.
- Feedback follow-up: 2026-11-19 — View repair now uses the Authoring model to set the live ID on the generated View, root control, and rule references before serialization. The Release self-test passed. Capture, list, and editable-list Views generated from live metadata matched the former identity rewrite and kept the intended GUID through rendering and hydration. A 24-Form and 24-View scan found no missing element paths after excluding empty default style blocks. A deeper Form comparison still found added RenderVersion attributes in older definitions and reordered Translations and States in one Form.
- Verification candidates: 2026-11-19 — The documented SmartBox extender generated CRUD for AutoNumber, AutoGuid, Guid, Text, and Number keys. Adding a typed SmartBox property, setting its extender maxlength metadata, and using UpdateSmartBoxProperty for Number to Decimal preserved sampled identities and method names in memory. Create still needs validation of provider identity, required inputs, and default methods. The SQL candidates used MapParameter with explicit caller parameter removal, and SmartPropertyDefinition.Type=File with provider String preserved, on representative non-SQL provider definitions. The local SQL broker had zero registered instances.
- Next review: Verify SmartBox create, populated update, and cleanup in a disposable category before an upstream code change. Verify a generated SQL SmartObject with a varchar(max) file column and a ConnectedUserFQN procedure under two callers before an upstream code change. Use Designer-generated fixtures to verify advanced Forms controls, layout, and rules before changing their implementation.
- Live verification: 2026-11-19 — Using the isolated API Support Validation 7322259 category and SQL fixture database, the SmartBox authoring SDK created CRUD objects, preserved a populated row through adding a length-limited Text field and widening Number to Decimal, and round-tripped fractional values. Direct deletion of a separate populated user SmartBox fixture succeeded after AutoGuid generation. The live generated SQL SmartObject accepted the typed File override and round-tripped the filename and exact bytes through varchar(max). Typed MapParameter plus removal of the caller parameter returned the current K2 caller to the stored procedure. The second caller was unavailable.
- Live verification: 2026-11-19 — Typed Form authoring deployed two tabs, a checked-in Style Profile, and a native Worklist control and Navigate rule that survived check-in and reload. The published list View advanced from version 1 to 2 with GUID, category, and dependent Form preserved. The validation Forms remain published. Runtime routes reached the K2 sign-in page. Task click and native Start/Task rules remain unverified because the installed Workflow Designer assembly returned Access Denied on fixture publication and the browser route requires an authenticated session.

### K2L-0015 - Form rule references need explicit View context

- Status: implemented-locally. Priority: high. Affected skill owner: $k2-smartforms. Disposition: local-commit. Last reviewed: 2026-11-24.
- Observed behavior: Native P&D rejected Form validation expressions for 13 View controls even though their ValidationGroupControl members had InstanceID. The 26 nested control-source Items lacked SourceInstanceID. The shared master-detail generator had this defect for Boolean, numeric-bound and optional-blank conditions. Separately, a project-local Form coordinator emitted 283 SetControlProperties actions using FormID for View controls and omitting ViewID. The global control GUIDs existed, so GUID-only checks and native Authoring round trips missed the scope errors.
- Implemented change: Scope generated master-detail validation sources to the master View instance. Check property-action ViewID/instance consistency and validation-source instance references before Form deployment and during native-hydration verification. Preserve literal constants, local Form-control sources, explicit valid cross-View references and inherited subform rules. The project-local coordinator was corrected in its own project; this repository adds a guard against that shape rather than claiming the shared generator previously emitted those actions.
- Evidence: New namespace-aware positive/negative Form-rule self-tests, existing master-detail Boolean/range/optional validation fixtures, complete SmartForms build/self-tests and Runtime/Calendar helper checks pass. Against the live repro snapshots, the shared verifier accepts all 27 repaired Forms and rejects the seven original invalid Forms. Native P&D exported the repaired solution after the 26 missing source references were fixed. No private assemblies, customer definitions, credentials or raw application data are committed.
- Acceptance criteria: Generated condition sources carry the correct instance; missing/deleted/conflicting contexts fail before publication; intended values, conditions and IDs remain unchanged; native P&D resolves the repaired references. XML hydration alone is not promoted to browser acceptance.
- Feedback history: 2026-11-24 - User explicitly requested fixing the skill repository and committing/pushing to remote master. Corrected the shared generator, added regression/verification coverage and updated the skill contract. Native application repairs remain outside this source repository.

### K2L-0016 - Package inventory must match the plan; size reporting must match native behavior

- Status: implemented-locally. Priority: high. Affected skill owner: $k2-package-deployment. Disposition: local-commit. Last reviewed: 2026-11-24.
- Observed behavior: The plan listed category-derived and explicit artifacts, but configuration serialization included only explicit artifacts. With a category root plus explicit includes, a real export omitted 18 of 27 planned Forms. A nonempty-archive check did not detect the incomplete release. Configuration now explicitly selects every reviewed artifact, respecting excluded types, and compares K2 Write-PackageConfig read-back against every planned definition and selected SmartBox dataset.
- Size evidence: Nintex's official 5.9.1 package considerations page, Performance, states a 5 MB maximum: https://help.nintex.com/en-US/nintexautomation/userguide/5.9.1/Content/PackageAndDeploy/PandD-Considerations.htm . The skill added its own unconditional post-export size rejection. The installed self-hosted engine successfully created and reopened exports around 9-10 MiB. The user supplied a similar manual export and requested that the hard gate be corrected. Keep the official statement and measured size visible as a warning; do not present a wrapper-only rejection as a native failure or silently omit artifacts to meet it. Intended-target compatibility/analysis remains required.
- Validation: Pure PowerShell tests cover category plus explicit selection, excluded types/data, retained native validation, missing definition rejection and missing selected-data rejection. Live native export/read-back matches 27 Forms, 59 Views, 31 SmartObjects, nine workflows and 16 selected whole SmartBox datasets. The archive has 173 members, including actual modern-control JS/CSS/image resources, and is 10,201,725 bytes. Native deployment configuration generation on the source environment succeeds; no target deployment is claimed.
- Acceptance criteria: Complete reviewed selection, native read-back equality, preserved exclusions/data approval, accurate size warning, and native target analysis without NoAnalyze. Raw packages and source application data remain outside the skill repository.
- Feedback history: 2026-11-24 - Implemented the selection/completeness checks and size-policy correction within the user-authorized skill repair. Keep source validation distinct from clean-target acceptance. Recommend an upstream regression fixture based on this failure mode, already included in the source tests.

### K2L-0017 - Validate and bind List search inputs

- Status: implemented-locally
- Affected skill owner: $k2-smartforms
- Disposition: local-commit
- Last reviewed: 2026-12-17
- Evidence: v0.54.3 skipped required inputs for list Views. The v0.55.0 native toolbar probe passed Designer hydration and the operator confirmed the department search in Runtime. Synthetic fixtures cover required Query and ShowId mappings. The original external service was unavailable.
- Acceptance: maintain auto-load for ordinary lists, reject missing mappings, preserve grid results, and verify button placement and manual search. Keep a broker-backed required-parameter test as follow-up.
- Feedback history: corrected the replacement retry to remove --forms-only before --resume. A disposable live replacement preserved the View and verified the Form.

## Review history — 2026-12-17

Reviewed open items for suite 0.88.0. Prioritize the live required-parameter fixture for $k2-smartforms, environment-neutral packaged samples for $k2-builder (K2L-0011), and the operation-specific support inventory (K2L-0013). Require a clean sample deployment and explicit verified versus unverified API coverage respectively. These remain future work.

### K2L-0018 - Verify List results using the target field system name

- Status: implemented-locally
- Affected skill owners: $k2-smartforms and $k2-jssp-service-brokers
- Disposition: local-commit
- Last reviewed: 2026-12-17
- Evidence: a JSSP fixture reproduced the false rejection of ShowId with display Name equal to Show ID and FieldName equal to ShowId.
- Acceptance: prefer FieldName, retain a Name fallback, reject incorrect and duplicate targets and identify the affected property.
- Feedback history: verified both grid configurations, capture Read and SQL List on K2. See RELEASE-0.88.1.md.

### K2L-0019 - Verify authoring and execution independently

- Status: implemented-locally
- Affected skill owners: $k2-workflows, $k2-builder
- Disposition: local-commit
- Evidence: K2 accepted a plural converter and returned an empty category field. A Designer publication succeeded while the configured deployment user lacked Start. The SQL broker echoed the ID for a nonexistent key.
- Acceptance criteria: verify the exact saved graph and ID, use explicit activation, check Start for the named caller, read back initial status, create the primary item reference and exercise both outcomes with notifications disabled.
- Feedback history: 2026-12-19 - Published and verified disposable request workflows and confirmed server-side rejection by the CLI for missing and completed items after closing the initial negative probe. Treat Designer SaveKprx and provider metadata calls as version-dependent. See K2L-0013.

### K2L-0020 - Preserve integrated Forms during small changes

- Status: implemented-locally
- Affected skill owners: $k2-smartforms, $k2-workflows, $k2-sql-smartobjects
- Disposition: local-commit
- Evidence: inherited IDs changed on repeated reads. An ambient Designer identity locked a test Form. SQL Create keys used bound control FieldID. Identity mapping was missing on object-backed method inputs.
- Acceptance criteria: use one authenticated FormsManager, preserve DefinitionID while comparing inherited rules, test unchanged replay, refusal on foreign checkout, task visibility after helper replacement, both child keys and spoofed reporter.
- Feedback history: 2026-12-19 - Pre-fill removal and re-addition preserved Form GUID and verified workflow bindings. Rollback restored an unchanged Form and retained the existing helper. A provider-created checkout remains outside the selected identity.

### K2L-0021 - Check actual control registration and data shape

- Status: implemented-locally
- Affected skill owners: $k2-smartforms-web-components, $k2-builder
- Disposition: local-commit
- Evidence: K2 registered a display-name-derived slug. Two package tags mapped to the same registration name.
- Acceptance criteria: enforce matching display name and tag before upload. Validate a scoped Gantt with real ISO date rows, duplicate and invalid inputs, keyboard selection and narrow widths.
- Feedback history: 2026-12-19 - Mismatch rejected. Actual scoped SmartObject data rendered in the isolated Edge test. Authenticated in-Form binding still needs a browser pass.

## Review history - 2026-12-19

Reviewed open learnings for the 0.89.0 development bundle. Existing samples under K2L-0011 and support classification under K2L-0013 remain open. Three recommended changes follow.

1. Local focused commit for $k2-builder, $k2-workflows and the affected specialists. Preserve the paired release, tests and guarded cleanup demonstrated by K2L-0019 through K2L-0021. Require clean builds, both worklist outcomes and a no-op verification replay.
2. Upstream code PR for $k2-smartforms and $k2-smartforms-web-components. K2L-0021 lacks a signed-in browser test. Require two identities, row-level denials, correct Gantt rows and reload after child edits.
3. Upstream documentation PR for $k2-workflows and $k2-builder. K2L-0013 covers version-sensitive provider calls. Record the tested K2 build, distinguish documented APIs from observed behavior, and retain a Designer handoff option.

### K2L-0022 - Measure task context and command output independently

- Status: implemented-locally
- Affected skill owners: $k2-builder and all nine maintained specialists
- Disposition: local-commit
- Evidence: 16,227 core tokens fell to 4,814. A verbose service-case log used 9,326 tokens, reduced to 1,761 for the summarized console stream. See RELEASE-0.90.0.md.
- Acceptance criteria: measure normalized text, enforce budgets before packaging, keep references reachable, preserve all output in a private log and keep failures visible.
- Feedback history: 2026-12-19 - Reviewed open items at 0.90.0. Packaging, installation, generation and negative budget and diagnostic tests passed. The 0.89.0 browser acceptance and API support items remain open.

## Review history - 2026-12-19 context release

1. Local focused commit for $k2-builder and the specialist documentation. Require the measured budget gate, linked references, package self-tests and installed-source parity.
2. Upstream code PR for $k2-builder. Compare equivalent task traces across releases, including reference reads and tool output. Require fewer tokens without lost warnings or missing deliverables.
3. Upstream documentation PR for $k2-workflows and $k2-smartforms. Keep the K2L-0013 build-specific support distinctions and K2L-0021 signed-in test gaps visible when compacting references.


### K2L-0023 - Prove the complete signed-in path

- Last reviewed: 2026-12-19
- Status: implemented-locally
- Owners: $k2-builder, $k2-smartforms, $k2-workflows, $k2-smartforms-web-components and $k2-style-profiles
- Evidence: a same-path HTTP 200 login passed the old route check. K2 rejected a browser user's Start with 24408 after Create. The separate Runtime Start identity allowed a signed-in submission, matching Worklist task and verified decision. The browser caught missing Handler Type=Else, the control event display name mismatch and noninteractive hidden inputs inside headers. The extender registration error cleared after waiting without another IIS recycle.
- Acceptance: verify the actual identity and route, visible controls, saved key, child filtering, registration, decisions and persisted history. Never retry an uncertain write. Use a new test directory per run.
- Feedback history: 2026-12-19 - Followed K2L-0019 through K2L-0022 from SDK checks to authenticated Edge. Reviewed the open support and package issues. The API support boundary in K2L-0013 and target promotion work in K2L-0016 remain.

## Review history - 2026-12-19 Runtime release

1. Local focused change for $k2-smartforms and $k2-builder. Require real readback and the browser case journey, including zero active tasks after Resolve. Keep screenshots and local identity files out of source.
2. Upstream code proposal for $k2-workflows. Reconcile incomplete starts against durable references, simulate failure after persistence, prove no duplicate K2 instance during recovery.
3. Upstream documentation proposal for $k2-smartforms-web-components. Document registration latency and matching event IDs and display names after checking on another K2 version. Keep supported APIs separate from observations.

### K2L-0024 - Validate editable rows while the editor is active

- Last reviewed: 2026-12-19
- Status: implemented-locally
- Owners: $k2-smartforms
- Evidence: Runtime showed aggregate success with zero contacts. Batch validation had marked hidden controls invalid. Moving validation before ListItemAdded and ListItemChanged AcceptItem kept a blank name open and persisted both an insert and an edit, confirmed in SQL.
- Acceptance: require one matching AcceptItem per validated row event. Verify staged values after reload and against the store. Check missing event, invalid row and changed row paths.
- Feedback history: 2026-12-19 - Extended K2L-0023 to distinguish browser writes from SDK exercises.

### K2L-0025 - Verify the populated schedule in Runtime

- Last reviewed: 2026-12-19
- Status: implemented-locally
- Owners: $k2-smartforms-web-components and $k2-smartforms
- Evidence: Runtime returned a Date object from Date.parse, causing three valid activities to be omitted. Normalize using the ISO Date constructor and getTime. Reproduce the override in the isolated test.
- Acceptance: check the live resource, populated callback and matching visible task count on first load and refresh.
- Feedback history: 2026-12-19 - Extended K2L-0023 beyond successful load events.

## Review history - 2026-12-19 suite 0.92.0

Local review completed for the Runtime, SQL and recovery changes. Keep separate-target promotion, scanner integration and Designer round trips open for future review.

### K2L-0026 - Preserve staged children during master hydration

- Last reviewed: 2026-12-19
- Status: implemented-locally
- Owners: $k2-smartforms
- Evidence: The internal Read following Create reloaded child lists and erased pending rows. Exclude it during generation, reconciliation and verification.
- Acceptance: Create with two staged child types, reopen and edit a contact. Reconcile twice without version churn.
- Feedback history: 2026-12-19 - Implemented and exercised on the local development server.

### K2L-0027 - Exercise native filters and visible requirements

- Last reviewed: 2026-12-19
- Status: implemented-locally
- Owners: $k2-smartforms, $k2-sql-smartobjects
- Evidence: Parent metadata left stale choices. An invisible required control blocked valid saves. Use change-driven filtered population and check visible inputs plus service constraints.
- Acceptance: Change category twice, include empty results, reject missing visible remedy and save an incident.
- Feedback history: 2026-12-19 - Implemented and exercised on the local development server.

### K2L-0028 - Verify ownership and recovery at each boundary

- Last reviewed: 2026-12-19
- Status: implemented-locally
- Owners: $k2-builder, $k2-package-deployment
- Evidence: A denial page returned HTTP 200. The broker supplied an ambient transaction. An interrupted workflow start could leave an unbound task.
- Acceptance: Check two identities, restore Execute, prove stale rejection, recover one exact process and distinguish package plans from deployment evidence.
- Feedback history: 2026-12-19 - Implemented and exercised on the local development server.

- Feedback history: 2026-12-19 - K2L-0028 now covers completed task recovery. The reporting SmartObjects required View Participate. Both interrupted decisions converged once and a second recovery verified unchanged revision 2.

### K2L-0029 - Verify accessible controls and generated assets

- Last reviewed: 2026-12-19
- Status: implemented-locally
- Owners: $k2-smartforms, $k2-style-profiles, $k2-builder
- Evidence: Six search and pager controls lacked labels and one read-only field failed contrast. Replacing hosted bytes left the browser using cached code.
- Acceptance: Use an isolated route preview. Confirm existing labels and foreign Views survive refresh, compare 12 automated rules and visible keyboard stops, and verify generated filenames contain the actual digest.
- Feedback history: 2026-12-19 - Installed preview passed all four default screens. Original CARE assets restored.

- Feedback history: 2026-12-19 - 0.94.0 added keyboard validation, error correction and modal focus checks. Native invalid text areas used a wrapper. A hidden modal must not suppress an announcement. Installed preview passed while both unchanged baselines reproduced the original issues.

## Review history - 2026-12-19 suite 0.93.0

1. Local follow-up for $k2-smartforms. Check dialog focus return and error announcements on actual states. Current checks cover initial screens only.
2. Upstream code candidate for $k2-builder. Extend outcome proof beyond the tested single assigned stage only after verifying reassignment and multiple activity histories. Ambiguity must continue to stop recovery.

## Review history - 2026-12-19 suite 0.94.0

Reviewed K2L-0029 and the previous recovery follow-up. Keep stage recovery scoped to verified single-stage history.

1. Local SmartForms follow-up. The K2 filter dialog needed a server request. Verify a disposable server-backed dialog with explicit read-only rules and focus return before extending coverage beyond local modals.
2. Style Profiles documentation candidate. Live DOM evidence proved the count changed from two to zero. Verify wording with an actual screen reader before making claims about spoken output.

### K2L-0030 - Guard dependent lookups and group section rules

- Last reviewed: 2026-12-19
- Status: implemented-locally
- Owners: $k2-smartforms, $k2-builder
- Evidence: An empty intermediate key returned every specification. A failed request left the client without a message. Desktop captions touched subtitles and the total followed Create.
- Acceptance: Clear and disable before filtering. Reject blank parents, show pending text until success, verify one section comparison per event and total before Create at two widths.
- Feedback history: 2026-12-19 - Verified on the local 0.95.2 quotation release.

### K2L-0031 - Exercise decimal readers on populated rows

- Last reviewed: 2026-12-19
- Status: implemented-locally
- Owners: $k2-sql-smartobjects, $k2-smartforms
- Evidence: SmartObjectReader failed on a populated dot-decimal row under en-DE. Empty verification passed.
- Acceptance: Use invariant number formatting scoped to the SDK read. Verify 37.05 in a populated list, restore the original culture and block a repeated exercise.
- Feedback history: 2026-12-19 - Verified on the local 0.95.2 quotation release.

## Review history - 2026-12-19 suite 0.95.2

Reviewed the existing accessibility and recovery follow-ups. Keep previous limits for server-backed modals, screen readers and reassigned tasks.

1. Local SmartForms follow-up. The simulated 503 left a Runtime console exception. Preserve blocking behavior while testing delayed, out-of-order and interrupted reads across builds.
2. Upstream SQL test candidate. Include populated fractional values under comma-decimal and dot-decimal host settings, asserting exact amounts and culture restoration.

### K2L-0032 - Verify the full review cycle and distinguish task handoffs

- Last reviewed: 2026-12-19
- Status: implemented-locally
- Owners: $k2-builder, $k2-workflows, $k2-smartforms
- Evidence: Layout and structural checks caught caption intersections and a final outcome mismatch. Two dedicated accounts completed correction, role approval and rejection. The SDK included the owner in DelegatedUsers even before any delegation. A Return-only delegate had no Advance option. The management redirect refused early and stale tasks.
- Acceptance: Verify request values, read-only fields, per-state workflow bindings, exact recipients, task outcomes and ordered histories. Distinguish one-action delegation with retained ownership from an overdue redirect. Guard assignment and repeat attempts.
- Feedback history: 2026-12-19 - Verified in three temporary deployments. Added workflow drift checks and a two-account Runtime runner. Removed all three server fixtures.

## Review history - 2026-12-19 suite 0.96.0

Reviewed earlier follow-ups on reassignment, recovery and accessibility. One-task handoffs now have live coverage. Interrupted task decisions and assistive technology remain separate tests.

1. Upstream workflow test candidate. The handoff test used one available item. Race a claim against redirect on a disposable request and require a single final actor and one history event.
2. Local builder improvement. Corrections currently use Case Desk. Add an owner-scoped correction command with concurrency protection and prove that a peer and a stale edit both fail.
3. Upstream SmartForms test candidate. A task can be allocated when opened. Exercise a lost response after submission and require read-only reconciliation by request and activity before any retry.

### K2L-0033 - Test both K2 authorization and the data boundary

- Last reviewed: 2026-12-19
- Status: implemented-locally
- Owners: $k2-builder, $k2-smartforms, $k2-sql-smartobjects
- Evidence: K2 served named Form and View authorization failures with HTTP 200. One signed-in account returned unrestricted rights (-1). The ordinary account saw the correct menu and its own draft. The privileged account reached restricted pages but the facade rejected data retrieval. A valid requester could not read lines or change a peer draft.
- Acceptance: Verify exact per-role object grants, connected caller binding, approved fields and cross-owner denials. Require a specific denial, never a timeout or empty result. Count unrestricted overrides separately.
- Feedback history: 2026-12-19 - Added the role-access recipe, multi-object policy receipt, native navigation rule, SQL snapshot, direct SDK tests and role-access browser journey. Verified all four roles in two projects under version 0.97.0.

## Review history - 2026-12-19 suite 0.97.0

Reviewed previous handoff and correction follow-ups. Claims owner checks are verified. The service-case correction workflow still requires its own scoped command.

1. Local builder improvement. Static direct-user membership currently requires coordinated changes. Add a reviewed membership migration with explicit revocation first, crash recovery and denial tests against warm and fresh sessions.
2. Upstream SmartForms test candidate. K2 returned HTTP 200 on English authorization screens. Verify localized denials with stable platform error identifiers, separate from missing artifacts and expired sessions.
3. Upstream workflow test candidate. Combine role revocation and pending tasks in a disposable workflow. Verify previously authorized actors lose decision rights while an approved successor can action once.

### K2L-0034 - Recheck role changes at the write boundary

- Last reviewed: 2026-12-19
- Status: implemented-locally
- Owners: $k2-builder, $k2-smartforms, $k2-sql-smartobjects, $k2-workflows
- Evidence: A staged edit survived an entitlement change in an open tab. The next save cleared the editor, rejected the update and preserved the prior note. Removing the last role denied all 29 objects. A separate first-review handoff retained its task IDs but changed destination. The successor advanced it. A stale plan was rejected after completion.
- Acceptance: Check server ownership and revision, refresh all role flags together, explicitly verify departing users even with no remaining memberships, and reconcile actual task destinations before redirect. Never replay an uncertain task action.
- Feedback history: 2026-12-19 - Verified native shared workspace, journaled member replacement, deliberate pause and resume, warm-session denial and single-task transfer on local 0.98.0. The installed package repeated the live browser checks.

## Review history - 2026-12-19 suite 0.98.0

Reviewed the 0.97 follow-ups. One-member revocation and pending review transfer now have live coverage. Localized error pages, bulk changes and concurrent allocation remain open.

1. Builder test candidate. Interrupt after each persistent handoff step and require a consistent restart without duplicating a change or granting access early.
2. Workflow test candidate. Race a claim against role reassignment on a new isolated process. Require one actor and one terminal decision or a clearly reported conflict.
3. SmartForms follow-up. Measure a supported idle-session refresh with unsaved edits. Require explicit notice before discarding input and no stale write.

### K2L-0035 - Verify receipts and line totals independently after a lost reply

- Last reviewed: 2026-12-19
- Status: implemented-locally
- Owners: $k2-builder, $k2-smartforms, $k2-sql-smartobjects
- Evidence: A test using an extra HTTP fetch hit a development certificate error while the quote committed. A response-stage interruption in the dedicated browser then reproduced acknowledgement loss without reissuing a request. A separate read showed two lines, total 139.80, Submitted, six revisions and six receipts.
- Acceptance: Exercise real numeric keyboard events, conditional delivery, stale revisions, changed payloads, late rollback, authority of catalogue prices, queued writers, cross-view totals and terminal state. Never retry submission on missing confirmation.
- Feedback history: 2026-12-19 - Installed 0.99.0 and verified the persisted rules, read-only reconciliation and repeat-exercise guard. SQL race checks and both authenticated browser tabs passed.

## Review history - 2026-12-19 suite 0.99.0

Reviewed last release follow-ups. The quote test covers lost HTTP replies and concurrent SQL edits. Competing workflow allocations and interrupted membership transfers remain separate follow-ups.

1. Builder follow-up. The demo holds one quote per caller. Add a scoped list of multiple independent drafts and prove two tabs can edit different drafts without sharing a key.
2. SQL follow-up. Each specification is one line. Introduce immutable line identifiers for repeat products with different destinations, and test atomic replacement of a complete revision.
3. SmartForms follow-up. Test a dependent-lookup change during a delayed response and ensure that the newest selection wins. Keep SQL validation authoritative.

### K2L-0036 - Qualify bulk edits at both the browser and SQL boundaries

- Last reviewed: 2026-12-19
- Status: implemented-locally
- Owners: $k2-builder, $k2-smartforms, $k2-sql-smartobjects
- Evidence: A first-use SQL projection omitted an empty nested array. A signed-in draft and PDF succeeded after an explicit empty array fallback. A rollback-only SQL test returned 25 lines and 50 splits. A two-page offline Edge fixture verified conflicts, cancellation, mismatched replies and focus.
- Acceptance: Derive the caller on the server. Reject stale writes and conflicting replay. Require a matching response before clearing pending edits. Keep binary data out of receipts.
- Feedback history: 2026-12-19 added batch control mappings, atomic procedures and separate SQL, offline and attended checks.

### K2L-0037 - Compare FormsManager definitions using stable identifiers

- Last reviewed: 2026-12-19
- Status: implemented-locally
- Owners: $k2-smartforms
- Evidence: Consecutive definition reads generated different rule instance IDs under stable DefinitionIDs. Windows-only checkout comparisons failed for a labeled connection. The checked-in expense Form passed a version 2 to 3 round trip.
- Acceptance: Require the exact declared ID, category, no existing checkout and an exclusive backup path. Compare normalized XML including rule order before and after check-in. Do not silently undo modified drafts.
- Feedback history: 2026-12-19 added roundtrip-form and labeled account matching. Visual Designer automation remains separate.

### K2L-0038 - Reconcile shared styles across category plans

- Last reviewed: 2026-12-19
- Status: implemented-locally
- Owners: $k2-package-deployment, $k2-builder
- Evidence: Two module plans omitted a referenced profile included in the first category. Three local plans resolved 14 Forms, 22 Views and one profile.
- Acceptance: Check a named external profile against a complete separate definition plan. Missing and ambiguous references must fail.
- Feedback history: 2026-12-19 added ProfilePlan and Test-MeridianPlan. Preserve independent deployment requirements for data, principals and hosted assets.

## Review history - 2026-12-19 suite 1.0.0

Reviewed the 0.99 recommendations. Multi-draft and nested line identity support is in the expenses pattern. Quotation still uses one basket per caller and one line per specification. Delayed response coverage targets draft acknowledgements. Older role-transfer race and interruption tests remain open.

1. SmartForms upstream test candidate. Add attended Designer open, edit, revert and check-in on a disposable generated Form. Require unchanged bindings and a passing Runtime journey after the save.
2. Builder upstream test candidate. Repeat the integrated run with fresh ordinary identities and record the elapsed time, interventions and failures for the four-paragraph prompt. Require two clean builds to claim repeatability.
3. SmartForms upstream test candidate. Inject delayed catalogue reads during fast parent changes. Verify that older replies cannot restore a stale child and SQL rejects invalid combinations.

### K2L-0039 - Check the Designer document and shared style cache

- Owners: $k2-smartforms-web-components, $k2-smartforms, $k2-builder
- Status: implemented-locally
- Disposition: upstream-code-pr
- Evidence: Designer linked both Gantt styles with no instances. Unqualified rules changed 160 visible divs. Reversing registration order in a temporary tab reversed which shadow preview lost its styling. The cache matched by filename.
- Acceptance: Reject either original package at source, ZIP and direct deployment. Preserve existing IDs and checked-in consumers. Verify zero affected siblings and correct styles in both orders.
- Feedback history: 2026-12-20. The release adds parsed selector checks, tag-prefixed resources, light DOM previews, backups and browser tests. The installed check reported zero changes among 699 Designer nodes. Signed-in Runtime verified all five activities across two apps, closing the binding evidence gap in K2L-0021.

## Review history - 2026-12-20 suite 1.0.1

Reviewed the open 1.0.0 follow-ups. New checks cover landing and Runtime behavior. Disposable edit and check-in, fresh identity repeatability and delayed catalogue tests remain open.

1. Web Components upstream code PR. Include K2L-0039 with the original CSS calibration and require passing host, ZIP and dual-order checks.
2. SmartForms upstream test PR. Extend the read-only Designer test to a disposable save and reopen exercise on an authorized fixture. Require unchanged bindings and a passing schedule check.
3. Package Deployment upstream test PR. Manual promotion can bypass CLI checks. Verify packaged control resources against the validated source on a separate authorized target before claiming deployment parity.

### K2L-0040 - Separate membership, screen authorization and record security

- Owners: $k2-builder, $k2-smartforms, $k2-sql-smartobjects, $k2-smartbox-smartobjects
- Status: implemented-locally
- Disposition: upstream-code-pr
- Evidence: Nintex Authorization Framework excludes SmartObject runtime rights despite SDK object entries. K2-managed mode audited 17 Form and View ACLs with 11 allows and six denials. The ordinary probe resolved Requester and Reviewer destinations. Thirteen data targets remain distinct from screen permissions.
- Acceptance: Never count SmartObject ACLs as direct-call protection. Reject missing trusted SQL mappings and invalid SmartBox policy declarations. No membership synchronization into SQL for new applications.
- Feedback history: 2026-12-20. Installed suite 1.0.2 changes passed the mixed policy tests and read-only audit. Existing applications remain unchanged.

## Review history - 2026-12-20 access policy

Reviewed the previous open follow-ups. Designer round trips, integration repeatability and promotion remain separate.
1. Builder upstream test. Exercise fresh Apply and Undo on disposable role-bound pages with two ordinary users and a revoked member.
2. Broker upstream adapter. Bind the menu projection to a trusted connected identity and prove direct method denial on a privileged operation.
3. SmartBox upstream integration. Exercise native Limited access with associations, including direct read and write tests, before offering automated provisioning.

### K2L-0041 - Choose navigation per application

- Owner: $k2-builder
- Status: implemented-locally
- Disposition: upstream-code-pr
- Evidence: UMUser.Get_Roles_for_User matched both Meridian fixture memberships in one call each. The ordinary user's four flags agreed with effective Form rights. FormOnly and RoleMenu both passed 17 Form and View checks.
- Acceptance: No runtime lookup for FormOnly. Derive the optional menu from the same policy. Audit divergence before release.
- Feedback history: 2026-12-20 reviewed K2L-0040. Prefer the native URM overlay ahead of any broker project. Next upstream integration test should exercise a published connected-user overlay with an ordinary user, group exclusions and spoofed inputs. Direct data checks remain separate.

### K2L-0042 - Connect server-load rules to their parent Forms

- Owner: $k2-smartforms, $k2-builder
- Status: implemented-locally
- Disposition: upstream-code-pr
- Evidence: The disposable ZRA View server event persisted but its List returned no rows on the Form until the generator explicitly invoked it by instance and rule definition. Signed-in Runtime then displayed the project roles with zero ajaxcall requests versus one on client Init. Form and View debug tables followed the inherited Boolean. Conflicting URL caller values left project roles unchanged. The SDK overlay returned the same eight names as the profile lookup. Removed the three artifacts and the project category.
- Acceptance: Require exactly one Form invocation for each generated embedded server rule. Keep mapped and deferred List reads on their existing paths. Keep authorization at each operation. The SQL ownership fixture passed including child rollback. SmartBox checks covered plans only.
- Feedback history: 2026-12-20 reviewed K2L-0041. Further release testing should cover ordinary-user group exclusions and revocation in two sessions, native SmartBox readback and direct write denials, and header-specific menu rendering.

### K2L-0043 - Validate access before UI and role provisioning

- Owner: $k2-builder, $k2-sql-smartobjects, $k2-smartbox-smartobjects, $k2-smartforms, $k2-workflows
- Status: implemented-locally
- Disposition: upstream-code-pr
- Evidence: Native ACL checks require named targets and role IDs. With the data contract, design and handoff tests passed on PowerShell 5.1 and 7. The five installed wrappers rejected missing ownership. A SmartBox project passed Builder validation with and without the companion document.
- Acceptance: Preserve lightweight shared reads and personal ownership without RBAC. Reject inconsistent caller mappings, undeclared methods, parent cycles, workflow reuse and policy drift. Deployment requires resolution of deferred decisions.
- Feedback history: 2026-12-20 reviewed K2L-0041 and K2L-0042. Recommend upstream coverage comparing declared operations to live generated methods and effective SmartBox rights. Require actual direct-call evidence before reporting enforcement.

### K2L-0044 - Resolve independent storage, document and presentation choices

- Owner: $k2-builder, $k2-smartforms, $k2-smartbox-smartobjects
- Status: implemented-locally
- Disposition: upstream-code-pr
- Evidence: Register deployed and rendered with two synthetic records, a shared header and three inherited debug tables. The Query SDK returned one aggregate group. A separate native Dynamic Chart rendered the snapshot count of two. The cross-product test covers nine repository/host pairs, and the stage model passed insertion and stale revision tests.
- Acceptance: A data-only request can start discovery early. External documents keep references. Build the native UI before styling and custom controls. Preserve declared View contracts. Distinguish SDK reads from published query methods and actual host verification.
- Feedback history: 2026-12-20 reviewed K2L-0042 and K2L-0043. Next upstream checks should publish a native Query via supported APIs and validate its P&D dependencies, exercise a real SharePoint library and ordinary-user embedded sign-in, and test a running case with an inserted child workflow.

### K2L-0045 - Dedicated Edge sign-in and crash recovery

- Owner: $k2-smartforms
- Status: implemented-locally
- Disposition: upstream-code-pr
- Evidence: The existing owner session rendered through the installed launcher. Keycloak rejected a peer autofill submission in the original VM helper. Simulated login, origin, callback, challenge, rejection and no-repeat checks passed. The installed Edge binary contains the crash-restore switch.
- Acceptance: Require explicit opt-in, dedicated profiles, exact trust settings and an attended fallback. Confirm identities independently. Do not retry a rejected sign-in.
- Feedback history: 2026-12-20. Verify fresh successful sign-in with two approved test users and crash recovery on a disposable profile before claiming unattended coverage.

### K2L-0046 - Query publication, stage checkpoints and cleanup

- Owner: $k2-builder, $k2-package-deployment, $k2-smartforms
- Status: implemented-locally
- Disposition: upstream-code-pr
- Evidence: Native query readback matched 2+1 records, then zero groups. Local package analysis found the source. Two live case runs completed four engine tasks each. Initial Builder cleanup skipped access lookup, corrected before retry. See [phase results](composable-applications.md).
- Acceptance: Check the source read boundary, discover service identity, verify the published method and keep its GUID receipt. Retire dependents before sources. Check revisions, actual worklist destinations and completed history before advancing the case.
- Feedback history: 2026-12-20 reviewed K2L-0044 and K2L-0045. Owner autofill returned rejected and stopped. Keep manual fallback. Verify protected reporting, multi-writer dispatch, live embedding and promotion separately.

### K2L-0047 - In-place View replacement

- Owner: $k2-smartforms, $k2-builder
- Status: implemented-locally
- Disposition: upstream-code-pr
- Evidence: A chart replacement kept its root GUID but generated new children. A consuming Form referenced the chart, debug table and handler and action DefinitionIDs. Two in-place updates retained the Form version, rendered the revised height, and passed drill-through and record load.
- Acceptance: Reject ambiguous or missing consumer references before checkout. Preserve names, types, field sources, event paths, dependencies and stable GUIDs through check-in. Verify every affected consumer.

### K2L-0048 - Composed native role reads

- Owner: $k2-sql-smartobjects, $k2-builder
- Status: implemented-locally
- Disposition: upstream-code-pr
- Evidence: A live role change reached both signed-in sessions. A two-role SmartObject returned zero, one and three rows with empty roster outputs. An SDK caller setting a mask property could not gain a role. The public Execute method can address a List service method.
- Acceptance: Bind Caller to ConnectedUserFQN. Bind fixed project roles inside the method, mask every roster, limit publication to the declared procedures and compare live service mappings. Recheck business access in each operation.

### K2L-0049 - Native task correlation

- Owner: $k2-workflows
- Status: implemented-locally
- Disposition: upstream-code-pr
- Evidence: Two disposable processes each traversed two native tasks and finished. ProcessId matched the running instance. The workflow service caller differed from ProcessOriginatorFQN. A direct dispatch from the deployment identity was rejected.
- Acceptance: Verify service identity separately from originator, assignee and submitter. Resolve the recipient on the server. Require an authorized persistent business decision before Confirm can advance protected work.

## Review history - 2026-12-20 register and dispatch

Reviewed K2L-0045 through K2L-0049 and the active work queue. Prioritize the three code changes above in their owning skills. Installed release qualification remains outstanding. Saved login expired on both sessions, then manual correction restored both. Empty, CRUD, filtering, sorting, paging, drill-through and package plan checks passed on a new register with different fields. Removed the register and dispatch fixtures and verified their codes available.

### K2L-0050 - File property binding

- Owner: $k2-sql-smartobjects
- Status: implemented-locally
- Disposition: upstream-code-pr
- Evidence: A File method parameter passed an SDK check yet lost a staged Runtime upload. Mapping a distinct root File property to the service parameter transferred real bytes. Owner and review Forms downloaded the original and revised files.
- Acceptance: Inspect the inferred file input property and method XML. Compare name and bytes after the browser finishes downloading. Verify versions, withdrawal and denied direct access separately.

### K2L-0051 - Ordered screen composition

- Owner: $k2-smartforms
- Status: implemented-locally
- Disposition: upstream-code-pr
- Evidence: A grid missing Column controls lost widths after check-in. Splitting a setup Form exposed a leftover output binding. Regeneration reordered two list refreshes when the source used an unordered map.
- Acceptance: Generate matching column controls, reject unbound commands in plan, preserve refresh order, verify stored mappings and compare actual layouts and Runtime interactions after publishing.

### K2L-0052 - Work transitions and history

- Owner: $k2-builder
- Status: implemented-locally
- Disposition: upstream-code-pr
- Evidence: Direct Confirm reissued a task. A delegated task completed for the alternate and expired for the original recipient. Choosing the same short username in another provider would have assigned the wrong user. Completion history could accidentally display the next stage caption.
- Acceptance: Match the complete qualified principal at selection and confirmation. Check the assignment and outcome against K2 reporting and the business audit independently. Preserve the finished stage caption before reading the next.

## Review history - 2026-12-20 protected application trials

Reviewed the open queue and K2L-0050 through K2L-0052. Prioritize those three changes in the owning skills. Both protected patterns reached authenticated development tests. Independent installation trials are outstanding. Inspect new checks on fresh namespaces before upgrading any evidence rating.

### K2L-0053 - Saved Edge sign-in

- Owner: $k2-smartforms
- Status: implemented-locally
- Disposition: upstream-code-pr
- Evidence: Manual clicks succeeded on two profiles after browser submissions failed. One pointer click on the focused and stable pinned Keycloak form renewed both profiles on expiry.
- Acceptance: Test focus, autofill presence, changed coordinates, MFA and rejected results. Stop on uncertainty. Confirm the dedicated process and a fresh signed-in Home read for each principal before writes.

### K2L-0054 - Worklist window ownership

- Owner: $k2-smartforms
- Status: implemented-locally
- Disposition: upstream-code-pr
- Evidence: A simultaneous readiness probe opened a new tab during a task launch. A browser-wide listener mistook the probe for the task. The application had already committed independent work.
- Acceptance: Listen on the originating worklist only, check the destination and expected case, inspect persistent state after interruption and resume without repeating a write.

### K2L-0055 - Reversible role probe

- Owner: $k2-builder
- Status: implemented-locally
- Disposition: upstream-code-pr
- Evidence: Moving the ordinary reviewer to another member denied the former account. Restoring the role reinstated access in the same browser.
- Acceptance: Check the exact role and database before each move. Journal the transition, reject active work, restore in finally and prove the original reviewer can read again. Verify participant removal separately.

## Review history - 2026-12-20 authenticated journeys

Reviewed open items and K2L-0053 through K2L-0055. Prioritize the three owning-skill changes above. One fresh expense journey passed, the investigation needed an inspected continuation after an unrelated tab appeared. Re-run both from new namespaces before final qualification.

### K2L-0056 - Package Style Profile assets without a control placement

- Owner: $k2-style-profiles
- Status: implemented-locally
- Disposition: upstream-docs-pr
- Evidence: Build 5.1021.26324.1 loaded two typed fileName URLs on a native Form with zero carrier elements. The KSPX contained the matching control ZIP after explicit inclusion. The resource handler allowed anonymous reads.
- Acceptance: Verify profile types and URLs, archive bytes, computed styling, script execution, no placement and Designer isolation. Cross-server import remains open.

- Follow-up in 1.4.0. The generator and conversion tool produced identical archives. After migration four consumers retained the same profile ID. Both accounts loaded the new resources with the previous mapping removed. The Designer check observed no style changes across 695 elements. See K2L-0085 and K2L-0086 for operational checks.

## Review history - 2026-12-20 packaged assets

Reviewed the queue and added the pattern to k2-style-profiles. Follow up in k2-package-deployment with explicit Control and StyleProfile selection and in k2-smartforms-web-components with a narrowly scoped carrier validation fixture.

### K2L-0057 - Defer secondary reads with an explicit parent boundary

- Owner: $k2-smartforms
- Status: implemented-locally
- Disposition: upstream-code-pr
- Evidence: The Documents tab made one read on first focus, zero on return and one on programmatic navigation after reload. A View Initialize binding would read on initial display too.
- Acceptance: Keep required fields and work authority eager. Mark secondary lists current only after the ordered read. Invalidate on parent replacement and relevant edits. Test navigation and recovery.

### K2L-0058 - Use native accessibility and choice metadata

- Owner: $k2-smartforms
- Status: implemented-locally
- Disposition: upstream-code-pr
- Evidence: A visible caption alone did not reliably give the field a name. Native accessibility text, a fixed choice and help text exposed expected names. Dismissing validation returned focus to Save draft.
- Acceptance: Verify names, tab order, conditional visibility, retention and focus recovery. Enforce required and permitted values at the service.

### K2L-0059 - Refresh asynchronous stage state deliberately

- Owner: $k2-builder
- Status: implemented-locally
- Disposition: upstream-code-pr
- Evidence: An ad-hoc workflow changed the revision while the manager still saw an old stage. The stale decision failed. Reading committed state allowed recovery without repeating work.
- Acceptance: Provide stage refresh and revision guards. Reconcile native history and task state with SQL. Test independent work before closure.

### K2L-0060 - Prove each optional appearance change independently

- Owner: $k2-style-profiles
- Status: implemented-locally
- Disposition: upstream-code-pr
- Evidence: A scoped Style Profile preserved four Form identities and all other definitions. Sampled text passed contrast checks at three widths and navigation remained usable when the profile script was blocked. An invisible debug table left a hidden input.
- Acceptance: Require native evidence and before snapshots. Preserve all consumers, check isolation and layout and retire only owned files and mappings.

### K2L-0061 - Treat a Gantt as an enhancement of protected data

- Owner: $k2-smartforms-web-components
- Status: implemented-locally
- Disposition: upstream-code-pr
- Evidence: A generated control rendered six authorized activities and no peer rows. Designer reported zero affected host nodes among 699 before and after registration and removal. Local analysis identified the profile but did not prove ZIP inclusion.
- Acceptance: Validate ZIP, dependencies, source and placement. Retain the native list. Test visible and empty data, keyboard and refresh. Check Designer before, after and on retirement. Respect the supplied business date and exclude terminal states from overdue counts.

## Review history - 2026-12-20 presentation and component verification

Reviewed the queue and the preceding journeys. Prioritize upstream code for deferred SmartForms reads (0057), Style Profile ownership (0060) and component registration and retirement (0061). Recheck calendar and spacing adjustments in a fresh application. No pull request was opened.

### K2L-0062 - Design List tools and headers separately

- Owner: $k2-smartforms
- Status: implemented-locally
- Disposition: upstream-code-pr
- Evidence: A native filter bar clipped Quick Search on a 375px screen. The redesigned register passed exact search, empty state, presets and reset, isolated personal filters, 10 + 10 + 4 paging and selected-row load before the panel swap. A label in a static, untitled panel needs no blank title bar.
- Acceptance: Choose settings per shared View and header properties per Form instance. Round-trip through Designer hydration and Runtime. Recheck after a chart update and at 375px. Never hide the only route to more records.

### K2L-0063 - Keep corrections and contained edits scoped

- Owner: $k2-smartforms
- Status: implemented-locally
- Disposition: upstream-code-pr
- Evidence: Editable grids generated Add and Delete plus writes even when only Save was requested. The first edit could also hit an initial blank draft. K2 refused removal of a referenced subform. A native initial reset and command pruning allowed the first correction. Two users and separate SDK reads confirmed the change and subform restoration.
- Acceptance: Reject drift in key, methods, entry points, missing validation and close/refresh rules. Verify invalid, Cancel, double-click, keyboard and confirmation paths. Remove referring Forms before their editors.

### K2L-0064 - Test visible list controls and active pages

- Owner: $k2-style-profiles
- Status: implemented-locally
- Disposition: upstream-code-pr
- Evidence: The default native paging wrapper measured zero width and was horizontally offset. Checking the document alone missed clipped inputs. A scoped layout kept the toolbar controls visible at 320–1366px and header cells aligned when scrolled. The 24-row styled test used Next and Previous and restored its rows.
- Acceptance: Audit bounds and focus on actual controls. Keep disabled, current-page and hidden-last states. Verify the same keys in a second session without the profile script and retire only owned assets.

## Review history - 2026-12-20 register tasks and list styling

Reviewed 0017, 0018, 0024, 0027 and 0036. Priorities are the shared List and title settings (0062), editor bindings and removal order (0063) and mobile profile checks (0064). Extend existing validation and search rules. No pull request was opened.

### K2L-0065 - Keep chart and keyboard selections equivalent

- Owner: $k2-smartforms
- Status: implemented-locally
- Disposition: upstream-code-pr
- Evidence: On this K2 build a native GenericChart column passed CategoryValue to a List read. Enter highlighted the summary row but Space applied the ListClick rule. A SmartBox register with 24 records returned 23 in the chosen category even after an in-place View update. The protected case query cleared an unmatched term when a category was chosen.
- Acceptance: Validate the summary method, category and metric, restrict resets to search bindings, and check the final page and neighboring editor. Never use a chart property for caller identity.
- Follow-up evidence: The expense browser runner exercised a pointer selection and reset, while its implementation check looked for a ListClick connection. The separate keyboard helper was not called. Validate the actual keyboard path for the selected design, including a dropdown or buttons where supported.

### K2L-0066 - Check bindings before provisioning dependent components

- Owner: $k2-builder
- Status: implemented-locally
- Disposition: upstream-code-pr
- Evidence: A new setup-only calendar action inherited a business record key and revision. Local Forms validation caught the absent controls before deployment. Setup commands now use the configuration revision.
- Acceptance: Reject a missing input before reservation and test business and configuration concurrency independently.

### K2L-0067 - Bind qualification to unchanged code and retained evidence

- Owner: $k2-builder
- Status: implemented-locally
- Disposition: upstream-code-pr
- Evidence: Changing a lazy-loaded browser helper interrupted the schedule read after cancellation. Fresh read-only recovery saw six manager rows and zero for the reviewer, 37 independent data checks and three terminal processes. Eleven altered register receipts were declined.
- Acceptance: Compare the running build before each step. Reject missing checks, changed definitions, inconsistent keys, unordered operations and mixed releases. Preserve interrupted receipts and require a fresh independent build after repairs.

## Review history - 2026-12-20 chart interaction and qualification

Reviewed 0044, 0047, 0059 and 0060. Priorities for the skills source are the chart fallback (0065), local validation (0066) and reproducibility checks (0067). Use the existing access and ownership gates. No release or remote change is implied.

### K2L-0068 - Keep the application calendar independent of trial time

- Owner: $k2-builder
- Status: implemented-locally
- Disposition: upstream-code-pr
- Evidence: Changing the day for a deadline affected work transfers. A fresh trial with customized review deadlines declined early and duplicate reminders, escalated only after the due date and verified that the bounded simulation had been reset after closure.
- Acceptance: Apply time offsets only to SLA checks. Preserve business dates for assignments and templates, prevent a reset during escalation, enforce reasons on optional work, and read the stored date after the trial.

### K2L-0069 - Distinguish a fresh authenticated read from a repeated action

- Owner: $k2-smartforms
- Status: implemented-locally
- Disposition: upstream-code-pr
- Evidence: OIDC expiry interrupted a decision in a long test. Independent checks identified the outstanding assignment. The recovery preserved the earlier receipts and completed the original assignment once. A separate harness tests renewal of read-only navigation.
- Acceptance: Require opt-in for one dedicated renewal, recheck both identities, block on error, rejection or MFA, and never resubmit a decision automatically. Preserve the interrupted trial as assisted.

### K2L-0070 - Check the entire authorized result set before hiding a pager

- Owner: $k2-builder
- Status: implemented-locally
- Disposition: upstream-code-pr
- Evidence: A synthetic set of 105 authorized expense records reached page 11. Subject and ID searches returned the oldest accessible record. Another user saw no such result. The temporary drafts were removed.
- Acceptance: Use a documented window only for bounded summaries. Verify older keys, filter changes from the last page, clear, denial and cleanup through the independent store.

## Review history - 2026-12-20 native trials

Reviewed 0034, 0045, 0053, 0059 and 0062. Keep the calendar, read renewal and complete list checks in the respective source skills. No change to sign-in credentials or shared applications is required.

### K2L-0071 - Resolve the Designer endpoint separately from inspection results

- Owner: $k2-smartforms-web-components
- Status: implemented-locally
- Disposition: upstream-code-pr
- Evidence: During the third presentation wave a PowerShell caller variable shadowed the Designer endpoint. The URL check stopped before registration. Recomputing the URL from the approved manifest allowed the baseline and post-registration checks. All 699 sampled elements were unchanged.
- Acceptance: Require an HTTPS Designer endpoint derived locally from the bound project. Check the unregistered state and registered CSS separately. Re-run all waves from a fresh deployment.

## Review history - 2026-12-20 control setup

Reviewed 0039, 0060 and 0061. Retain both Designer checks and isolate the new endpoint lookup (0071) in the Builder integration. Reuse the existing component verification scripts.

### K2L-0072 - Give chart controls their own SmartObject association

- Owner: $k2-smartforms
- Status: implemented-locally
- Disposition: upstream-code-pr
- Evidence: Signed-in Runtime plotted two correct amounts. Designer flagged the chart List method as missing on the control. Reordering ten variants did not resolve the cause. A separate association source keyed to the chart retained the native Populate action, rendered both points and cleared the warning. Both diagnostic Views were removed.
- Acceptance: For each chart preserve the primary object, clone the fields with independent IDs, bind the association to the control and verify the method, result target and click consumers. Reject a missing association or reused field ID.

### K2L-0073 - Inspect the generated Forms in Designer

- Owner: $k2-smartforms, $k2-builder
- Status: implemented-locally
- Disposition: upstream-code-pr
- Evidence: The Designer landing page and SDK inspection were clean while two deployed Forms had invalid rules. The new browser check rejected the offending Home Form and passed a seven-View task Form with 23 events. SDK inventory matched before and after.
- Acceptance: Open the exact owned Form through search. Verify its ID and embedded View IDs. Inspect the layout, Rules and validation flags without checkout. Fail on errors, permission dialogs or identity and version drift. Include the readback in every presentation wave.

## Review history - 2026-12-20 chart editing

Reviewed 0060, 0071, 0072 and 0073. Keep the SmartForms binding and editor checks in the source suite. Require clean landing and authoring evidence separately in Builder. The live expense run will also test the chart refresh rules.

### K2L-0074 - Check typed File inputs and omit unused chart bindings

- Owner: $k2-smartforms
- Status: implemented-locally
- Disposition: upstream-code-pr
- Evidence: Runtime accepted the synthetic upload but the parent Form editor marked both upload rules invalid. Mapping FileIn as the actual File object property fixed both. Five parent Form variants isolated a separate alert when Dynamic Chart supplied an empty DatasourceSeries. Omitting the unused binding cleared it. The native and styled expense Forms exposed 26 embedded Views and 100 events with zero editor alerts.
- Acceptance: Verify command target type, instance, field ID and storage type. Retain the typed File round trip and evaluate the chart on its consuming Form. Reject an empty series binding.

### K2L-0075 - Prove in-place presentation changes and keep business rules

- Owner: $k2-builder, $k2-smartforms
- Status: implemented-locally
- Disposition: upstream-code-pr
- Evidence: A revision changed only the existing expense entry View from version one to two. All 43 named controls, the parent and neighboring artifacts retained their IDs. A K2 watermark can occupy the HTML input until it receives focus.
- Acceptance: Reject added role or command properties and changed methods or chart bindings. Check original and amended hints on an empty form, confirm the hint clears on focus, validate genuine input and repeat the business journey.

### K2L-0076 - Plan small projects by category identity

- Owner: $k2-package-deployment, $k2-builder
- Status: implemented-locally
- Disposition: upstream-code-pr
- Evidence: Server-wide metadata scans contended with SQL memory grants. Two expense namespaces planned 36 definitions with all ten expected SQL SmartObjects, then 37 after styling. Offline tests covered missing definitions, drift, duplicates and 65 IDs.
- Acceptance: Support opt-in project scope with bounded batch reads and fail on unknown or changed identities. Reconcile the exact live definition set, all providers, no included data and the separate resource dependencies. Retain the full environment option for mixed ownership.

## Review history - 2026-12-20 authoring, presentation and package analysis

Reviewed 0072 through 0076. Retain the Designer check and typed input changes in SmartForms, the targeted presentation update in Builder and project discovery in the package skill. Keep the development runs distinct from fresh installed-release trials.

### K2L-0077 - Wait for a cold Home without replay

- Owner: $k2-smartforms
- Status: implemented-locally
- Disposition: upstream-code-pr
- Evidence: After attaching a Style Profile IIS served repeated HTTP 200 Home documents within the original 20 seconds. No View was available. Both dedicated users passed the next check. A local isolated Edge route then simulated three documents and a delayed View with no network access.
- Acceptance: Allow one additional wait only for multiple successful top-level GETs of the exact parameter-free Home URI. Never initiate another navigation or replay a sign-in. Reject a redirect, error, other user or wrong action. Check the original register in a fresh run.

## Review history - 2026-12-20 warm-up

Reviewed 0070, 0073 and 0077. Add the bounded wait and isolated test to the SmartForms build. Retain the separate identity check on each browser journey.

### K2L-0078 - Check and reserve a new project just once

- Owner: $k2-builder
- Status: implemented-locally
- Disposition: upstream-code-pr
- Evidence: The same live Form and View inventory ran twice under SQL memory pressure. Each call took about a minute. An idempotent reservation for a matching solution name could otherwise accept a prior synthetic run.
- Acceptance: Combine live inventory with a new-only reservation for fresh trials. Reject offline use, adoption and even a matching existing registration. Test on a temporary profile and keep established update commands intact.

### K2L-0079 - Match current native assignment after an interrupted transfer

- Owner: $k2-builder, $k2-smartforms, $k2-workflows
- Status: implemented-locally
- Disposition: upstream-code-pr
- Evidence: During an investigation the K2 recipient was visible under a busy lookup. SQL held the allowed redirection. Native reporting still showed the original assignee. The independent process and work check located one undecided task. After a fresh identity check, continuing from the unperformed redirect reconciled three processes and 44 stored checks.
- Acceptance: Wait for clickability, recheck the exact recipient before selection and acceptance, then verify actual K2 assignment and the business decision. Do not replay a decision or grant. Keep assisted receipts separate from release qualification.

## Review history - 2026-12-20 trial reservations and transfers

Reviewed 0059, 0067, 0077, 0078 and 0079. Keep the fresh reservation in Builder, the picker guard in SmartForms and the independent task reconciliation across both skills. The pending installed-release tests need a new namespace each.

### K2L-0080 - Check child selection on a master switch

- Owner: $k2-smartforms, $k2-builder
- Status: implemented-locally
- Disposition: upstream-code-pr
- Evidence: The owner completed a full investigation cycle and a cancelled second cycle, then saved two unrelated drafts. The same Form showed one current file, none on a draft and one again. The selected ID, message and download were cleared, lookup and keyboard filters still worked and the second user saw no draft. Independent SQL checks found no stages or documents on either draft.
- Acceptance: Permit a synthetic case and distinct drafts in the brief. Use native controls, open the last saved version, change parent without reloading the Form and verify both the list and command panel on every wave. Keep scope checks and the terminal database comparison.

## Review history - 2026-12-20 master and child evidence

Reviewed 0057, 0075 and 0080. Extend the existing protected trial with application-specific drafts and a single-session file selection test. Retain native, styled and control reads separately.

### K2L-0081 - Record the failing tab operation without retrying writes

- Owner: $k2-smartforms
- Status: implemented-locally
- Disposition: upstream-code-pr
- Evidence: An intake user timed out during the deferred child test after the first draft. Database and worklist both showed no Start, participants or files. Three subsequent read-only cycles passed. The root cause is unconfirmed.
- Acceptance: Use bounded actionability waits for tab activation. Record tab name, dialog count and transition. Recheck the saved key, identity and task state before a reviewed continuation. Require a clean complete run for acceptance.

### K2L-0082 - Count the documents selected for a scenario

- Owner: $k2-builder
- Status: implemented-locally
- Disposition: upstream-code-pr
- Evidence: Summing every optional reference obscured what an individual run could read. Five explicitly selected files for the initial trial guides totalled 4,875, 4,967 and 4,997 o200k_base tokens. Duplicate and invalid path tests passed.
- Acceptance: Provide --trials and repeatable --include with explicit reading sets. Report the encoding and separate core and reference totals. Exclude chat, command output and hidden context from these estimates.

## Review history - 2026-12-20 diagnostics and document counts

Reviewed 0067, 0077, 0081 and 0082. Keep the interaction diagnostics in SmartForms and the reading-set measurement in source tooling. Do not expand default skill instructions with benchmark-specific evidence.

### K2L-0083 - Inspect a project badge separately from viewport overflow

- Owner: $k2-style-profiles, $k2-smartforms, $k2-builder
- Status: implemented-locally
- Disposition: upstream-code-pr
- Evidence: At 320px a three-letter project code occupied two lines on both Home and Saved Filters although neither page overflowed. A browser-only preview with the revised layout produced a single line at six widths and with a four-letter stress case. A separate Designer and unrelated-page fixture stayed unchanged.
- Acceptance: Keep the code together. Stack code and title below 360px. Measure the computed badge height and accessible filter and pager bounds during authenticated checks. Reject a split code and clipped filter actions in changed copies of the evidence.

## Review history - 2026-12-20 narrow screens

Reviewed 0075, 0080 and 0083. Apply the shared badge fix to the Style Profile asset, use browser readback in SmartForms and require the measurements in Builder. Keep the independent qualification on one clean patch release.

### K2L-0084 - Keep interrupted builds in independent reviews

- Owner: $k2-builder, $k2-smartforms
- Status: implemented-locally
- Disposition: upstream-code-pr
- Evidence: Five fresh starts on one installed release delivered three independent results. The first register attempt stopped during profile attachment. The first investigation stopped after a committed move but before a skip. Their replacements used the original prompts. One accepted build needed the hosting process working set trimmed without changing the app or repeating an action.
- Acceptance: Preserve an original prompt digest and inputs per attempt. Validate sequential runs and retirement against the release and matching prompts. Distinguish independent application work from host assistance, interrupted attempts and assisted recovery. The joint review rejected changed copies covering wrong inputs, repairs, a restart, an invalid timeline and mismatched retirement.

## Review history - 2026-12-20 independent trials

Reviewed 0075 through 0084 and the existing backlog. Recommend the Builder review and its negative tests upstream together. Keep small targeted development checks in the project. Preserve earlier workflow portability and API questions for a separate release. The next operational item is the association between per-project IIS mappings and memory pressure.

### K2L-0085 - Avoid creating IIS mappings for each generated workspace

- Owner: $k2-style-profiles, $k2-builder
- Status: implemented-locally
- Disposition: upstream-code-pr
- Evidence: One IIS worker retained 29 Less and 12 esbuild processes through resource registration and changing the profile. After retiring the old mapping and reopening Designer and Runtime the same worker had 31 and 13. SQL memory waits cleared after a single resident-set trim in an earlier trial. These observations do not isolate a single cause.
- Acceptance: Generate package resources by default for custom CSS and JavaScript. Require explicit opt-in to create IIS mappings. Record process ancestry, commit and SQL grant pressure independently. Keep sampling read-only.

### K2L-0086 - Check profile links before removing a registered control

- Owner: $k2-smartforms-web-components, $k2-package-deployment, $k2-builder
- Status: implemented-locally
- Disposition: upstream-code-pr
- Evidence: The resource control had zero placement dependencies and three live profile links. The removal check refused the operation. A separate local package contained the control ZIP and ordered profile links.
- Acceptance: Block deletion while any profile references the control. Verify a zero-placement registration, check the actual archive and ordered links when supplied, and keep local inventory evidence distinct from target import.

## Review history - 2026-12-20 packaged profile delivery

Reviewed K2L-0056 and K2L-0083 through K2L-0086 and the existing queue. Recommend shipping the guarded resource delivery and read-only diagnostics together. Retain the previous layout, example portability and API support questions. Verify the internal resource handler on each new K2 build before adopting the pattern there.

### K2L-0087 - Score the delivered application separately from runner completion

- Owner: $k2-builder, $k2-smartforms
- Status: implemented-locally
- Disposition: upstream-code-pr
- Evidence: An otherwise complete application missed a delivery requirement. A stopped journey produced further records during recovery. Focused mutation tests isolated faulty observations without modifying archived evidence.
- Acceptance: Use stable IDs for individual requirements. Distinguish missing evidence from failed checks. Validate timing and exclude later assisted work from the original result.

### K2L-0088 - Keep reviewed application baselines reproducible

- Owner: $k2-builder
- Status: implemented-locally
- Disposition: upstream-code-pr
- Evidence: The comparison detected fixes, regressions and lost observations. Selecting the previous reference recovered the original result. A manual finding could lower the score without changing the source.
- Acceptance: Keep immutable named snapshots and actual percentages. Regrade after a rubric change. Publish model comparisons only after a stable release with a recorded model and configuration.

### K2L-0089 - Measure work at the boundary where it happens

- Owner: $k2-builder
- Status: implemented-locally
- Disposition: upstream-code-pr
- Evidence: Separate synthetic agent responses combined into one accepted brief and passed the installed preview. Tests preserved retry costs, partial counters and failed operations across regrades. K2 receipts provide step durations while Codex records usage per turn.
- Acceptance: Preserve one-shot mode. Measure optional design, workflow and sample-data calls independently. Count cached input and reasoning output once, mark absent counters, separate task failures from assertions and never retry a live write for a score.

## Review history - 2026-12-21 application grading and onboarding

Reviewed K2L-0084 through K2L-0089 and the open workflow layout, example portability and API support questions. Recommend the three Builder changes above together with their offline tests. Keep the rubric outside the agent packet. Use the short README and linked guides for setup. Defer model results to a stable release.

### K2L-0090 - Keep record context and choices visible in native workspaces

- Owner: $k2-builder, $k2-smartforms, $k2-style-profiles
- Status: implemented-locally
- Disposition: upstream-code-pr
- Evidence: In a regenerated investigation, two users saw separate authorization results. The owner could follow a business reference across four tabs, select eligible people, change pending stages and read closed history.
- Acceptance: Require the native case summary, two scoped charts, help, role display and selection-dependent actions. Verify the styled header reflects the same session and retain native fallback.

### K2L-0091 - Handle initial evidence in the submission transaction

- Owner: $k2-builder, $k2-smartforms
- Status: implemented-locally
- Disposition: upstream-code-pr
- Evidence: An untouched native upload supplied the scnull XML sentinel. Failed transactions consumed identity values. Scratch SQL rollback tests and live resumed submissions exposed both assumptions.
- Acceptance: Normalize the exact empty envelope only for initial intake. Validate any supplied file, require evidence before dispatch and discover actual generated keys. Keep interrupted trials distinct from clean qualifications.

### K2L-0092 - Limit embedded task lists to the owning workflow folder

- Owner: $k2-smartforms, $k2-workflows
- Status: implemented-locally
- Disposition: upstream-code-pr
- Evidence: Two-account worklist checks exercised the generated native folder filter during delegation, redirection and escalation.
- Acceptance: Bind the exact folder in native filter settings and check visible rows, task authorization and actual process recipients separately.

## Review history - 2026-12-21 record experience

Keep these changes in the application skills branch. Use a fresh build for a scored trial. Assisted recovery preserves failed browser receipts and is excluded from independent qualification.

### K2L-0093 - Measure conditional layouts after K2 renders them

- Owner: $k2-style-profiles, $k2-smartforms
- Status: implemented-locally
- Disposition: upstream-code-pr
- Evidence: Ten empty native cells retained 19 px each. The compact phone intake measured 575 px versus 836 px. A first flex layout increased the document strip to 613 px on mobile. Explicit wrapping reduced it to 304 px. Desktop filters beside charts moved the register up by 239 px.
- Acceptance: Compare visible controls and occupied height at phone and desktop widths. Verify the adjacent list stays reachable, the primary action fits and selection changes still reveal only authorized actions.

### K2L-0094 - Separate workflow task state from service outputs

- Owner: $k2-builder, $k2-smartforms
- Status: implemented-locally
- Disposition: upstream-code-pr
- Evidence: Runtime passed but Designer flagged three task rules. Two local file selection fields were mapped to missing service outputs. Separating them yielded 19 events and zero validation flags. Injecting a bogus result into the generator was rejected.
- Acceptance: Validate output names against the result contract and check Designer after Runtime. On selection show the filename and clear previously fetched content. Keep the ID in local state.

### K2L-0095 - Use one authorized directory for participation

- Owner: $k2-builder
- Status: implemented-locally
- Disposition: upstream-code-pr
- Evidence: Two grids and both mutation buttons were shown before selection. A single scoped projection passed manager, participant, unrelated-user and live revocation checks.
- Acceptance: A manager sees only the applicable operation for a selected row. Other users cannot enumerate candidates or use a stale grant. Direct authorization remains server-side.

## Review history - 2026-12-21 screen walkthrough

Reviewed the three findings above against K2L-0090 through K2L-0092. Recommend the compact layout, local result guard and scoped directory together in the application skills branch. Keep protected upload and download operations bound to native controls. Treat list-header file controls and popup editors as optional designs requiring their own Runtime tests.

### K2L-0096 - Resize on a secondary tab before checking the dashboard

- Owner: $k2-style-profiles, $k2-smartforms
- Status: implemented-locally
- Disposition: upstream-code-pr
- Evidence: Changing viewport on Documents left status paths outside their SVG when Home returned. An inactive one-pixel native download helper at 1089 px also widened a 768 px viewport. The corrected script loaded in an isolated Runtime tab passed real chart clicks, keyboard filtering, fallback and three widths with at most one pixel of measured overflow.
- Acceptance: Redraw after reveal. Constrain only the matching inactive helper. Keep live upload wrappers and native event bindings intact. Measure page and chart after switching records and tabs.

## Review history - 2026-12-21 responsive follow-up

Pair K2L-0096 with the density checks in K2L-0093. Preserve the initial failure and the separate browser-source recheck. Recheck on K2 upgrades because native file helpers are implementation-specific.

## Native-first record layouts

### K2L-0097 - Native child tab visibility and list toolbar upload
- Owner: $k2-smartforms, $k2-builder
- Status: implemented-locally
- Disposition: upstream-code-pr
- Evidence: The disposable case desk passed master switching and file checks. A collapsed inbox required an explicit expansion in the journey.
- Acceptance: Hide dependent panels until selection, clear stale state, expand optional lists before interaction and test the native upload binding.

### K2L-0098 - Upload readiness and atomic intake
- Owner: $k2-builder, $k2-style-profiles
- Status: implemented-locally
- Disposition: upstream-code-pr
- Evidence: Early Save stored one of three files. Waiting stored all three. Duplicate names failed. An isolated browser check blocked early Save and resumed validation after transfer.
- Acceptance: Verify counts and bytes after transfer, duplicate rollback and replay. Retain a native timing caveat until the host exposes reliable readiness without script.

### K2L-0099 - Optional popup and protected actions
- Owner: $k2-style-profiles, $k2-builder
- Status: implemented-locally
- Disposition: upstream-code-pr
- Evidence: Two-session inspection passed popup focus, Escape, input preservation, script-disabled navigation and latest-version byte comparison. All 44 independent state checks passed after assisted continuation.
- Acceptance: Keep the native editor usable. Verify server denials independently of button visibility.

## Review history - 2026-12-21 native-first application layouts

Recommend K2L-0097 through K2L-0099 together on the feature branch. Recheck file readiness and keyboard handling on K2 upgrades.

### K2L-0100 - Disabled case tabs
- Owner: $k2-smartforms, $k2-style-profiles
- Status: implemented-locally
- Disposition: upstream-code-pr
- Evidence: Native IsEnabled produced a disabled class but Documents still opened. In a browser-only profile preview, click, Enter and Space stayed on Home. Opening an existing case enabled Documents and New locked it again.
- Acceptance: Keep scoped tabs visible and disabled until selection. Preserve native hide without scripts and independent server checks. Recheck after Runtime upgrades.

## Review history - 2026-12-21 tab interactions

Recommend K2L-0100 upstream with the record inspection checks. Keep the native fallback until functional disabling is verified.

## Demo workspace patterns

### K2L-0101 - Select visual examples by task
- Owner: $k2-builder
- Status: implemented-locally
- Disposition: upstream-code-pr
- Evidence: The six original example layouts provide desktop and phone images. A mobile intake review moved attachments ahead of Submit.
- Acceptance: Resolve role, page purpose and layout independently of implementation starter. Return local links in discovery and load only relevant images.

### K2L-0102 - Demo preview and translation
- About review, 2026-12-21. The generated guide previously omitted why an organisation uses the app and how to try it alone. The revised generator passed an isolated investigation manifest check and expense copy checks. Preserve the stop before live review because the submitter is excluded from that assignment.
- Owner: $k2-builder, $k2-smartforms, $k2-style-profiles
- Status: implemented-locally
- Disposition: upstream-code-pr
- Evidence: The published role-enabled demo returned a separate switch flag through trusted role mapping. The Superuser changed destinations with unchanged identity. The ordinary reviewer had no switcher. Both sessions passed English, Arabic and RTL phone checks.
- Acceptance: Keep the switcher specific to explicitly approved demos. Preserve true actor, permissions, record content and machine identifiers. Check ordinary users separately. Platform text and bespoke content need their own language plan.

### K2L-0103 - Focused design iterations
- Owner: $k2-builder, $k2-smartforms
- Status: implemented-locally
- Disposition: upstream-code-pr
- Evidence: Isolated presentation previews caught header density and RTL issues before publication. A dedicated browser check changed views and languages without repeating workflow writes. Early verification receipts needed refreshing after inspection.
- Acceptance: Preview the affected feature first. Preserve original receipts. Qualify the complete journey when the design settles and recheck relevant security boundaries whenever changed.

## Review history - 2026-12-21 demo workspaces

Recommend K2L-0101 through K2L-0103 on the feature branch. Keep role preview separate from real delegation and compare screenshots by task, with language-specific product review before production.

## Review history - 2026-12-21 About content

Recommend the K2L-0102 guide changes for the builder source branch. Before publishing, follow the read-only and draft routes with one test account, check the real handoff boundary and review translated captions on a phone.

### K2L-0104 - Keep comparable records in a table on narrow screens
- Owner: $k2-smartforms, $k2-style-profiles, $k2-builder
- Status: implemented-locally
- Disposition: upstream-code-pr
- Evidence: The published register showed eight fields on desktop, five at tablet width and reference, subject, due date and status at 320 and 390 px. The full table remained available. A status selector used the same scoped results as the native chart. Recent updates opened the selected record. Two users saw different rows.
- Acceptance: Preserve sort, selection, paging, keyboard filtering, reset and RTL. Keep a usable native fallback. Check field identities and navigation before hiding any column or filter. Never hide an active page transition.

### K2L-0105 - Separate Runtime culture from caption translation
- Owner: $k2-smartforms, $k2-style-profiles, $k2-builder
- Status: implemented-locally
- Disposition: upstream-code-pr
- Evidence: Selecting Arabic culture without the profile changed direction and native paging text. The example app's authored captions stayed English. The packaged demo translated mapped captions and restored the original 22 guide labels exactly. The test made no environment translation changes.
- Acceptance: Inventory native keys and usages before proposing changes. Include translation transfer alongside P&D when needed. Identify which captions the demo profile owns and test language restoration, accessibility and mixed-script data in both directions.

## Review history - 2026-12-21 responsive workspaces and About

Recommend K2L-0102, K2L-0104 and K2L-0105 together on the builder, SmartForms and Style Profile source branch. Both users opened About before record selection. A submitter followed the read-only route via an existing draft, checked the document controls, progress and history, then tried the sample fields without saving. The trial stopped before a workflow handoff. The two local generated examples passed manifest validation and differ in stage conditions and line entry. Recheck native and styled screens whenever the route, evidence requirements or captions change. K2L-0005, K2L-0008, K2L-0011 and K2L-0013 remain open for their owners.

### K2L-0106 - Separate manager settings from reports and explain them in About
- Owner: $k2-builder, $k2-smartforms, $k2-style-profiles
- Status: implemented-locally
- Disposition: upstream-code-pr
- Evidence: The runtime manager saw seven assigned stages and the reviewer saw one. The reviewer had no Settings entry and a direct request for the Form was denied. All five settings writes rejected the reviewer in a rollback-only SQL test. A stale manager change also failed. A regenerated policy matched all 44 existing targets. The two users opened the updated About before selecting a case. Its 24 mapped captions switched to Arabic and back.
- Acceptance: Build navigation and About from enabled destinations. Explain the effect on future submissions, new deadlines and work in progress where each decision occurs. Scope settings to the authorized role, including private child Views. Fail before publishing if private Views are missing or shared. Preserve native navigation and check it again after styling, including return, keyboard, small screens and both real identities.

### K2L-0107 - Rebind a generated View's own references during repair
- Owner: $k2-smartforms
- Status: implemented-locally
- Disposition: upstream-code-pr
- Evidence: K2 added a numeric suffix while regenerating two existing lists. Their Init event references kept the temporary name and a required list parameter failed to bind. After rebinding the verified self-references, both repairs preserved identity and the manager could select and clear a stage with its expected duration.
- Acceptance: Update the View, its own event source and ViewID properties on rules and nested actions only where the generated identity matches. Preserve unrelated text, names and references. Keep the missing-binding refusal. Cover this with the CLI self-test and verify the repaired Views and their Forms.

## Review history - 2026-12-21 Settings and About

Recommend K2L-0106 on the application branch across builder, SmartForms and Style Profiles and K2L-0107 in the SmartForms CLI on the same branch. Desktop and phone checks covered both languages, the real manager and reviewer, and direct access denial. Local expense and investigation builds covered different guide content. Changes to live settings and workflow handoffs were outside this check. K2L-0005, K2L-0008, K2L-0011 and K2L-0013 remain open for their owners.

### K2L-0108 - Check every dashboard action from the declared charts

- Owner: $k2-builder, $k2-smartforms, $k2-style-profiles
- Status: implemented-locally
- Disposition: upstream-code-pr
- Evidence: A second native column chart rendered and showed tooltips but clicking issued no List request. The existing check for K2L-0065 only exercised the first chart. The new validator identified the missing control on the old Form. On the revised Form pointer and keyboard both filtered by each field in Modern and with the profile. The manager saw four records and the reviewer saw one. A separate browse-only SmartBox Location example passed local validation. Offline checks with repeated control names rejected absent and mismatched proof.
- Acceptance: Enumerate source View and control per Form. Pair each operational grouping with a caller-scoped detail read, equivalent keyboard route, visible selection and reset, even for browse-only apps. Require a reason for an informational graphic on a Form with a List. Test each declared interaction separately. Compare authorized keys, replacement after a search, different accounts, the unstyled fallback and long choices at multiple widths.

## Review history - 2026-12-21 Dashboard filters

Recommend K2L-0108 as an upstream code change on the application branch across Builder, SmartForms and Style Profiles. This extends K2L-0065 to cover missing connections. English and Arabic Profile checks covered the grouped picker and About. Keep K2L-0005, K2L-0008, K2L-0011 and K2L-0013 with their existing owners. The additional SmartBox grouping was validated offline. The live two-account exercise used the protected SQL app.

### K2L-0109 - Check SmartBox method grants through an actual caller

- Owner: $k2-smartbox-smartobjects, $k2-builder
- Status: implemented-locally
- Disposition: upstream-code-pr
- Evidence: A grant list saved under the public SmartObject alias read back successfully but a read-only operator could still save. Using the service object name from live service metadata produced SecurityException on the same-value policy Save. Two separate browser accounts exercised the allowed paths and direct URL denials. Whole-object permissions apply to the store, with no per-claimant row isolation implied.
- Acceptance: Bind the public GUID and underlying name, compare grants before and after, test an allowed read followed by a prohibited same-value operation on synthetic data, and remove only captured grants on retirement. Reconcile membership changes or reassess the pattern before adding another claimant.

### K2L-0110 - Exercise Query parameters, manual keys and property mappings

- Owner: $k2-smartbox-smartobjects, $k2-smartforms, $k2-builder
- Status: implemented-locally
- Disposition: upstream-code-pr
- Evidence: K2 accepted Query metadata with @Ref but rejected it when executing the Query. A supplied Review key also needed the UniqueId extender. A Form sent no SmartBox value when a standard property was bound like a command parameter. The native pilot passed after using ClaimKey, executing each Query, matching system field names and passing keys from its parent Form.
- Acceptance: Keep generated and supplied key metadata separate. Plan and read back each binding, test with a real parent key, and run a typed Query with representative safe arguments before publication. A replacement View or Form needs fresh identity and permission checks.

### K2L-0111 - Keep one method collection for each workflow SmartObject

- Owner: $k2-workflows, $k2-builder
- Status: implemented-locally
- Disposition: upstream-code-pr
- Evidence: Referencing Create and Save through separate method collections for the same SmartObject failed to publish. A shared collection let a single native workflow route through both reviewers and correction. The calibration ran five claims in several focused checks, seven rounds, eleven line snapshots, fifteen decisions and two local exports. The workflow changed between checks. This is calibration evidence only.
- Acceptance: Merge references by system name and method, check the deployed workflow and actual task outcomes, and require a clean independent run for a score. Reconcile process IDs, frozen policy, receipts and terminal statuses before export. Keep the accounting file local.

## Review history - 2026-12-21 SmartBox expense claims

Recommend K2L-0109 through K2L-0111 together for the native builder and affected CLIs. The disposable calibration project and its scoped permissions were retired. Preserve K2L-0005, K2L-0008, K2L-0011 and K2L-0013 for their existing owners. Multi-claimant isolation, a third reviewer and real ledger delivery are outside this pilot.

### K2L-0112 - Verify local inference settings and separate startup from model work

- Owner: $k2-builder
- Status: implemented-locally
- Disposition: upstream-code-pr
- Evidence: A low output limit interrupted one answer. A title request escaped usage accounting. A large model continued to load after the startup connection closed. The chat endpoint rejected one native effort name and accepted its highest compatible value. A loopback fixture verified all three request bodies and confirmed a single request per test.
- Acceptance: Set the same client window, step and output limits, timeout and retry policy. Record requested sampling and effort separately from verified server settings. Wait for a completed streaming readiness event. Count all partial steps and grade only one complete final answer. Check both CSV column order and named values.
- Follow-up evidence: A long response began with about eleven percent of the configured input window. Large cumulative usage included repeatedly processed context. The four selected entry documents totalled 3,651 o200k_base tokens. For local clients compare actual peak inputs, time to first token, response durations, reads of supplied references versus project files, interrupted calls and compaction events. Aggregate locally and omit prompt, response and reasoning text.

### K2L-0113 - Distinguish document provider, data storage and access mode

- Owner: $k2-builder
- Status: ready
- Disposition: upstream-docs-pr
- Evidence: Independent designs supplied the data store for the document provider despite correctly using a File property. One provided role names in place of an access mode. Correcting only the affected fields in memory passed the installed check. The original captures remain unchanged.
- Acceptance: In the next skill revision describe each field independently. `storage` selects the record store, `documents` selects the document provider and `access` selects a mode. Give the exact scalar type and accepted values for each provider. Keep business role membership in its own mapping. Require a fresh comparison after a packet change.

### K2L-0114 - Separate model decisions from shared K2 generation and deployment

- Owner: $k2-builder, $k2-smartforms, $k2-smartbox-smartobjects, $k2-workflows
- Status: implemented-locally
- Disposition: upstream-code-pr
- Evidence: An offline copy with altered currency, category ceiling, deadline and VAT passed the builder check and failed four business checks. The same contract rejected an extra layout property. A viewport test exercises the shared Forms implementation. A malformed-response retry could never reach a parseable brief rejected by the installed validator.
- Acceptance: Show model brief and generated application checks separately. For independent builds, let the model author the artifacts being scored. Test observable outcomes and accept different valid layouts and object names. Measure first attempts separately from any revisions using validator feedback. Admit only sanitized errors from non-mutating checks. Keep grading criteria, identities and live writes outside that loop.
- Follow-up evidence: The generic template now runs under tests/regression. The independent benchmark starts with an empty output folder. An agent corrected a missing parent refresh and then an invalid SmartBox filter using two native CLI diagnostics. In a controlled copy of a delivered application, 13 of 14 deliberate business errors survived validation. Independent checks caught all 14, including a valid-width payment with a reversed posting key. Per-attempt checks show gains and regressions without passing scores to the agent.

## Review history - 2026-12-21 Local inference and benchmark validity

Recommend K2L-0112 for the local client, K2L-0113 for the next documentation revision and K2L-0114 for benchmark design. The existing scorecard now distinguishes brief and application coverage. Preserve original results and the existing owners of K2L-0005, K2L-0008, K2L-0011 and K2L-0013. Keep model results private until a stable release.

### K2L-0115 - Reapply state after a SmartBox action

- Owner: $k2-smartforms
- Status: implemented-locally
- Disposition: upstream-code-pr
- Evidence: The native editor returned a valid draft key but the next action stayed disabled. SmartBox property results and explicit transfers could change the same variable. A caption could also collide with another control name.
- Acceptance: Apply the final enabled and visible values once to the affected widgets and captions after outputs and transfers. Test unrelated fields and unique visible names. Confirm a real create, add, edit, remove and submit interaction.

### K2L-0116 - Check required SmartBox inputs before publication

- Owner: $k2-builder, $k2-smartbox-smartobjects, $k2-workflows
- Status: implemented-locally
- Disposition: upstream-code-pr
- Evidence: The first workflow persisted a review before a Save omitted required draft properties. The native method rejected the call. The client had treated Save as a partial update.
- Acceptance: Check Create and Save mappings against required non-generated properties before deployment. Check the engine method permissions and test a renamed schema. Return a precise method and missing property in the non-mutating validation loop.

### K2L-0117 - Associate Runtime observations with the exact process and submitted version

- Owner: $k2-workflows, $k2-smartforms, $k2-builder
- Status: implemented-locally
- Disposition: local-commit
- Evidence: A task returned a generated activity name alongside its human-readable activity title. A read just before the task appeared captured the previous submission. A horizontal bar chart required a different orientation from a column chart.
- Acceptance: Use the process, destination, activity title and history together. Wait for work before reading the associated rows. Compare both submitted versions, receipt bytes and decision order. Exercise real chart selection and the separate keyboard path.

### K2L-0118 - Keep native validation and publication consistent on action-only panels

- Owner: $k2-smartforms, $k2-builder
- Status: implemented-locally
- Disposition: upstream-code-pr
- Evidence: A navigation-only panel passed validation but failed publication on its required empty Init after 27 Views and two Forms. The original project then deployed with all 34 UI items and passed SDK readback on the corrected CLI. Both deployments were removed after inventory checks.
- Acceptance: Permit default initialization on a native SmartBox panel, keep implicit task loading, and reject user triggers without actions during validation. Preserve specific CLI errors. Stop on an uncertain write and verify the remaining inventory before release.

### K2L-0119 - Distinguish the policy editor from the policy role

- Owner: $k2-builder, $k2-smartbox-smartobjects, $k2-smartforms
- Status: ready
- Disposition: upstream-code-pr
- Evidence: A published matrix correctly saved both changed and restored limits and their reasons. Its change record stored the same hard-coded role for every editor. Permissions alone cannot identify an individual change.
- Acceptance: Verify a supported caller-bound identity or an attributable native audit record for a SmartBox write. Grant the editing role to two test people in turn. Show both changes attributed to the right person and reject a forged identity input. Keep the audit check failing whenever the only identity is a role name.

### K2L-0120 - Give Form-driven child lists a safe first load

- Owner: $k2-smartforms
- Status: ready
- Disposition: upstream-docs-pr
- Evidence: Two independent submissions first mapped the refresh after row selection but omitted the initial parent mapping. A different rule used workflow confirmation on a line deletion. Both mistakes needed separate validation cycles.
- Acceptance: Show a small example with no selected parent, the declared child filter property, refresh on parent selection and clearing stale rows. Verify that no unrelated children appear on open. Distinguish ordinary destructive actions from task decisions. Check the example with the native CLI and Runtime.

### K2L-0121 - Use one absolute workspace path for local agent file operations

- Owner: $k2-builder
- Status: implemented-locally
- Disposition: local-commit
- Evidence: Windows supplied a short temporary path. OpenCode denied an absolute write to the correct folder when it used the expanded form of that path. A controlled loopback request reproduced the denial, then passed with a resolved working directory.
- Acceptance: Resolve the temporary directory before starting each local author. Test relative and absolute writes inside the output folder for all configured profiles and a denied write outside it. Keep application permissions unchanged and exclude interrupted setup runs.

### K2L-0122 - Exercise a workflow Query with an absent child category

- Owner: $k2-workflows, $k2-smartbox-smartobjects, $k2-builder
- Status: ready
- Disposition: upstream-docs-pr
- Evidence: After two CLI corrections a workflow passed structural validation. It iterated over all policies and read a grouped sum for each category. In a synthetic trial a claim with no lines for one category produced zero rows, even with COALESCE around SUM. Four independent scenarios stopped at the same lookup. The workflow requires one row per call. The simulation also exercised typed policy keys, display names and YesNo filters.
- Acceptance: Document one grouped Query for a list and one ungrouped scalar lookup for a decision. Test zero, one and several matching rows, including a zero limit that applies only to a present category. Exercise both a numeric policy reference and a category caption. Check the results in K2 before relying on the simulation alone.

### K2L-0123 - Distinguish draft and submitted references in the application handoff

- Owner: $k2-builder, $k2-smartbox-smartobjects
- Status: ready
- Disposition: local-commit
- Evidence: One project defined private draft and published claim headers with different access. Its claim locator identified only the engine-created header. A separate overall policy row was also legitimate. The grader now checks the four required category limits individually and names the specific indexed method when access is missing. An initial category-path mismatch returned a confusing instruction to make data.json match itself.
- Acceptance: In the next version of the shared packet, document how to identify a separate draft header, its editable fields and its link to the submitted reference. Prove both designs with dissimilar keys, correct rights and a reviewer denied draft access. Report the required category path from the declared project name and separate schema-version errors. Preserve the current authoring packet for comparable trials.

### K2L-0124 - Keep validator diagnostics and examples consistent

- Owner: $k2-builder, $k2-smartbox-smartobjects, $k2-workflows
- Status: ready
- Disposition: local-commit
- Evidence: Two submissions followed a SmartBox example that appended “data” to the title. Both failed the benchmark wrapper. One passed the underlying offline checks unchanged. The other found an undocumented 20-Query helper limit after a correction, then a numeric parameter restriction after the next. Another workflow changed a previously valid 20-Query bundle to 21. Its workflow validation succeeded even though a separate offline data check rejected the new bundle. An accounting correction removed only a schemaVersion field.
- Additional evidence: A capture View used List with an empty methods array. The access validator still requested List because it also checks for a list View, a chart or metric cards. Name the View and the actual failed condition so the agent can repair its layout without changing valid method bindings.
- Acceptance: Derive the ownership scope independently of a component label. Preserve strict code and path containment. Revalidate changed dependencies and return all safe, independent diagnostics with expected values in a single response. Align versioned-file examples and distinguish helper limits from K2 constraints. Verify a valid alternate display name and reject an unrelated category, unsupported parameter and changed dependency.

### K2L-0125 - Check the intent of a requirement with equivalent alternatives

- Owner: $k2-builder, $k2-smartforms
- Status: ready
- Disposition: local-commit
- Evidence: A guide describing how to send the claim to the manager failed the offline check when it used a synonym for submit. Four labels repeating three keywords passed the same check. The local export contract allows total or per-line rounding. The offline grader accepts only per-line rounding and the live observer uses a different tie rule from the writer. These probes used in-memory copies and left the captured runs untouched.
- Follow-up: The newer source check accepts a status chart keyed by the relevant claim or review field and rejects unrelated fields and fake measures. A bad retry key still blocks publish, while independent local accounting content can be evaluated safely.
- Acceptance: Pair a valid alternative and a broken example for each semantic check. Test reachable help, keep text quality separate from navigation, and flag content needing review. Exercise a keyboard filter in the browser and permit any usable control that returns the required records. Declare the VAT basis, payment date cutoff and rounding policy before grading. Exercise two 0.02 lines and a 0.03 tie in both observers with independent expected values. Preserve the original comparison.

## Review history - 2026-12-22 Independent expense applications

Reviewed K2L-0065 and K2L-0110 through K2L-0125 against the standalone benchmark, developer package and archived K2 observations. Keep the scores and private diagnostics outside release documentation. The fixed-template checks now live in tests/regression. The following three actions have the greatest value for the next revision.

1. **Local benchmark commit for $k2-builder, $k2-smartbox-smartobjects and $k2-smartforms.** K2L-0123 through K2L-0125 show two avoidable first-attempt naming failures, an invalid dependency accepted mid-build and a guide check that accepts meaningless keywords. Accept the scoped component label, verify draft and published keys separately and report actionable independent errors together. Test equivalent behavior alongside unsafe and incorrect alternatives.
2. **Upstream code change for $k2-smartforms and $k2-smartbox-smartobjects.** K2L-0119 records a real policy change attributed only to a role. Bind the trusted editor at the service boundary or use a supported audit source. Demonstrate two distinct authorized editors and refusal of an unrelated identity before claiming attributable history.
3. **Upstream documentation change for $k2-workflows and $k2-smartbox-smartobjects.** K2L-0122 identifies four simulations blocked by the same empty category lookup. Give one compact example of list versus scalar aggregation. Check absent, present and split categories against native results, including an always-review policy that applies only when a line is present.

### K2L-0126 - Let agents inspect one manifest field at a time

- Owner: $k2-builder and the nine specialist skills
- Status: implemented-locally
- Disposition: upstream-code-pr
- Evidence: A single control-kind lookup used 26 estimated o200k_base tokens. The full Forms schema exceeded 5,000. Six compiled CLIs expose reflected models. Dynamic readers supply templates, field declarations and shared validation constants. Package checks rejected a changed bound and missing or orphaned contracts. All twelve contracts and 42 shipped examples passed.
- Follow-up: One high-effort trial issued 124 lookups in 80 steps and still read schema files. A later initial data attempt used 15 lookups in six steps plus all three data schemas. The tool-only option now verifies all six contracts first. The packaged control kind lookup used 29 estimated tokens against 5,864 for the full Forms file.
- Follow-up: Generate the shared CLI catalog from the release commands and the PowerShell reader declarations. Reject duplicate names across skills. A single-skill check must detect an outdated shared catalog. The new package passed offline Draft 2020-12 validation for all twelve contracts, 42 samples and 1,000 root, type and member requests. Its Forms file used 6,002 estimated tokens, with 29 for the control kind.
- Follow-up: After adding task confirmation, refresh and reset guidance the Forms schema used 6,061 estimated tokens. The same field still used 29. Some agents ask for five to eight fields at once. Bound these requests to eight paths and 200 characters, and return valid siblings for mixed field names. Check the whole package against recorded queries without sending any manifest or user data.
- Acceptance: Rebuild the tools, check schema drift, validate the installation and query a scalar, collection, map and nested type. Keep the actual validator authoritative. A local stdio client may request registered contracts only. Report lookup overhead and real usage before making it a benchmark default.

### K2L-0127 - Preserve useful diagnostics across authoring attempts

- Owner: $k2-builder, $k2-workflows, $k2-smartforms
- Status: implemented-locally
- Disposition: local-commit
- Evidence: Rejecting encoded spaces in an otherwise valid scoped task link consumed both workflow corrections. The original file passed the native check and five offline exercises unchanged. A missing SmartBox method obscured an unrelated Start binding, missing task variables and an empty Inbox. A second access rejection emerged on the audit View.
- Follow-up: The first client parser misclassified an empty continuation as a duplicate finish. Only silent intermediate finishes now qualify for recovery. A later uninterrupted capture exercised a real length limit.
- Follow-up: A missing Load key suppressed independent workflow and panel diagnostics. After scope checks, report missing required inputs alongside offline results. Keep unsafe targets, untrusted routes and malformed files out of native validation. The captured attempt now shows the missing key and the separate method, chart and panel corrections in one pass.
- Acceptance: Accept local spaces or %20 only, keep project scope and block external hosts or encoded delimiters. A failed access check still blocks the command. Offline validation reports errors from peer Views or Forms with original fragment positions. Remaining diagnostics follow the files into the next task. No extra attempts or points for passing validation.

### K2L-0128 - Measure context per request and test corrections separately

- Owner: $k2-builder
- Status: implemented-locally
- Disposition: local-commit
- Evidence: An OpenCode loopback sent 250 synthetic markers per tool step and observed 250, 500 and 750 on successive requests. Optional reasoning settings did not stop replay. One real Forms step used over 40,000 reasoning tokens before a file read. A total over the context limit alone cannot establish compaction.
- Follow-up: In one high-effort trial the 55 steps calling only the lookup tool carried 2,152,226 input tokens in total. Those include conversation replay. The lookup tool itself took under a second across those steps. Group independent queries when the client allows it.
- Acceptance: Separate request peaks, time before first edit, observed throughput, retry cost and cached input. Keep reasoning private. Compare supported efforts with one frozen package and preserve earlier captures separately.

### K2L-0129 - Keep chart keyboard alternatives executable

- Owner: $k2-smartforms, $k2-builder
- Status: implemented-locally
- Disposition: upstream-code-pr
- Evidence: The guide allowed a keyboard preset or dropdown while the CLI demanded a summary List. A parameterized read also needed an Init mapping. Offline CLI tests now cover summary navigation, panel presets, applied choices, wrong fields, missing reset, identity parameters and a start action hidden in a filter. The benchmark checks the approval value and the same target read.
- Acceptance: Exercise both selection paths and resets against live scoped history. Compare returned records and verify an unrelated account cannot see extra rows. Use dynamic summaries for changing category sets. Record the exact alternatives proven in Runtime.

## Review history - 2026-12-22 Manifest authoring and validation

1. **Local benchmark change for $k2-builder.** K2L-0127 shows two retries spent on a valid task URL. Preserve the first capture, then compare diagnostics, first-pass stages and time to repair on fresh projects.
2. **Upstream code change for all ten skills.** K2L-0126 shows the cost difference between a field and its full schema. Ship the generated contracts and lookup together once the package matches the validators and read-only tool tests pass.
3. **Upstream verification for $k2-smartforms.** K2L-0129 identifies alternatives once rejected by the compiler. Document the exact keyboard path that passes live selection and reset. Keep other paths marked as offline until tested.

### K2L-0130 - Grant access to SmartBox children explicitly

- Owner: $k2-builder, $k2-smartbox-smartobjects
- Status: implemented-locally
- Disposition: upstream-code-pr
- Evidence: An author switched eight children between broad access, inherited scope and an unavailable protected service. A different draft passed the data CLI while exposing child reads to a reviewer. In-memory replay cleared the first set of access errors by preserving the data keys, removing inherited access fields and retaining independent method grants. The second case remained a real privacy failure.
- Acceptance: Show the real relationship in the SmartObject model. Name affected children together when a plain method grant claims inherited checks. Demonstrate reviewer denial on the source, child files and Query route. Grant reads on submitted evidence and progress as required. Recheck with two real identities.

### K2L-0131 - Diagnose the workflow step that needs attention

- Owner: $k2-workflows, $k2-builder
- Status: implemented-locally
- Disposition: upstream-code-pr
- Evidence: A graph referenced four variables on paths with no assignment. A separate submission used two unqualified role names. The old message also mentioned notifications although they were correctly disabled. A copy passed offline workflow validation after changing only the two destinations.
- Acceptance: Identify one short failing path per missing variable. Keep optional task notes separate from the actual K2 activity name. Give the exact task and project-scoped role format and report notifications independently. Verify valid corrections and reject foreign roles, duplicate destinations and enabled notifications.

### K2L-0132 - Bind keys where the native panel uses them

- Owner: $k2-smartforms, $k2-builder
- Status: implemented-locally
- Disposition: upstream-code-pr
- Evidence: A captured Form put six variables on three Forms where hosted panels could not bind them. Two child lists lacked their first filter. The validator and grader required an extra SQL reload output on the SmartBox path. An offline copy passed the Forms CLI after moving the variables, setting the initial filters and resolving chart and access errors.
- Acceptance: Retain the SQL reload key and Start ticket checks. Accept a SmartBox draft key taken from the actual Create output on a hosted panel. Reject unbound keys and report the affected panels and missing child reads in one pass. Check empty, selected, changed and cleared parents in Runtime before claiming live behavior.

## Review history - 2026-12-22 Local authoring and targeted lookups

Reviewed K2L-0119 through K2L-0132 against frozen attempts, offline replays and the developer installation. Keep deployment proof separate from schema and CLI acceptance.

1. **Local benchmark change for $k2-builder.** K2L-0126 and K2L-0128 show repeated reads when a client has both forms of schema access. Offer tool-only access with a startup check for every exposed contract. Keep normal file packets available. Measure actual calls, retries, time and request sizes, and verify identical business prompts.
2. **Upstream code change for $k2-workflows and $k2-smartforms.** K2L-0131 and K2L-0132 show that generic messages can conceal several independent errors. Retain the tests for scoped roles, assignments on every path, panel variables and no-match initial filters alongside the CLI changes.
3. **Upstream verification for $k2-builder and $k2-smartbox-smartobjects.** K2L-0130 shows that a structurally valid data file can expose raw drafts. Use isolated synthetic data to test reviewer denial independently of the screens, then verify reads of the authorized snapshot. Publish the exact supported scope.

### K2L-0133 - Resolve worklist and locator alternatives consistently

- Owner: $k2-builder
- Status: implemented-locally
- Disposition: local-commit
- Evidence: An author grouped locators as the handoff table did. This produced sixteen redundant errors. The claimant and reviewer both had access to a shared Inbox in the header, but the old source and browser checks expected a claimant worklist on a different page.
- Acceptance: Accept equivalent flat and grouped locator names with no conflict. Reject duplicate, reserved or unsafe entries. Use one route selection for the source and browser checks. Verify worklist grants and the exact folder for the claimant and reviewer. Exercise both actors on a shared Inbox in Runtime before claiming browser proof.

### K2L-0134 - Calculate a working-day deadline at task assignment

- Owner: $k2-smartbox-smartobjects, $k2-workflows, $k2-builder
- Status: implemented-locally
- Disposition: local-commit
- Evidence: A Finance step used the sum of both task allowances after manager approval. A fixed synthetic clock could also accept a deadline calculated too early. A copy with the correct duration passed immediate and delayed assignment scenarios. A fixed deadline failed the delayed one.
- Acceptance: Include a weekend crossing, simulate the same stage starting on two different dates and exercise a month boundary. Keep live checks based on observed assignment dates. Describe when to call WORKDAY in the native Query reference.

### K2L-0135 - Keep chart parameter and property mappings separate

- Owner: $k2-smartforms
- Status: implemented-locally
- Disposition: upstream-code-pr
- Evidence: A chart mixed fields and filterParameter. The summary row tried to send a parameter through ListClick. An unrelated overlong hint hid the chart problem and both missing child refreshes. The revised diagnostic named the independent errors in one validation pass.
- Acceptance: Demonstrate valid GetList property and List parameter reads. Reject a dual mapping. Explain how a commandFlow summary rule sends the selected category. Continue ignoring checks that would rely on an invalid View and keep publishing blocked until every error is fixed.

## Review history - 2026-12-22 Expense delivery replay

Reviewed K2L-0125 through K2L-0135 against the new source checks, two independent local authoring runs and the compiled tools. The offline copy with corrected permissions, snapshot reads, deadlines and Forms passed all 25 implementation checks. Restoring either draft exposure, missing claimant access, the wrong allowance or a conflicting mapping triggered the expected check. This exercise supplied no live points.

1. **Local benchmark commit for $k2-builder.** K2L-0133 shows locator grouping could consume several attempts. Check identical lookup results for grouped and flat keys, reject duplicates, and preserve the original authored files in the report.
2. **Upstream code change for $k2-smartforms.** K2L-0135 shows an unrelated hint hid independent mapping issues. Keep the native validation and the source grader aligned and check a project with several intersecting form dependencies.
3. **Upstream documentation for $k2-smartbox-smartobjects and $k2-workflows.** K2L-0134 shows how to distinguish a cumulative allowance from the time available in the current stage. Retain one short rule about execution time. Verify against the two assignment dates in the benchmark.

### K2L-0136 - Include native value constraints in field lookups

- Owner: $k2-workflows and $k2-builder
- Status: implemented-locally
- Disposition: upstream-code-pr
- Evidence: An otherwise valid workflow needed another authoring pass for punctuation in a step label. The CLI used a regular expression unavailable to the author. A Forms lookup copied the type name ViewCall where the JSON member was actions.
- Acceptance: Generate the step identifier, project code and label patterns from the same character definitions as the validator. Point to the failing value. Suggest the real member for a known child type, without treating the type as a JSON member.
- Follow-up: A workflow supplied free text where an input required a variable or fixed literal. Export the same map-value pattern the CLI enforces. Identify the step, property and a reusable lookup such as `BoxStep.inputs`. Strip array indexes, custom dictionary keys and unknown fields from the suggested lookup. Keep the actual input value out of error text.

### K2L-0137 - Explain the specific panel issue before K2 deployment

- Owner: $k2-smartforms and $k2-builder
- Status: implemented-locally
- Disposition: upstream-code-pr
- Evidence: Eight responsive Views with valid cell counts produced a row-size warning. Seven declared methods on panels and one also contained a chart. Secondary writes pointed to three ordinary capture Views. Replaying the files distinguished each issue. A generated panel also declared a default on a control removed during panel composition.
- Follow-up: An author tried to confirm a line deletion as a task decision and omitted the method on a chart refresh. The lookup now explains both fields. Rechecking the original files identifies the button and the exact list method to use. Keep task and non-task validation separate.
- Acceptance: Name the View, diagnose methods, charts, defaults, responsiveness and cell counts separately and identify missing hosted Load panels. Require explicit step inputs for persisted defaults. Ordinary capture Views retain their default behavior.

### K2L-0138 - Follow persisted fields into workflow decisions

- Owner: $k2-workflows and $k2-builder
- Status: implemented-locally
- Disposition: local-commit
- Evidence: Five offline exercises stopped before the first review. A Load returned no initial state. Mapping a literal in the draft Create on an in-memory copy allowed all five paths to run. A locator, caption or property definition is insufficient proof of persistence.
- Acceptance: Trace real Create and pre-start Save inputs and their key. Show the decision, producing call and empty property on a failed launch without printing business values. Keep early workflow checks possible before any Form exists. Record runtime outcomes separately.

### K2L-0139 - Group nearby manifest questions without fetching a whole contract

- Owner: $k2-builder
- Status: implemented-locally
- Disposition: upstream-code-pr
- Evidence: One correction used 19 lookups. Several asked for individual properties of the same type. The cost of resending a long agent conversation outweighed the field text. The tool-only packet let a fresh data task pass in one attempt without reading a schema file.
- Follow-up: Some agents asked for five related fields. The initial limit of four rejected the entire group. A wider lookup preserved all previously valid requests in a 487-call replay. Of 22 initial failures, ten resolved and seven more returned valid answers alongside the remaining mistakes.
- Acceptance: Support up to eight ordered selectors within 200 characters. Keep the same single-field result, report unknown members and reject extra arguments, file paths and unapproved commands. Test through the local tool host and recheck all generated properties. Measure total session usage separately from returned text.

### K2L-0140 - Reproduce an agent correction from the exact failing files

- Owner: $k2-builder and $k2-smartforms
- Status: implemented-locally
- Disposition: local-commit
- Evidence: A single independent retry received the same nine input files, old tool package, model, requested effort and instruction text. Only the 12 diagnostic messages changed. The original used 867 seconds and 6,129,135 total tokens and left 12 errors. The replay used 262 seconds and 676,769 tokens and cleared the errors in both validator versions. It also reached manager review in the offline exercise. One receipt guard still failed. Neither attempt reached its time cap.
- Acceptance: Retain original files and scores, compare both results against both validators and report the replay as a single diagnostic observation. Avoid rerunning whole applications to isolate one wording change.
- Follow-up: In a separate workflow correction a named input and lookup path took 23 seconds to resolve, compared with 46 seconds and an unresolved error initially. The model used fixed question text. Keep the behavioral check for saving actual reviewer input independent of successful validation.
- Follow-up: Use `tests/benchmark/recheck_attempt.py` to compare a sealed attempt with newer tools offline. Show changes in the diagnostics, both tool fingerprints and the original attempt status. Never change a grade on the basis of this comparison.
- Follow-up: Two retries after the reset rejection in K2L-0149 consumed 1,675 seconds and 5,973,269 tokens. The first returned all 15 files unchanged and the next reordered keys in a single chart action. The checker now separates formatting, reordered keys, changed values, array order and unclassified edits. Keep the original byte comparisons and verify actual behavior separately.

### K2L-0141 - Accept a qualified type from the manifest index

- Owner: $k2-builder
- Status: implemented-locally
- Disposition: upstream-code-pr
- Evidence: An agent prefixed CommandPanel and PanelRow with the name of the type index. Replaying 365 field requests from three sessions resolved seven earlier failures. The remaining request used a type in place of the actual member. The new diagnostic suggests the valid member and direct type lookup.
- Acceptance: Equality-test qualified and bare names. Keep exact type casing, disallow missing types and avoid hiding an actual member. An unknown member must never become valid merely because it resembles a type.

### K2L-0142 - Check key progression instead of forbidding every write during iteration

- Owner: $k2-workflows and $k2-builder
- Status: implemented-locally
- Disposition: local-commit
- Evidence: A candidate advanced a QuestionKey using the minimum key greater than the previous one, exited immediately on zero and saved the current question as answered. The previous preflight rejected the Save just like a Create. Two corrections spent 523 seconds without changing the files. [Nintex's workflow example](https://help.nintex.com/en-us/k2five/userguide/Current/Content/Tutorials/Build/LeaveRequestExtended/06AddRework.htm) uses Save to update an existing item. [SmartBox properties](https://help.nintex.com/en-US/k2Five/userguide/current/Content/Create/SmartObjects/SmartBox.htm) describe the unique key.
- Acceptance: Retain the exhaustion and strict progression checks. Allow updating only the current sole AutoNumber key in the bounded source loop. Reject inserts, other key mappings, reassigned cursors and late exhaustion checks. Report unchanged corrections from saved file digests. Preserve original scores.

### K2L-0143 - Resolve a workflow Query to its grant in the diagnostic

- Owner: $k2-builder and $k2-smartbox-smartobjects
- Status: implemented-locally
- Disposition: upstream-code-pr
- Evidence: Two steps used a projection of a draft. The engine had Load but lacked GetList on the underlying object. Naming the Query method alone sent the agent to the wrong manifest. Adding just the missing source read to an in-memory copy resolved both failures under the revised scope check.
- Acceptance: Include the access manifest, actual method, Query and step. List direct and projected method failures together. Reject missing rights without changing them. Keep Query read access independent of screen grants.

### K2L-0144 - Keep useful work at the OpenCode tool limit

- Owner: $k2-builder
- Status: implemented-locally
- Disposition: local-commit
- Evidence: After a length stop and context compaction an agent saved Forms files but reached the configured 60 tool rounds without a final message. The original runner recorded an interruption. A loopback reproduced the clean exit. A later build hit this condition four times.
- Acceptance: Require a clean exit with exactly the configured number of completed tool rounds. Reject unexpected events, incomplete calls and missing final approval for deployment. Preserve the files and feedback using only remaining corrections. Record time and session usage including corrected totals.

### K2L-0145 - Keep temporary text out of the submitted application

- Owner: $k2-builder
- Status: implemented-locally
- Disposition: local-commit
- Evidence: A temporary text note interrupted a data attempt after all five named files were written. Reconstructing the edits in memory and rechecking the result yielded one rejection for the three extra notes. The interrupted trial remained unscored.
- Acceptance: Only valid artifact names enter CLI checks. Report misnamed text files for removal and deny acceptance while any remain. Refuse executable names, binary temporary content, links, excess data and changes outside the output area.

### K2L-0146 - Match list access checks to the View and its source

- Owner: $k2-builder and $k2-smartforms
- Status: implemented-locally
- Disposition: upstream-code-pr
- Evidence: A pilot rejected all content Views before reaching the native panel check. Three SmartBox lists also defaulted to List where the declared method was GetList. The same app used List legitimately on projected Queries.
- Acceptance: Leave control compatibility to k2forms. Require the read method for pilot editable lists. Check ordinary, content and editable list reads against method grants. Suggest GetList only when declared. Reject unknown or engine-only methods.

### K2L-0147 - Start with the current manifest guide

- Owner: $k2-builder
- Status: implemented-locally
- Disposition: upstream-docs-pr
- Evidence: With reasoning disabled, a first data task read 68 files and wrote none. In a single replay with explicit guide paths and a request to save early, it made 31 reads and wrote five required files plus three notes. It took longer. The notes triggered K2L-0145. A subsequent low-effort data build passed in one attempt.
- Acceptance: Name the relevant guides, preserve access to deeper references and request a short final message. Test first-save time, completed files, actual CLI results and total input separately. Avoid treating one replay as proof of model-wide improvement.

### K2L-0148 - Compare explicit screen rights independently of the file layout

- Owner: $k2-builder and $k2-smartforms
- Status: implemented-locally
- Disposition: local-commit
- Evidence: A correction restructured 35 screen assignments without changing any permission. Rechecking the first attempt with an equivalent reader exposed two native Form errors immediately. An archived project also supplied schemaVersion 1.
- Acceptance: After fragment assembly, compare explicit assignments supplied by full screen name or grouped under Forms and Views. Preserve the authored files. Reject mixed layouts, duplicate assignments, wrong screen kinds, undeclared screens, missing grants, invalid versions and nonhuman roles. Use the same rights for source checks and deployment. Test both allowed and denied access in Runtime before awarding live credit.

### K2L-0149 - Honor the Query's reset value on a chart filter

- Owner: $k2-smartforms and $k2-builder
- Status: implemented-locally
- Disposition: upstream-code-pr
- Evidence: A parameterized history read used the same literal in Init and Reset. The original Forms CLI and the grader required a blank. With three synthetic statuses the actual expression returned all three for its opening literal, one for an individual status and none for a blank. Rechecking the unchanged capture passed the updated CLI and D5. Substituting a blank failed D5.
- Acceptance: Accept a blank or a literal matching the opening read on an independent read-only reset. Require a separate keyboard selection. Reject conflicting fields and identity inputs. Exercise simple status predicates on synthetic rows. Keep a separate Runtime check that each reset restores all permitted claims and no others.

### K2L-0150 - Test equality and an absent category together

- Owner: $k2-smartbox-smartobjects and $k2-builder
- Status: implemented-locally
- Disposition: upstream-docs-pr
- Evidence: With a lowered inclusive limit of 120, two rows of 60 bypassed review. Switching to an inclusive comparison alone routed unrelated rows to Finance because the missing category returned zero against a zero limit. An explicit presence test fixed both paths. Separate draft grants still failed the privacy check. An in-memory correction passed 25 source checks and CLI validation without changing the model's score.
- Acceptance: State whether equality counts. Test split totals at, below and above the boundary after a limit change. Include a zero-limit category with and without a matching row. Check review access back to the underlying store and deny raw draft Load and GetList. Check the candidate separately in Runtime.

## Review history - 2026-12-22 Targeted CLI lookup and local grading

Reviewed the open items K2L-0005, K2L-0008, K2L-0011, K2L-0013, K2L-0113, K2L-0119, K2L-0120 and K2L-0122 through K2L-0125 alongside K2L-0126 through K2L-0150. This work extends the absent-category and equivalent-behavior checks. Live verification of those patterns, separate identities and product support remain distinct from CLI validation. Earlier deployment, integration and workflow design questions stay open where no new evidence applies.

1. **Local benchmark commit for $k2-builder.** K2L-0140 and K2L-0148 show the cost of rejecting equivalent files. Keep immutable original scores and compare one sealed attempt offline before scheduling a new build. Require equal explicit grants after assembly, reject ambiguous roles and retain each original receipt and tool fingerprint.
2. **Upstream code change for the ten K2 skills.** K2L-0126 and K2L-0149 show how easily generated contracts, field guidance and native validation diverge. Ship the shared lookup with drift checks. Require all 12 schemas, 42 examples and 1,000 field requests to pass on a clean install. Keep actual Query and permission verification in the native and Runtime checks.
3. **Upstream documentation change for $k2-smartbox-smartobjects and $k2-workflows.** K2L-0122 and K2L-0150 exposed a failure on an absent child category. Show the short scalar and grouped alternatives. Check equality, absent rows and a mid-process limit change in the next eligible Runtime trial. Retain the current application boundary and freeze the clarified brief before comparing providers.

### K2L-0151 - Review task flow and rendered headings in Modern

- Owner: $k2-builder and $k2-smartforms
- Status: implemented-locally
- Disposition: upstream-docs-pr
- Evidence: A signed-in expense claimant saw the app title twice and a selection action on a separate tab from the draft list. A reviewer saw the Worklist label repeated and a generic empty message. Both Forms loaded before the workflow passed deployment.
- Acceptance: Start with one app identity, put row actions near the rows, and check empty states and selection context on desktop and phone. Use the app brief to choose a layout. Ask consequential design questions interactively and record chosen defaults for unattended runs.

### K2L-0152 - Review rendered pages before handover

- Owner: $k2-builder
- Status: proposed
- Disposition: upstream-docs-pr
- Evidence: A demo app passed its functional checks but was rejected on sight. Screenshots then exposed cut-off text, empty cards, contradictory figures, misaligned numbers and a thin About page. The existing About guidance had not been opened.
- Acceptance: Before handover capture every page for every role at desktop and phone width, including an empty list, a new record, an overdue record and a refused page. Follow the About path literally against the sample data.

### K2L-0153 - Keep demo identity out of business records

- Owner: $k2-builder and $k2-smartforms
- Status: implemented-locally
- Disposition: local-commit
- Evidence: The persona guidance told builders to print the demo identity in history. The owner wanted the header switcher as the only sign. K2 also fired the drop-down change when the page filled it, which changed role again.
- Acceptance: Show only the actor on screen. Accept a DropDown rule source only with a current-value guard. Check one page load, one reload after a change and no write on opening.

### K2L-0154 - Generic layout for apps with several pages

- Owner: $k2-style-profiles
- Status: implemented-locally
- Disposition: upstream-code-pr
- Evidence: Styling was tied to one generated workspace. Moving native rows into columns left lists hidden, because K2 sizes Views through their original parents. Chart text is sized against a small root.
- Acceptance: Derive the layout from the Forms manifest with optional choices. Keep native rows in place. Refuse unknown names. Pass on a second app with different forms before calling it general.

### K2L-0155 - Revise live profile assets safely

- Owner: $k2-smartforms-web-components and $k2-style-profiles
- Status: implemented-locally
- Disposition: upstream-code-pr
- Evidence: The control tool refused every update while a Style Profile linked to the carrier, so a small CSS correction needed a detach. Five live revisions then succeeded with a named profile.
- Acceptance: Allow a revision only for an unplaced project carrier, its own checked-in profile, an exact control ID and a backup. Keep any other linked profile blocking. Pages are unstyled between the two updates. Test refusal with a wrong profile.

### K2L-0156 - Read the test account from its session and grant start rights to roles

- Owner: $k2-builder and $k2-workflows
- Status: proposed
- Disposition: upstream-code-pr
- Evidence: A tester's account name was assumed and a role went briefly to the wrong user before being removed. The same trial showed that the rights file names one start user, so other employees could save but not submit.
- Acceptance: Read the signed-in FQN from the session before any grant and refuse any other account. Let start rights name a K2 role. Prove submission by a second user who holds only that role.

### K2L-0157 - Offer roles in a demo switcher, not people

- Owner: $k2-builder
- Status: implemented-locally
- Disposition: local-commit
- Evidence: A demo offered nine choices, including numbered second people, because the guidance suggested second stand-ins and mapped each job to a role. The owner wanted to show only how pages change with more or fewer rights. Five merged K2 roles kept every workflow rule. Extra stand-ins moved into the SQL tests. Merging also mixed two record types on pages that had relied on one role seeing one type.
- Acceptance: Three to five roles ordered by access, each with different pages and waiting work. The K2 roles match the switcher. After merging, every page filters its own record type. Validation advises against second stand-ins and more than five choices without blocking either.

### K2L-0158 - Offer the open task on the record page

- Owner: $k2-style-profiles and $k2-builder
- Status: implemented-locally
- Disposition: upstream-code-pr
- Evidence: A user opened a record from its list, added a file and found no way to progress it. The decision existed only on the K2 task, reached from another page. Every scripted journey had started from the task, so none noticed.
- Acceptance: From each record page the person with open work reaches the right native task in one click. Nobody else sees the button. The remembered task opens once. Test journeys that start from every list, not only from the task list.

### K2L-0159 - A result column named like the parameter empties a child list

- Owner: $k2-sql-smartobjects
- Status: implemented-locally
- Disposition: upstream-code-pr
- Evidence: Three record-detail lists showed no rows. A database capture showed K2 calling each procedure without its parent parameter although the browser sent it. Each result set also returned a column of the parameter's name. Offline SQL tests passed, and an automatic save that refreshed the lists had hidden the fault in screenshots.
- Acceptance: Documented. Removing the column restores the rows. The journey asserts rows in each detail list after selecting from the record list. A static check in the SQL tooling is still open.

### K2L-0160 - Drop-down change rules fire while commands fill the form

- Owner: $k2-smartforms
- Status: proposed
- Disposition: upstream-code-pr
- Evidence: A rule saving on drop-down change ran while opening a record filled the drop-downs, before the record key arrived. Approvers saw an ownership error and a second draft was created.
- Acceptance: The generator refuses, or guards, a write on change of a control that a method result also fills. Meanwhile save with a button.

### K2L-0161 - Button visibility refreshes only after known verbs

- Owner: $k2-smartforms
- Status: proposed
- Disposition: upstream-code-pr
- Evidence: After a custom verb added a line, the Send button stayed hidden although the returned flag allowed it. Visibility is re-applied only after a fixed verb list in the generator.
- Acceptance: Visibility rules are re-applied after every command verb, or the manifest declares which verbs refresh. Validation names a button whose verb will not refresh.

### K2L-0162 - Let applications live under any parent category

- Owner: $k2-builder and $k2-style-profiles
- Status: implemented-locally
- Disposition: upstream-code-pr
- Evidence: A demo portfolio was asked for its own category. The style builder, application runner and identity inventory required `K2 Skills` as the parent.
- Acceptance: `K2 Skills` stays the default. Any parent is accepted when the last part is `CODE.Title`. Moved apps redeploy into the new folder and pass their journeys. The skill's own trial generators keep their fixed root.

### K2L-0163 - Every setting has a screen

- Owner: $k2-builder
- Status: implemented-locally
- Disposition: upstream-code-pr
- Evidence: An approval limit lived in a database row and the approval levels in procedure code. The user asked where they were controlled and saw no settings page.
- Acceptance: Guidance makes an administrator screen the default for any steering value. The app's approval rules, budgets, suppliers and timing are edited live, and a test follows a changed rule to a new task.

### K2L-0164 - Keep the entry form off the landing page, with links that carry the record

- Owner: $k2-builder and $k2-smartforms
- Status: implemented-locally
- Disposition: upstream-code-pr
- Evidence: The user objected to the new-record form sitting on Home. A link could only open a Form, not a chosen record.
- Acceptance: Command rules accept `query` with `navigate`, List row clicks may navigate, and `?name` reads a page parameter. Self-tests refuse bad names and query without navigate. Guidance makes a separate record Form the default.

### K2L-0165 - A Form named like one of its Views breaks the shell

- Owner: $k2-style-profiles
- Status: implemented-locally
- Disposition: upstream-code-pr
- Evidence: A record Form and its panel shared a name. The whole page took the panel's style and was unreadable while every functional check passed.
- Acceptance: The profile builder refuses the clash. Page pictures are reviewed after adding a Form.


### K2L-0166 - The control starter has no list-bound variant

- Owner: $k2-smartforms-web-components
- Status: candidate
- Disposition: upstream-code-pr
- Evidence: A card catalogue needed one list binding. The starter has no Data property or list callback in either script, and the package check refused it until both were added by hand.
- Acceptance: The scaffold offers a list-bound starter that passes validation unedited.


### K2L-0167 - A short result sentence in a figures panel is shown as a large number

- Owner: $k2-style-profiles
- Status: validated
- Disposition: upstream-code-pr
- Evidence: A figures panel held "1. The buyer decides." and "Ready to send." beside money values. The length test alone let both show at 26px.
- Acceptance: A value that is a sentence shows as text whatever its length. Money and counts stay large.

### K2L-0168 - A translated list is matched to its columns by position, and colours land on the wrong one

- Owner: $k2-style-profiles
- Status: validated
- Disposition: upstream-code-pr
- Evidence: Runtime draws list columns in SmartObject property order, not the order the list names them. With translated headings the shell fell back to position and coloured a date instead of a status. The shell now matches the translated heading, which needs the headings in shell text.
- Acceptance: Status colours and widths follow their column in every language, and the builder adds heading words to shell text by itself.

### K2L-0169 - Flat tone words were silently ignored

- Owner: $k2-style-profiles
- Status: validated
- Disposition: upstream-code-pr
- Evidence: shell.json accepted `{"Blocked":"bad"}` but the shell only read per-column colours, so apps showed their own colours as plain. The shell now reads both forms and the reference says so.
- Acceptance: Both forms colour the word.

### K2L-0170 - Reloading sample data strands open K2 tasks

- Owner: $k2-builder
- Status: validated
- Disposition: upstream-documentation-pr
- Evidence: A presenter reset hid records and cancelled their launches while their workflows stayed active. K2 listed tasks no role could open. A record with a running task must move to the new run, or the workflow must be ended with it.
- Acceptance: After a reset, every task in the K2 worklist opens for its role.

### K2L-0171 - K2 Server memory grows across repeated deployments

- Owner: $k2-builder
- Status: candidate
- Disposition: upstream-documentation-pr
- Evidence: After many Style Profile and Form deployments the host service held 17 to 20 GB and calls failed with network or memory errors. Restarting K2 Server recovered it.
- Acceptance: Batch guidance checks host memory between applications.

### K2L-0172 - A package that deploys cleanly can still leave an application unusable

- Owner: $k2-package-deployment, $k2-builder
- Status: implemented-locally
- Disposition: upstream-documentation-pr
- Evidence: Moving 25 applications to another server needed role members, page and workflow permissions, SQL and its Service Instance, translations and sample rows on top of the packages. Page buttons and task links also named the source server. The skill listed some exclusions without order, method or proof. A new SQL Service Instance defaulted to impersonation and failed only at the first read.
- Acceptance: The skill gives an inventory, an installation order, a scan for source-bound values and a rehearsal by removal and reinstall.

### K2L-0173 - Translations are lost when the target has no default language

- Owner: $k2-package-deployment, $k2-smartforms
- Status: implemented-locally
- Disposition: upstream-documentation-pr
- Evidence: On the second server the pages deployed, then every import failed with "No matching keys found in default locale ''". K2's deployment procedure stores page texts only when a default language is set. The import accepts a key if the file carries its default-language row. Shown with disposable keys on the source server. The repaired install on the second server is not yet confirmed.
- Acceptance: The default language is checked before deployment and import files keep the default-language rows.

### K2L-0174 - The package tool refuses HTML5 workflows found in a category

- Owner: $k2-package-deployment
- Status: implemented-locally
- Disposition: upstream-code-pr
- Evidence: `package` stopped with "Unsupported artifact type: HTML5Process". K2 lists an HTML5 workflow as HTML5Process with its full name and as Workflow with its short name. Only the full name matches the package inventory.
- Acceptance: A category holding an HTML5 workflow packages with that workflow once, and the native inventory check passes.

### K2L-0175 - Name the failed View binding and accept equivalent draft reads

- Owner: $k2-smartforms and $k2-builder
- Status: implemented-locally
- Disposition: local-commit
- Evidence: Both final Forms errors had the same source, a parameterized List refresh pointed at a capture summary. The original feedback named only the Form and rule. The new message identifies the exact View and permissible binding. The source grader expected Load even though a Query read the stored draft by its key. The revised check passed the saved Query and rejected it when the key predicate was removed.
- Acceptance: Keep binding errors actionable, accept equivalent reads supported by the exercised workflow, and state exact accounting expectations in the benchmark handoff. Preserve original grades and require native deployment evidence separately.

### K2L-0176 - Resolve the full native Query signature before deploying Forms

- Owner: $k2-builder and $k2-smartforms
- Status: implemented-locally
- Disposition: local-commit
- Evidence: Forms Plan reported a missing revision input in the first reviewer List after all 25 application source checks passed. The Form supplies one Query input through formListParameter. The offline benchmark now checks all declared Query inputs against the available bindings.
- Acceptance: Verify both a valid single-key Form-driven read and a two-input Query missing its second binding. Preserve submitted-revision scope. Check actual K2 metadata and execution before awarding live credit.
- Follow-up: Glimmer's second focused repair deployed all 37 Queries, ten Forms, 36 Views and the active workflow. Two signed-in sessions established role and access evidence. The Home action did not open the expected Entry Form, including with a bounded navigation wait. Verify click navigation and direct links separately before claiming the intake journey works.

### K2L-0177 - Let every K2 user present a demo and send tasks to the originator

- Owner: $k2-builder and $k2-workflows
- Status: implemented-locally
- Disposition: local-commit
- Evidence: A list of presenters and one fixed task owner had to be maintained on every server, and colleagues who submitted a record never received its approval task. The dispatch call already receives the workflow originator. A user in no application role completed a SQL and a SmartBox journey, including the K2 task, after the change.
- Acceptance: With default settings a user in no role can open, switch role, submit and complete the task. With everyone false only the operators role can switch. A departmental or production design still refuses role switching, and its approvals go to real approvers.

### K2L-0178 - Give Everyone the workflow Start right as an unlabelled group

- Owner: $k2-builder and $k2-package-deployment
- Status: implemented-locally
- Disposition: local-commit
- Evidence: UpdateOrAddProcUserPermissions and UpdateProcGroupPermissions both returned True for Everyone, yet starting failed with error 24408. K2 had stored a user, or a group with the default label. UpdateGroupPermissions stored plain Everyone, as on K2's own workflows, and starting worked. A leftover user entry named Everyone blocks the group entry.
- Acceptance: Read the group back and prove Start with a user who has no other right. Rights on other workflows stay unchanged.

### K2L-0179 - Record web use and refused tools without ending a benchmark run

- Owner: $k2-builder
- Status: implemented-locally
- Disposition: local-commit
- Evidence: Run XGQA (Muse Glimmer 1.5 30B Q8_0, suite 1.15.0, OpenCode 2.6.6) called opencode_worktree_remove early in the delivery task. OpenCode refused it and the session finished normally, but the runner marked the attempt failed and never validated the files. The session also connected to a websearch MCP server from the user's home OpenCode configuration.
- Decision: The user accepts web access. The prompt forbids it and asks for a closing statement. The runner compares that statement with the recorded calls. A refused call counts as a tool failure. An unlisted tool that completes still interrupts, except web tools.
- Acceptance: Tests cover accurate, false and missing statements, a refused tool and a completed shell call. The next full run shows web_calls, web_claim and web_statement in the attempts export.

### K2L-0180 - Test an always-review category only when the claim contains it

- Owner: $k2-workflows
- Status: observed
- Disposition: undecided
- Evidence: Run XGQA checked the Equipment policy's FinanceAlways flag before checking for Equipment lines. Every claim reached Finance, including Travel at 499.99. Structural validation passed. Only the offline workflow exercise (C2 and C3) found it.
- Acceptance: Workflow guidance shows the line-count test before an always-review flag. A claim below every limit without that category stays with the manager, and one with it goes to Finance.

### K2L-0181 - Align buttons in a right-hand column with the right edge

- Owner: $k2-smartforms
- Status: implemented-locally
- Disposition: local-commit
- Evidence: The user reported left-aligned buttons in right-hand table columns as jarring, because they start in the centre-right of the page. Guidance covered journey footers only. commandPanel built equal columns with no cell alignment.
- Change: commandPanel right-aligns a button in the last of several cells through the native cell style. form-layout.md covers other tables, middle cells, lone buttons and list action columns. Deployed Views change only when regenerated.
- Acceptance: The self-test proves right alignment for the last-cell button and no change for others. Still to do: check a deployed panel at 1440 and 390 pixels, with and without the shell, and right to left.

### K2L-0182 - Stage lines on every one-to-many initiation Form

- Owner: $k2-smartforms and $k2-builder
- Status: implemented-locally
- Disposition: local-commit
- Evidence: Run XGQA made users create a draft to get a parent key before adding lines. The staged masterDetail pattern was documented, but the SmartBox panel guidance never mentioned it. A SmartBox masterDetail manifest passed offline validation alone and beside commandFlow.
- Decision: The user wants lines staged on every such Form, with Save draft added on top where warranted.
- Change: `commandFlow` gained SaveLines and LoadLines steps, plus transfers that run straight after a step. The SmartBox pilot stages its lines, offers Save draft and can submit without one. The benchmark accepts staged lists and line panels under the same checks.
- Acceptance: Guidance states one default and the SmartBox pages link to it. Self-tests cover the generated rules and the pilot validates with receipts required and optional.
- Live evidence: 2026-12-25, temporary pilot STGA on the local server. Five claims passed, including reopening a draft, removing and correcting lines, files in list rows and one submission without a draft. With one line save blocked in the browser, the parent was kept, no workflow started, and a retry reused the same parent with one line and one ticket.
- Fixed during the test: verification rejected the inherited copy K2 adds of the View's own filtered Load rule. The list helper now reads authored headings, finds unsaved rows without aria-rowindex, and waits for row selection before Edit.
- Follow-up: the pilot's type DropDown started on its first value. It now sets allowEmptySelection. A temporary Form confirmed a blank start and refused a row without a type. repair-view declined to update the View on a Form with commandFlow rules, so STGA itself keeps the old default.
- Still to do: test a line without a receipt live, and a benchmark app with staged lines. Six columns are cramped at 390 pixels and headings are clipped. Consider fewer columns or a phone layout.

### K2L-0183 - Keep the limits of an example separate from the limits of SmartBox

- Owner: $k2-builder, $k2-smartbox-smartobjects and $k2-sql-smartobjects
- Status: implemented-locally
- Disposition: local-commit
- Evidence: A small model offered a user only the SQL expense trial or the SmartBox pilot. It said SmartBox needs a receipt on every line and has no dashboard, reports or worklist. The pilot rejected requireDocument=false although its guide called the field a Boolean. Three pages sent approvals, reports or parent and child records to SQL.
- Change: Pages now offer a custom app when no example fits and reserve SQL for transactions, enforced relationships, joins, volume and direct access. The pilot accepts optional receipts in its line check, entry rules and wording.
- Acceptance: With receipts required, generated files match the previous version apart from unordered keys. Both settings pass offline Forms, data and workflow validation. Still to do: submit a line without a receipt on a live server and confirm the workflow copies the empty file.

### K2L-0184 - Let replacement recovery run under Windows PowerShell

- Owner: $k2-smartforms
- Status: implemented-locally
- Disposition: local-commit
- Evidence: AEXP (Qwen4 35B A3B in OpenCode, suite 1.17.0) redeployed Forms with replaceExisting through `k2env invoke --command powershell.exe`. K2 deleted all ten Views and Forms, then the deploy stopped with NativeCommandError. The model recovered by running it again. `k2forms.ps1` captures `2>&1` with ErrorActionPreference Stop, so Windows PowerShell 5.1 throws on the first stderr line and never reaches the automatic recovery pass. An offline copy of that pattern fails in 5.1 and works in PowerShell 7. `k2wf.ps1` has the same capture in its validate branch.
- Acceptance: A stub executable that writes the recovery message to stderr triggers one recovery pass under both PowerShell versions. Other failures keep their message and exit code.
- Result: Both wrappers now collect stderr without stopping. `test-wrapper-recovery.ps1` covers recovery, other failures and success in Windows PowerShell 5.1 and PowerShell 7. The old script fails it.

### K2L-0185 - Do not cover Forms that have no tabs

- Owner: $k2-style-profiles
- Status: implemented-locally
- Disposition: local-commit
- Evidence: AEXP applied the native-tabs-sidebar profile to its Home Form and to two task Forms without tabs. An offline page without tabs stayed behind the OPENING WORKSPACE cover until the 2.5 second failsafe. A tabbed page cleared within about 0.6 seconds. All three task screenshots in the run are the same image of the cover.
- Acceptance: A page without tabs clears its cover as soon as the Form is ready. The fixture tests that case, and the guide says how to style task Forms. Tabbed pages still avoid a flash of the native strip.
- Result: A Form without tabs clears its cover in about 0.1 seconds in the fixture. A single native tab stays visible and late tabs still attach. Not yet seen on a live Form.

### K2L-0186 - Guard custom claim flows against repeat and empty submissions

- Owner: $k2-builder, $k2-workflows and $k2-smartforms
- Status: implemented-locally
- Disposition: local-commit
- Evidence: The AEXP manifests validate and deploy, but reading them shows Submit and Save stay available on pending and approved claims. The workflow never checks the current status or whether lines exist, so an approved claim can restart and lines can change during approval. Approvers see a total but no lines or receipts. Drafts have a blank status, the claimant name is typed, and Type is free text. A first Submit still needs a saved draft. None of these cases was exercised live. The guides state several of these rules in prose. No validator reports them.
- Acceptance: A small complete example shows status and line checks before the first task, locked fields after submission, a read-only line list for approvers and direct submission. Validation warns when a flow with a start rule saves a status without testing the loaded one.
- Result: `smartbox-approval` ships as a complete example. On a live server 1,999.99 needed only the manager, 2,000.00 also needed Finance, a decline stopped, an approved request did not restart and an empty one returned with a note. `k2wf validate` warns when a flow saves a status without testing the loaded one. With the limit set to 500, all 11 live-build browser checks passed with two accounts, including lines, attached file and a repeat submission.

### K2L-0187 - Document one route for a custom SmartBox application

- Owner: $k2-builder, $k2-smartbox-smartobjects and $k2-workflows
- Status: implemented-locally
- Disposition: local-commit
- Evidence: The AEXP model planned to use k2build, then found it does not deploy project queries. It ran each specialist tool instead and never wrote a solution manifest or ledger. Start rights were missing until a real submission failed, although workflow verification had passed. Seeding needed a hand-written script. Forms were deployed before the Style Profile, which forced a full replacement.
- Acceptance: One page gives the order: data, queries, seed, Style Profile, Forms, workflow, Start rights, browser check. Deployment or verification reports a missing Start right. A documented seed example is safe to repeat and looks up keys by the returned column names.
- Result: The guide `custom-smartbox.md` gives the order, and the example deployed in that order in 23 seconds. `k2wf verify` warned before the Start right existed and not afterwards. The seed script ran twice live and added no duplicate rows.

### K2L-0188 - Name the field in manifest errors

- Owner: $k2-smartforms and $k2-builder
- Status: implemented-locally
- Disposition: local-commit
- Evidence: An object in `visibleWhen` returned only "No parameterless constructor defined for type of System.String". K2FORMS_DEBUG added nothing, because the CLI prints details only for unexpected errors. The model found the field by bisecting manifests. k2schema describes visibleWhen only as `string`. "Invalid report or source." and "Use unique scoped Query and source names" also hid the actual cause, a dot in the name and an old raw query field.
- Acceptance: A wrong type reports its JSON path, the expected type and a short example. The schema says visibleWhen and enabledWhen name a Boolean hidden variable. Query errors name the failing rule and value.
- Result: Manifest errors in four CLIs name the path, expected type, value and an example. Query and report errors name the rejected value. k2wf already reports its own path and was not changed.

### K2L-0189 - Supply a browser journey for authored applications

- Owner: $k2-smartforms
- Status: implemented-locally
- Disposition: local-commit
- Evidence: AEXP spent about an hour writing and repairing a 41 KB browser script, because the shipped journeys only fit their own recipes. Setting values through the DOM left K2's model empty, header cells are not th elements, tasks open in a popup that needs a real mouse click, and a click during layout missed the row. EditableList.cjs already solves the list part but no guide mentions it. The script passed text checks on task pages while its screenshots showed only the loading cover. It also used saved Edge sign-in twice without asking for permission.
- Acceptance: A documented helper fills panels, edits lists, opens a named task and records its action for any manifest. It fails when a cover hides the page. The sign-in guide says to ask before the first saved sign-in of a run.
- Result: `ProjectBrowser.cjs` fills panels, edits lists, opens a named task and fails on a loading cover. An offline page test covers it. The sign-in guide asks for permission on each run. It drove the approval example live with two accounts.

### K2L-0190 - Write the first manifests before reading every guide

- Owner: $k2-builder
- Status: implemented-locally
- Disposition: local-commit
- Evidence: AEXP took 37 minutes to write its first manifest. The first context compaction came before that, and the model then spent about six minutes looking for deployments that never happened. It compacted five times in all. A single reasoning step of about 72,000 characters on whether access grants apply to one account hit the output limit. The model also used the STGA test evidence as its main example, so this run is not an independent test of the guides.
- Acceptance: The builder guide asks for a short progress file and a draft data manifest right after the design questions. It states what a one-account demo does about method grants. Compare the time to first manifest on a run without earlier project folders in reach.
- Result: The guide asks for `PROGRESS.md` and a draft `data.json` first, and says what one account cannot prove. The live-build benchmark refuses other folders to file tools. Time to first manifest still needs comparing.

### K2L-0191 - Say which task assignees are accepted

- Owner: $k2-builder
- Status: implemented-locally
- Disposition: local-commit
- Evidence: The approval example was deployed with a named user as task assignee. The access check stopped with "Undeclared workflow role on manager." A named user is refused by design, but the message does not say so. The data, Forms and seed rows were already deployed.
- Acceptance: The message names the rejected assignee and the accepted forms, `$originator` or `$role:CODE.Role` from the access file. The custom application guide lists role creation before the workflow.
- Result: The access check names the assignee and the accepted forms. The SmartBox guide states them.

### K2L-0192 - Report a button in a middle cell

- Owner: $k2-smartforms
- Status: implemented-locally
- Disposition: local-commit
- Evidence: The shipped approval example placed Save draft in the middle of three cells. It appeared in the centre of the page, which the user has already rejected under K2L-0181. The guide forbids it but validation passed. The example now uses the two edges. Its Drafts list also still shows a request just after submission, because the list refreshes before the workflow changes the status.
- Acceptance: `k2forms validate` warns about a button in a middle cell. The example does not show a submitted request as a draft.
- Result: k2forms warns during validate, plan, doctor and deploy.

### K2L-0193 - Remove small script traps in the SmartBox route

- Owner: $k2-builder, $k2-style-profiles
- Status: implemented-locally
- Disposition: local-commit
- Evidence: Found in live builds on suite 1.18.0. Qwen4 35B took 27 minutes and Glimmer 30B Q8 took 11. Both passed all 11 browser checks. An earlier Glimmer run reached the three-hour limit, probably because Qwen was still loaded beside it. The runner now refuses to start while another model is loaded.
  - `Set-K2SmartBoxMethods.ps1 Verify` passes its checks, then fails because it does not create the `evidence` folder.
  - `k2env.ps1 invoke` passes `-Manifest` to a script as plain text, so named parameters fail or bind wrongly. Reproduced. Both models hit it. Qwen wrote a wrapper script to run the final `k2build` check.
  - The `build-assets.ps1` example printed a `Get-FileHash` error after a correct build when Windows PowerShell was started from the agent's shell. The likely cause is an inherited module path, not yet confirmed.
  - `Invoke-K2SmartBoxQueries.ps1 Verify` has the same missing `evidence` folder fault (Glimmer rerun).
  - The approval example's `k2` blocks assume integrated sign-in. On a K2SQL profile the first live call failed until every block was rewritten (Glimmer rerun).
  - Example wording survives copying. The Glimmer rerun's receipt panel still says "open its quote."
  - The role name pattern in `k2access.ps1` is written in lowercase but ignores case. Glimmer read it as "lowercase only" and spent its last minutes writing its own role script.
- Acceptance: Both Verify commands work in a new project folder. The guide says to set the `k2` blocks from the profile before the first live call. The example uses neutral wording for its file panel. `invoke` accepts named script parameters or rejects them with the correct form. The asset build ends without an error from both PowerShell editions. The role pattern shows that capitals are allowed.
- Result: Evidence folders are created and repeat runs work, `rows` seeds are read, named parameters bind through `k2env invoke`, the example copy and asset builds no longer report false errors.

### K2L-0194 - Do not report a slow page as a failed sign-in

- Owner: $k2-smartforms
- Status: implemented-locally
- Disposition: local-commit
- Evidence: `Start-K2SavedSignIn.ps1 -UseSavedSignIn` did not report both accounts ready, yet both new tabs had opened the landing page and showed no login error. A second look without the switch reported both ready. The live-build check now takes that second look, which never signs in.
- Acceptance: The helper keeps observing through a page change and reports ready when the landing page loads. It still clicks at most once.
- Result: A lost page context counts as waiting, up to eight in a row, within a 45 second limit. At most one submission is unchanged.

### K2L-0195 - Check server memory before a long build

- Owner: $k2-builder
- Status: implemented-locally
- Disposition: local-commit
- Evidence: After four days of repeated builds the `K2_net4` IIS worker held about 7 GB of a 16 GB server and 32 leftover `less_minify.js` node processes. Its application pool had no timed recycle or memory limit. The shortage ended an unattended build. An ordinary recycle left the old worker running past its 90 second shutdown limit. Stopping and starting the pool cleared it and free memory rose from about 1 GB to 7.5 GB. The cause of the growth was not established.
- Acceptance: Environment checks report free memory and the K2 worker size, and warn when little is free. They never recycle a pool themselves, because that interrupts everyone using K2.
- Result: `k2env invoke` warns below 2 GB. The benchmark can reset the pool and K2 Server first.

### K2L-0196 - Warn when approvers cannot open their task list

- Owner: $k2-builder, $k2-smartforms
- Status: implemented-locally
- Disposition: local-commit
- Evidence: A live build granted its Home Form to Claimants only, while Home also held the Tasks tab. The structural access audit passed all 13 grants. Runtime told the approver that the Form could not be found, so 8 of 11 checks could not pass. With the task opened by direct link and nothing changed, all 11 passed.
- Acceptance: `Set-K2RolePolicy.ps1` Plan, or solution validation, compares workflow assignee roles with the Form that holds the worklist and with every View on it, and warns when a role has no access. The guidance suggests a separate Tasks Form or access for approver roles.
- Result: Plan and Apply warn. Checked against the failed live build's own files: both approver roles were named, and the corrected policy gave no warning.

### K2L-0197 - Shell script stops on a Form with an editable list

- Owner: $k2-style-profiles
- Status: implemented-locally
- Disposition: local-commit
- Evidence: `assets/shell/shell.js` calls `list()` for every `.grid`. `shell_options.py` gives a capture-list the kind `plain` with no `columns`, so `Object.keys(spec.columns)` throws. The entry Form of a live build raised the error on every update and never got its sidebar, while Forms without an editable list were correct. Functional checks passed 11 of 11, so they do not detect it.
- Acceptance: A Form with a staged editable list gets its sidebar and raises no script error in Runtime. A test covers a `plain` grid without columns. The live-build checks report uncaught page script errors.
- Result: Verified live on a temporary application: no script errors, sidebar and cards present. The same test showed that K2 adds a digit to a View name that clashes on a Form, which also lost its layout. Both are fixed.

### K2L-0198 - Style the whole application, not only the sidebar

- Owner: $k2-style-profiles
- Status: implemented-locally
- Disposition: local-commit
- Evidence: Three of four live builds were asked for a custom corporate blue profile with a sidebar and recoloured only the sidebar example. Headers, lists and buttons kept K2's default grey. The example had no colour sheet for native parts, its guide said task Forms "get the colours", and the skill never said what a full profile covers. The selected tab was also never highlighted, because a base rule was more specific.
- Acceptance: The guide says what a full profile covers without choosing a look. The sidebar example colours every native part from one palette. `k2style` warns, without failing, when a profile leaves parts at K2's defaults.
- Result: Verified live at desktop width on a temporary application with both layouts.

### K2L-0199 - Verify role policies when a test account is unrestricted

- Owner: $k2-builder
- Status: implemented-locally
- Disposition: local-commit
- Evidence: `Set-K2RolePolicy.ps1` applied a policy and then failed because one test account had unrestricted K2 rights. The model read this as a failed deployment.
- Acceptance: Such an account is reported as unable to prove access and no longer stops the run. A warning asks for an ordinary account.

### K2L-0200 - Do not show a submitted request as a draft

- Owner: $k2-builder
- Status: implemented-locally
- Disposition: local-commit
- Evidence: Submit refreshed the drafts list before the workflow changed the status, so the submitted request appeared as a draft until the next page load. All builds based on the example copied this.
- Acceptance: The example does not refresh drafts after a first submission, and the guide says why. Confirmed live on 2026-12-27: none of four new builds showed a submitted claim as a draft.

## Review history - 2026-12-25 Staged lines, button edges and example limits

Reviewed K2L-0179 through K2L-0183 for release 1.16.0. Earlier open items had no new evidence and were not rechecked.

1. **Local commit for $k2-smartforms.** K2L-0181 and K2L-0182 need one live SmartBox Form with staged lines. Check create, reopen, edit, remove, a failed line, files and button edges at 1440 and 390 pixels.
2. **Local commit for $k2-builder.** K2L-0182 and K2L-0183. Move the SmartBox pilot to staged lines, submit one line without a receipt live, and let the benchmark accept staged entry Forms.
3. **Local commit for $k2-workflows.** K2L-0180. Show the line-count test before an always-review rule in the workflow guidance.

## Review history - 2026-12-25 Staged SmartBox lines

Reviewed K2L-0182 and K2L-0183 for release 1.17.0 with live evidence. K2L-0181 gained desktop evidence: a last-cell button aligned right in the deployed pilot. Other open items were not rechecked.

1. **Local commit for $k2-smartforms.** K2L-0182. Give editable lists a usable phone layout. Accept when every heading and input is readable at 390 pixels.
2. **Local commit for $k2-builder.** K2L-0183. Submit a line without a receipt on a pilot with optional receipts. Accept when the workflow copies the empty file and the claim completes.
3. **Local commit for $k2-smartforms.** Let repair-view keep rule bindings from a commandFlow Form. Accept when an in-place View change preserves its lines rules.

## Review history - 2026-12-26 AEXP session

Reviewed the AEXP OpenCode session and its files. The user stopped it during the last browser run. The output shows both approval routes passed, with the final screenshot missing. Added K2L-0184 through K2L-0190. K2L-0184 and K2L-0185 were reproduced offline. Other open items were not rechecked.

Of the learnings AEXP recorded for itself, seeding is confirmed in K2L-0187 and the visibleWhen error in K2L-0188. Its claim that task names with spaces break Runtime links is not supported by the session. No such name was tried. Its LaunchTicket rule is already documented.

1. **Local commit for $k2-smartforms.** K2L-0184. Fix recovery first, because a failed replacement leaves the application without Forms.
2. **Local commit for $k2-style-profiles.** K2L-0185. Clear the cover on Forms without tabs.
3. **Local commit for $k2-builder, $k2-workflows and $k2-smartforms.** K2L-0186 and K2L-0187. Ship one complete custom SmartBox example with status and line checks, seed data and Start rights.

## Review history - 2026-12-26 Release 1.18.0

Implemented K2L-0184 through K2L-0190 and added the live-build benchmark. Other open items were not rechecked.

1. **Local commit for $k2-builder.** K2L-0186 and K2L-0189. Run the browser checks on the approval example with two accounts. Accept when every route passes.
2. **Local commit for $k2-builder.** K2L-0190. Compare time to first manifest across the three live-build runs with the AEXP session.
3. **Local commit for $k2-smartforms.** K2L-0182. Give editable lists a usable phone layout.

## Review history - 2026-12-27 Release 1.18.1

Implemented K2L-0191 through K2L-0200 after four live builds. Other open items were not rechecked.

1. **Local commit for $k2-style-profiles.** K2L-0198. Rerun the live builds. Accept when each application is styled beyond its navigation and pages raise no script errors.
2. **Local commit for $k2-builder.** K2L-0200. Submit a request on the example live. Accept when it never appears as a draft.
3. **Local commit for $k2-smartforms.** K2L-0182. Give editable lists a usable phone layout.

### K2L-0201 - Wait for the real task list element

- Owner: $k2-smartforms
- Status: implemented-locally
- Disposition: local-commit
- Evidence: `ProjectBrowser.cjs` waited for a `WorklistItemGrid` class that K2 5.1021 does not render. A Form with only a task list on its open tab timed out, although it worked for the approver.
- Acceptance: The helper opens a Form with only a task list, with and without tasks. Confirmed live on two builds. Needs a release to reach installed skills.

### K2L-0202 - Give the example a proper page title and one button row

- Owner: $k2-builder
- Status: superseded
- Disposition: local-commit
- Evidence: Three of four builds kept the example's layout. Its page title is plain text in a large empty card, "Start again" sits alone on a second row, and the approval pages have no sidebar or status colour.
- Acceptance: The example has a clear page title and one button row, and its approval pages match the start page. The guide still leaves the design open.
- Update 2026-12-27: K2L-0206 removed the complete example from the skill, so it no longer sets a layout.

### K2L-0203 - Document starting and testing a smartbox-flow on the server

- Owner: $k2-workflows
- Status: implemented-locally
- Disposition: local-commit
- Evidence: All four builds logged part of this. `k2wf start --item` is refused and `--data LaunchRef=KEY` works. Tasks are named by EventName. The deployment account sees no role-assigned tasks and cannot act on them (error 24411).
- Acceptance: `smartbox-flow.md` shows a start command that works and says that approval needs the assignee.
- Update 2026-12-27: `smartbox-flow.md` now gives the start command and the assignee rule.

### K2L-0204 - Reject unknown keys in the workflow rights file

- Owner: $k2-builder
- Status: implemented-locally
- Disposition: local-commit
- Evidence: One build wrote `view` instead of `viewParticipate` in `rights.json`. Start was granted and View Participate was silently left out.
- Acceptance: `k2access.ps1` refuses an unknown key and names the accepted ones.
- Update 2026-12-27: `k2access.ps1` refuses unknown keys before it connects. Covered by the offline test.

### K2L-0205 - Keep the application code the user gave

- Owner: $k2-builder
- Status: observed
- Disposition: undecided
- Evidence: One build was asked for a four-letter code, checked that it was free, then reserved a three-letter version of it. One run only.
- Acceptance: Decide after another occurrence whether the skill needs a line on this.

## Review history - 2026-12-27 Live builds on 1.18.1

Reviewed K2L-0191 through K2L-0205 after four live builds. All four passed 11 of 11 browser checks and were styled beyond their navigation without page script errors, which meets K2L-0198. Other open items were not rechecked.

1. **Local commit for $k2-builder.** K2L-0202. Improve the example's title, buttons and approval pages.
2. **Local commit for $k2-workflows.** K2L-0203. Document the server-side start and the assignee rule.
3. **Local commit for $k2-builder.** K2L-0204. Refuse unknown rights keys.

### K2L-0206 - Design the data before opening an example

- Owner: $k2-builder
- Status: implemented-locally
- Disposition: local-commit
- Evidence: All four 1.18.1 expense builds had the example's three objects and the same 17 fields after renaming two of them. Three read the example's data within 45 seconds. The fourth wrote its own model first, then replaced it with the example's. Two kept the example's demo totals.
- Acceptance: The guide asks what the business must record before any example is opened. The complete approval application is replaced by single-mechanic manifests with minimal neutral fields. On the next live builds, data models differ from each other and from bundled manifests, and quality does not drop.
- Update 2026-12-27: Met. Four live builds of a course booking app made four different data models of 3 to 5 objects. Each shared two fields with its closest bundled file, against 9 to 11 in the previous round.

### K2L-0207 - Keep test details out of a build benchmark

- Owner: $k2-builder
- Status: implemented-locally
- Disposition: local-commit
- Evidence: The live-build runner gave every model a filled-in sample file with tab, field and page names before the build. Two models used its three tabs exactly.
- Acceptance: The request for control names is sent after the build ends. A unit test checks that build-time text contains none of it.

### K2L-0208 - Say which marker file the query script needs

- Owner: $k2-builder
- Status: implemented-locally
- Disposition: local-commit
- Evidence: `Invoke-K2SmartBoxQueries.ps1` failed with a bare path error when `trial.json` was missing. The guide never mentioned the file, because the old example contained it. Found by deploying the new pieces live.
- Acceptance: The script names the missing file and the pieces include it. The pieces deploy live, start a workflow and create a task. Confirmed on 2026-12-27.

## Review history - 2026-12-27 Release 1.18.2

Implemented K2L-0201, K2L-0203, K2L-0204 and K2L-0206 through K2L-0208. Other open items were not rechecked.

1. **Local commit for $k2-builder.** K2L-0206. Run the live builds on a different application. Accept when the data models are not renamed copies of a bundled manifest.
2. **Local commit for $k2-smartforms.** K2L-0182. Give editable lists a usable phone layout.

## Live course booking builds - 2026-12-27

### K2L-0209 - Name the workflow account before limiting data rights

- Owner: $k2-smartbox-smartobjects, $k2-workflows, $k2-builder
- Status: implemented-locally
- Disposition: local-commit
- Evidence: In one of four live builds the model gave SmartBox method rights to its roles and the deployment account. Its workflows then failed at their first SmartBox step. K2 ran them as `K2SQL:Administrator`. Finding and fixing this took about 55 of 171 minutes. The other three builds kept the default open rights. The guidance exists only in `work-dispatch.md` and `target-setup.md`.
- Acceptance: The method rights guide says how to find the workflow account and to put it in the engine role first. It asks for one workflow start straight after the rights change.
- Update 2026-12-27: `k2env.ps1 detect-auth` reports the workflow account. The build guide says to list it before the first grant and to start one workflow straight after. `Set-K2SmartBoxMethods.ps1` warns when Engine differs. The build that failed had written its own grant script, so the guide matters more than the warning. Not yet tried in a new live build.

### K2L-0210 - Check what the approver reads

- Owner: $k2-smartforms, $k2-builder
- Status: implemented-locally
- Disposition: local-commit
- Evidence: Three of four approval pages had a fault: a course ID in place of a name, a raw UTC time on the wrong day with a blank count, and labels for course, date, count and requester with no values. Server checks passed in each case. One build also gave every task the same title.
- Acceptance: The approval guidance asks for a read of one real task record and its bound fields. Names, dates and counts must have readable values, and each task title must identify its record.
- Update 2026-12-27: `Test-K2ApprovalRecord.ps1` reads one record through the task Form's own Load steps and marks blanks, bare IDs and raw dates. On the four live builds it found the known fault in three and passed the fourth. It reads command panel task Forms only, and does not check task titles.

### K2L-0211 - Reduce the sidebar example to its mechanics

- Owner: $k2-style-profiles
- Status: implemented-locally
- Disposition: local-commit
- Evidence: Three of four builds had nearly the same sidebar and dark section bars, taken from the native-tabs-sidebar example. Their data models differed, so splitting the data example worked and the style example is now the main source of sameness.
- Acceptance: The example keeps the tab mechanics and leaves colours, spacing and headers to the project. Repeated builds no longer share one look.
- Update 2026-12-27: The example now holds position and behaviour. `design.css` is empty and the build stops until it and the palette are filled. Section title bars have their own palette colours. A filled trial design rendered correctly on a live K2 page at desktop, collapsed and phone sizes, without deployment. Whether repeated builds now look different needs new live builds.

### K2L-0212 - Browser helper faults on long and scrolling pages

- Owner: $k2-smartforms
- Status: implemented-locally
- Disposition: local-commit
- Evidence: `ProjectBrowser.cjs` and `EditableList.cjs` lost a dropdown when the page scrolled. Row selection ignored later list pages. Tasks with the same title could not be told apart, and a task opening in the same window was missed.
- Acceptance: The helper scrolls before it opens a dropdown, turns list pages, and finds a task by its instance number. Confirmed by the browser helper test and four live check runs. Not in the installed 1.18.2 package.

### K2L-0213 - Fill typed references in the live checks

- Owner: $k2-builder
- Status: implemented-locally
- Disposition: local-commit
- Evidence: The test map can name a reference that the person types. The live checks typed the literal word `{reference}`, so four working steps looked broken. Captions in place of control names had the same effect.
- Acceptance: The checks fill the reference with a unique text and turn captions into control names. The unit test fails on an unfilled word.

### K2L-0214 - Allow a deployed project query to change

- Owner: $k2-smartbox-smartobjects
- Status: implemented-locally
- Disposition: local-commit
- Evidence: `Invoke-K2SmartBoxQueries.ps1` refused to replace a query that its own receipt covers, and Cleanup refused once the file had changed. The model had to restore the old text, clean up, then deploy again. Two builds also found that a query column with bare arithmetic is rejected live but accepted by the local check.
- Acceptance: A query with a matching receipt can be updated in one step. The local check reports bare arithmetic columns.
- Update 2026-12-27: Added `Update`, which keeps the query ID, and Cleanup after a local edit. The local check names bare arithmetic columns and reserves `Free` as a parameter. Date columns can be compared with a Text parameter. Checked live on 5.1021 with a disposable application, since removed.

## Review history - 2026-12-27 Course booking builds

Reviewed K2L-0206 through K2L-0214. Two builds passed 12 of 12 browser checks and two passed 11. Other open items were not rechecked.

1. **Local commit for $k2-smartbox-smartobjects.** K2L-0209. Name the workflow account before limiting data rights.
2. **Local commit for $k2-smartforms.** K2L-0210. Check what the approver reads.
3. **Local commit for $k2-style-profiles.** K2L-0211. Reduce the sidebar example to its mechanics.

## Release 1.18.3 - 2026-12-27

### K2L-0215 - Say early that a panel cannot use a lookup

- Owner: $k2-smartforms
- Status: implemented-locally
- Disposition: local-commit
- Evidence: One live build spent about 23 minutes on `lookupControls` with a command panel. The local check accepted it and deployment failed with an unrelated layout message.
- Acceptance: The local check rejects it and names the working route, a list View as rule source. Covered by a self-test.

### K2L-0216 - Space scripted workflow starts

- Owner: $k2-workflows
- Status: implemented-locally
- Disposition: local-commit
- Evidence: Several scripted starts within seconds passed K2's process instance threshold in a live build. The records stayed in their first status, which looked like a workflow fault.
- Acceptance: The workflow guide says to start one instance at a time.

## Review history - 2026-12-27 Release 1.18.3

Implemented K2L-0209, K2L-0210, K2L-0211 and K2L-0214 through K2L-0216. Other open items were not rechecked.

1. **Local commit for $k2-builder.** K2L-0209 to K2L-0211. Run the live builds again. Accept when no approval page has a blank, bare ID or raw date and the pages no longer share one look.
2. **Local commit for $k2-smartforms.** K2L-0182. Give editable lists a usable phone layout.

## Live build infrastructure - 2026-12-28

### K2L-0217 - Close the tab used to check a saved sign-in

- Owner: $k2-smartforms
- Status: implemented-locally
- Disposition: local-commit
- Evidence: Every saved sign-in check opened a new tab on the configured start page and left it open. Two browsers held about 70 dead tabs and 2 GB of memory. Three builds were then refused for low memory.
- Acceptance: A successful check closes its own tab, keeps it when a person must act, and never closes the last tab. Unit test and one live check with two accounts passed.

### K2L-0218 - Keep local model timings comparable

- Owner: $k2-builder
- Status: implemented-locally
- Disposition: local-commit
- Evidence: A gateway that closed silent connections after 50 seconds dropped 38 requests in one build and 25 in the next. With that fixed, helper agents and the main session together passed the 256,000-token context, and waits rose from seconds to 3 to 5 minutes. The link between the two is inferred from timing, not from a server log.
- Evidence, effort: LM Studio left the prompt unchanged for every effort level sent to the Glimmer Q8 file, so earlier Glimmer runs used its default, extra high. An instruction line with its own number (8, 32, 256 or 512) works. Average reasoning over the same questions: Glimmer low 172, high 1,123; Mistral low 352, high 672; Qwen low 209, high 272, extra high 525, with 4 to 9 samples each.
- Acceptance: Local live builds run without helper agents and record their reasoning effort. Check for dropped requests and long waits before comparing times. Prove that a model receives its level, and compare models at a level they all have.

### K2L-0219 - Reduce the second sidebar example too

- Owner: $k2-style-profiles
- Status: verified in the 1.18.4 round
- Disposition: local-commit
- Evidence: In the 1.18.3 round one model copied the `smartobject-sidebar` style files with 93 to 98% identical lines. K2L-0211 reduced only `native-tabs-sidebar`. One model of four wrote its own design.
- Acceptance: `smartobject-sidebar` carries mechanics only and its build refuses an unfilled design.
- Change: The example keeps position, small-screen behaviour, focus, loading cover and fallback. Colours come from `palette.json` and look from an empty `design.css`, and the build stops until both are filled. A browser test at two sizes passed. `northstar-native-homepage` keeps its look on purpose, because it is a named design.

### K2L-0220 - Require the child list on an approval page

- Owner: $k2-smartforms
- Status: partly verified in the 1.18.4 round, see K2L-0224
- Disposition: local-commit
- Evidence: Two of four approval pages in the 1.18.3 round showed no attendees. One of these passed `Test-K2ApprovalRecord.ps1`, which does not look for a missing child list.
- Acceptance: The approval check reports a master record whose child rows are not shown.
- Change: `Test-K2ApprovalRecord.ps1` now finds stored rows that carry the main record's key and notes those the page leaves out. It knows nothing about the subject. On three 1.18.3 apps it reported the one missing attendee list and accepted the two that were shown. It is a note, not a failure.

### K2L-0221 - Create a K2 task for an approval by default

- Owner: $k2-workflows
- Status: verified in the 1.18.4 round
- Disposition: local-commit
- Evidence: One model built separate approve and decline pages without any K2 task, so nothing told the manager that a booking was waiting.
- Acceptance: The guidance says that an approval normally creates a K2 task, and when a page alone is a fair choice.
- Change: One line in the workflow skill: give a named decider a K2 task. A page alone suits a shared queue or own work.

### K2L-0222 - Check role members after a role is recreated

- Owner: $k2-builder
- Status: observed
- Disposition: local-commit
- Evidence: K2 still offered new tasks to an account that had been removed when a role was deleted and recreated with the same name. It was not retested after a K2 restart.
- Acceptance: Known whether a restart clears it, and the role guidance says what to do.

### K2L-0223 - Keep query SmartObjects in their own folder

- Owner: $k2-builder
- Status: implemented after the 1.18.4 benchmark package. A live test of project queries passed: move, same IDs, fresh deploy, cleanup. Report and role queries share the helper but were not run
- Disposition: local-commit
- Evidence: Three scripts published query SmartObjects to the application root, beside its folders. Tables already went to `Data`.
- Acceptance: Queries land in `<root>\Queries`. Update moves older ones without changing their ID. Cleanup removes the empty folder.

### K2L-0224 - Report an unfiltered related list on an approval page

- Owner: $k2-builder
- Status: implemented after the 1.18.4 benchmark package
- Disposition: local-commit
- Evidence: In the 1.18.4 round `Test-K2ApprovalRecord.ps1` told one model that attendees were missing. It added a list without a filter, so the page showed the attendees of every booking. The check skipped lists without a filter, and the live browser check only looked for the expected names.
- Acceptance: The approval check fails such a list and names the filter to add. The browser check fails when a second booking makes the same people appear more often.

### K2L-0225 - Align side menu labels to the start in Shell

- Owner: $k2-style-profiles
- Status: implemented after the 1.18.4 benchmark package, not yet seen live
- Disposition: local-commit
- Evidence: With `nav: side` the menu labels were centred, because the native button centres its content.
- Acceptance: Labels start at the same edge in left-to-right and right-to-left pages.

### K2L-0226 - Let people choose stored records instead of typing IDs

- Owner: $k2-smartforms, $k2-builder
- Status: implemented after the 1.18.4 benchmark package, awaiting live builds
- Disposition: local-commit
- Evidence: In the 1.18.4 round one booking form asked for a session ID, a course ID, the course name, the date and the number of attendees. The records were listed on another page. Another model put the list on the same page and filled the fields from the chosen row.
- Change: One general rule in the SmartBox guide. `k2forms` validate, plan, doctor and deploy warn when a text box supplies the ID of another stored record. Boxes filled from a chosen row are accepted. It warned about both ID boxes in that app and about nothing in the other app or the four bundled pieces with rules.
- Acceptance: New apps offer a list or drop-down for stored records.

### K2L-0227 - Fill a panel drop-down from a SmartObject

- Owner: $k2-smartforms
- Status: implemented-locally in 1.18.8
- Disposition: local-commit
- Result: A panel DropDown takes `lookup`, an entry of `application.lookups`. A signed-in trial passed: choose, refuse an empty choice, save the key, fill details from the chosen record, reopen from a list and reopen by link. The first version did not fill the details, because the guard for fixed choices waits for a current value. A lookup rule now runs whenever it holds a choice, and may not write to its own control.
- Evidence: A drop-down on a command panel accepts only 2 to 40 fixed choices, so a short list of stored records needs a separate list View. Ordinary capture Views already support lookups.
- Acceptance: A panel drop-down loads label and key from a SmartObject List method, works with rules and reopening a record, and is proven in Runtime and Designer.

### K2L-0228 - Say that transfers accept a selected column

- Owner: $k2-smartforms
- Status: implemented after the 1.18.4 benchmark package
- Disposition: local-commit
- Evidence: The guide allowed `@Column` for inputs and did not mention transfers. One model spent 24,000 reasoning tokens on that question, then wrote a probe manifest to find out.
- Acceptance: The panel guide states it once.

### K2L-0229 - Say what a workflow Save does with optional properties left out

- Owner: $k2-workflows
- Status: implemented after the 1.18.4 benchmark package
- Disposition: local-commit
- Evidence: The flow guide said Save needs all required properties and was silent on the optional ones. Qwen on low debated whether they would be wiped, then mapped all nine properties on every Save. Paragraphs touching that question held about 8% of its 1.2 million reasoning characters. Sonnet's flows left optional session, department and seat fields out of their Saves, and the stored rows still held the values.
- Acceptance: The guide states that omitted optional properties keep their values. A later build maps only the key, the required properties and what changes.

### K2L-0230 - Low effort did not reduce reasoning on a long build

- Owner: benchmark
- Status: tried and removed
- Disposition: local-commit
- Evidence: Qwen used 280,779 reasoning tokens on low against 85,856 on high in the previous round, one run each on different packages. Its template only adds the sentence "Reasoning effort is set to low." to the prompt. Ten of 266 steps used 110,222. Replaying the step before the longest pause three times per setting, with a 6,000 token limit, gave 2,196, 5,964 and 4,345 on low and 5,943, 4,483 and 2,687 on high. A line asking for settled decisions did not help. Removing all earlier reasoning from the conversation gave no reasoning at all, and keeping the last three blocks still reached the limit once. LM Studio obeys `thinking_budget_tokens`: a limit of 200 stopped at 200, and limits of 1,000 and 2,000 at the replayed step led to ordinary next actions.
- Result: A full build with a limit of 1,000 per answer obeyed it on every step. It used 230,076 reasoning and 366,979 total output tokens against 344,402 without the limit, in 533 steps instead of 266, and passed 9 of 12 checks instead of 11, after a Save click missing from its page map was added. By the first complete View deployment it had already used about 224,000 output tokens, against 229,000 for the earlier build through its complete Form deployment. About 120 further steps went to K2L-0232. From step 316 it also read the other builds, so it isn't a clean comparison.
- Decision: The limit missed its target and was removed. Next, repeat low without the limit on a version that has K2L-0232 and K2L-0233, more than once, because single runs vary widely.
- Acceptance: Repeated low builds use clearly fewer tokens and pass at least as many checks.

### K2L-0231 - Fill a single attendee box with every name

- Owner: benchmark
- Status: implemented and retested
- Disposition: local-commit
- Evidence: Mistral's app takes all names in one text box. The page map could only offer the booker's name, so the checks typed one of two names and typed a name for the booking without attendees. Two checks failed wrongly. With the names typed properly both passed.
- Acceptance: The page map offers `{people}`, one name per line and empty for no attendees.

### K2L-0232 - Refuse a list click that is handled twice

- Owner: $k2-smartforms
- Status: implemented after the 1.18.4 benchmark package
- Disposition: local-commit
- Evidence: Both Qwen builds combined the behavior `load-form-list-click` with a `commandFlow` rule on the same list, on Forms that also host an editor of that object. Local validation passed. Deployment then stopped with "Command would replace a live event" in one build and K2's "ViewID 'Property' already exists" in the other, which took about 120 steps and 11 minutes to solve. Removing the behavior fixed both.
- Acceptance: `k2forms validate` names the Form and list and gives the fix. It refuses the two Forms of the second build with the behavior put back, and accepts all five deployed apps.

### K2L-0233 - Refuse arithmetic between two number inputs of a Query

- Owner: $k2-smartbox-smartobjects, $k2-builder
- Status: implemented after the 1.18.4 benchmark package
- Disposition: local-commit
- Evidence: K2 passes Number inputs to a Query as text. In one build `@TakenIn+@SeatsIn` gave "21" for 2 and 1, and the query check still passed. In another `@Capacity-@Approved` failed only at runtime, with the reason only in the server log.
- Acceptance: The local query check refuses it and shows a form that starts with a number or column. The guide says so once. All queries of the four local-model apps still pass.

### K2L-0234 - Report builds that read another build

- Owner: benchmark
- Status: implemented
- Disposition: local-commit
- Evidence: The capped Qwen build opened other builds' folders through the shell 21 times and copied their solution. The report only named the shared parent folder. The four published builds of the round opened none.
- Acceptance: The report marks such a run as not comparable and names the builds. Keep other builds out of reach before a repeat.

### K2L-0235 - Warn about pages that nothing opens

- Owner: $k2-smartforms
- Status: implemented after the 1.18.5 benchmark package
- Disposition: local-commit
- Evidence: The user found that the Glimmer app of the 1.18.4 round has no way to its new-booking page. Its workspace also lacks links to cancelling and to the catalogue. The Mistral app has no way to its cancel page. Nothing reported it.
- Acceptance: `k2forms` validate, plan, doctor and deploy name the pages when more than one page that is not a task Form has no link. It names both apps above and is quiet on the other three. It also names pages in five bundled example manifests. Whether each needs a link there is not yet reviewed.

### K2L-0237 - Plan the way through the app before its Forms

- Owner: $k2-builder
- Status: implemented after the 1.18.5 benchmark package, awaiting live builds
- Disposition: local-commit
- Evidence: The user suspected that the thread of a cohesive app is lost in planning, before any warning can help. The plans confirm it. Glimmer's `PROGRESS.md` lists six Forms by function and no route between them. Mistral lists three addresses as entry points. The custom app guide asked five questions about data and then moved to single-page pieces. The guide on navigation was not linked from it.
- Acceptance: A plan written before the Forms names each person's first page and the clicks for each job. New apps need no unlinked-page warning (K2L-0235), and every page has a way back.

### K2L-0238 - Plan how the app's own lists and settings are maintained

- Owner: $k2-builder
- Status: implemented after the 1.18.5 benchmark package, awaiting live builds
- Disposition: local-commit
- Evidence: The user noticed that courses cannot be added. In the 1.18.4 round four of five apps have no page that adds or changes courses or dates. The fifth has one, but nothing links to it (K2L-0235). The guide asked which lists someone maintains and never asked where.
- Change: The planning step of K2L-0237 also asks who maintains what the app relies on, and on which page, and what else the people who run the app need. Leaving something out is allowed when the reason is recorded. It names no subject or page.
- Acceptance: In new apps each maintained list has a reachable page for the people responsible, or the plan says why not.

### K2L-0239 - One application must not change the environment's default style

- Owner: $k2-builder, $k2-style-profiles, benchmark
- Status: implemented in 1.18.7
- Disposition: local-commit
- Evidence: One unattended build of the 1.18.4 round set its own Style Profile as the default of the shared environment profile. The two Qwen builds after it (the capped one and the stopped one) started with that default. Removing the application left the default pointing at a deleted profile. The saved inventory also kept listing removed applications.
- Change: The default was put back to none and the inventory refreshed before the 1.18.6 round. The benchmark run resets the default before each build.
- Acceptance: The guides say to name the profile in the application's own manifest and change the shared default only on request. Removing a run leaves no default that points at it.

### K2L-0240 - Reason about people and their work before K2 parts

- Owner: $k2-builder
- Status: implemented after the 1.18.6 benchmark package, awaiting live builds
- Disposition: local-commit
- Evidence: Glimmer's 1.18.6 build read the planning step of K2L-0237 and K2L-0238, then about 20 technical guides and pieces, and wrote its plan 28 tool calls after the step. The plan has no route between pages. Its reasoning derived the pages from the mechanics, one Form per workflow action. It never discussed a menu, a way back or where the manager finds tasks. It saw the unlinked-page warning three times. The guide itself started with data and put pages second.
- Decision by the user: Do not block pages without a link, because valid cases exist. The failure is missing reasoning about the requirements. The warning stays a hint.
- Change: One section, answered before any other guide is opened: people, their work, upkeep, pages, then data. Pages are derived from the first three. The plan is read back as each person and read again before the Forms.
- Acceptance: The plan covers each person's work before any K2 object. Pages follow from it, waiting work can be found, and pages without a link are deliberate.

### K2L-0241 - Refuse an address value that the linked Form never reads

- Owner: $k2-smartforms
- Status: implemented in 1.18.7, awaiting live builds
- Disposition: local-commit
- Evidence: Qwen's 1.18.6 build sent `CancelBookingId` to its cancel Form, whose Init rule read `CancelBookingId` instead of `?CancelBookingId`. The page opened empty, so no booking could be cancelled. The Form for returned bookings has the same fault.
- Change: Validation refuses it and names the right input value.
- Acceptance: The faulty manifest is refused. The other apps of the round and the bundled examples pass.

### K2L-0242 - localhost is a valid address on the K2 server

- Owner: $k2-workflows, $k2-style-profiles, benchmark
- Status: implemented in 1.18.7, awaiting live builds
- Disposition: local-commit
- Evidence: Mistral's 1.18.6 build used `https://localhost` for its task Forms and its style files, as our examples did. The browser checks stopped at every task, because the test browser is signed in at the public address only and localhost needs its own sign-in. The app was not at fault.
- Decision by the user: localhost is a valid path for K2 on this server and must not count against a build.
- Change: The checks open a localhost task at the signed-in address of the same server. The tools print a note, not a warning. Examples show a placeholder host.
- Acceptance: A build with localhost task links can pass every check.

### K2L-0243 - The ready-made banner hid its title and fixed text

- Owner: $k2-style-profiles
- Status: implemented in 1.18.7, awaiting live builds
- Disposition: local-commit
- Evidence: On Sonnet's 1.18.6 start page the banner shows dark text on dark blue. The layout only made DataLabels light, not the View title or Labels.
- Change: All text in a banner is white.
- Acceptance: Title and Labels in a banner are readable.

### K2L-0244 - A connected-user value does not record who made a request

- Owner: $k2-smartbox-smartobjects
- Status: implemented in 1.18.7, awaiting live builds
- Disposition: local-commit
- Evidence: Glimmer's 1.18.6 approval page names K2SQL:Administrator as the requester. The property takes the connected user on every save, and the workflow saved the row.
- Change: The guide says so directly and names two alternatives.
- Acceptance: After the workflow has saved a request, it still shows the person who made it.

### K2L-0245 - Test pages with tabs and apps without a task list

- Owner: benchmark
- Status: implemented
- Disposition: local-commit
- Evidence: Glimmer's 1.18.6 checks could not run without a task list page, and then failed because its decision page uses tabs. The app itself passes 11 of 12.
- Change: Without a task list the checks open the task by its own link and say so. They look through all tabs. The report also lists pages people cannot reach and objects no page adds.

### K2L-0246 - Apply a flag's default to the controls it shows

- Owner: $k2-smartforms
- Status: implemented
- Disposition: local-commit
- Evidence: Mistral's 1.18.7 app gave `dlbNew` the default `true` and used it as `visibleWhen` on Save. The tool accepted the default, but created the button hidden and changed it only when a rule set the flag. Nobody could book or add a course date. Redeployed with the fix, the same manifest passed 12 of 12 browser checks.
- Change: `visibleWhen` and `enabledWhen` controls start in the state of the flag's default. A control whose flag has no true default and that no rule sets is refused. Bundled examples and all four live manifests pass.

### K2L-0247 - Keep the task list off the task page

- Owner: $k2-smartforms
- Status: implemented
- Disposition: local-commit
- Evidence: Mistral used one Form as task page and menu task list. Opened from the menu it showed "Worklist item could not be loaded" and a loading cover stayed for at least 24 seconds after OK. A task list on another page worked.
- Change: `validate`, `plan`, `doctor` and `deploy` warn about a task Form with a Worklist tab. It is a warning, not a block.

### K2L-0248 - One-column lists stay open after Enter

- Owner: benchmark
- Status: implemented
- Disposition: local-commit
- Evidence: Qwen's attendee list has one column. K2 kept its row open after Enter and after a click elsewhere, but Add and Submit both took the row. The checks scored 2 of 12 until they allowed this, then 12 with the app unchanged.
- Change: The checks no longer require Enter to close a row. They judge the saved booking. They also close and note a message shown when a page opens.

### K2L-0249 - Role names from the claims example spread to other apps

- Owner: $k2-builder
- Status: proposed
- Disposition: local-commit
- Evidence: Mistral's course booking app created roles named Claimants, PolicyAdmins and Finance. `smartbox-methods.md` uses those names. Its data grants also stopped the test hand-off from adding courses with the deployment account.
- Proposed change: Use neutral role names in the guide and say to name roles after the people in the plan.

### K2L-0250 - Let a SmartBox page read the record in its address

- Owner: $k2-smartforms
- Status: implemented-locally in 1.18.8
- Disposition: local-commit
- Evidence: The link check (K2L-0241) told authors to read a value with `?name`, but SmartBox steps refused it. No SmartBox page could open a chosen record from a link.
- Result: Load and LoadLines in Init accept `?name`. A page opened without the value shows K2's own error, so the guide says to open it only by its link.

### K2L-0251 - Shell gives structure only

- Owner: $k2-style-profiles
- Status: implemented-locally in 1.18.8
- Disposition: local-commit
- Evidence: Applications built with the shell shared its cards, type and header. The user asked for structure only, as in K2L-0219 for the sidebar.
- Result: 249 decorative declarations are gone from `shell.css`. Layout, focus, invalid fields, field outlines and status words stay. The build needs a filled `design.css` and a chosen `palette.json`. The `header` choice is gone. A trial with its own design was checked at 1280 and 390 pixels.

### K2L-0252 - Two steps that read the same link value fail only at deployment

- Status: implemented-locally in 1.18.9, live builds done
- Priority: high
- Affected skill owners: $k2-smartforms
- Disposition: local commit
- Observed behavior: Three Init steps each read `?Booking`. `validate` passed. Deployment stopped with "Parameter collision on Booking" after two Forms were created.
- Evidence: Live build SONG, suite 1.18.8. The build worked around it with one hidden variable.
- Recommended skill change: Declare each link parameter once and reuse it in every step.
- Acceptance criteria:
  - A page whose Init reads one `?name` in two or more steps deploys and opens its record.
  - A self-test covers it.
- Result: Each link value is declared once, however many Init steps read it.
- Feedback history:
  - 2026-12-29 - Found by the model in a live build.
  - 2026-12-30 - No build stopped at deployment for this reason in nine live builds on 1.18.9.

### K2L-0253 - A Form can name a workflow with its category in front

- Status: implemented-locally in 1.18.9, live builds done
- Priority: high
- Affected skill owners: $k2-smartforms, $k2-builder
- Disposition: local commit
- Observed behavior: A Form's `commandFlow.process` was `K2 Skills\\<project> WFs\\<workflow>`. The published name has no `K2 Skills\\`. Validation, deployment and verification passed. Every submit then failed with "Process ... not found", so nobody could use the application.
- Evidence: Live build GLIG, suite 1.18.8: 2 of 12 browser checks. The model reported the workflows as verified, because it had started them by script and not from the Form.
- Recommended skill change: Refuse a process name that starts with the solution's category root. Let `verify` compare each Form's process with the published workflows and warn when one is missing.
- Acceptance criteria:
  - `validate` names the wrong part and shows the right name.
  - `verify` reports a process that is not published. It stays a warning, since Forms can be deployed first.
- Result: `validate` refuses a process name with the solution category in front and shows the right one. Comparing with the published workflows in `verify` is still open.
- Feedback history:
  - 2026-12-29 - Found in the browser checks of a live build.
  - 2026-12-30 - Nine live builds on 1.18.9: every Form starts its workflow. The refusal never fired, so the builds do not prove it.
  - 2026-12-30 - Nine live builds on 1.18.10: the two forms of the name both start. One application had no starting Form at all, see K2L-0266.

### K2L-0254 - Hosting style files led a model to restart the whole web server

- Status: implemented-locally in 1.18.9, live builds done
- Priority: high
- Affected skill owners: $k2-style-profiles
- Disposition: local commit
- Observed behavior: A model put its style folder under a website that answered with error 500. It then copied and edited the web server's configuration by hand and stopped the web server service, which other people use. It repaired the setup and nothing was lost.
- Evidence: Live build GLIG, suite 1.18.8, minutes 5 to 8.
- Recommended skill change: Give one command that adds the folder to the website that serves K2 and checks the public address. Say plainly not to stop the web server or edit its configuration file.
- Acceptance criteria:
  - The command works on a server with more than one website and leaves other folders alone.
  - A live build hosts its files without stopping a service.
- Result: Partly done. The guide says not to stop the web server or edit its configuration by hand. The single hosting command is still open.
- Feedback history:
  - 2026-12-29 - Found while reading a live build's commands.
  - 2026-12-30 - Nine live builds on 1.18.9: none stopped the web server or edited its configuration.

### K2L-0255 - A K2 website setting can swap day and month

- Status: implemented-locally in 1.18.9, live builds done
- Priority: high
- Affected skill owners: $k2-builder, $k2-smartforms, benchmark
- Disposition: local-commit
- Observed behavior: The stored course date was 1 March 2027 and lists showed it correctly as 01/03/2027. A step that loads one record received 2027-01-03. GLIH saved that value with the booking, so the stored date became 3 January. A second load swapped it back, which hid the fault on the manager's page.
- Evidence: Live builds SONG and GLIH, suite 1.18.8. The K2 server's own answer to the page held the swapped date, whatever language the browser asked for. The K2 service account uses month first and the account of the website's application pool uses day first. Reading the service's text with the website's settings gives the same swap, and it fails for days after the 12th, which looked right. Changing the server setting has not been tested.
- Correction: Two earlier causes were wrong. The first version suspected the Form tool. 1.18.9 blamed the regional settings of the website's Windows account. Aligning that account and restarting the website changed nothing, so it was put back.
- Cause: The K2 service sends one loaded date as text in its own account's format, here `2/15/2027 12:00:00 AM`. The website reads that text with `SmartObject.ExecutionCulture` from its Web.config, here `en-GB`. K2 setup writes this value from the language of the person who installs. Lists use another route and stay right.
- Server fix: With `en-US` in the Runtime and Designer Web.config, both test pages show the stored date in four browser languages. The original files are kept.
- Result: From 1.18.10, `k2env.ps1 validate`, `discover` and `refresh` compare the service account with that setting on a local server and warn. The warning asks for a report, not a change. The live build tests use a day that is also a month number and compare the date on every page.
- Feedback history:
  - 2026-12-29 - Found while comparing screenshots of live builds.
  - 2026-12-30 - Cause traced to the server.
  - 2026-12-30 - Nine live builds on 1.18.9: the warning appeared in each. Six still showed a swapped date, because the server is unchanged. Two store course and date as one text and one shows no date to the manager.
  - 2026-12-30 - Real cause found and corrected on the test server with the owner's approval.
  - 2026-12-30 - Nine live builds on 1.18.10 with the corrected server: the course date is right in all eight applications where it could be checked.

### K2L-0256 - Several attendees were stored as one text value

- Status: implemented-locally in 1.18.9, live builds done
- Priority: medium
- Affected skill owners: $k2-builder, $k2-smartbox-smartobjects, benchmark
- Disposition: local commit
- Observed behavior: The request says that one booking covers several attendees. One build stored a typed count and all names in one memo field, with no attendee records. The count and the names can disagree. All 12 checks passed.
- Evidence: Live build MISI, suite 1.18.8. Its notes give the choice as a default: "stored as one memo value rather than child rows". MISK did the same. MISJ stored attendee records, but also asks for a typed count, and it accepted a booking with a count and no attendees.
- Recommended skill change: When reasoning over the data, treat "several X per Y" as related records, unless the request asks for free text. Report the data shape in the live build report, next to the checks.
- Acceptance criteria:
  - The live build report says whether attendees are records of their own. It stays a note, not a score, unless the user decides otherwise.
- Result: The planning guide asks for related records and for totals that the application works out. The live build checks now fail when no object holds an attendee as a record of its own.
- Feedback history:
  - 2026-12-29 - Found while comparing screenshots of live builds.
  - 2026-12-30 - Nine live builds on 1.18.9: eight keep attendees as records. MISN still uses one text field.

### K2L-0257 - A button can require a value that only its own start step returns

- Status: implemented-locally in 1.18.9, live builds done
- Priority: high
- Affected skill owners: $k2-smartforms
- Disposition: local commit
- Observed behavior: The cancel button required the reason and the hidden launch ticket. Only the workflow start in that same rule fills the ticket, so the button always answered "Enter a reason before cancelling the booking", with a reason on the page. Nobody could cancel. Validation, deployment and the model's own workflow test passed.
- Evidence: Live build MISJ, suite 1.18.8: 9 of 12 browser checks.
- Recommended skill change: Let `validate` refuse a rule whose `required` names a control that only its own later steps, or its own start, fill. Name the control in the message.
- Acceptance criteria:
  - The MISJ rule is refused with the control's name.
  - A second rule that needs the ticket after the start still passes.
- Result: Cause found in the tool: Start demanded the LaunchTicket control in `required` and never checked that anything fills it. `validate` now refuses such a button and says that LaunchTicket is the key of the saved record. The MISJ design is refused. Eleven designs that worked still pass.
- Feedback history:
  - 2026-12-29 - Found in the browser checks of a live build.
  - 2026-12-30 - Nine live builds on 1.18.9: cancelling works in the seven apps where it could be tested. The refusal never fired, so the builds do not prove it.

### K2L-0258 - The workflow example started nothing from the ordinary page

- Status: implemented-locally in 1.18.9, live builds done
- Priority: high
- Affected skill owners: $k2-workflows
- Disposition: local-commit
- Observed behavior: The manifest example set `makeStartStateDefault` to false, and the guide advised it. The page people open then saves a record but starts no workflow. Only an address with `_state` does.
- Evidence: Live build GLII, suite 1.18.8: 2 of 12 browser checks. Its manifest had the example's value, and its menu linked to the ordinary page.
- Result: The example sets true. The guide says when to choose false and what else that needs. `validate` and `deploy` warn and name the address. It stays a warning, since a shared Form can use false on purpose.
- Feedback history:
  - 2026-12-30 - Found while preparing 1.18.9.
  - 2026-12-30 - Nine live builds on 1.18.9: every submit started its workflow.

### K2L-0259 - Hiding a column on an ordinary list empties the whole list

- Status: implemented-locally in 1.18.10, live builds done
- Priority: high
- Affected skill owners: $k2-smartforms
- Disposition: local commit
- Observed behavior: A `list` View with `hiddenProperties` was accepted, deployed and verified. At runtime the headings and all values were gone, so a manager saw a blank attendee list.
- Evidence: Live build GLIK, suite 1.18.9. `ApplyHiddenProperties` removes whole template rows on this View type. The guide allows the setting only on `capture` and `capture-list`, but nothing enforces that.
- Recommended skill change: Refuse `hiddenProperties` on ordinary lists, or remove only the matching column. Name the setting that works.
- Acceptance criteria:
  - The GLIK design is refused, or it shows its other columns. Capture and capture-list Views stay as they are.
- Result: `validate` refuses `hiddenProperties` on `list` and `content` Views and shows the `selectionOnly` line to use. The GLIK design is refused.
- Feedback history:
  - 2026-12-30 - Found in the live builds on 1.18.9.
  - 2026-12-30 - Live build QWEQ, suite 1.18.10: the refusal fired, the model used `selectionOnly` and the list is filled.

### K2L-0260 - A booking counted against its own reserved places

- Status: implemented-locally in 1.18.10, live builds done
- Priority: medium
- Affected skill owners: $k2-builder, $k2-workflows
- Disposition: local commit
- Observed behavior: The workflow reserved places on submit and repeated the same capacity query after approval. The query counted the record itself, so a request for more than half of the free places never succeeded.
- Evidence: Live build MISN, suite 1.18.9: 8 of 13 checks. The model tested only a request with plenty of room.
- Recommended skill change: When a limit is checked again later, leave the current record out. Test a request that fits exactly.
- Acceptance criteria:
  - The planning guide says this for any shared limit, without naming a use case.
- Result: The planning guide says to leave the record itself out of a repeated limit check and to test an exact fit.
- Feedback history:
  - 2026-12-30 - Found in the live builds on 1.18.9.
  - 2026-12-30 - Nine live builds on 1.18.10: an exact fit is confirmed in all five applications where it could be tested. Questions and chance cannot be told apart.

### K2L-0261 - An approval page showed only record numbers

- Status: implemented-locally in 1.18.10, live builds done, only partly effective
- Priority: medium
- Affected skill owners: $k2-builder, $k2-smartforms
- Disposition: local commit
- Observed behavior: The approver saw a parent record number and a count. The name, date and child records were missing.
- Evidence: Live build QWEM, suite 1.18.9. The same build left out cancelling, which the request asks for, and said so.
- Recommended skill change: Before finishing, compare each requested step with the pages, and ask whether an approver can decide from the page alone.
- Acceptance criteria:
  - The final review step covers both points in general terms.
- Result: The planning guide asks whether the approver can decide from that page alone, and ends with a comparison of the request with the pages.
- Feedback history:
  - 2026-12-30 - Found in the live builds on 1.18.9.
  - 2026-12-30 - Nine live builds on 1.18.10: two approval pages still miss the course and one misses the attendees (MISO, GLIO, GLIN). The questions are not enough.

### K2L-0262 - A typed total was not compared with the records

- Status: implemented-locally in 1.18.11
- Priority: low
- Affected skill owners: $k2-builder, $k2-smartforms
- Disposition: local commit
- Observed behavior: People typed the number of attendees and added attendees separately. A booking with a number and no attendees reached the manager.
- Evidence: Live build GLIL, suite 1.18.9. Seen before in MISJ, see K2L-0256.
- Recommended skill change: Work out totals from the child records, or compare them before the workflow starts.
- Acceptance criteria:
  - A request with a total and no child records does not start.
- Result: `k2build` warns when a workflow reaches a task without testing a count of the rows. It fires on GLIL, QWEM, QWEP and QWEQ and on none of the designs that count them.
- Feedback history:
  - 2026-12-30 - Found in the live builds on 1.18.9.
  - 2026-12-30 - Found again in QWEP and QWEQ, suite 1.18.10. A typed number of places reaches the manager without any names. Three cases in two rounds, so raise the priority.
  - 2026-12-30 - Implemented in 1.18.11.
  - 2026-12-31 - Live builds on 1.18.11. MISS got the warning and added the count; a booking without names is refused. GLIR got it and compares the typed number with the rows instead, so 0 matches 0 and the task still starts. The warning should ask for at least one row.

### K2L-0263 - The Start message about LaunchTicket stops most builds once

- Status: implemented-locally in 1.18.10, live builds done
- Priority: medium
- Affected skill owners: $k2-smartforms
- Disposition: local commit
- Observed behavior: Validation answered "Start needs a button with the LaunchTicket output control in required" in seven of nine builds. Each build then had to repair its design.
- Evidence: Live builds QWEL, QWEN, GLIJ, GLIK, GLIL, MISL and MISM, suite 1.18.9.
- Recommended skill change: Show the complete button in the first example people read, or let the tool add the requirement itself.
- Acceptance criteria:
  - Most live builds pass this rule on the first validation.
- Result: In five of the seven builds the button started a second workflow on an existing record, which the guide did not show. The guide now has that button. The message names the control to add.
- Feedback history:
  - 2026-12-30 - Found in the live builds on 1.18.9.
  - 2026-12-30 - Nine live builds on 1.18.10: the message stopped one build once, GLIM. That model then left the start out, see K2L-0266.

### K2L-0264 - The browser test could not handle some valid designs

- Status: partly implemented-locally
- Priority: medium
- Affected skill owners: benchmark
- Disposition: local commit
- Observed behavior: The test failed on applications that worked: a booking list without numbers, a missing cancel page, test records refused by strict rights, and a task list behind an empty first tab. LM Studio also refused one model version by its full name.
- Evidence: Live builds QWEL, QWEM, QWEN, GLIK and MISM, suite 1.18.9. Corrected scores are marked in the results.
- Recommended skill change: Fix the reading faults. Let the test add its records through the application when rights refuse them, and open tasks on any tab.
- Acceptance criteria:
  - No first score needs correcting by hand in the next round.
- Result: The reading faults, the missing cancel page and model loading are fixed. Test records and task lists are still open. In 1.18.11 the test finds a shortened code by itself, opens tasks by link when the list is not filtered, and names style files that were not found. Test records that rights refuse are still open.
- Feedback history:
  - 2026-12-30 - Found in the live builds on 1.18.9.
  - 2026-12-30 - More cases in the builds on 1.18.10: a list without a record number, a task list with tasks of all applications, a shortened application code and a wrong column name in the mapping. The look check does not cover the menu, see K2L-0268.
  - 2026-12-30 - Implemented in 1.18.11.
  - 2026-12-31 - Live builds on 1.18.11: six of nine first scores changed. Fixed in the test: a course name inside a longer list text, a waiting booking that the manager still has to decide, and a course date shown in UTC on the day before. Corrected in the mapping of single builds: two bookings with the same free title, and a cancel page opened without its booking. Test places had to be freed through the pages of MISR, because its rights refuse direct changes.

### K2L-0265 - Task lists should be filtered to the app unless the user prefers K2's general list

- Status: implemented-locally in 1.18.11
- Priority: medium
- Affected skill owners: $k2-builder, $k2-smartforms, benchmark
- Disposition: local commit
- Observed behavior: An application sent its approver to K2's general task list. That is a valid choice, but nobody was asked and the test refused it. The Form guide also said that a task list cannot be filtered by process, although `processFolder` does that.
- Evidence: Live build GLIM, suite 1.18.10. Decision by the skill owner on 2026-12-30.
- Recommended skill change: Ask which task list people want. Without an answer use one in the app, filtered to its workflows.
- Acceptance criteria:
  - The guides give the question, the default and the setting.
  - The test accepts both kinds of task list.
- Result: Guides and test changed. Not part of the running 1.18.10 builds. Released in 1.18.11.
- Feedback history:
  - 2026-12-30 - Found in a live build and decided by the owner.
  - 2026-12-30 - Implemented in 1.18.11.

### K2L-0266 - An application can be finished without any page that starts its workflow

- Status: implemented-locally in 1.18.11
- Priority: high
- Affected skill owners: $k2-smartforms, $k2-builder
- Disposition: local commit
- Observed behavior: The workflows were published and tested by script. No Form starts them, so a saved booking never reaches the approver. The model chose generated data entry pages and noted that their Save button cannot start a workflow.
- Evidence: Live build GLIM, suite 1.18.10. The same happened in GLII, suite 1.18.8.
- Recommended skill change: Warn when a solution has a workflow that no Form starts. Keep it a warning, since a schedule or another system can start one.
- Acceptance criteria:
  - The GLIM and GLII designs give the warning. Designs that start their workflows give none.
- Result: `k2build` warns. Of the saved designs only GLIM and one demo helper workflow in MISH get it. GLII gives another existing warning about its Start state.
- Feedback history:
  - 2026-12-30 - Found in the live builds on 1.18.10.
  - 2026-12-30 - Implemented in 1.18.11.
  - 2026-12-31 - Live builds on 1.18.11: MISR got the warning for both workflows and started them from its pages. No build was left without a start.

### K2L-0267 - An application can overwrite the style files of another one

- Status: implemented-locally in 1.18.11
- Priority: high
- Affected skill owners: $k2-style-profiles
- Disposition: local commit
- Observed behavior: Build QWEP hosted its files in `/QWEAssets`, which belonged to the application with code QWE. The deployment tool saw an existing folder with the same path and replaced the files without a warning. The older application now shows the name and style of the newer one.
- Evidence: Live builds QWEO and QWEP, suite 1.18.10. `RequireMapping` in `AssetHost.cs` only compares the physical path.
- Recommended skill change: Mark a hosted folder with the solution that owns it. Refuse files from another solution unless the user explicitly shares the folder.
- Acceptance criteria:
  - A second solution cannot replace files of the first.
  - The owner can deploy again without extra steps.
- Result: The tool records in the folder which Style Profile hosted each file. It refuses to replace a file of another one, and cleanup keeps it. Folders can still be shared with other file names.
- Feedback history:
  - 2026-12-30 - Found in the live builds on 1.18.10.
  - 2026-12-30 - Implemented in 1.18.11.

### K2L-0268 - The menu can load a style file that is not hosted

- Status: implemented-locally in 1.18.11
- Priority: high
- Affected skill owners: $k2-style-profiles, benchmark
- Disposition: local commit
- Observed behavior: The shell script loads `sidebar-application.min.css`, but the manifest hosts that file as `misq-sidebar-application.v1.min.css`. The menu works without any styling. The deployment reports success, and the look check of the benchmark does not cover the menu.
- Evidence: Live build MISQ, suite 1.18.10, already in the first screenshot.
- Recommended skill change: Compare the addresses in the shell script with the targets in the manifest before deployment. Let the look check include the menu.
- Acceptance criteria:
  - The MISQ files are refused with both names in the message.
  - The look check reports an unstyled menu.
- Result: Doctor, plan and deploy refuse a script that loads a file from its own folder that nobody hosts. The saved MISQ files are refused, no others. The look check names style files that were not found.
- Feedback history:
  - 2026-12-30 - Found in the live builds on 1.18.10.
  - 2026-12-30 - Implemented in 1.18.11.

### K2L-0269 - A drop-down of dates does not say what the date is for

- Status: implemented-locally in 1.18.11
- Priority: high
- Affected skill owners: $k2-smartforms, $k2-builder
- Disposition: local commit
- Observed behavior: The list of course dates shows only the date. Courses on the same day look identical, so people book the wrong one. In one application people also type the course name themselves, so the stored name and the chosen date can differ.
- Evidence: Live builds GLIN and MISO, suite 1.18.10. Test bookings for three courses were all stored on the last one.
- Recommended skill change: Warn when a lookup displays only a date or a number, and suggest a query column that combines name and date.
- Acceptance criteria:
  - The GLIN and MISO designs give the warning.
  - A lookup that displays a name gives none.
- Result: `k2forms` warns when a drop-down source shows only a date or an ID, or only the name of the parent record.
- Feedback history:
  - 2026-12-30 - Found in the live builds on 1.18.10.
  - 2026-12-30 - Implemented in 1.18.11.
  - 2026-12-31 - Live builds on 1.18.11: GLIQ saw the warning in four commands and GLIR in three. Both kept the dates-only list and lost five checks each. A warning alone does not change this model.

### K2L-0270 - A page leaves out values that its workflow writes later

- Status: implemented-locally in 1.18.11
- Priority: medium
- Affected skill owners: $k2-builder, $k2-smartforms
- Disposition: local commit
- Observed behavior: The booking page does not store the course name and date. The approval page shows them empty. After approval the workflow writes the empty date to the course and stops, so the booking stays pending.
- Evidence: Live build GLIO, suite 1.18.10. The script tests of the model used complete records, so they passed.
- Recommended skill change: Compare the values that a workflow reads from the started record with the values that the starting page stores. Test with a record made by the page, not by a script.
- Acceptance criteria:
  - The GLIO design gives a warning that names both fields.
- Result: `k2forms` warns when a new record stores a read-only control that no rule fills. It names both GLIO fields and nothing in the other saved designs.
- Feedback history:
  - 2026-12-30 - Found in the live builds on 1.18.10.
  - 2026-12-30 - Implemented in 1.18.11.

### K2L-0271 - A refused redeployment was taken for a success

- Status: implemented-locally in 1.19.0
- Priority: high
- Affected skill owners: $k2-smartforms, $k2-builder
- Disposition: proposal
- Observed behavior: The model corrected an unfiltered attendee list in its Form manifest. Deployment refused to replace the existing Form, because `replaceExisting` was false. `verify` then reported `Missing ordered action`. The model called that a quirk of the generator, since `Test-K2ApprovalRecord.ps1` showed the right rows. That script reads the manifest, not the live Form. The manager sees the attendees of other bookings.
- Evidence: Live build GLIQ, suite 1.18.11, steps 113 to 123, and the live approval page.
- Recommended skill change: Let `verify` say that the live Form is older than the manifest and name the setting that replaces it. Let the approval check say what it reads, and refuse or warn when the live Form differs.
- Acceptance criteria:
  - The GLIQ sequence ends with a message that names the difference and the next step.
  - The approval check does not pass for a Form that was never redeployed.
- Feedback history:
  - 2026-12-31 - Found in the live builds on 1.18.11.
  - 2027-01-01 - `k2app.ps1` replaces changed Forms itself, and exit codes are honest, see K2L-0275.

### K2L-0272 - A date copied from a list row names the day before

- Status: implemented-locally in 1.19.0
- Priority: high
- Affected skill owners: $k2-smartforms
- Disposition: proposal
- Observed behavior: A page copies a DateTime column of the selected list row into a text field. K2 delivers it in UTC, so midnight on 4 February becomes `2027-02-03 20:00:00Z` on this server. The person who books and the manager both read the wrong day. MISU shows the right day, but as a raw UTC time.
- Evidence: Live builds QWER and MISU, suite 1.18.11. The approval check passed in QWER, because it read a seeded booking with a clean date.
- Recommended skill change: Warn when a rule copies a DateTime list column to a text property or label. Suggest a formatted text column in the query or a date control.
- Acceptance criteria:
  - The QWER design gives the warning. Designs that show a stored label or a date control give none.
- Feedback history:
  - 2026-12-31 - Found in the live builds on 1.18.11. The date check of the benchmark now catches it.
  - 2027-01-01 - `k2app.ps1 check` names the column and the field and suggests a stored text.

### K2L-0273 - The approval page is often not read with a record made by the page

- Status: implemented-locally in 1.19.0
- Priority: medium
- Affected skill owners: $k2-builder
- Disposition: proposal
- Observed behavior: MISS never ran the approval check. Its manager sees `Course date ID 4` and no course name. QWER ran it on a seeded record only and missed a wrong date.
- Evidence: Live builds MISS, MISR and QWER, suite 1.18.11. Two of nine builds did not run the check. See K2L-0210 and K2L-0270.
- Recommended skill change: Run the check from the final verification of the solution, on the newest record, and report in the output whether a page or a script made it. Report an ID label without a readable name from the design alone.
- Acceptance criteria:
  - The MISS design is reported without a manual step.
- Feedback history:
  - 2026-12-31 - Found in the live builds on 1.18.11.
  - 2027-01-01 - `k2app.ps1 start` prints the record and the task page after the start.

### K2L-0274 - Styled does not mean readable

- Status: open
- Priority: medium
- Affected skill owners: $k2-style-profiles, benchmark
- Disposition: proposal
- Observed behavior: Inactive menu items are pale text on a pale background, and one panel heading is dark text on dark blue. The look check counts both as styled.
- Evidence: Live build MISS, suite 1.18.11, on all three pages.
- Recommended skill change: Measure the contrast of menu items, headings and buttons on the finished page and report values below 4.5 to 1. Leave the choice of colors to the model.
- Acceptance criteria:
  - MISS is reported with the affected parts. QWES, QWET and MISU are not.
- Feedback history:
  - 2026-12-31 - Found in the live builds on 1.18.11.

### K2L-0236 - Check that people can reach a page, not only that it works

- Owner: benchmark
- Status: proposed
- Disposition: local-commit
- Evidence: The browser checks open the booking and cancel pages by address, taken from the builder's own page map. Glimmer's map even named the booking page as the start page. Two apps passed booking and cancel checks although people cannot find those pages.
- Acceptance: A check starts on the page people open first and fails when the booking or cancel page cannot be reached from it by links, tabs or menus.

### K2L-0275 - A failed tool reported success

- Status: implemented-locally in 1.19.0
- Priority: high
- Affected skill owners: $k2-builder, $k2-smartbox-smartobjects, $k2-smartforms, $k2-workflows, $k2-style-profiles, $k2-sql-smartobjects
- Disposition: local commit
- Observed behavior: Run as `pwsh -File`, the wrappers returned exit code 0 after a failure. An agent or script then goes on as if the deployment had worked.
- Evidence: Found while building `k2app.ps1`: a refused deployment was reported as deployed. K2L-0271 may have the same cause.
- Recommended skill change: End each wrapper with the exit code of its tool.
- Acceptance criteria:
  - A failing validate returns a nonzero code from all five wrappers and from `k2env.ps1 invoke`.
- Result: Fixed and covered by `test-smartbox-pieces.ps1`.
- Feedback history:
  - 2027-01-01 - Implemented in 1.19.0.

### K2L-0276 - Most of the reading and most mistakes were about K2 settings, not the application

- Status: implemented-locally in 1.19.0
- Priority: high
- Affected skill owners: $k2-builder and its specialists
- Disposition: local commit
- Observed behavior: Builds read 43,000 to 175,000 tokens of guides, schemas and scripts, and made about 40 long tool calls. Much of it served settings that are the same for every application: connection blocks, folders, header View, grants, task addresses.
- Evidence: 36 live builds on 1.18.8 to 1.18.11. 18 passed every check.
- Recommended skill change: Let one command fill in what follows from the design, check it, deploy only what changed, show it as text and remove it. Keep the design files short.
- Acceptance criteria:
  - A complete small application is about 12 KB of design files.
  - A second deploy skips unchanged steps.
  - Each common mistake gets a message that names the cause and the way out.
- Result: `k2app.ps1` with check, show, deploy, rows, start and remove. Proven live with the supply order sample, a sample with drafts and files, and a second workflow added later.
- Feedback history:
  - 2027-01-01 - Implemented in 1.19.0.

### K2L-0277 - K2 reads one object at a time, and nobody says so

- Status: implemented-locally in 1.19.0
- Priority: high
- Affected skill owners: $k2-builder
- Disposition: local commit
- Observed behavior: Applications show a number where people need a name, because lists, drop-downs and task pages cannot look a name up in another object.
- Evidence: K2L-0261, K2L-0269 and the approval pages of the builds on 1.18.11.
- Recommended skill change: State the fact at the start and its result: store the name people know beside the key. Say so again when a design lacks it.
- Acceptance criteria:
  - `k2app.ps1 check` names the object and the missing text field.
  - The sample stores the supplier name with the order.
- Result: In the entry page of `k2-builder`, the sample and the check.
- Feedback history:
  - 2027-01-01 - Implemented in 1.19.0.

### K2L-0278 - Missing parts were reported as known limits

- Status: implemented-locally in 1.19.0
- Priority: high
- Affected skill owners: $k2-builder
- Disposition: local commit
- Observed behavior: The closing report lists something the request asks for under limitations, and the build ends.
- Evidence: Live builds on 1.18.8 to 1.18.11.
- Recommended skill change: Finish by comparing each sentence of the request with the deployed application as text. A requested function is never a limit.
- Acceptance criteria:
  - The entry page says so and `show -Live` gives the text to compare.
- Result: In step 4 of the entry page.
- Feedback history:
  - 2027-01-01 - Implemented in 1.19.0.

### K2L-0279 - The query check gave number advice for joined texts

- Status: implemented-locally in 1.19.0
- Priority: medium
- Affected skill owners: $k2-builder, $k2-smartbox-smartobjects
- Disposition: local commit
- Observed behavior: `[A]+' - '+[B]` was refused with the advice to use ROUND, which fails for texts.
- Evidence: Live builds on 1.18.11 and a probe on K2 5.1021: `TRIM` around the joined texts works, a text joined with a date does not.
- Recommended skill change: Advise `TRIM(...)` for texts and storing the label when a date or number is part of it.
- Acceptance criteria:
  - Both messages are covered by a test.
- Result: Done.
- Feedback history:
  - 2027-01-01 - Implemented in 1.19.0.

### K2L-0280 - A task page can show another record than the one it decides about

- Status: implemented-locally in 1.19.1
- Priority: high
- Affected skill owners: $k2-builder, $k2-workflows
- Disposition: local commit
- Observed behavior: K2 opens a task page with the record that started the workflow. When a workflow asks about a different record, people decide about something they do not see.
- Evidence: Trial build GLIS, suite 1.19.0. The browser checks passed 14 of 14 and did not notice.
- Recommended skill change: State the fact, and name the page and the field when a design does this.
- Acceptance criteria:
  - The GLIS design gives the note. The sample and the other two trial designs give none.
- Result: Note in `k2app.ps1 check` and one line in the file guide.
- Feedback history:
  - 2027-01-02 - Found in the trial builds on 1.19.0 and implemented in 1.19.1.

### K2L-0281 - K2 refuses many everyday words as query input names

- Status: implemented-locally in 1.19.1
- Priority: medium
- Affected skill owners: $k2-builder
- Disposition: local commit
- Observed behavior: Metadata accepts an input called `User`, the query then fails when it runs. Deployment stops halfway.
- Evidence: Trial build MISV, suite 1.19.0. A read-only probe of 64 words on K2 5.1021 found 29 that are refused, such as User, Type, State, Role, Limit, Start and Open.
- Recommended skill change: Refuse these names offline and suggest two words.
- Acceptance criteria:
  - `User` is refused before deployment with a name that works.
- Result: Done and covered by a test.
- Feedback history:
  - 2027-01-02 - Found in the trial builds on 1.19.0 and implemented in 1.19.1.

### K2L-0282 - Wrong field names and empty pages passed the offline check

- Status: implemented-locally in 1.19.1
- Priority: high
- Affected skill owners: $k2-builder
- Disposition: local commit
- Observed behavior: A misspelled field in a workflow or page appeared only while deploying. A page without content was deployed and linked in the menu.
- Evidence: Trial build MISV, suite 1.19.0: two failed deployments, and an Approvals page without the task list.
- Recommended skill change: Compare every field name with the data and query files. Refuse an empty page. Tell when no page lists the tasks.
- Acceptance criteria:
  - Each fault is found by `check` with the name of the file, step or page.
- Result: Done and covered by tests.
- Feedback history:
  - 2027-01-02 - Found in the trial builds on 1.19.0 and implemented in 1.19.1.

### K2L-0283 - Replacing a workflow removes the right to start it

- Status: implemented-locally in 1.19.2
- Priority: high
- Affected skill owners: $k2-builder
- Disposition: local commit
- Observed behavior: K2 drops the start rights of a workflow when it is replaced. `k2app deploy` reported the rights as unchanged and did not grant them again. People then got error 24408.
- Evidence: Build GLIV, suite 1.19.1. Cancelling failed after the workflow was deployed a second time. After granting the right again the same build passed 14 of 14.
- Recommended skill change: Grant the start rights again whenever their workflow was deployed.
- Acceptance criteria:
  - After a changed workflow is deployed, both workflows verify their start rights.
- Result: Done. Verified on K2 with a changed copy of GLIV.
- Feedback history:
  - 2027-01-02 - Found in the first scored round on 1.19.1 and implemented in 1.19.2.

### K2L-0284 - A record was loaded with the key of another object

- Status: implemented-locally in 1.19.2
- Priority: high
- Affected skill owners: $k2-builder
- Disposition: local commit
- Observed behavior: A page loaded a record of its own view with the key of a related record. Both names exist, so the offline check passed. People saw an error as soon as they chose something.
- Evidence: Build MISW, suite 1.19.1. K2 showed that BookingId is a required property for Load.
- Recommended skill change: Refuse Load, Save, Update and Delete without the key of the object, in pages and workflows.
- Acceptance criteria:
  - The MISW design is stopped with the page and rule. Ten other designs pass this check.
- Result: Done and covered by a test.
- Feedback history:
  - 2027-01-02 - Found in the first scored round on 1.19.1 and implemented in 1.19.2.

### K2L-0285 - A style setting of the wrong kind broke the page script

- Status: implemented-locally in 1.19.3
- Priority: low
- Affected skill owners: $k2-builder, $k2-style-profiles
- Disposition: local commit
- Observed behavior: `shell.pills` was written as words with colours instead of a list of fields. The check passed and the page script stopped with an error. The pages still worked.
- Evidence: Build MISC, suite 1.19.2. The browser logged `options.pills.indexOf is not a function`.
- Recommended skill change: Refuse the wrong kind and name the setting that takes colours.
- Acceptance criteria:
  - `k2app check` stops with the setting and a correct example.
- Result: Done and covered by a test.
- Feedback history:
  - 2027-01-02 - Found in the scored round on 1.19.2 and implemented in 1.19.3.

### K2L-0286 - A workflow used a value it had read before storing the new one

- Status: implemented-locally in 1.19.4
- Priority: high
- Affected skill owners: $k2-builder, $k2-workflows
- Disposition: local commit
- Observed behavior: A workflow read a stored total, counted the rows, stored the count, and then tested the limit with the first value. For a new record that value is empty, so every record fits. A demo record that already held a total hid the fault.
- Evidence: Build QWED, suite 1.19.3. A record that did not fit was approved, 11 of 14 checks.
- Recommended skill change: Name the step that uses a value read before a later step stored another value in the same field.
- Acceptance criteria:
  - The QWED design gives a note for both steps. Twenty other saved designs give none of this kind.
- Result: Done and covered by a test.
- Feedback history:
  - 2027-01-02 - Found in three extra Qwen builds on 1.19.3 and implemented in 1.19.4.

### K2L-0287 - Releases had no outside check of the packaged skills

- Status: implemented-locally in the release tools after 1.19.4
- Priority: medium
- Affected skill owners: all ten skills
- Disposition: local commit
- Observed behavior: NVIDIA SkillEvaluator was run by hand on the source folders. Its security, licence and personal data checks were not part of a release. Compiler leftovers in the source folders also gave false personal data findings.
- Evidence: SkillEvaluator 1.5.0 on the ten packaged 1.19.4 skills. Quality 80.5 to 87.5. Every serious finding was read and is listed with a reason in `build/nvidia-reviewed.json`.
- Recommended skill change: Check the staged package, and stop on any serious finding that nobody has reviewed.
- Acceptance criteria:
  - Packaging fails on an unreviewed serious finding or a quality score below 80.
  - `release.json` says whether the checks ran.
- Feedback history:
  - 2027-01-02 - Added from the release work and implemented in `build/evaluate-skills.py`.

### K2L-0288 - Security findings were accepted that could be removed

- Status: implemented-locally in 1.19.5
- Priority: medium
- Affected skill owners: $k2-smartforms-web-components, $k2-dotnet-service-brokers, $k2-builder, $k2-package-deployment, $k2-smartforms
- Disposition: local commit
- Observed behavior: The first review accepted 42 serious findings with a reason. Most had a cause that could be fixed. The secrets check was switched off, because Gitleaks was missing.
- Evidence: Packaged 1.19.4 skills. 15 findings came from two zipped CSS packages, one from a compiled example, ten from the licence policy, and the rest from wording, test names and indirect program calls. Gitleaks found 12 possible secrets in the history. All were K2's fixed ID for the Folio field.
- Recommended skill change: Ship readable source. Call programs by name. Use a policy for the licence, and check the exact licence. Run Gitleaks on the files and the history.
- Acceptance criteria:
  - Only declared tools, generated checksums and one tested SVG check are accepted.
  - A missing or unfinished secrets check stops a release.
- Feedback history:
  - 2027-01-02 - Added and implemented after the maintainer asked for the findings to be fixed.

## Review history - 2026-12-28 Live builds on 1.18.3

Reviewed K2L-0209 through K2L-0222. Browser checks passed: 12, 12 (two confirmed separately), 11 and 10 of 12. K2L-0209 was not exercised, because no model limited data rights. K2L-0210 helped with course names, but not with missing child lists or raw dates in every app. K2L-0211 needs K2L-0219. Other open items were not rechecked.

1. **Local commit for $k2-style-profiles.** K2L-0219. Reduce the second sidebar example.
2. **Local commit for $k2-smartforms.** K2L-0220. Require the child list on an approval page.
3. **Local commit for $k2-workflows.** K2L-0221. Create a K2 task for an approval by default.

## Review history - 2026-12-28 Live builds on 1.18.4

Reviewed K2L-0219 through K2L-0234. Browser checks passed: Sonnet 12, Glimmer, Mistral and Qwen 11 of 12, all on low. All three local models styled the reduced sidebar example themselves (K2L-0219) and all four created a K2 task (K2L-0221). Three approval pages listed the attendees as records, one of them for every booking (K2L-0220, K2L-0224). Older open items were not rechecked.

1. **Local commit for $k2-smartforms.** K2L-0232. Refuse a list click that is handled twice.
2. **Local commit for $k2-smartbox-smartobjects.** K2L-0233. Refuse arithmetic between two number inputs.
3. **Proposal for $k2-smartforms.** K2L-0227. Fill a panel drop-down from a SmartObject.

## Review history - 2026-12-28 Live builds on 1.18.6

Reviewed K2L-0231 through K2L-0245. Browser checks passed: Sonnet 12, Glimmer 11, Qwen 10 and Mistral 9 of 12, all on low. Mistral's first result was 3, because the test could not open its localhost tasks (K2L-0242). Sonnet, Qwen and Mistral linked all their pages. Glimmer left two unlinked, and Mistral has no page to add courses or dates (K2L-0237, K2L-0238). K2L-0240 replaces that planning text and has no live evidence yet. Older open items were not rechecked.

1. **Local commit for $k2-builder.** K2L-0240. Reason about people and their work first.
2. **Local commit for $k2-smartforms.** K2L-0241. Refuse address values that nothing reads.
3. **Local commit for $k2-workflows.** K2L-0242. Accept localhost and say when another address is needed.

## Review history - 2026-12-29 Live builds on 1.18.7

Reviewed K2L-0236 through K2L-0249. Browser checks on low reasoning: Sonnet 12, Glimmer 11 and Qwen 12 of 12. Mistral scored 2 as built and 12 after the K2L-0246 fix, using the task list on its start page. K2L-0240 now has live evidence: all four planned and built course administration, and three linked every page. Glimmer left three pages unlinked and kept typed IDs despite both warnings, so the warnings stay warnings and the open question is planning. Older open items were not rechecked.

1. **Local commit for $k2-smartforms.** K2L-0246. Honour the default of a visibility flag.
2. **Local commit for $k2-smartforms.** K2L-0247. Warn about a task list on a task page.
3. **Proposal for $k2-builder.** K2L-0249. Use neutral role names in the data access guide.

## Review history - 2026-12-29 Release 1.18.8

Reviewed K2L-0219, K2L-0227, K2L-0236 and K2L-0241 through K2L-0251. K2L-0227, K2L-0250 and K2L-0251 are done and were checked signed in on a small trial application, since removed. They have no benchmark evidence yet. Older open items were not rechecked.

1. **Local commit for $k2-smartforms.** K2L-0227 and K2L-0250. Drop-downs of stored records, and record pages opened by a link.
2. **Local commit for $k2-style-profiles.** K2L-0251. Shell structure without a look.
3. **Proposal for $k2-builder.** K2L-0249. Use neutral role names in the data access guide.

## Review history - 2026-12-30 Live builds on 1.18.8 and release 1.18.9

Reviewed K2L-0252 through K2L-0258. Three builds per local model and one for Sonnet, all on low reasoning. All 12 browser checks passed in 1 of 1 Sonnet build, 3 of 3 Qwen, 2 of 3 Mistral and 1 of 3 Glimmer. Each of the three failed builds had a fault that our tools or examples allowed or caused: K2L-0253, K2L-0257 and K2L-0258. The new checks find all three in the saved designs. There are no live builds with them yet. Older open items were not rechecked.

1. **Local commit for $k2-smartforms and $k2-workflows.** K2L-0253, K2L-0257 and K2L-0258. Find a button that can never start its workflow.
2. **Local commit for $k2-builder.** K2L-0255. Warn when the server swaps day and month.
3. **Proposal for $k2-style-profiles.** K2L-0254. One command that hosts style files safely.

## Review history - 2026-12-30 Live builds on 1.18.9

Reviewed K2L-0252 through K2L-0264. Three builds per local model, all on low reasoning. Every check passed in 2 of 3 Qwen, 2 of 3 Mistral and 1 of 3 Glimmer builds. Two checks are new, so the scores do not compare directly with 1.18.8. Five first scores were corrected after faults in the test, see K2L-0264. The three faults that 1.18.9 targets did not come back, but its new refusals never fired. Older open items were not rechecked.

1. **Local commit for $k2-smartforms.** K2L-0259. Refuse a hidden column on an ordinary list.
2. **Proposal for $k2-builder.** K2L-0260 to K2L-0262. General review questions about limits, approval pages and totals.
3. **Proposal for $k2-smartforms.** K2L-0263. Show the complete Start button early.

## Review history - 2026-12-30 Release 1.18.10

Reviewed K2L-0255 and K2L-0259 to K2L-0263. The date fault had another cause than 1.18.9 reported, see K2L-0255. It is corrected on the test server, and the warning now checks the right setting. The new refusal catches the saved GLIK design. The other eight designs of that round still pass. No live builds with these changes yet. K2L-0262 and K2L-0264 are open.

1. **Local commit for $k2-smartforms.** K2L-0259 and K2L-0263. Refuse hidden columns on read-only lists and show how a button starts a workflow for an existing record.
2. **Local commit for $k2-builder.** K2L-0255, K2L-0260 and K2L-0261. Check the setting that swaps dates and add general review questions.
3. **Proposal for the benchmark.** K2L-0264. Let the test add its own records through the application when rights refuse them.

## Review history - 2026-12-30 Live builds on 1.18.10

Reviewed K2L-0253, K2L-0255, K2L-0257 and K2L-0259 to K2L-0270. Three builds per local model, all on low reasoning. Every check passed in 2 of 3 Mistral, 1 of 3 Qwen and 0 of 3 Glimmer builds. That is fewer than with 1.18.9. Five first results were corrected after faults in the test. The refusal of K2L-0259 worked in a live build. K2L-0257 has no new evidence. Older open items were not rechecked.

1. **Proposal for $k2-smartforms.** K2L-0266, K2L-0269 and K2L-0262. Warn about a workflow that no page starts, a drop-down that shows only dates and a typed number that is not compared with the records.
2. **Proposal for $k2-style-profiles.** K2L-0267 and K2L-0268. Protect hosted files of other solutions and check the addresses in the menu script.
3. **Local commit for $k2-builder.** K2L-0265. Ask about the task list and filter it to the application by default.

## Review history - 2026-12-30 Release 1.18.11

Reviewed K2L-0262 and K2L-0264 to K2L-0270. All new checks ran on the 32 saved live designs and matched the faults found in the browser. Four are warnings, because valid applications can do the same. Two are refusals in the style tool, where nothing valid is lost. No live builds with these changes yet. Older open items were not rechecked.

1. **Local commit for $k2-builder and $k2-smartforms.** K2L-0262, K2L-0265, K2L-0266, K2L-0269 and K2L-0270. Warnings and the task list question.
2. **Local commit for $k2-style-profiles.** K2L-0267 and K2L-0268. Protect hosted files and check addresses in scripts.
3. **Proposal for the benchmark.** K2L-0264. Let the test add its own records through the application when rights refuse them.

## Review history - 2026-12-31 Live builds on 1.18.11

Reviewed K2L-0262, K2L-0264, K2L-0266 and K2L-0269, added K2L-0271 to K2L-0274. Nine live builds: four passed all 14 checks, two from Qwen, one from Glimmer and one from Mistral. Mistral acted on the new warnings about unstarted workflows and uncounted rows. Glimmer did not act on the warning about lists with only dates. Older open items were not rechecked.

1. **Proposal for $k2-smartforms.** K2L-0271 and K2L-0272. Say clearly when the live Form is older than the design, and warn about dates copied from a list row.
2. **Proposal for $k2-builder.** K2L-0273. Read the approval page as part of the final verification.
3. **Proposal for $k2-style-profiles.** K2L-0274. Report text that is hard to read.

## Review history - 2027-01-01 Release 1.19.0

Reviewed K2L-0261, K2L-0269 and K2L-0271 to K2L-0279. The route for a new SmartBox application is one entry page, one file guide, one sample and one command. NVIDIA SkillEvaluator 1.5.0 ran offline on the changed skills before and after: no errors in either. We took its advice on descriptions, a command table and what to do after a failure, and left out headings that only raise the score. No live model builds with this release yet. Older open items were not rechecked.

1. **Local commit for $k2-builder.** K2L-0276 to K2L-0278. One command, K2 facts first, and a finish that compares with the request.
2. **Local commit for the specialists.** K2L-0275 and K2L-0279. Honest exit codes and correct query advice.
3. **Proposal for $k2-style-profiles.** K2L-0274. Report text that is hard to read.

## Review history - 2027-01-02 Trial builds on 1.19.0 and release 1.19.1

Reviewed K2L-0275 to K2L-0282. One trial build per local model on low reasoning took 6, 15 and 17 minutes. Glimmer passed 14 of 14 at once. Qwen and Mistral first scored 12 of 14 through two faults in the test: a page opened without its record, and a button looked for before the page had loaded. Both passed 14 of 14 on the same builds after the test was corrected. The designs still showed three real faults that the test does not see, K2L-0280 to K2L-0282. These trials are not the scored round. Older open items were not rechecked.

1. **Local commit for $k2-builder.** K2L-0280 to K2L-0282. Find these faults before deployment.
2. **Local commit for the benchmark.** Open a page the way a person does, and wait for a button after a page change.
3. **Proposal for $k2-style-profiles.** K2L-0274. Report text that is hard to read.

## Review history - 2027-01-02 First scored round on 1.19.1 and release 1.19.2

Reviewed K2L-0280 to K2L-0284. Three builds per local model on low reasoning. Three of nine builds passed 14 of 14 at the first check. Six did not. Four of those passed 14 of 14 on the same build after faults in the test were corrected: an unclear status in the hand-off, an expired browser session and a replaced choice text. Two builds had a real fault, K2L-0283 and K2L-0284. Result: Qwen 3 of 3, Glimmer 2 of 3, Mistral 2 of 3. Older open items were not rechecked.

1. **Local commit for $k2-builder.** K2L-0283 and K2L-0284. Fix the tools, no new text in the skill.
2. **Local commit for the benchmark.** Say which status is meant, keep the choice text and accept a full workflow path.
3. **Proposal for $k2-style-profiles.** K2L-0274. Report text that is hard to read.

## Review history - 2027-01-02 Scored round on 1.19.2 and release 1.19.3

Reviewed K2L-0283 to K2L-0285. Three builds per local model on low reasoning, with one frozen suite. All nine builds pass 14 of 14. Seven passed at the first check. Two Qwen builds passed on the same build after a fault in the test: an expired browser session, and a drop-down label that holds more than the mapping said. Two codes were refused before a build started, because older web folders begin with the same letters, and were replaced. Older open items were not rechecked.

1. **Local commit for $k2-builder.** K2L-0285.
2. **Local commit for the benchmark.** Choose the only option that holds the name. Next: renew the browser session before each check.
3. **Proposal for $k2-style-profiles.** Make a declining button look different from an approving one in the default layout.

## Review history - 2027-01-02 Extra Qwen builds on 1.19.3 and release 1.19.4

Reviewed K2L-0286. Three new Qwen builds ran with skill and test frozen, and only the first check counted: 14, 11 and 14 of 14. The one failure was a real fault in the application. Older open items were not rechecked.

1. **Local commit for $k2-builder.** K2L-0286.

## Review history - 2027-01-02 Final Qwen rounds on 1.19.4

Reviewed K2L-0286. Two rounds of three Qwen builds on the same suite. The first scored 12, 14 and 14 at the first check. The 12 was a fault in the test, which looked for a record number that the list hides. The unchanged build then passed 14 of 14. The second round was declared the last one before it started, with skill and test frozen: 14, 14 and 14 at the first check. Glimmer and Mistral scored 14 in all six builds on 1.19.2, and were not built again. Older open items were not rechecked.

1. **Local commit for the benchmark.** Find a row by its stored number when the list hides that column.
2. **Proposal for the benchmark.** Renew the browser session before each check.

## Review history - 2027-01-02 Glimmer and Mistral on 1.19.4, README and NVIDIA checks

Reviewed K2L-0286 and added K2L-0287. Glimmer scored 14, 14 and 14 at the first check, and Mistral 14, 14 and 11. The 11 was an expired browser sign-in during the check. The unchanged application then passed 14 of 14. With the last Qwen round, all nine builds on 1.19.4 pass. Results are in `benchmark/results.md`. Older open items were not rechecked.

1. **Local commit for the release tools.** K2L-0287.
2. **Proposal for the benchmark.** Renew the browser session before each check. This has now interrupted at least three checks.

## Review history - 2027-01-02 Release 1.19.5

Reviewed K2L-0287 and added K2L-0288. Release 1.19.5 fixes the causes of most security findings and adds secrets scanning. The live builds were not repeated. The build route differs from 1.19.4 by one reworded sentence in the file guide. Older open items were not rechecked.

1. **Local commit for the release tools and five skills.** K2L-0288.
2. **Proposal for releases.** Sign the command-line tools, because scanners can't read them.
