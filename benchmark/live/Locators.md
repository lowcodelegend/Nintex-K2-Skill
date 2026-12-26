# locators.json

Tells the browser tests where things are in your application. Use the exact names from your manifests. The values below are examples.

```json
{
  "process": "APP.Expense Claims WFs\\APP.Approve claim",
  "entry": {
    "form": "APP.Home", "tab": "Claims",
    "header": {"txtTitle": "{title}", "txtPurpose": "Client visit"},
    "order": ["btnNew", "header", "lines", "btnSubmit"]
  },
  "lines": {
    "view": "APP.Lines",
    "values": {"Date": "{date}", "Type": "Travel", "Item": "{item}", "Amount": "{amount}"},
    "receipt": "Receipt"
  },
  "reopen": {"form": "APP.Home", "tab": "History", "view": "APP.Submitted"},
  "inbox": {"form": "APP.Home", "tab": "Tasks"},
  "manager": {"form": "APP.Manager", "approve": "btnApprove", "decline": "btnDecline", "lines": "APP.Review lines"},
  "finance": {"form": "APP.Finance", "approve": "btnApprove", "decline": "btnDecline", "lines": "APP.Review lines"},
  "data": {"claim": "APP_Claim", "title": "Title", "status": "Status", "approved": "Approved", "declined": "Declined"}
}
```

- `order` lists what a claimant does for a new claim. Use button names, `header` to fill the header controls and `lines` to add the expense lines. The last entry submits.
- Keep `{title}`, `{date}`, `{item}` and `{amount}` as written. The tests replace them.
- `lines` for an editable list uses column headings in `values` and `receipt`. If lines are entered in separate controls, use control names there and add `"add": "btnAddLine"`.
- `reopen` is the list where a claimant finds a submitted claim by its title.
- `inbox` is the page with the approver's worklist. Leave out `tab` where a Form has none.
- `data` gives the claim SmartObject, its title and status fields, and the final status values.
