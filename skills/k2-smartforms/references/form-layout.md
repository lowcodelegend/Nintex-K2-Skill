# View titles, capture properties and layout

## Design the page around its main job

Start with native Modern and check the rendered page before styling. Use one visible app identity and a short page title when it adds context. Check the actual header, View instance titles and labels together. On a role landing page, put the primary action next to the list it acts on. Open a draft from its row or keep the selected row next to its action. When a list is empty or has no selection, give the user a next step and disable actions that need a record.

Verify the primary action from the signed-in role landing page. Click the real control and confirm the expected Form and its first usable field. Opening the destination directly verifies access and rendering. Test the click separately because the navigation rule can fail even when both Forms load.

Keep the selected record's reference and summary visible during edits. Favor one clear primary action for the current state. Put row actions on the row or inside a focused editor. Open the question or cancellation reason when that action is selected. Pick inline editing for short repeated changes and a subform for contained work with more fields or files. Keep technical keys in bindings and show business references. Check the long labels, empty state and action placement on desktop and phone.

For charts that filter records, keep the chart, filter indicator, results and reset close together. If the results are on another tab, deliberately navigate and show what changed. Give a worklist a short visible title such as Tasks. Where the native empty message is generic, add brief page-level guidance about whose tasks appear there and where users can find completed work.

## Align buttons with an edge

A button at the left of a right-hand column starts in the middle of the page and lines up with nothing. Give every button an edge.

- In a row with several cells, right-align a button in the last cell so it ends at the panel's right edge. `commandPanel` does this for the last cell. Set the native cell alignment yourself on any other table.
- Put Back or Cancel in the first cell, left-aligned, and the main action in the last cell. Avoid a button in a middle cell.
- Put a lone button in its own one-cell row, left-aligned under the fields it acts on.
- In a list, make the action column the last one, only as wide as its button, and right-align its heading and cells.

Check at 1440 and 390 pixels. Every button should share an edge with the fields, the table or the panel.

## Parent keys and summaries

Keep child actions in the child list or its editor. Start with native inline editing when the row fits comfortably. Use a subform when fields, attachments or validation need a larger editor. Give a persistent item editor above or below the list a specific reason, such as a split workspace where the user must compare details while browsing other rows.

[Stage lines by default](detail-design.md#stage-lines-by-default). For an editor on lines that are already saved, bind the child List and writes to the same parent key returned by Create or Load. Use the selected child key for Save and Delete. Give the first child read a safe no-match value until a parent is available. A parameterized summary displayed as a List can refresh with the same parent key. Ordinary capture Views need a Load step. Chart Views use `chart:<name>` in refresh.

## Form view titles

Every view added to a form receives a K2 view-instance title. The default is the declared view name. Use `viewTitles` for friendlier visible labels:

```json
{
  "name": "EXP.Expense Management",
  "views": ["EXP.Expense Editor", "EXP.Expense List"],
  "viewTitles": {
    "EXP.Expense Editor": "Expense Details",
    "EXP.Expense List": "Expenses"
  }
}
```

If a deliberate layout should have no title, use `untitledViews` and provide the reason as its value. A view cannot appear in both maps.

```json
{
  "untitledViews": {
    "EXP.Inline Summary": "The surrounding summary card already provides the same heading."
  }
}
```

Blank `viewTitles` values are invalid. Deployment writes the `Title` property on the view's AreaItem control, and verification checks every effective title or explicit suppression.

For capture and capture-list views, `properties` must contain every required input property reported by every method in `methods`. The `all-properties` option also satisfies this check. A detail foreign key supplied by `form.masterDetail` is the supported exception. SQL column defaults are not treated as SmartObject input defaults.

Supported view types are `capture`, `list`, `content`, and `capture-list`. Supported options are `display-controls`, `all-properties`, `all-methods`, `labels-left`, `colon-labels`, `toolbar`, and `editable`. Editable types require `editable`.

`readOnlyProperties` names selected capture/capture-list properties whose controls remain visible with K2 `IsReadOnly=true`. Use it for generated keys, workflow status, audit timestamps/users, and calculated values. It does not supply required method inputs.

`defaultValues` maps selected non-lookup capture/capture-list properties to literal initial values and literal SmartObject Create-rule parameters. Use it when a Create input is intentionally system-managed, such as `{ "Status": "Draft", "PreferredLanguageCode": "en" }`; normally also put that property in `hiddenProperties`. The literal rule mapping is authoritative—the save does not depend on a hidden control or SQL default. The CLI rejects a required read-only Create input without this mapping or a `form.masterDetail` foreign-key supply. Keep lookup/user-selectable values editable and never put secrets in defaults.

`layoutColumns` defaults to `2`. Capture Views use K2 label-above mode, a native Table with `IsResponsive=true`, two 50% field cells, and bold colon-suffixed Labels stacked above their controls. TextArea and File rows span both columns, section boundaries restart pairing, and hiding one field preserves its adjacent cell. `colon-labels` is added automatically for capture Views.

Native `Label` controls generated on Views and Forms have `WrapText=true` by default. This applies to field captions, section headings and explanatory labels without a manifest option or custom styling. The stored Boolean property includes `DisplayValue`, `NameValue`, and `Value`, all `true`. Existing deployed definitions are not silently mutated by upgrading the CLI; regenerate or use guarded `repair-view` after a disposable proof when applying the new default to an owned View.

For an explicit dense-desktop exception, set `layoutColumns: 4` with `labels-left`; the CLI normalizes this to 20/30/20/30 label/control pairs. `labels-left` with `layoutColumns: 2` retains a deliberate 40/60 single-field row. Omit `labels-left` for the default.
