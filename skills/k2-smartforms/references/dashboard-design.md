# Dashboards, lifecycle and shared frameworks

## Operational charts

For `charts`, use a dedicated capture View. Its parameterless List method returns one authorized row per category with a numeric value. Use a single-source SmartObject Query or a protected projection. Give the chart a short business title, empty state and readable labels. Keep the fields outside the chart as an accessible table of equivalent values. Use columns for comparisons and lines for ordered trends. Test composition charts with few categories, zeros and missing values. Check width, contrast, long titles, localization and refresh on the deployed build.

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

Use `metricCards` on a dedicated capture View for a small set of decision-relevant summary measures, normally three to six. Back them with a parameterless aggregate SmartObject List that returns exactly one row. The CLI removes the generated source rows and maps the result into responsive read-only cards. Labels must state the measure plainly, and explanations must define the population or threshold well enough that an operator can interpret the number without guessing. Order cards from overall workload through risk and exception measures, use semantic tones consistently, and provide text labels so colour is never the only signal.

Metric-card verification proves the labels, read-only value controls, result mappings, generated-source-row removal, and responsive card layout. It does not prove typography, contrast, or comprehension; include those in authenticated Runtime visual acceptance.

## Case lifecycle tracker

Use a native `Progress` control for the canonical ordered stage path when the case stores a stable current-stage code. Keep the control read-only: it communicates position and is never a stage picker. Labels may be friendlier than codes, but each item value must exactly match the persisted code so the existing SmartObject Read mapping selects the correct stage. Show exceptional states such as hold, breach, block, skip, and reopen in adjacent semantic status fields and history; a single linear Progress control cannot fully represent branching or repeated stage instances.

## Presentation

K2's named themes—including `Lithium`—are the legacy theme system; the manifest still supplies one as required `FormGenerator` compatibility metadata. Always explicitly write `UseLegacyTheme=false`, regardless of whether the Form uses a custom Style Profile. When no Style Profile is selected, this enables K2's plain modern default theme. Never set `useLegacyTheme=true`. Prefer the durable environment profile's selected default Style Profile when custom styling is wanted unless the solution explicitly overrides it.

## Environment common frameworks

Treat shared header/footer views as an available environment contract, not copied solution artifacts or automatic decoration. Initial `k2env` discovery inventories likely framework views. Inspect `psf` first and ask about any discovered PSF bundle, but never assume it exists or is wanted. Review exact view GUIDs, controls, parameters, user/system events, calls/mappings, instance-title requirements, and first/last placement used by representative forms. Persist the agreed header, optional footer, initialization/server rules, titles, parameter templates, and server-load control transfers outside projects.

`k2forms` adds a framework only when `application.commonHeader` selects it or a Form explicitly sets `useCommonHeader=true`; an environment selection alone never changes a Form. An application selection is inherited by its Forms, but `useCommonHeader=false` removes that dependency and `useCommonFooter=false` permits header-only composition. The same per-Form rule applies to `application.styleProfile` through `useStyleProfile`. It places a selected header in the first view position and a selected footer in the final view position; on tabs the header is on the first tab and footer on the last. An inherited view-rule definition is not an invocation. The CLI creates a Form `Init` call for configured initialization parameters. It creates one Form `ServerPreRender` transfer action containing all configured header-control values and explicitly executes every configured header server rule with `DesignTemplate=ServerRuleExecute`; their relative order comes from the discovered environment contract. Verification checks view order, instance names/titles/collapse settings, target control GUID/type/value, exactly one combined transfer, configured action order, inherited rule definitions, explicit calls by event definition ID, and absence of declined framework instances. `reconcile` removes exact known redundant profile/header/footer bindings and lifecycle actions in place; it never deletes the shared artifacts. Arbitrary additional external form rules remain outside the contract and must be reported as errata.

The discovered PSF convention uses `PSF.FrameworkHeader` plus `PSF.FrameworkFooter` and Style Profile `PSF UX v1`. When selected, the header instance name is exactly `Header`, its visible title is blank, and it is non-collapsible. Form server load first calls header `ServerPreRender`, then one transfer action sets the form name on `Main Header Data Label` and application name on `Sub Header Data Label`; those values are not header parameters. The footer remains last. Apply this only after live discovery and user selection.
