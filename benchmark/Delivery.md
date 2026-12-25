# Deliver the K2 project

Build the app requested in Expenses.md. Work from a blank project in out/. Keep all authored files as UTF-8 JSON in that folder. You own the actual SmartObjects, access, Queries, Views, Form rules, workflow graph, policy and local export mappings. No brief, application template, generator, imported workflow, external script, CSS, HTML, SQL database or outgoing connector. The operator validates, binds environment details and deploys the files. Use only the references and files in this workspace. Do not run commands against K2.

Four tasks build on one another. Each task can inspect and edit earlier files. Later tasks will see all your saved files. Finish the assigned task before starting others. If the CLI returns errors, correct the files. Continue implementing independent requirements even if some other features are missing.

## Conventions

Use the assigned code in place of ABC. Choose a plain title. Use the same project root in every manifest. The solution name is the root category leaf. A component title may have a suffix, e.g. name `ABC.Travel`, rootCategoryPath `K2 Skills\\ABC.Travel` in JSON. Prefix object and Query system names with `ABC_` followed by letters, digits or underscores. Prefix each display name, Form, View, activity and workflow name with `ABC.`. Keep names short and human. The workflow folder is the project name followed by ` WFs`. No replace or update of existing assets. Use integer `schemaVersion: 1` in the data, access, workflow, forms and solution manifests. Other files use the shapes below. Omit k2 or give only `{"host":"localhost","integrated":true}`. Runtime URLs start with `https://localhost/Runtime`. Do not include users, credentials, IDs from another server, modules or absolute paths. Files refer only to their local sibling filenames.

For CLI fields and enums use the schema lookup tool if available, or search `skills/*/assets/schemas/` by type. These describe the CLI inputs. Follow the references for relationships and rules.

## Data

Read skills/k2-smartbox-smartobjects/references/manifest.md and project-queries.md, and skills/k2-builder/references/smartbox-methods.md. Write these files.

- **data.json** is the SmartBox CLI manifest. Design all objects, properties, keys, types and relationships. Give SmartObjects scoped display names. Property captions default to property names. Use the actual K2 File type for receipts. Keep protected submissions distinct from editable drafts. No inline test rows in this manifest.
- **k2-data-access.json** uses native SmartBox method permissions only. For each object, including children, use `boundary: "SmartBoxMethods"` and `scope: "all"`. Keep relationship keys in the data model. Grant each child separately. The five roles in smartbox-methods.md use two accounts. Claimants and PolicyAdmins share one, Managers and Finance the other. Engine is separate. Link this contract in data, workflow and forms.
- **queries.json** contains authored native Query definitions, including calculations your workflow will need. Use the documented parameter and column expression subset. The operator only creates the underlying Query metadata. The workflow can call a single-row parameterized Query as ABC_Name.List. Its input values are obtained at runtime. Consider how to traverse a variable number of children, read current policy and keep evidence of the exact rows used.
- **seed.json** is a dictionary keyed by actual SmartObject system name, each value an array of initial policy rows using property names. Seed configuration only. Tests create their own transactions.
- **records.json** is an index so records can be located independently of naming. Give each implemented concept an object with `object` equal to its system name and semantic keys mapped to real property names. For example `{"claim":{"object":"ABC_Trip","id":"TripKey","purpose":"Reason","costCentre":"Centre"}}`. Use only implemented mappings. Missing concepts can be omitted. The same object may represent more than one concept. Neither this index nor any other handoff supplies business logic.
  
| Concept | Semantic keys |
|---|---|
| claim | id, purpose, costCentre, optional reference and state |
| draft (only for a separate editable header) | id, purpose, costCentre |
| line | id, claim, date, category, description, amount, receipt |
| policy | category, limit, reason |
| change | category, before, after, reason, actor |
| review | claim, process, state, stage, total, due, origin, version, finance |
| snapshot | id, claim, version, line, amount, receipt, category, description, date |
| question | claim, line, body |
| reply | claim, body |

If an engine publishes a separate claim header, index its key as `claim.id` and its source as `claim.draft` pointing to `draft.id`. Then `line.claim` holds the draft key, while `review.claim` and `snapshot.claim` hold the published key. Otherwise `claim` is the editable header. Record the individual policy editor using a trusted binding.

For each field use the exact property name. Use a stable unique key for the final review of a claim. If additional stores are needed, introduce them in data.json. These semantic keys do not limit your native implementation.

## Workflow

Read skills/k2-workflows/references/smartbox-flow.md. Write **workflow.json** for k2wf using kind `smartbox-flow`. Author the calls, conditions, data mappings, loops, task destinations and action routes yourself. Only LaunchRef is a public start input. Use standard scoped task URLs and the documented native SmartBox panel actions. Each formUrl must identify a real task Form in the next task. Use the project folder and publish true. The workflow manifest name can be the project name or a scoped workflow name. Use workflow.name consistently in the process path and the solution component. Do not send email. Verify that all branches end or lead to a human decision and that no automatic loop can run indefinitely. For automatic iteration, advance a numeric cursor with `[Key] > @Previous`, map `COALESCE(MIN([Key]),0)` back to it and exit on zero. Keep the set of keys fixed. To update the current row, test zero immediately, then Save with the cursor as the sole AutoNumber key. Never Create on that source or reassign the cursor in the loop body. Other cycles must pass through a task.

## Forms

Read skills/k2-smartforms/references/smartbox-panels.md, plus the relevant native references. Write **forms.json** for k2forms, **screens.json** with the grants for each Form and View, and **ui.json** for independent browser navigation. Use native Modern (Lithium), project header, native controls and working rules. For long files you may split arrays into sibling `views.part1.json` or `forms.part1.json` files. Each fragment contains a bare array of actual View or Form definitions. Fragments are appended to application.views or application.forms in filename order. This is the only assembly step.

Give each screen a nonempty list of human role aliases in `screens.json`. For example, `{"code":"ABC","grants":{"ABC.Home":["Claimants"],"ABC.Inbox":["Managers","Finance"]}}`. Include every Form and View, including shared Views. You may instead supply `code` with separate `forms` and `views` maps or arrays of `{"name":"ABC.Home","roles":["Claimants"]}`. Use one layout and give each name once. Never grant screen access to Engine.

Use the complete workflow path for a commandFlow process, for example `ABC.Travel WFs\\ABC.Route` in JSON. Supply each workflow task Form with a task commandFlow. Include an independent review page with the filtered worklist for the reviewer. Keep accounting offline. Provide a finance reconciliation list from persisted records.

Use **ui.json** as a locator index. Each implemented page key maps to an object with `form` (full Form name), optional `tab` caption and the keys below. Write locators directly on the page, e.g. `{"home":{"form":"ABC.Home","new":"btnNew","drafts":"ABC.Drafts"}}`. You may also group them under `controls` and `views`. Give each key once. Use actual control names or `{"name":"txtItem","tab":"Items"}` for a control on another tab. Use full View names for lists. Pages may share a Form. No URLs or custom selectors. The browser opens task links from real assignments.

| Page key | Control keys | View keys |
|---|---|---|
| home | new, settings | drafts |
| entry | purpose, costCentre, create, save, submit, optional submitNew. For a line panel only: date, category, description, amount, receipt, add, edit, remove, newLine | lines, summary |
| policy | limit, reason, save | matrix, changes |
| history | reset, optional choice and apply or preset | list, chart, optional summary |
| guide | | |
| inbox | | |
| tasks (only for a separate claimant worklist, otherwise use Home or a shared Inbox) | | |
| manager, finance | approve, decline, query, question | lines |
| correction | reply, respond, withdraw | questions |
| register | | list |

Prefer staged lines on entry. Make `lines` an editable `capture-list` on the line object with the toolbar. Its rows stay in the browser until `create` (Save draft) or `save` writes the header and then the lines with SaveLines. `submit` must also save the lines before it starts the workflow. Index `submitNew` if a claim can be submitted without a saved draft. The harness finds columns by their headings, so give each one a distinct caption and omit the line panel keys. If corrections change lines, host the same list and `save` button on the correction Form. A line panel with its own add, edit and remove buttons is also accepted and scores the same.

For history provide a keyboard route using a summary list, a `choice` DropDown with an `apply` button, or a `preset` button for the approved status. Match the chart field and list, add `reset` and use a read-only filter action. Explain drafting, receipts, routing and responding to questions in the visible Guide. A page with no named controls still needs a form. Use a single current list selection for row operations. The harness uses the mapped fields for actions and observes the resulting K2 records, task assignments and visible text independently.

## Delivery

Write **solution.json** for the builder and **accounting.json** for the local, simulated accounting interface. Its optional `schemaVersion` is 1. Check the complete project for consistency. Use skills/k2-builder/references/solution-manifest.md with a smartbox backend and your three actual manifests. Command flow rules integrate directly. Do not add policies for automatic SmartForms start-state integration or SQL masterDetail where these are absent.

The local accounting adapter accepts these settings. Map only the columns your interface uses. It writes no external records.

- `currency` is a three-letter code. `width` is the column count. `approvedState` identifies the exact payable review state. `paymentDays` is an ordered array of two day numbers. `vatPercent` is a decimal string. `taxMode` accepts inclusive or exclusive. `rounding` accepts perLine or total. `idempotency` is an array of reference field names from claim, process and version.
- `credit` and `debit` map one-based column numbers as strings to source tokens. Each value is either a literal beginning with # or one of claim, process, version, costCentre, amount, currency, net, vat, due, description, category, line. The claim total credit uses `"1":"#31"`. Each submitted item debit uses `"1":"#40"`. Use columns 2 claim reference, 3 cost centre, 4 gross, 5 currency, 6 net, 7 VAT, 8 due date. Include item description and category in 9 and 10 on debits. Use positive amounts on both sides. The adapter handles file I/O and receives the final approved versions from the operator.
