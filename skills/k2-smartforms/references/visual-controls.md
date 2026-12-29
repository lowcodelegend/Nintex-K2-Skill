# Charts, metrics, Web Components and lifecycle

## Native charts

Add `charts` to a dedicated `capture` View. Category and value properties must also be selected in `properties`; a parameterless `defaultListMethod` supplies the chart data. The chart transformer removes the generated source-property rows. Do not declare a companion `list` View unless the customer explicitly requests a sortable/exportable or accessible data alternative; the chart View already owns the governed projection and List call.

```json
"charts": [{
  "name": "chtCasesByStage",
  "title": "Open cases by stage",
  "type": "bar",
  "categoryProperty": "StageLabel",
  "valueProperty": "CaseCount",
  "height": 260,
  "showLegend": false,
  "showLabels": true,
  "emptyState": "No open cases."
}]
```

Supported types are `column`, `bar`, `line`, `area`, `pie`, and `donut`; height must be 180–800 pixels. The live environment must register `GenericChart`. Use a governed aggregate SmartObject projection, not an unbounded transactional List.

## Metric cards

Add `metricCards` to a dedicated `capture` View whose parameterless List method returns exactly one summary row. Each property must also appear in `properties`. The generated View maps the result into responsive read-only Data Labels with concise labels and explanatory tooltips, then removes the generated source-property rows.

```json
"metricCards": [{
  "property": "OpenCaseCount",
  "label": "Open cases",
  "tone": "neutral",
  "explanation": "Cases not in a terminal state."
}, {
  "property": "SLAAtRiskCount",
  "label": "SLA at risk",
  "tone": "warning",
  "explanation": "Open cases approaching or beyond their SLA threshold."
}]
```

Supported tones are `neutral`, `positive`, `warning`, `critical`, and `info`. Tone is semantic metadata for consistent Style Profile treatment; never rely on colour alone to convey status. Keep KPI definitions in a governed SQL view or procedure and document the population, time basis, and threshold behind each value.

## Modern Web Component placement

Add one `webComponents` entry to a `capture` View only after its control package has been registered through `$k2-smartforms-web-components`. The component replaces the entire visible View body; it cannot be combined with charts, metric cards, lifecycle trackers, sections, or help controls. Selected SmartObject properties remain hidden bindings, and the View remains the owner of methods and rules.

```json
"webComponents": [{
  "name": "Northstar Command Palette",
  "controlType": "northstar-command-palette",
  "replaceBody": true,
  "properties": {
    "Value": "",
    "Suggestions": "[]",
    "SearchUrlTemplate": "/Runtime/Runtime/Form/APP.All%20Cases?q={query}",
    "Width": "100%",
    "Height": "48px",
    "TagName": "northstar-command-palette",
    "RuntimeScriptFileNames": "northstar-command-palette-runtime.js",
    "DesigntimeScriptFileNames": "northstar-command-palette-designtime.js",
    "RuntimeStyleFileNames": "northstar-command-palette-runtime.css",
    "DesigntimeStyleFileNames": "northstar-command-palette-designtime.css",
    "Icon": "northstar-command-palette-icon.svg"
  },
  "dataBinding": {
    "property": "Suggestions",
    "method": "List",
    "serverUserScoped": true
  },
  "events": [{
    "name": "Navigate",
    "action": "navigate",
    "sourceProperty": "Value",
    "target": "_self"
  }]
}]
```

`controlType` is the registered lower-case kebab-case custom element tag. `replaceBody` must be true for the bounded component-host View, not for the whole Form. `dataBinding.property` must be a declared component property, `dataBinding.method` must equal the View's `defaultListMethod`, and `serverUserScoped` must be true. The generator places the List execute action inside the owning View's real Init lifecycle rule and binds its result to the component; it must not create a synthetic control-scoped `Initializing` rule. The component receives K2's list-change event object and must consume `itemsChangedEventArgs.NewItems`. The SmartObject method must receive K2's current-user FQN through a server-side system-value mapping; generated component bindings never send caller identity as a method input. Each event creates a View-owned custom event whose supported `navigate` action reads `sourceProperty`; persistence and workflow actions remain native and outside the control.

Use the full tag as the resource filename prefix. K2 can share the shadow style cache across controls by filename. Run the Web Component skill's Designer isolation test before relying on a placement. For a generated service schedule use `Test-K2Runtime.ps1 -Manifest case-forms.json -Code ABC -Journey schedule` to check assets, stylesheet ownership, dimensions and rows without submitting data.

Use `new-smartforms-placement.ps1` from the Web Component skill to derive resource metadata from its source manifest, and keep array fallbacks in the component itself. Verification checks the control type, name, properties, sole-body View placement, list association and initialization rule, event action, stored definition, and Designer authoring-model hydration. Full-page Web Components are not the case-management homepage default.

Set `"reuseExisting": true` on a declared View only when the manifest must compose an already deployed shared View into a new/replaced Form without owning that View's lifecycle. The View must exist before deployment. Deploy, replacement, resume, cleanup, and Forms-only operations preserve it; verification still resolves its stable identity and Form dependency. Keep the declaration's SmartObject/type/properties complete so the manifest remains reviewable. Never use this flag to hide drift in a View the current application actually owns.

## Hidden bound properties

Use `hiddenProperties` on a `capture` or `capture-list` View when a generated method still requires technical/defaulted fields but the user should not see them. Every name must remain selected in `properties`; the CLI preserves its SmartObject field, bound controls, defaults, and method/rule mappings. A capture View removes the property's dedicated layout row. A `capture-list` removes only the property's aligned Header, data Display, Footer, and Edit cells plus its column placement, then redistributes the remaining column widths to 100 percent. The editable-list structural verifier requires exactly one of each template row, equal cell/column counts, aligned visible field placements, and no hidden field placement. Use this for a dedicated initiation View, never to conceal workflow state on a general workspace where operators need context, and never to bypass required user input.

```json
"hiddenProperties": ["CaseId", "Status", "CurrentStageCode", "ConfigurationVersion"]
```

Use `propertyLabels` on task-specific capture Views to replace technical property captions without changing the SmartObject contract, for example `{ "PriorityCode": "Priority", "OwnerFQN": "Owner" }`. Keys must be selected, visible properties and values must be non-empty. Prefer business language; keep database suffixes such as `Code`, `Id`, and `FQN` out of reporter-facing Forms unless they carry necessary meaning.

## Lifecycle trackers

Add `lifecycleTrackers` to a `capture` View and select the current-stage property in `properties`. The CLI transforms that property's generated control into the registered native K2 `Progress` control while preserving its field ID, Read result mapping, method mappings, and any declared default value.

```json
"lifecycleTrackers": [{
  "name": "Case Lifecycle",
  "property": "CurrentStageCode",
  "stages": [
    { "code": "CAPTURE", "label": "Capture" },
    { "code": "INVESTIGATE", "label": "Investigate" },
    { "code": "DECIDE", "label": "Review & Decide" },
    { "code": "CLOSE", "label": "Close & Learn" }
  ]
}]
```

Stage codes must be unique and match the values persisted by the lifecycle model. At least two stages are required. The generated control is read-only and disabled; lifecycle changes must use governed commands rather than direct selection.

## Filter a list from a chart

For fixed categories, pair ChartClick with a Load panel and a DropDown plus Apply or preset buttons. On GetList refresh `{"APP.Items":"Region=ddlRegion"}` or `{"APP.Items":"Region=#North"}` and reset with `{"APP.Items":""}`. For a parameterized List set `formListParameter:"RegionIn"` on the target. Use `method:"List"` and `filterParameter:"RegionIn"` on ChartClick. Omit `fields`. Refresh with `RegionIn=@Region` from a summary list rule or `RegionIn=ddlRegion` from Apply.

Add a Reset button. Match Init and Reset to the Query's all-permitted-rows value, e.g. `RegionIn=#Any` if the Query explicitly accepts Any. Use `RegionIn=#` only for a supported blank. Test reset, keyboard and denials.
