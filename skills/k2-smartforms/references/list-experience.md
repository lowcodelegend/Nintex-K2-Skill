# Native Lists and editors

Start with semantic layout in K2 Modern. Use a shared project header unless embedded. Keep business rules, selection and result mappings native. Lists shared by multiple Forms share their settings. Use separate Views if operators need different tools. Test without any Style Profile, then [style the native controls](../../k2-style-profiles/references/list-controls.md).

## Start from the narrowest useful table

For comparison, keep reference and title first, due date and status last. Rank additional fields in between. Match the projection and View order. Check the rendered order because the broker may supply its own. Keep keys out of sight and authorization on the server. A column hidden by CSS is still downloaded.

- For a native read-only list use `propertyLabels` to shorten headings by field name, e.g. `{"DurationDays":"Days","Caption":"Stage"}`. Keep the property and selection mappings unchanged. Hide technical revisions with `selectionOnly` when needed by the rules. Check the rendered headings, row transfer and narrow layout.
- Keep an action column last, narrow and [right-aligned](form-layout.md#align-buttons-with-an-edge).
- Plan four useful fields at phone width. Substitute equivalent decision fields for another domain. Shorten headings, use unambiguous dates, preserve full identifiers and wrap text. Provide access to every field and record.
- Use [progressive columns](../../k2-style-profiles/references/list-controls.md) for a verified read-only grid. Plain Modern and unknown, editable or dense grids retain their native table. Allow local horizontal scrolling where essential.
- Prefer a compact updates feed for a title, event, reference and date with one Open action. Use cards for an individual decision or a narrative with a clear action. Stack only a handful of fields that read naturally together.
- For every [operational breakdown](dashboard-design.md), keep an equivalent native keyboard filter and Reset. Group short, complete choices by field near search. An optional profile can consolidate these without losing the native fallback. Say whether criteria combine or replace one another.

## Show only useful tools

- Small bounded summary or child list — `"listSettings":{"filtering":false,"paging":false,"multiSelect":false}`. Keep paging on when size is unknown or queries are expensive. Use a required parent key at the service boundary. Never auto-load an unconstrained child collection.
- Everyday work — search a purpose-built method by text or supply preset buttons. Include a clear route back to all permitted results. Native SmartBox properties support equality in the register. Substrings, date ranges, nulls, ordered pagination and caller filtering need an appropriate method. Choose a dedicated projection only after measuring this app.
- A browse-only chart target with no manual search can use `"listSearch":{"autoLoad":true,"inputs":[],"presets":[{"text":"All records","values":{}}]}`. Use only when an initial authorized read without inputs is safe. Required inputs still apply.
- Administration or personal saved searches — `"listSettings":{"filtering":true,"paging":true,"pageSize":10,"multiSelect":false}`. Test with two users. In this CLI the native filter strip includes Quick Search. Worklist search uses its own settings.
- Omit `pageSize` if paging is off. The CLI removes PageSize and FilterDisplay for unchecked settings. Avoid CSS clipping and a fake huge page size. A native page limit can strand records behind a hidden pager. Check beyond one page and cover the tail after a new filter or sort. Temporary simplification still needs a way to every authorized row.

A read-only List View can carry these members. For this example the method exposes an optional Category input.

```json
{
  "listSettings": {"filtering":false,"paging":true,"pageSize":10,"multiSelect":false},
  "listSearch": {
    "buttonText":"Find","autoLoad":true,
    "inputs":[{"target":"Category","label":"Category"}],
    "presets":[{"text":"Displays","values":{"Category":"Displays"}},{"text":"All records","values":{}}]
  }
}
```

Use `presetOnly:true` on an input to omit its textbox. Omit buttonText if all inputs use presets only. Each preset executes a separate native List call and synchronizes visible fields. Required inputs must exist on every path. No initial call unless autoLoad is set. See [method binding](tabs-search.md). A listSettings.toolbarLabel can name a compact List in its toolbar. Keep it short and plain.

## Title bars and task-specific editors

- Use `viewTitles` and `viewSettings` on the Form. A titled panel with `collapsible:false` is a persistent section. Use `collapsible:true, collapsed:true` for optional details. This changes visibility only. Defer expensive reads on first expansion only after measurement. Never collapse a section with no route to reopen it.
- Give a View its own heading or a visible toolbar label, then put its name and reason in `untitledViews`. A blank title plus hidden collapse icon removes the whole title bar. Do this for self-titled charts and the shared app header. Keep `tblDebug` and inherited `showDebugTables`. Never put secrets there.
- Focused edits — load the selected key first, expand Details and collapse the list. Re-expand the list after Save, Create and Delete. Leave an obvious route to create a new record. Here are Form members for a generated matching List and capture pair.

```json
{
  "viewTitles":{"APP.Items":"Records","APP.Edit":"Details"},
  "viewSettings":{"APP.Items":{"collapsible":true},"APP.Edit":{"collapsible":true,"collapsed":true}},
  "behaviors":["load-form-list-click","refresh-list-form-submit","refresh-list-form-load"],
  "connections":[
    {"source":"APP.Items","event":"ListClick","actions":[{"view":"APP.Edit","panel":"expand"},{"view":"APP.Items","panel":"collapse"}]},
    {"source":"APP.Edit","event":"Save","actions":[{"view":"APP.Items","panel":"expand"}]}
  ]
}
```

- Simple rows, including child records — default to native inline editing when fields fit the row. On a standalone `capture-list` use options editable and toolbar, `methods:["GetList","Save"]`, defaultListMethod GetList, read-only key and `listSettings.editOnDoubleClick:true`. Add Create or Delete only if intended. Keep child keys and the current parent key bound and checked on writes. Provide Edit for touch and keyboard. Enter accepts a row, Escape discards, Save persists. Test the first edit after reload and switching parents. Use a transactional method when atomicity is required.
- Rows that need more room — default to a subform for wide records, files or additional validation. Keep the list compact and refresh it after a successful save. For the supported standalone edit pattern, declare a dedicated single-View child Form before its parent. Use Load and Save, the same object, a read-only key, required fields and no pre-fill or shared header. Set `"subformEditor":{"source":"APP.Items","target":"APP.Edit item","key":"RecordId","heading":"Edit item","width":720,"height":540}` on the parent. Use a standalone single-select List with an unparameterized initial read and no competing click rule. Test Save, Cancel, a second open, the child URL and readback. For scoped child lists, verify parent and row keys and direct access independently. Remove the parent before its editor.
- For shared destinations a projectTitle View accepts `projectLinks` mapping short captions to declared standalone Forms. Use a protected role menu where appropriate. Check all target URLs during promotion. Every key, filter and parameter is untrusted. Enforce direct access, row access and workflow rights separately.

See Nintex [List settings](https://help.nintex.com/en-US/nintexautomation/userguide/5.10/Content/Create/Views/ListViewSettings.htm), [View properties](https://help.nintex.com/en-US/nintexautomation/userguide/5.10/Content/Create/Views/ViewProperties.htm), [editable Lists](https://help.nintex.com/en-US/nintexautomation/userguide/5.10/Content/Create/Views/EditableListViews.htm) and [subform sizing](https://help.nintex.com/en-US/nintexautomation/userguide/current/Content/How-Tos/SetWindowSize/HowToUseSetWindowSize.htm).
