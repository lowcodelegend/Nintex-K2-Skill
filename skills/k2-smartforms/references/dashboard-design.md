# Dashboards, lifecycle and shared frameworks

## Operational charts

For `charts`, use a dedicated capture View. Its parameterless List method returns one authorized row per category with a numeric value. Use a single-source SmartObject Query or a protected projection. Give the chart a short business title, empty state and readable labels. Keep the fields outside the chart as an accessible table of equivalent values. Use columns for comparisons and lines for ordered trends. Test composition charts with few categories, zeros and missing values. Check width, contrast, long titles, localization and refresh on the deployed build.

### Native Dynamic Chart

Use `controlType` on a chart entry. Omit it for `GenericChart`. For one text category and one numeric metric, the CLI also supports the [Dynamic Chart](https://help.nintex.com/en-US/nintexautomation/userguide/current/Content/Create/K2Designer/Controls/DynamicChart/DynamicChart.htm) as a column, bar or line chart. Select it on a capture View. Initialize the data via its View rule. Validate the registered server control, property mappings and real plotted labels.

```json
{"name":"chtTotals","controlType":"DynamicChart","title":"Claim amounts by status (EUR)","type":"column","categoryProperty":"Status","valueProperty":"Amount","height":280,"showLabels":true,"valueDecimals":2,"emptyState":"No amounts available."}
```

`valueDecimals` is optional, 0–4 with visible labels. Test translation, long labels, grouped amounts and empty data. Do not infer a selected category from a click event alone. This builder uses the chart below for interactive filtering. The [spending example](../../k2-builder/assets/records/spending.ps1) supplies four metrics and an equivalent table with no pager because the status vocabulary is bounded.

### Designer compatibility

For both chart controls, retain the primary source. Add one matching Association source per control, with ContextID equal to the control GUID and distinct source and field IDs. Populate with the actual List method and preserve the result target. Check that the numeric field is returned. For a single series omit the unused `DatasourceSeries` property. An empty value can make an embedded Dynamic Chart invalid even when the standalone View and Runtime look correct. Inspect the parent Form layout and Rules, then check the chart and exact values in Runtime.

### From a category to records

Use native `GenericChart` for the selected category on this K2 build. Bind `ChartClick` to a List read. The generator passes the clicked Category property through K2 rules. Provide the same filter from a keyboard-operable summary List with the same reporting SmartObject, method, category and numeric value. Name the summary toolbar clearly, such as “Filter by department”. Keep the chart read-only. Never send a role or identity as a chart input.

```json
{
  "connections":[
    {"source":"APP.Group totals","event":"ListClick","actions":[
      {"view":"APP.Record List","method":"GetList","fields":{"Category":"Category"}},
      {"view":"APP.Record List","clearSearch":"Search property Category"}
    ]},
    {"source":"APP.Record Count","event":"ChartClick","chart":"chtRecordCount","actions":[
      {"view":"APP.Record List","method":"GetList","fields":{"Category":"Category"}},
      {"view":"APP.Record List","clearSearch":"Search property Category"}
    ]}
  ]
}
```

Use `clearSearch` only for an existing textbox on this search path. A protected list can instead use `"filterParameter":"StateIn"` and a matching summary command refresh `"StateIn=@Status"` on a List method. Always apply caller scope before the filter. Replace a stale search when the chart narrows results. Provide Show all. Confirm all records remain reachable after a selection and on the last page.

For [keyboard access](https://help.nintex.com/en-us/k2five/userguide/Current/Content/Create/K2Designer/Controls/RuntimeKeyboardAccessibility.htm), tab through the summary header to its rows, navigate with arrows, then press Space. On the tested build Enter could select without invoking the ListClick filter. Test the rendered column and keyboard action independently, including after a View replacement. Repeat without profile JS. Never infer keyboard support from a clickable SVG.

## Operational metric cards

Use `metricCards` on a dedicated capture View for a small set of decision-relevant summary measures, normally three to six. Back them with a parameterless aggregate SmartObject List that returns exactly one row. The CLI removes the generated source rows and maps the result into responsive read-only cards. Labels must state the measure plainly, and explanations must define the population or threshold well enough that an operator can interpret the number without guessing. Pair each label with its value in reading order. Neutral values inherit the theme. Reserve explicit tones for meaningful exceptions and keep text labels visible.

The CLI checks source and method, label order, display controls and field-to-control mappings. Verify row counts, exact totals, zero and denied states, mobile layout and contrast separately in Runtime.

## Case lifecycle tracker

Use a native `Progress` control for the canonical ordered stage path when the case stores a stable current-stage code. Keep the control read-only: it communicates position and is never a stage picker. Labels may be friendlier than codes, but each item value must exactly match the persisted code so the existing SmartObject Read mapping selects the correct stage. Show exceptional states such as hold, breach, block, skip, and reopen in adjacent semantic status fields and history; a single linear Progress control cannot fully represent branching or repeated stage instances.

## Presentation

K2's named themes—including `Lithium`—are the legacy theme system; the manifest still supplies one as required `FormGenerator` compatibility metadata. Always explicitly write `UseLegacyTheme=false`, regardless of whether the Form uses a custom Style Profile. When no Style Profile is selected, this enables K2's plain modern default theme. Never set `useLegacyTheme=true`. Prefer the durable environment profile's selected default Style Profile when custom styling is wanted unless the solution explicitly overrides it.

## Environment common frameworks

A selected common header or footer is an environment dependency. Initial `k2env` discovery inventories likely framework Views. Confirm which bundle is wanted before binding. Otherwise create one shared project header and omit it only on deliberately embedded screens. Review exact view GUIDs, controls, parameters, user/system events, calls/mappings, instance-title requirements, and first/last placement used by representative forms. Persist the agreed header, optional footer, initialization/server rules, titles, parameter templates, and server-load control transfers outside projects.

`k2forms` adds a framework only when `application.commonHeader` selects it or a Form explicitly sets `useCommonHeader=true`; an environment selection alone never changes a Form. An application selection is inherited by its Forms, but `useCommonHeader=false` removes that dependency and `useCommonFooter=false` permits header-only composition. The same per-Form rule applies to `application.styleProfile` through `useStyleProfile`. It places a selected header in the first view position and a selected footer in the final view position; on tabs the header is on the first tab and footer on the last. An inherited view-rule definition is not an invocation. The CLI creates a Form `Init` call for configured initialization parameters. It creates one Form `ServerPreRender` transfer action containing all configured header-control values and explicitly executes every configured header server rule with `DesignTemplate=ServerRuleExecute`; their relative order comes from the discovered environment contract. Verification checks view order, instance names/titles/collapse settings, target control GUID/type/value, exactly one combined transfer, configured action order, inherited rule definitions, explicit calls by event definition ID, and absence of declined framework instances. `reconcile` removes exact known redundant profile/header/footer bindings and lifecycle actions in place; it never deletes the shared artifacts. Arbitrary additional external form rules remain outside the contract and must be reported as errata.

For example, a header named `Header` may require a blank instance title and a hidden collapse button. Its `ServerPreRender` rule may need to run before transferring Form and application names into two label controls. In that case use one transfer action after the rule and keep any footer last. Follow the live instance and event contract.
