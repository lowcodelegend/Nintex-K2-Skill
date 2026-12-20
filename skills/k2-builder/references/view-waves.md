# Replaceable Views and build waves

Default to a stable native Form shell with independently replaceable business Views. Honour explicit layout requirements. Use one shared header, optional navigation and a summary. Forms coordinate navigation, workflow state, master keys and cross-View events. Views own field layout, local validation and methods. Keep showDebugTables inherited and never trust it for authorization. Use a single protected read where possible.

| Screen | Compose when applicable |
|---|---|
| Home | Personal metrics, tasks, recent records, authorised shortcuts and chart drill-down |
| Browse | Search, scoped results and contextual actions |
| Intake or Edit | Capture, conditional guidance, child editor, save draft and submit |
| Details | Summary, related records, documents, comments and chronological history |
| Task | Protected summary, evidence, decision, reason and workflow actions |
| Administration | Separately protected reference maintenance and configuration |
| Reports | Bounded filters, native metrics and scoped charts |

## Waves

1. Start with wave native. No Style Profile, custom controls or injected scripts. Use native theme, headings, responsive tables, semantic buttons, header unless embedded, validation, lists and a native chart. For a Gantt request, retain the authorized schedule with dates, record and status. Show names only when appropriate. Verify Designer open/edit, Runtime, keyboard, widths, data, direct permission checks and actual task paths. Record evidence before marking nativeVerified.
2. If styleProfile or customCode is requested, set wave style. Use native profile settings for simple colours. Generated CSS/JS uses [packaged assets](../../k2-style-profiles/references/packaged-assets.md) and a reviewed unplaced control. Keep IIS unchanged by default. Recheck affected screens before marking styledVerified. Keep the native baseline available.
3. For requested gantt or other control set wave control after earlier checks. Skip optional styling when unnecessary. Register dependencies before the enhanced View. Test CSS and scripts against unrelated Designer and Runtime pages, accessible fallback, resize, data and events. Re-run native journeys. An explicit advanced request still requires completing this wave. Never imply the fallback satisfies it.

Booleans in applicationDesign are recorded assertions, not automated proof. Preserve per-wave evidence. The qualification runner checks manifest ordering, phase receipts, Designer landing and style isolation, Runtime behavior and inventory. Each Inspect also invokes [the Designer check](../../k2-smartforms/scripts/Test-K2FormDesigner.ps1) on all generated Forms. It verifies the actual layout and Rules editor, embedded View identities, warning markers, exceptions, version stability and checkout state. No Designer save is performed. Exercise any required interactive edit and save separately. Individual specialist commands require the same discipline.

## Change one View

Record source, public properties, inputs, outputs, IDs, events, hidden variables, validation, state rules, methods and parent consumers. Inspect the live version first. Save a backup and compare with the generated baseline. For a compatible replacement use scripts/Update-K2ViewDraft.ps1 ORIGINAL REPLACEMENT_VIEW NEW_FILE with the original name. It creates a sibling draft. It permits layout, labels, presentation hints, reordering and selected chart display options. It rejects changed methods, source fields, validation, chart bindings, control types, role settings, files and new commands. For example use `revisedSubjectHint` in a [protected trial](benchmarks.md) to amend the subject TextBox while keeping its control ID. Verify unnamed layout controls, rule references and manual changes independently. Keep replaceExisting false. Use targeted supported updates, preserve identities and recheck all consumers. A changed contract needs an explicit migration.
