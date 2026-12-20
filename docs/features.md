# K2 patterns and command-line tools

Use the [quick start](../README.md#quick-start) for your first build. The table below helps choose a pattern before generating anything. The individual skills document the editable options.

## Choose the application

| Request | Pattern | Key decisions |
|---|---|---|
| Build the data first | [Discovery](../skills/k2-builder/references/composition.md) and [data-first design](../skills/k2-builder/references/data-first.md) | Ask if a full app will follow. Design keys, authority, concurrency and documents early. Stop at the requested layer. |
| Shared asset register | [Register trial](../skills/k2-builder/references/benchmarks.md) and [native reporting](../skills/k2-builder/references/native-reporting.md) | SmartBox for shared synthetic edits. Group on one source. Test totals against matching records. |
| IT support or service requests | [Service case](../skills/k2-builder/references/service-case.md) and [case operations](../skills/k2-builder/references/case-operations.md) | Contacts, intake, targets, worklist, Gantt, activities and decision outcomes. |
| Quotes or orders | [Quotations](../skills/k2-builder/references/quotation.md) and [quote baskets](../skills/k2-builder/references/quote-basket.md) | Lookups, conditional sections, multiple lines, totals, conflict resolution and replay. |
| Expense claims | [Review cycles](../skills/k2-builder/references/review-cycle.md), [claims](../skills/k2-builder/references/claims.md) and [approval matrices](../skills/k2-workflows/references/approval-matrices.md) | Receipts, return and resubmission, amount or department routing, reports and terminal decisions. |
| Case investigations | [Stage composition](../skills/k2-builder/references/stage-composition.md) and [dispatch](../skills/k2-workflows/references/work-dispatch.md) | Template snapshots, optional work, independent tasks, participants, reminders, delegation, escalation, cancellation and reopening. |

Read the [record workspace defaults](../skills/k2-builder/references/record-experience.md) for identity, references, direct intake, scoped worklists and contextual actions.

## Choose the building blocks

| Concern | Options and evidence |
|---|---|
| Data and roles | [Storage architectures](composable-applications.md#storage-architectures), [native roles](../skills/k2-builder/references/native-access.md), [adaptive access](../skills/k2-builder/references/adaptive-access.md) and [caller mapping](../skills/k2-sql-smartobjects/references/native-role-methods.md). Choose Form-only access or filtered navigation. Enforce row access again at the data boundary. Unrestricted SmartBox CRUD cannot provide private rows by hiding controls. |
| Documents and hosting | [K2, SharePoint and custom repositories](../skills/k2-builder/references/documents-and-hosts.md). Choose record storage, file storage and the host independently. External providers and embedded hosts were simulated in the local qualification. |
| Layout and interaction | [Native defaults](../skills/k2-smartforms/references/generated-defaults.md), [layout](../skills/k2-smartforms/references/form-layout.md), [View headings and list editors](../skills/k2-smartforms/references/list-experience.md), [validation](../skills/k2-smartforms/references/validation.md) and [native rules](../skills/k2-smartforms/references/native-rules.md). Reuse a header. Share master keys with children through inherited state. Toggle debug tables with `showDebugTables`. |
| Discovery and navigation | [Tabs and search](../skills/k2-smartforms/references/tabs-search.md), [native charts](../skills/k2-smartforms/references/dashboard-design.md), [list control styling](../skills/k2-style-profiles/references/list-controls.md) and [navigation](../skills/k2-style-profiles/references/native-tabs-sidebar.md). Keep every authorized row reachable. |
| Iteration and custom controls | [Native, styling and control waves](../skills/k2-builder/references/view-waves.md). Preserve existing bindings and identities. Deliver approved profile files through [K2 resources](../skills/k2-style-profiles/references/packaged-assets.md). Check [Designer isolation](../skills/k2-smartforms-web-components/references/isolation.md) before and after registration. |
| Integration | Choose built-in connectors first. Use [JSSP](../skills/k2-jssp-service-brokers/references/runtime-contract.md) for HTTP mapping or [.NET](../skills/k2-dotnet-service-brokers/references/sdk-contract.md) for native SDKs and specialized service contracts. |
| Testing and deployment | [Browser verification](../skills/k2-smartforms/references/browser-verification.md), [keyboard checks](../skills/k2-smartforms/references/keyboard-interactions.md), [business journeys](qualification-prompts.md), [benchmarking](../benchmark/README.md), [SmartBox Package Data](../skills/k2-package-deployment/references/smartbox-data.md) and [P&D policy](../skills/k2-package-deployment/references/package-policy.md). |

Full synthetic application trials are available for the shared register, expenses and investigation. Other requirements use the individual tools and patterns. Check [qualification boundaries](phase-status.md) before extrapolating to a new environment.

## CLI reference

### `k2env` and `k2build`

- Discover, persist, list, show, validate, and refresh K2 environment profiles.
- Inventory K2 version, endpoints, themes, Style Profiles, common framework views, and short-code use on existing Forms/Views.
- Emit compact resolved environment JSON and inspect and refresh one short code live without full rediscovery.
- Persist Style Profile and header/footer lifecycle choices, including rule calls, control transfers, titles, and ordering.
- Require an explicit SQL or SmartBox data-backend choice, then validate and plan complete SmartObjects → SmartForms → workflow dependencies.
- Deploy and verify complete solutions in dependency order, with resumable checkpoints.
- Clean up complete solutions directly from their manifests in reverse dependency order, without broad rediscovery or repeated inspection.
- Reserve unique 3–4 letter solution codes per environment. Enforce version-free names, shared categories, workflow states, approval-matrix/Admin UX, and master-detail contracts.
- Copy bundled `corporate-workflow`, `expense-claim`, `request-management`, and `smartbox-request` examples into a project.

### `k2sql`

- Create databases, schemas, tables, views, stored procedures, keys, checks, foreign keys, seed data, and runtime grants.
- Create, update and refresh SQL Server Service Instances. Generate SmartObjects and place them in `<solution>\Data`.
- Verify declared master/detail primary keys, generated parent IDs, exact FK types, delete behavior, and child FK indexes.
- Generate threshold, dimensional, and multi-stage approval-matrix tables, seeds, and resolver procedures.
- Plan, deploy, inspect, verify SQL/SmartObject metadata, run List smoke tests, and explicitly clean up disposable instances/databases.

### `k2smartbox`

- Create native K2 SmartBox SmartObjects from checked-in manifests without provisioning a database or Service Instance.
- Support AutoNumber/AutoGuid keys plus Text, Memo, Number, YesNo, Date, DateTime, Guid, File, and Image properties.
- Publish and verify native Create, Save, Delete, Load, and GetList methods under `<solution>\Data`.
- Permit safe additive updates, reject destructive model changes, and clean up only exact manifest-owned objects.
- For reporting, publish a single-source SmartObject Query and verify column types and caller scope. For cross-object projections consider a separate reporting service.

### `k2jssp`

- Build a single deployable `.jssp` bundle for K2's constrained, browser-like asynchronous JavaScript engine.
- Flatten and normalize nested REST/JSON responses into explicit stable SmartObject schemas without assuming full Node.js at runtime.
- Upload idempotently through K2's system JSSP management SmartObject, then create/refresh one Service Instance and generate its SmartObjects.
- Test schemas, mappings, input validation and simulated HTTP responses. Inspect, test and update the declared assets, then remove them in dependency order.
- Examples flatten nested addresses and companies, calculate post excerpts and normalize task status.

### `k2broker`

- Build classic .NET Framework 4.8 C# providers against the locally installed K2 ServiceSDK without redistributing K2 assemblies.
- Register stable Service Type and Service Instance GUIDs, coordinate the K2 Server restart, regenerate SmartObjects, and verify deployed DLL hashes.
- Cover advanced boundaries unavailable to JSSP, including server-side cryptography, allowlisted host diagnostics, and bounded filesystem access.
- Support static attributed schema by default and document dynamic discovery for providers that genuinely require it.
- Clean up only the exact manifest-owned SmartObjects, Service Instance, Service Type, and broker DLL.

### `k2forms`

- Generate checked-in capture, list, content, and editable-list views plus composed forms.
- Start with native K2 Modern. Add a Style Profile in a later wave when requested.
- Build tabs, list/details navigation, native My Tasks Worklist tabs, lookup and cascading dropdowns with verified View-initialization population rules, and lookup/approval-matrix Admin UX.
- Build master-detail Forms with one Save action. Transfer the returned key, load children for the selected record, save changes in batches and show the outcome.
- Use responsive capture layouts and human-readable labels. Store shared values in `tblDebug` on each Form and View. Toggle visibility with the inherited `showDebugTables` parameter.
- Generate native responsive KPI cards, SmartObject-backed charts, and read-only lifecycle Progress controls. Add companion data Views only for explicitly requested customer use cases.
- Generate guided Forms with supported `Step N of M` progress text, semantic Back/Continue/Save/final-action alignment, and verification against installed Form-control availability metadata.
- Apply discovered shared headers/footers, view titles, initialization/server-load rules, combined control transfers, and footer ordering.
- Preserve exact manifest order on flat dashboard/report Forms and expose supported live Form-definition diagnostics.
- Plan, deploy, inspect, verify Runtime definitions/routes, check in exact forms, and dependency-safe cleanup/replace.
- Repair one exact manifest-declared View in place with required GUID/backup guards while preserving its name, category, SmartObject binding, Form dependencies, and check-in state.
- Resume partial generation without replacing successful artifacts, automatically recover the known K2 5.10 post-delete connection invalidation in a fresh process, or regenerate Forms only while preserving View GUIDs.

### `k2style`

- Generate versioned CSS and JavaScript in a K2 resource control, with relative Style Profile URLs and no screen placement. Creating an IIS mapping is an explicit opt-in.
- Create new K2 Style Profiles from scratch, update exact profiles in place, check them in, inspect definitions, and block unsafe name collisions.
- Preserve integrated or non-integrated K2 author identity across Style Profile definition load, deployment, and check-in without accepting an author override.
- Generate a semantic colour adapter from the installed K2 variable contract, prove every variable/context mapping before deployment, and audit computed native Runtime colours at desktop and mobile widths.
- Preserve CSS/JS file order and verify category, metadata, checkout state, HTTPS responses, MIME types, and source/served hashes.
- Enforce runtime-only CSS scoping and explicit JavaScript Designer guards so shell transforms, observers, overlays, and loading screens do not run in design mode.
- Build either a cross-Form shell from a SmartObject-backed K2 List View or an in-Form shell that relocates K2’s real native tab strip, preserving K2 rules, Worklist behavior, accessibility, and programmatic selection.
- Validate compression/cache delivery, Designer isolation, cold and warm painted frames, synchronous Form transitions, timeout recovery, overflow, and browser diagnostics in authenticated Edge.
- Refuse replacement or deletion of system/internal profiles and refuse cleanup while Forms consume a profile.

### `k2wf`

- Create K2 Five HTML5 Workflow Designer JSON and publish runtime definitions.
- Generate request status updates, Originator emails, human tasks, customized task notifications, decisions, and Approved/Rejected paths.
- Resolve threshold/dimensional/multi-stage approval matrices and loop through applicable stages.
- Add native SmartForms Start/Task states and rules, including verified default Start-state behavior.
- Plan, render, deploy, inspect, verify, unlock Designer artifacts, automatically check in integrated forms, release locks, and clean up workflows without runtime instances.

### `k2controls`

- Validate and register modern Web Components. Verify archive identity, CSS scope, accessible alternatives, events and binding.
- Inspect both placements and Style Profile links before removing a control.

### `k2package`

- Check source and target prerequisites, dependencies and exclusions. Select K2 definitions and optional SmartBox data explicitly.
- Compare included resource archives and native profile URLs. Plan SQL schemas, connections, grants, role members and external services separately.
- See the [package manifest](../skills/k2-package-deployment/references/manifest.md) for the local plan and target-specific gates.

### Packaging

- Build deterministic per-skill and suite ZIPs with SHA-256 sidecars and a release manifest.
- Install atomically to Codex, Claude Code, or a custom skill root with automatic backup and rollback.
- Ship operational skills with compiled CLIs, capability references, wrappers, and examples. Curated broker examples may include buildable source/project files under `assets/examples`. The package excludes vendor SDK binaries, CLI source and repository build tools.
- Keep repository-level prototypes, screenshots, recordings, deployment ledgers, and solution evidence outside the operational suite ZIP. Retain only curated final evidence in Git and send raw browser/video frames to ignored `.artifacts`.

When using installed skills, follow the documented manifest and CLI contracts. Report unsupported requirements. To extend a skill or CLI, change the source in a repository clone, build a release and install the package.

The tools never modify the K2 database directly. Mutating commands require explicit confirmation. Generated UX remains a baseline that should be reviewed in Designer and exercised in an authenticated browser before production use.

See [verified learnings](LEARNINGS.md), [release mechanics](RELEASING.md), and the [roadmap](ROADMAP.md).
