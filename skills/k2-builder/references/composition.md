# Native application discovery and composition

For new work load the existing solution and answers first. Translate the request into a short brief with shortCode, title, applicationDesign and optional fields (Name or Name:Type), owned and logical roles. Reuse decisions across skills. The resolver consumes structured answers. The agent interprets prose and asks the user.

## Discovery

For interactive work ask about unresolved choices that materially affect the app. For a benchmark or explicitly unattended build, choose documented defaults using the brief and audience. Record consequential assumptions in the handoff. Existing authorization still governs deployment, roles, data and integrations.

Open the [example catalogue](gallery.md) for layout selection. Treat prototypes and demonstrations as common starting points. When intent is unclear offer a demo alongside production choices. Never infer permission to create privileged users or load synthetic data into business systems. Use the resolver's gallery suggestions to show one or two relevant pictures when a visual choice matters. Ask which audiences, languages, text directions and demo administrators apply.

- Data first? Unless answered, ask whether a complete app is planned. Offer wider discovery now (futureApp yes), anticipate likely needs (anticipate), data only (no), or existing application (existing). Keep scope data until the user requests further implementation. For existing systems inspect the current model and consumers first.
- Infer demo, departmental or production intent and data, process or case architecture. For a clear specification ask only consequential gaps. For a vague request group 1–4 relevant questions per round. Explain material consequences and recommend a choice. Reuse explicit answers. With delegation infer reversible defaults and record assumptions. Resolve ambiguity about rights, destructive changes, external publishing and records of authority before acting.
- Ask about the system of record, ownership and roles when they influence design. Decide caller, roles, department boundaries and exceptions using [data-first access](data-first.md). Use K2 membership and separate record checks. Never infer unrestricted rights from a brief prompt.
- If receipts, files or evidence are involved ask the [document and host question](documents-and-hosts.md). A URL to an intranet alone does not decide storage.
- For CRUD infer lists, search and details. Ask about administration, import, reporting or maintenance only when material. For processes identify actors, drafts, rejection versus correction, approval authority, routing, totals, notification recipients and audit. Ask whether people open tasks in the app or in K2's general task list. Recommend a list filtered to the app. For cases ask what triggers stages, whether tasks can be added independently, participation, SLAs, parallel work and insertion into running cases. Ask what should happen on cancellation, delegation, repetition or reopening if relevant. Avoid offering every feature.
- Assess portability early. If the application will move to another server, keep Runtime addresses, account names and security labels in settings, and plan what a [package leaves out](../../k2-package-deployment/references/target-setup.md). Prefer SmartBox, native Query methods, controls and workflow activities where adequate. Select SQL for required transaction boundaries or relational guarantees. For aggregate trade-offs see [reporting](native-reporting.md). Existing services take precedence.

## Resolve

Use scripts/Resolve-K2Application.ps1 -Design BRIEF.json -Json. It accepts an applicationDesign object or a file containing it. Use nextQuestions as suggestions. Explicitly fill inferred answers to suppress redundant questions. The resolver never grants access or provisions resources. Copy applicationDesign into solution-manifest.json. k2build plan reports pending decisions, dependencies and presentation waves. A deploy or verify requires resolved choices. Older manifests remain supported.

- scope data, component or application. discovery guided or delegated. purpose demo, departmental or production. architecture data, process or case.
- storage auto, smartbox, smartbox-sql, sql or existing. Record atomicWrites, relationalIntegrity and crossObjectReporting if needed. access shared, owner, roles or existing. Choose shared only when warranted.
- Set concurrency shared only for accepted overwrites. Use revision for stale-write rejection, or existing with a verified recordSource. SmartBox with reporting SQL alone cannot enforce transactional revisions. Prefer native portability. Choose definitions-only when external assets cannot be provisioned. If extensions are approved, list them and their target configuration separately.
- process none, simple, tracked, configured or dynamic. Use [stage guidance](stage-composition.md).
- capabilities selects individual functions. Use the [unified examples](gallery.md). Add explicit choices. An empty list suppresses optional defaults.

## Generate and extend

For a full synthetic application first compare the [three complete trial presets](benchmarks.md). The editable register, expense desk and investigation desk each include Forms and independently checked behavior. Reuse one only where its business and access contracts fit. Otherwise compose from individual contracts.

For a partial design or read-only register use PowerShell 7.2+ scripts/New-K2Pattern.ps1 -Brief BRIEF.json -Directory FRESH. The [register](../assets/patterns/register.json) gives a deployable browse demo with a native Query and chart after profile and namespace checks. Pass -EnvironmentName ENV. Use reportGroup for a grouping field or omit it for a single count on a simple register. See [live benchmarks](benchmarks.md) and [native reporting](native-reporting.md). The [expense](../assets/patterns/expenses.json) and [investigation](../assets/patterns/investigations.json) examples generate design drafts. Protected deployments require actual facade or native grant decisions. SQL and existing sources hand off model.json to the relevant skill. Finish every selected capability, child filter, integration and workflow with its specialist. Do not stop at scaffold generation.

Use the [View and wave contract](view-waves.md). Honour scope. Inspect current live artifacts, test with ordinary accounts and review package analysis before claiming portability. Record the installed versions, real evidence, pending decisions and any manual setup.

## Shared register choices

Use [native List and editor options](../../k2-smartforms/references/list-experience.md). In a shared synthetic SmartBox register declare one grouped text column and required fields. With search requested, the generator defaults to a dedicated Find and All records. Set top-level `listExperience` only for additional decisions. For example, `{"field":"Category","presets":["Displays","Furniture"],"tasks":["savedFilters","inline","subform"]}` adds common filters, personal saved searches, quick corrections and a longer contained edit. Include only tasks the business needs. For a single administrative screen choose `"search":"native"` without presets or a separate savedFilters task. Leave editing focused unless `"focus":false` suits simultaneous review. `columns` adds visible fields. Choose `"summaryPaging":true` if a grouping might be large. Keep protected or transactional operations behind their own methods.
