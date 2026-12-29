# Lookup controls and dependencies

## Lookup sources and controls

Declare each reusable lookup source once under `application.lookups`, then bind target properties in capture views:

```json
{
  "lookups": [
    {
      "name": "Expense Category",
      "smartObject": "EXP_ExpenseSql_EXP_ExpenseCategory",
      "method": "List",
      "valueProperty": "CategoryCode",
      "displayProperty": "CategoryName",
      "adminForm": "EXP.Expense Category Administration"
    }
  ],
  "views": [
    {
      "name": "EXP.Expense Editor",
      "type": "capture",
      "properties": ["ExpenseId", "CategoryCode", "Title"],
      "lookupControls": [
        { "property": "CategoryCode", "lookup": "Expense Category", "allowEmptySelection": false }
      ]
    }
  ]
}
```

On a command panel use the same `lookups` entry through a [DropDown with `lookup`](smartbox-panels.md) instead of `lookupControls`.

The lookup method must be a parameterless SmartObject List method. The target property and lookup `valueProperty` must have compatible K2 types (`Number`/`Autonumber` and `Guid`/`AutoGuid` are compatible pairs). `displayProperty` supplies the dropdown label.

An editable property ending in `CountryCode` or `CountryId` is always a governed lookup. Declare it in both `lookupControls` and `lookupRequiredProperties`; a free-text country reference is rejected. Reuse a governed enterprise Country SmartObject when available, or use the reusable ISO 3166-1 country catalog supplied by `$k2-sql-smartobjects`.

For every binding the CLI writes `OriginalProperty`, rewrites any generated lookup population action, and requires exactly one View `Init` `List` action whose result targets the dropdown control. This applies when FormGenerator originally emitted either a TextBox or a foreign-key dropdown; control datasource properties without the matching action fail verification. Keep target-column `minLength`, `maxLength`, `pattern`, or `format` contracts in `validations` even though the property becomes a DropDown. The CLI evaluates every returned lookup value against those declarations, rejects a violating domain, and does not write TextBox-only `MaxLength` or Validation Pattern properties onto the DropDown. It rejects lookup domains above 10,000 rows because it cannot prove them completely through this seam.

For cascading dropdowns, declare both parent and child controls and add the join contract to the child:

```json
"lookupControls": [
  { "property": "CountryId", "lookup": "Country" },
  {
    "property": "CityId",
    "lookup": "City",
    "cascade": {
      "parentProperty": "CountryId",
      "parentJoinProperty": "CountryId",
      "childJoinProperty": "CountryId"
    }
  }
]
```

`parentProperty` names another property/control on the same View. `parentJoinProperty` must exist on the parent lookup SmartObject and `childJoinProperty` on the child lookup SmartObject. The CLI emits and verifies K2 `ParentControl`, `ParentJoinProperty`, and `ChildJoinProperty` metadata. Use a purpose-built lookup SmartObject when the required filter or projection is more complex than this equality join.

`adminForm` is optional because external masters and fixed workflow vocabularies may not be application-administered. When present, it must reference a form with `area: "admin"` that contains CRUD capture and List views over the lookup SmartObject. Business-managed lookups should declare it by default.

Native SmartBox capture methods are `Create`, `Load`, `Save`, and `Delete`; select `GetList` for list Views. Admin CRUD validation accepts `Save` as the native alternative to SQL `Update`. Generated AutoGuid/AutoNumber DataLabels are intrinsically read-only and can be declared in `readOnlyProperties`; friendly SmartBox captions do not need to be renamed to technical property names.

Set `area` on each view/form to `application` (the default) or `admin`. Admin artifacts deploy below `<root>\Admin`, while ordinary artifacts remain in the standard `Views` and `Forms` folders.

Each form's optional `useLegacyTheme` defaults to `false`. Always keep it `false`, including when `application.styleProfile` is omitted; the CLI writes the K2 `UseLegacyTheme` property explicitly and verifies it after deployment, enabling K2's plain modern default theme when no custom Style Profile is selected. Never set it to `true`.

Each newly generated Form also gets a test-only bottom `Pre-fill` button by default. It derives dummy values from control types, lookup samples, and `validations`; use `validations[].example` when a custom pattern cannot be synthesized. Values must satisfy declared length and format contracts before transfer. The helper never truncates generated text; an impossible format/length combination remains manual and is reported in the warning. The CLI emits an `ERRATA test-only Pre-fill` warning while it is enabled. Before production, explicitly disable and remove it through regeneration:

```json
"preFill": {
  "enabled": false,
  "disabledReason": "Removed after authenticated test acceptance and before production go-live."
}
```

When `enabled` is false, `disabledReason` is mandatory and verification rejects any retained Pre-fill control or rule. Omitting `preFill` keeps generation and verification enabled by default. Existing Forms created before this contract must therefore be regenerated with the helper for continued testing or declare the production opt-out explicitly. File uploads, cascading/empty lookups, unsupported controls, and custom patterns without a valid example remain manual and are counted in the button warning.

On a Form with `guidedJourney`, generation and verification place the helper at the bottom of the first physical journey screen. On a non-guided Form it remains at the bottom of the last visible panel. Its containing K2 Table Cell receives native left alignment implicitly; there is no manifest alignment field.

For actual parent-change filtering use [native rules](native-rules.md) and the [quotation example](../assets/quotation/quote-forms.json).
