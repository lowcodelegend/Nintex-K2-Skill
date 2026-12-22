# Solution manifest

The [solution manifest](../assets/schemas/k2build.schema.json) links the component manifests. Its name matches the leaf of the project root. Keep each component inside that root. Check [access](../assets/schemas/data-access.schema.json) and [Queries](../assets/schemas/queries.schema.json) separately.

```json
{
  "schemaVersion": 1,
  "shortCode": "EXP",
  "name": "EXP.Expense Approval",
  "application": {
    "rootCategoryPath": "K2 Skills\\EXP.Expense Approval"
  },
  "components": {
    "smartObjects": {
      "backend": "sql",
      "manifest": "manifest.json"
    },
    "forms": {
      "manifest": "smartforms-manifest.json",
      "dependsOn": ["smartObjects"]
    },
    "workflows": [
      {
        "name": "EXP.Expense Approval",
        "manifest": "workflow-manifest.json",
        "dependsOn": ["smartObjects", "forms"]
      }
    ]
  },
  "policies": {
    "dataModelComplexity": "small",
    "versionFreeNames": true,
    "modernForms": true,
    "masterDetails": [
      {
        "name": "EXP.Claim Lines",
        "masterSmartObject": "EXP_ExpenseSql_EXP_ExpenseClaim",
        "masterKey": "ExpenseClaimId",
        "detailSmartObject": "EXP_ExpenseSql_EXP_ExpenseLine",
        "detailKey": "ExpenseLineId",
        "foreignKey": "ExpenseClaimId",
        "form": "EXP.Expense Request",
        "masterView": "EXP.Claim Editor",
        "detailView": "EXP.Claim Lines"
      }
    ],
    "workflowEntries": [
      {
        "workflow": "EXP.Expense Approval",
        "form": "EXP.Expense Request",
        "formOwnership": "dedicated",
        "startStateDefault": "auto"
      }
    ]
  },
  "verification": {
    "runtimeBaseUrl": "https://k2.example.test/Runtime",
    "scenarios": [
      {
        "name": "Submit and approve an expense",
        "entryForm": "EXP.Expense Request",
        "steps": [
          "open the ordinary form URL without a state query parameter",
          "create a valid request",
          "prove the request row was saved",
          "prove a workflow instance started for the request identifier",
          "prove the expected participant received the task",
          "approve the task",
          "prove the request status became Approved"
        ]
      }
    ]
  }
}
```

## Fields

- `schemaVersion` must be `1`.
- `shortCode` is required and contains exactly three or four uppercase letters. Check and reserve it with `k2env` in the target environment before generating artifacts; validation of its shape does not by itself prove uniqueness.
- `name` is a human-readable solution name prefixed with `<shortCode>.`. Do not add a release number.
- `application.rootCategoryPath` is the shared K2 application root. Every selected specialist manifest must match it. Both SmartObject specialists derive `<root>\Data`; SmartForms derives ordinary `<root>\Views`/`Forms` and administrative `<root>\Admin\Views`/`Forms`. The root may sit under any parent category, for example one per portfolio (`DEMO - Sales Navigator\\EXP.Expense Approval`); `K2 Skills` is only the default. Its last part must stay `CODE.Title`. When moving a deployed app, re-parent its category through the Categories API and change every manifest before redeploying.
- The category leaf and all solution-owned artifact names in referenced manifests must use the same `<shortCode>.` prefix. Fully qualified SQL objects normally satisfy this by using the short code as their schema.
- `components.smartObjects.backend` is required and is `sql` or `smartbox`. Ask the user when the requirement has not selected one; do not infer a backend from the word SmartObject.
- `components.smartObjects.manifest` points to the matching `$k2-sql-smartobjects` or `$k2-smartbox-smartobjects` manifest.
- `components.forms.manifest` points to a `$k2-smartforms` manifest.
- `components.workflows` is an array of named `$k2-workflows` manifests.
- Each referenced workflow manifest must set `application.workflowCategoryName` to `<application root leaf> WFs` (for example, `EXP.Expense Approval WFs`). Generic `Workflow` or `Workflows` category names are invalid.
- Manifest paths are relative to the solution manifest.
- `dependsOn` makes deployment order explicit. Forms normally depend on SmartObjects; SmartForms-integrated workflows normally depend on both.
- `policies.dataModelComplexity` is required: use `small` to default lookups to stable code/text foreign keys, or `complex` to default them to normalized surrogate keys. Explicit per-lookup requirements may override that default.
- Country references are not an overrideable free-text choice: every editable `*CountryCode` or `*CountryId` must use a declared required lookup. Reuse a governed enterprise source; the bundled ISO catalog is available only with the SQL backend.
- `policies.versionFreeNames` and `policies.modernForms` should normally remain true.
- Approval matrices require the SQL backend and live in the referenced SmartObjects manifest's root `approvalMatrices` array. The builder validates their namespace, requires Admin maintenance UX in the referenced Forms manifest, validates workflow matrix codes/dimension inputs, and previews stages/rule counts. Routing destinations must be explicit; `$designer` is resolved only when deliberately declared.
- Form-facing database invariants live in the referenced SmartObjects manifest's root `formConstraints` array. For every matching editable SmartForms View property, the builder requires exactly one `validations` entry with the same required, length, range, format/pattern, and must-be-true semantics; named checks link through SQL `sourceConstraints` and View `sourceConstraint`.
- `policies.masterDetails` makes each one-to-many relationship a cross-layer requirement. Every item must match one SQL `masterDetails` relationship by name and one SmartForms `form.masterDetail.details` child by Form, keys, and Views. Every declared Form child must have exactly one policy item, including when several child tables share a master Form. The named View SmartObjects must match `masterSmartObject` and `detailSmartObject`; incomplete cross-layer models are rejected.
- Each `workflowEntries` item binds a workflow, a generated form, and the entry-state decision.
- `formOwnership` is `dedicated` when the form belongs to this workflow solution, or `shared` when independently owned behavior must be preserved.
- `startStateDefault` accepts `auto`, `true`, or `false`. Use strings so intent is reviewable across JSON tooling.
- `verification.scenarios` describes observable business outcomes, not merely API calls.

## Entry-state resolution

| Form ownership | Value | Resolution |
|---|---|---|
| `dedicated` | `auto` | Start state is default. |
| `dedicated` | `true` | Start state is default. |
| `dedicated` | `false` | Allowed only with a documented alternate entry route. |
| `shared` | `auto` | Invalid; require an explicit decision. |
| `shared` | `true` | Change the shared form default intentionally and verify all consumers. |
| `shared` | `false` | Preserve its current default; use a state-specific link or a dedicated entry form. |

The workflow specialist manifest must agree with the resolved value in `workflow.smartForms.makeStartStateDefault`. Resolve mismatches before deployment.
