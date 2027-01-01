# SmartBox panels and rules

Details beyond the [file guide](../../k2-builder/references/custom-smartbox.md), which has the basics. `k2app.ps1` turns short files into full manifests and keeps them in `.k2app/forms.json`. Read that file when you need to see a complete one. Look up fields with `k2schema.ps1 k2forms PanelControl` (or `SmartBoxStep`, `CommandRule`).

## Panels

- Dates are typed in a TextBox as `2027-03-14`. Panels have no date picker. If day and month swap, run `k2env.ps1 validate`.
- A `lookup` names an entry under `lookups`: `{"name":"Teams","smartObject":"LAB_Team","method":"GetList","valueProperty":"TeamId","displayProperty":"Title"}`. Use `"method":"List"` for a query. The control holds the key and starts empty. For records that need more than one text, let people click a list row instead.
- An upload needs `allowedTypes` (`"txt,pdf,png"`) and `maxFileKiB`. For a download use `readOnly:true` without them.
- Limits: 1–3 cells per row, 2–40 `choices`, 50 characters for `hint`. Control names are unique on a page. A button in the last cell sits on the right.
- Button styles: `mainaction`, `normal`, `quietaction`, `destructiveaction`.
- Each step writes or reads through a panel bound to that object. A second object needs its own small panel on the page, even when it only reads.
- A control is hidden or disabled through a Boolean hidden variable. Set it in `Init` and after each action, and test both states.

## Rules

- One `Init` and one rule per button. A rule on a `lookup` DropDown runs when a record is chosen or loaded. One on fixed `choices` needs `current`, a Text hidden variable that holds the value in force.
- Save and Create set only what `inputs` names. Save needs the key. Create must not set a generated key. Store the first status in Create: `"Status":"#Draft"`.
- Order inside a rule: steps, workflow action, `transfers`, `refresh`, `navigate`. A step's own `transfers` run right after that step. What comes after a failed step does not run.
- Clear a control with `"#"`. Refresh a list with `""`, or with its filter: `"JobId=dlbKey"`.
- A page opened with `query` reads the key with `?JobId`. Opened without it, K2 shows an error.
- `showTab` opens a tab on the same page.

## Workflow on a page

- **Start.** `outputs` on the page, `"start":true` on the rule. For a stored record: `{"source":"btnWithdraw","start":true,"required":["dlbKey"],"guidance":"Choose a record."}`. With more than one workflow, name it beside the page's `rules`: `"process":"LAB.Withdraw order"`. One page starts one workflow.
- **Task page.** `dlbWorkflowWork` holds the record key before `Init` runs, so load the record with it. A decision button has `"confirm":true` and `"decision":"Approve"`, or Query, Decline, Respond, Withdraw. Save a note before the decision in the same rule. Name `dlbWorkflowWork` in `required`.
- **Task list.** A tab with `"worklist":{}`, or `"tasks":true` for the page. It shows the tasks of this app. Filter by folder only when the person should see other apps too.

## Full manifests

Without `k2app.ps1`, every View also needs `methods`, `options` and `responsive`, every Form `viewTitles`, `viewSettings`, `preFill` and a header View, and `commandFlow` needs `smartBox:true` and `view`. Copy the structure from a generated `.k2app/forms.json`. Run `k2forms.ps1 validate --manifest forms.json` before deploying.

More: [charts](visual-controls.md), [filter a list from a chart](visual-controls.md#filter-a-list-from-a-chart), [tabs](tabs-search.md), [layout](form-layout.md).
