# SmartForms deployment manifest

- [Charts, metrics, Web Components and lifecycle](visual-controls.md)
- [Field and application settings](fields.md)
- [Lookup controls and dependencies](lookups.md)
- [View titles, capture properties and layout](form-layout.md)
- [Item validation, sections, help and hidden variables](validation.md)
- [Master and detail rules](master-detail.md)
- [Guided journeys](journey.md)
- [Worklist, tabs and parameterized List search](tabs-search.md)

## Example

```json
{
  "name": "Expense CRUD UX",
  "k2": {
    "host": "localhost",
    "port": 5555,
    "integrated": true,
    "securityLabel": "K2"
  },
  "application": {
    "rootCategoryPath": "K2 Skills\\Expense",
    "theme": "Lithium",
    "replaceExisting": false,
    "checkIn": true,
    "views": [
      {
        "name": "Expense Editor",
        "smartObject": "ExpenseSql_app_Expense",
        "type": "capture",
        "properties": ["ExpenseId", "Title", "Amount", "Status"],
        "readOnlyProperties": ["ExpenseId", "Status"],
        "defaultValues": { "Status": "Draft" },
        "hiddenVariables": [{ "name": "dlbMode", "dataType": "Text", "defaultValue": "Create" }],
        "methods": ["Create", "Read", "Update", "Delete"],
        "options": ["editable", "toolbar"]
      },
      {
        "name": "Expense List",
        "smartObject": "ExpenseSql_app_Expense",
        "type": "list",
        "properties": ["ExpenseId", "Title", "Amount", "Status"],
        "methods": [],
        "defaultListMethod": "List",
        "options": ["toolbar"]
      }
    ],
    "forms": [
      {
        "name": "Expense Management",
        "useLegacyTheme": false,
        "useStyleProfile": false,
        "useCommonHeader": false,
        "useCommonFooter": false,
        "views": ["Expense Editor", "Expense List"],
        "options": ["no-tabs"],
        "behaviors": ["load-form-list-click", "refresh-list-form-submit", "refresh-list-form-load"]
      }
    ]
  },
  "verification": {
    "expectedViews": ["Expense Editor", "Expense List"],
    "expectedForms": ["Expense Management"],
    "smokeTestRuntime": true,
    "runtimeBaseUrl": "https://k2.example.test/Runtime"
  }
}
```
