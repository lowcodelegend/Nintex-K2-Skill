# Worklist, tabs and parameterized List search

## Tabs and Worklist

Use `form.tabs` to assign every declared form view to one named tab exactly once. A tab contains either `views` or one `worklist`, never both. Do not combine `tabs` with `options: ["no-tabs"]`.

```json
{
  "name": "EXP.Expense Management",
  "views": ["EXP.Expense Editor", "EXP.Expense List"],
  "tabs": [
    { "name": "Expenses", "views": ["EXP.Expense List"] },
    { "name": "Expense Details", "views": ["EXP.Expense Editor"] },
    {
      "name": "My Tasks",
      "worklist": {
        "processFolder": "EXP.Expenses WFs",
        "rows": 20,
        "refreshIntervalSeconds": 300,
        "showToolbar": true,
        "showFilter": true,
        "showSearch": false,
        "enableSearch": true,
        "height": "445px",
        "openTaskInNewWindow": true,
        "actions": ["viewWorkflow", "sleep", "redirect", "release", "share"]
      }
    }
  ],
  "options": [],
  "listClickTabNavigation": [
    { "sourceView": "EXP.Expense List", "targetTab": "Expense Details" }
  ],
  "behaviors": ["load-form-list-click", "refresh-list-form-submit", "refresh-list-form-load"]
}
```

The CLI validates that the installed environment registers the native `Worklist` control. It generates a grid with Folio, Task Start Date, and Workflow Name columns plus a click rule that opens the selected Worklist item URL. Supported action-menu entries are `viewWorkflow`, `sleep`, `redirect`, `release`, and `share`. Set a zero refresh interval only when automatic refresh should be disabled.

`listClickTabNavigation` is a generic list/detail navigation contract. Each entry names a declared list `sourceView` and a different existing `targetTab`. It requires the `load-form-list-click` behavior. On the source View's `ListClick` rule, the CLI preserves the generated SmartObject `Read` action and appends one native synchronous `Focus` action targeting the destination tab Panel. Verification requires exactly one matching action and proves that it follows the Read. Use it when selecting an item should drill into a details/editor tab—for example, a workflow request list opening `Request Details`. Multiple list views may each target their own tab, but each source view may appear only once.

Tabs must have stable, version-free names. The CLI supports one Worklist tab per form and loads the current K2 user's tasks. Set `processFolder` to the app's workflow folder to show only its tasks. This is the default for an app. Without it the list covers every process. Workflow-specific SmartObjects and fixed users are not configured.

When expected artifacts are omitted, verification defaults to every declared view and form. Verification checks tab order/content, list-click Read-before-tab-focus behavior, native Worklist properties, its click-to-open-task rule, and any resolved common framework's header-first/footer-last placement and titles, initialization bindings, server-load control targets/values/order, and explicit server-rule calls. Runtime routes use `<runtimeBaseUrl>/Runtime/Form/<URL-encoded-form-name>/`; an unauthenticated CLI may verify the route up to the environment's interactive authentication redirect, which is not an interactive Worklist test.

## Search a List method with inputs

Check every required input against the SmartObject method signature. A native Query can expose the same name as both a method parameter and an input property. Map both when native Plan requires them. The current Form-driven List contract binds one `formListParameter` only. Use it with a single stable scoped key or choose a supported multi-input search. For immutable review rows, bind to the selected submitted revision. Verify initial load, selection changes and the no-selection state.

Use a read-only list View for a button-driven collection search. Keep return columns in properties and put the search controls in listSearch.inputs. The CLI adds the toolbar. Search runs on demand by default. For autoLoad, presets, paging and title bars use [native List options](list-experience.md). Omitting listSearch retains the normal automatic List for methods without required inputs.

```json
{
  "name": "TVS.Show Search",
  "type": "list",
  "smartObject": "TVS_Shows",
  "properties": ["ShowId", "Title"],
  "defaultListMethod": "SearchShows",
  "listSearch": {
    "buttonText": "Search",
    "inputs": [
      { "target": "Query", "targetType": "property", "label": "Search shows" }
    ]
  }
}
```

Set targetType to property (the default) for SmartObject input properties or parameter for native method parameters. Use the exact input name from the method contract. For example, a ListCast method that declares ShowId as a numeric method parameter uses `{"target":"ShowId","targetType":"parameter","label":"Show ID"}`. Every binding creates a TextBox. Text, Memo, GUID, Number, AutoNumber and Decimal are supported. Declare one mapping per required input. Optional inputs can be omitted. Give each input a label. Provide buttonText for manual input only. The CLI checks names case-insensitively and writes canonical names.

An input-only property can be absent from the result grid. Explicit List selections in capture.methods fail early. Keep single-record Read methods on capture. Search targets ordinary read-only list Views. Editable lists, content views, custom bodies and cascading dropdowns use separate contracts.

Use SmartObject system names in properties and input targets. A JSSP property such as ShowId can display as Show ID. The verifier follows each native grid result to its primary field and checks FieldName before falling back to Name. Echoed inputs can be omitted from the grid. Empty SelectReturnProperties requires no workaround when K2 supplies the native grid results.
