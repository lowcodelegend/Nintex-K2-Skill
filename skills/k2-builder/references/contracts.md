# Cross-artifact contracts

- [Routing, approvals and workflow shell](workflow-contracts.md)
- [Forms, constraints, states and recovery](presentation-contracts.md)

Apply these contracts before invoking any mutating specialist command.

## Artifact graph

Select the data backend before creating specialist manifests. Ask whether to use native SmartBox or SQL Server whenever the request says only SmartObject/data model. Start with SmartBox. It supports parent and child records, optional or required files, approval matrices, drafts, history, comments, dashboards and single-object reports through native Queries, Forms and workflow.

Choose SQL when the app needs one of these:

- several records saved in one transaction, or enforced foreign keys and unique rules
- joins or reports across objects, or stored procedures
- large volumes, tuning, or direct access by other systems

An approval, a report, an attachment or a line item does not by itself need SQL. Name the requirement that decides it, and tell the user what SmartBox would leave to the app, such as cleaning up after a partly saved parent and its lines.

Use the dependency direction `data storage/SmartObjects in <root>\Data → views → forms → workflow → form integration rules`. SQL adds database objects and a Service Instance before its generated SmartObjects; SmartBox uses the installed native Service Instance. Deploy and verify in that order. Cleanup, when authorized, runs in reverse order.

## Solution namespace

Choose one memorable uppercase code containing exactly three or four letters. Treat `<CODE>.` as the solution namespace and prefix all solution-owned deployable or Designer-visible artifact names consistently. For example, `FIN.ExpenseApproval`, `FIN.Expense Request`, and `FIN.Manager Approval` belong to the same solution.

Derive the code from the business solution name, check it against other applications in the target environment, and keep it stable after the first deployment. Choose a distinct code without interrupting routine generation when the requirement makes one obvious; ask the user only when plausible codes collide or carry materially different business meaning.

Apply it to the solution name, database, Service Instance system/display names, application category leaf, generated SmartObject system names, views, forms, workflows, workflow steps, and workflow-created form states. Make fully qualified SQL object names begin with the code, normally by using the code as the SQL schema (`FIN.Request`, `FIN.RequestSummary`, `FIN.Request_Submit`).

Do not prefix fixed K2-generated `Data`, `Queries`, `Views`, `Forms`, or `Admin` subfolders or ordinary internal vocabulary such as property names, SmartObject method names, task actions, and status values. Name the workflow child category `<prefixed application root leaf> WFs`—for example, `FIN.Expense Approval WFs`. Never call a workflow category `Workflow` or `Workflows`; those generic names interact badly with K2's workflow folder system. K2 may sanitize a Service Instance `<CODE>.` prefix to `<CODE>_` in generated SmartObject system names; treat that as the same namespace and reference the live system name exactly.

Names shared across manifests must resolve to the same K2 artifacts:

- SmartForm view bindings must name SmartObjects declared by the selected data specialist.
- Workflow SmartObject steps and references must use the same request SmartObject and identifier used by the entry form.
- Workflow `smartForms.form` must name a form declared in the SmartForms manifest.
- Every specialist `application.rootCategoryPath` must equal the solution root. Both SmartObject CLIs derive the fixed `<root>\Data` child from that value; do not configure a separate SmartObject root.

## Lookup and administration contract

- Use a lookup table and foreign key for user-selected controlled values. SQL Server checks cannot read lookup rows; keep checks for row-local invariants.
- For a small application, prefer a meaningful code/text foreign key unless surrogate-key normalization is requested. For a complex application, prefer normalized surrogate lookup keys unless a stable code is the intentional domain key.
- Every dropdown binds a target property to a generated lookup SmartObject, parameterless List method, value property, and friendly display property.
- Every editable property ending in `CountryCode` or `CountryId` declares both `lookupControls` and `lookupRequiredProperties`. Prefer a governed enterprise Country SmartObject; otherwise use the reusable ISO 3166-1 catalog bundled with `$k2-sql-smartobjects`. Store the stable code/key, display the friendly name, and never substitute a two-character TextBox.
- Every business-managed lookup declares an Admin form containing CRUD capture and List views under `<root>\Admin`; external masters and fixed workflow/system vocabularies omit Admin UX deliberately.
- Verify the dropdown definition and execute the lookup List method. Browser-test that options load, the displayed label differs from an opaque key where appropriate, and create/update persists the selected value.

## Master-detail contract

Treat any requirement for multiple line items, details, rows, allocations, attachments, or repeated child entries as a one-to-many collection. Name it explicitly in the artifact graph. A complete contract requires all of these:

- SQL master and detail tables with separate primary keys; the master key is generated before children are written.
- A non-null detail foreign key with the exact master-key type, a real SQL foreign key, intentional delete behavior, and a leading index.
- Both generated SQL SmartObjects under `<root>\Data`.
- A capture/item master View, an editable-list detail View, and a Form containing both. Controlled detail values use the shared lookup contract.
- A Form-level create batch: master Create returns its key, then child Create runs once for each `Added` row with that key mapped to the child foreign key.
- A Form-level update batch: child Update for `Changed`, Create for `Added`, and Delete for `Removed` rows.
- No unfiltered child View List initialization. After master Read, a Form-level not-blank condition passes the master key into the child List foreign-key input. Cross-view coordination must never be placed on a View rule.

Declare every relationship in SQL `masterDetails`, the containing SmartForms `form.masterDetail.details`, and solution `policies.masterDetails`; `k2build` rejects any child omitted at a layer. One Form may contain several child tables, and each must independently satisfy the key, persistence, load, lookup, and bypass-control invariants. Keep workflow status and the primary workflow reference on the master unless child-specific processing is an explicit requirement.

The complete-solution UX contract is one Form-level transaction: a capture/item master, native editable-list children, returned master identity, foreign-key transfer for `Added` rows, blank-key-gated and foreign-key-filtered List after Read, coordinated update of `Changed`/`Added`/`Removed` rows, and a success popup after persistence. Do not expose any master Item View button or detail Save/Refresh button that bypasses that transaction; retain child Add/Edit/Delete for staging. Default generated labels to bold and capture label/control widths to 40/60 (20/30/20/30 for four columns). Include disposable tests proving no List call for a blank master, two-row creation, reload isolation between two masters, mixed add/change/remove updates, hidden bypass actions, and both Create/Update feedback paths.

When approval routing depends on a master total derived from details, make the persisted total authoritative and recompute it from saved child rows in the same transaction or a SQL method. Keep it read-only on forms. Never route on a separately editable amount that can diverge from the detail sum.

Choose fields and views per stage. Keep workflow-managed status, audit, identity, and derived values read-only when visible. Split stages into different Forms when actors/security/actions differ materially; otherwise compose stage Views on one Form and use Form-level state/visibility rules. Prefer four-column label/control layouts only for wide screens with short related fields. Put transient rule variables in hidden `tblDebug` Data Labels. Use cascading lookups for dimensional dependencies and Admin forms for application-managed parent/child lookup values.

The verification scenario must create at least two child rows, prove they share the returned parent key, reload only that parent's children, then add/change/remove rows and prove all three item states persisted. Record authenticated browser interaction as errata when it cannot be executed.
