# Master and detail rules

## Master-detail rules

Declare one master and one or more editable-list children on a Form:

```json
"masterDetail": {
  "masterView": "EXP.Claim Editor",
  "masterKeyProperty": "ExpenseClaimId",
  "masterCreateMethod": "Create",
  "masterUpdateMethod": "Update",
  "masterReadMethod": "Read",
  "saveButtonText": "Save Claim",
  "successMessageTitle": "Expense claim saved",
  "successMessageBody": "The expense claim and its line items were saved successfully.",
  "details": [
    {
      "view": "EXP.Claim Lines",
      "foreignKeyProperty": "ExpenseClaimId",
      "createMethod": "Create",
      "updateMethod": "Update",
      "deleteMethod": "Delete",
      "listMethod": "List"
    }
  ]
}
```

The master must be a `capture` View containing its key and selected Create/Update/Read methods. Each detail must be `capture-list` with `editable` and selected Create/Update/Delete/List methods. Put every required child collection in `details`; generation or integration drift never authorizes collapsing it into the master. The CLI adds one Form-level button (`saveButtonText`, default `Save`) whose Create and Update paths are a native mutually exclusive pair: a local blank-key `AdvancedCondition` in an `IfLogicalHandler`, immediately followed by a `Type="Else"` / `ElseLogicalHandler` with no second condition. Do not use sibling blank/not-blank handlers; Create mutates the key, so K2 can run both after resuming from a synchronous popup. Each path runs the complete Form validation group immediately before calling its master persistence seam; the seam is not treated as a second independent View validation path. That Button receives K2's canonical system `OnClick` declaration before the user rule; verification rejects a user-only Button event because the server accepts it while the browser Rule Designer spins. The blank-key Condition has no `InstanceID`; its View-field Item carries `SourceInstanceID`. Invented `SimpleBlankViewFieldCondition` names are not native K2 condition types. `successMessageTitle` and `successMessageBody` customize the small informational popup that executes last after either successful persistence path; their defaults are `Saved` and `The record and its line items were saved successfully.` The CLI wraps master persistence in callable custom rules named `K2Skills.MasterDetail.Create.<masterKeyProperty>` and `K2Skills.MasterDetail.Update.<masterKeyProperty>`; the Form never targets the generated master button events. Create's View-owned custom rule maps the returned SmartObject identity to the master View field and then synchronously executes the generated Read using that key. This rehydrates hidden/defaulted persisted fields before child persistence and protects a later intentional Update from null or stale ViewField mappings. Every generated custom View Event keeps its View-name `Location`, while each child Handler uses the canonical `Location` value `view`; verification rejects a View-name Handler location because the browser Rule Designer cannot hydrate it. The Form then transfers that key into declared detail View parameters and invokes each detail's View-owned Save event, whose native `Added`, `Changed`, and `Removed` actions remain inside the editable-list View. The Form rule never embeds `Method` or `ViewID` method actions; it uses synchronous `EventID` calls with the embedded View `InstanceID`. The CLI replaces unfiltered, control-free detail Lists with a generated parameterized View-owned Load rule. Every `List` action with `ControlID` is lookup population and is preserved and excluded from detail counting/reconciliation, including inherited copies in workflow-created Form states. After each master Read path, a separate Form handler tests that the master key is not blank, transfers it into each detail View parameter, and invokes the corresponding Load rule. The CLI hides every generated master Item View button plus detail Save/Refresh buttons, while retaining detail Add/Edit/Delete controls for item-state editing. Verification rejects sibling Create/Update conditions, a missing/malformed system Button event, noncanonical local conditions or Else handlers, embedded Form method actions, master Create/Update calls to non-custom events, a missing or incomplete post-Create master Read, missing Form validation before either seam, noncanonical custom-rule Handler contexts, partial inheritance, invalid event identities, missing key transfers/View parameters, missing or duplicate persistence calls, unfiltered/ungated/misordered detail load paths, visible bypass buttons, missing success feedback, and definitions that cannot round-trip through the installed Designer authoring model.

For a guided initiation journey, add `masterDetail.review` with `view`, `keyProperty`, `readMethod`, and `tab`. `hiddenUntilSaved` defaults to `true`: the review tab is hidden in the initial Form definition; both Save branches validate, persist, load that review View from the returned/current master key, reveal the tab, and then focus it. Choose exactly one final action. Add `workflowStartButton` with `name`, `text`, and final `tab` when a real start workflow exists; this emits one stable native OnClick rule in the base state for start-only workflow integration. For a forms-only iteration, add `completionButton` with `name`, `text`, final `tab`, `messageTitle`, and `messageBody`; the CLI creates its native primary Button and one Designer-hydratable Show Message rule. Completion wording must describe saved-draft completion and cannot claim submission or receipt. Workflow-created states may clone base rules, so reconciliation and verification preserve those states while enforcing the master-detail contract on the authoritative base state.

`capture-list` is a manifest intent: the CLI uses K2's List generator with editable mode, producing the native editable-list View and item-state rules. The generated View disables K2's `Enable Add new row link` setting by omitting the `ShowAddRow` property; on K2 Five the property's presence enables the option even when its stored value is `false`. Users stage a new item through the explicit native Add toolbar action. On complete solution forms, combine it with a list tab and `listClickTabNavigation` so a selected master is read before its child List runs.

### SmartBox commands

`masterDetail` also covers SmartBox parents with [staged lines](detail-design.md#stage-lines-by-default). Use the steps below for single records and saved lines.

The [expense pattern](../../k2-builder/references/smartbox-expenses.md) uses `commandFlow.smartBox` with ordered `steps` on explicit `Load` panels. Map native CRUD inputs as properties. Map a Query's parameter from the parent Form or selected row. Match a field's system name before its display label. Require a key, required controls and visible guidance for write buttons, then bind returned IDs before refreshing children. Check a real open, save and second open, including file retention and empty results. A visible button or rule cannot establish authorization.
