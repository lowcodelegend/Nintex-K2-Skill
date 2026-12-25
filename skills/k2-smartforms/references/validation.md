# Item validation, sections, help and hidden variables

Use these Item View contracts:

```json
"singleLineProperties": ["ContactName", "TelephoneNumber"],
"requiredProperties": ["FullName", "EmailAddress", "ReportSummary", "NDAAccepted"],
"lookupRequiredProperties": ["ResidenceCountryCode", "EvidenceTypeCode"],
"validationMethods": ["Create", "Update"],
"validations": [
  {
    "property": "EmailAddress",
    "required": true,
    "minLength": 6,
    "maxLength": 120,
    "format": "email",
    "message": "Enter a valid email address."
  },
  {
    "property": "ReportSummary",
    "required": true,
    "minLength": 20,
    "maxLength": 2000,
    "message": "Enter at least 20 characters."
  },
  {
    "property": "NDAAccepted",
    "required": true,
    "mustBeTrue": true,
    "message": "Accept the NDA before continuing.",
    "sourceConstraint": "CK_Submission_NDAAccepted"
  }
],
"sections": [
  { "title": "Your details", "properties": ["FullName", "EmailAddress", "TelephoneNumber"] },
  { "title": "Report", "properties": ["ReportSummary", "NDAAccepted"] }
],
"help": [{
  "property": "NDAAccepted",
  "linkText": "Read the NDA",
  "title": "Non-disclosure agreement",
  "body": "Insert the approved NDA wording here."
}]
```

For a File column in an editable list add `allowedTypes` (e.g. `"txt,pdf,png"`) with `maxFileKiB` (e.g. 512). Add `required:true` only if every line needs a file.

Properties containing `Email` automatically use TextBox. `singleLineProperties` is the explicit override for other Memo-mapped strings. `sections` must contain every visible property exactly once and in `properties` order. `requiredProperties` must be visible, editable, and user-supplied; `validations[].required=true` also adds the property to that contract.

`validations` supports `required`, `minLength`, `maxLength`, `format` (`email`, `phone`, `url`, or `guid`), custom JavaScript-compatible `pattern`, `minimum`, `maximum`, `exclusiveMinimum`, `exclusiveMaximum`, `mustBeTrue`, `message`, `example`, and traceability-only `sourceConstraint`. Text `maxLength` becomes native K2 `MaxLength`; min/format/pattern combinations become a solution-owned K2 Validation Pattern; numeric and must-be-true checks become native K2 validation-group `<Conditions>` expressions with Number/Boolean operands. Optional numeric ranges explicitly allow blank values before applying their bound. A message is mandatory for min-length, numeric, format/pattern, and must-be-true constraints. Also declare an explicit message for required and maximum-length validation wherever the target K2 control exposes `ValidationMessage`, so Runtime behavior does not depend on a generic localization string. The CLI verifies the stored control properties, pattern identity, group members/conditions, and validation immediately before persistence. It owns and cleans up the generated Validation Patterns by their deterministic names.

Editable lists validate Added and Changed rows before native AcceptItem while the editor is visible. Keep ItemState on batch Execute only. Test invalid input, then add and edit a valid row, save, reopen and compare stored values. A success popup alone cannot prove persistence.

For single records, validation runs before selected `Create`, `Update`, `Save`, and `Submit` methods. Set `validationMethods` to the exact selected mutating methods when an application uses other names. `lookupRequiredProperties` makes a missing `lookupControls` binding a manifest error. `help` creates a native Button and valid `OnClick` popup rule; K2 Hyperlink does not support `OnClick`.

`hiddenVariables` adds named Data Label controls inside a hidden `tblDebug` table:

```json
"hiddenVariables": [
  { "name": "dlbMode", "dataType": "Text", "defaultValue": "Create" },
  { "name": "dlbValidationStatus", "dataType": "Boolean" }
]
```

These controls are transient rule variables, not persisted data or a place for secrets.

Supported form options are `no-tabs`. Supported behaviors are `load-form-list-click`, `refresh-list-form-submit`, and `refresh-list-form-load`.
