# Staged lines in commandFlow

Make the list a `capture-list` without its parent key in `properties`. `k2app.ps1` adds the toolbar and methods. In a full manifest give it methods `Create`, `Save` and `Delete` and `defaultListMethod:"GetList"`. Put required fields and file limits in the list's `validations`. Set `allowEmptySelection:true` on a required dropdown, or a new row starts on the first value. Then use two list steps, each with the parent key as its only input:

- `LoadLines` reads the saved rows. Use `#0` on Init and New for an empty list, and the loaded key after opening a record.
- `SaveLines` writes added, changed and removed rows. Place it after the parent Create or Save. Follow it with `LoadLines` so new rows gain their keys.

```json
{"source":"btnSaveNew","required":["txtTitle"],"guidance":"Enter a title.","steps":[
  {"view":"LAB.Job","method":"Create","inputs":{"Title":"txtTitle"},"outputs":{"JobId":"dlbKey"},
   "transfers":{"dlbNew":"#false","dlbSaved":"#true"}},
  {"view":"LAB.Lines","method":"SaveLines","inputs":{"JobId":"dlbKey"}},
  {"view":"LAB.Lines","method":"LoadLines","inputs":{"JobId":"dlbKey"}}]}
```

Give new and saved records their own Save and Submit buttons, shown by `dlbNew` and `dlbSaved`. The step `transfers` run straight after that step. They swap the buttons before a line can fail, so a retry updates the same parent. A Submit rule also saves the parent and lines, then locks the draft or creates its ticket, with `start:true` on the rule. Its `LaunchTicket` can come from a Create step in the same rule. The workflow must check the saved lines itself and return an empty or invalid record.

The saves are separate calls, not one transaction. See [master-detail design](detail-design.md#stage-lines-by-default) for when to stage and what to test.
