# Files of a SmartBox application

`k2app.ps1` reads these files and adds the connection, names, folders, rights and other K2 settings. Anything you set yourself wins. The full manifests it makes are in `.k2app`. To change the app, change the files below, never `.k2app`.

| File | Holds |
|---|---|
| `app.json` | `code` (3–4 capitals), `name`, `menu` (label to page), `roles` (role to K2 accounts), `start` (who may start, default `Everyone`) |
| `data.json` | `smartObjects` with `properties` |
| `queries.json` | `queries`: filters, counts and comparisons |
| `seed.json` | `rows`: demo records |
| `forms.json` | `lookups`, `views`, `forms` |
| `workflow.json` | `name`, `steps`. More workflows: `workflow-2.json` |
| `style/` | `palette.json`, `design.css` |

Start every name with the code: `LAB_Order` for data, `LAB.Home` for pages and roles. Give pages and views different names. For a field not explained here run `k2schema.ps1 k2forms CommandRule` (or `PanelControl`, `ViewDefinition`, `k2wf BoxStep`, `k2smartbox`).

## Data and queries

- Types: AutoNumber, AutoGuid, Text, Memo, Number, Decimal, YesNo, Date, DateTime, File, Image. One `key` per object. Link a child with a Number field that has the same name as the parent's key.
- Mark a field `required` only if every Save can supply it. Check what a person must enter on the page instead.
- A query reads one object. `where` and `columns` take `[Field]`, `@Parameter`, comparisons, AND, OR, CASE WHEN, COUNT, SUM, MIN, MAX, COALESCE, ROUND, TRIM, CAST AS DATE, DATEADD and GETDATE. Use `groupBy` for totals per value.
- Parameters are Number, Decimal or Text and need other names than the columns. Use two words, such as `OrderKey`. K2 refuses many single ones. Two number inputs need a number in front: `0+@Spent+@Extra<=[Budget]`.
- Wrap a column that calculates: `ROUND([Budget]-[Spent],0)`, or for texts `TRIM([Town]+' - '+[Street])`. A text and a date cannot be joined.
- For a workflow, return one row with words to test: `CASE WHEN COUNT(*)>0 THEN 'Yes' ELSE 'No' END`. To find the next record, use `COALESCE(MIN([OrderId]),0)`; `0` means none.
- In `seed.json`, `match` names the fields that identify a row, so a repeat adds nothing. `as` names its key and `$name` reuses it. Seed some records in each state, not only finished ones.

## Pages

A view is a panel (`rows` of 1–3 `cells`), a list (the default) or `"type":"capture-list"`, rows to fill in. `title` heads it. A page lists its `views` and `rules`; `"tasks":true` adds the task list. The menu appears on every page by itself.

- **Cells:** TextBox, TextArea, DropDown (`choices` or `lookup`), DataLabel for a value, Label for fixed text, FilePostBack, Button. Buttons save only through a rule.
- **Rules** run on `Init`, a button, a row click (`source` is the list's name) or a choice in a DropDown. In order: `steps`, workflow start or decision, `transfers`, `refresh`, `navigate`.
- **Steps** load or write one object through a panel bound to that object. `inputs` and `outputs` name the field first, `transfers` the control to fill. Values are a control name, `#literal`, `@Column` of the clicked row, `$user`, or `?Name` from the page address. To fetch the name behind a chosen key, Load it in the DropDown's rule and store it in a hidden variable.
- Keep keys and flags in `hiddenVariables`. `visibleWhen` names a flag that a rule sets to `#true` or `#false`.
- A button that writes needs `required` controls and `guidance`. Keep separate buttons for adding and changing.
- **Child rows:** `SaveLines` after the parent's Create, `LoadLines` with `#0` to start empty.
- **Filtered list:** a query with a parameter and `refresh: {"LAB.Items shown": "OrderKey=@OrderId"}`, or `=$user` for the person's own records. Use the same list on the task page with `dlbWorkflowWork`, the key of the task's record. In `Init` pass `#0` when nothing is chosen yet.
- **Start:** a button rule with `"start":true` and page `outputs`: `LaunchTicket` is the control with the key, `FolioText` the title people see in the task list. A page for an existing record loads it first and starts the same way.
- To open a record on its own page use `"navigate":"LAB.Order","query":{"OrderId":"@OrderId"}` and read `?OrderId` there in `Init`. That page then needs the key, so keep it out of the menu.

More: [panels](../../k2-smartforms/references/smartbox-panels.md), [drafts and child rows](../../k2-smartforms/references/staged-lines.md), [where a feature belongs](application-pages.md). `assets/pieces` has a saved draft and rows with a file.

## Workflow

- Steps run from the first one. A `call` is `Object.Load`, `.Save`, `.Create` or `Query.List`. `LaunchRef` is the record's key. `inputs` and `outputs` name the field first: `"outputs": {"Status": "Current"}` puts Status in the variable `Current` for later steps. `when` compares a variable with one text.
- Load first and continue only from the expected status, so a repeat ends quietly. Send an incomplete record back with a note.
- Save only the fields that change. After the page's first save, only the workflow sets the status.
- A task page opens with the record that started the workflow. If the decision is about another record, store its key on the starting record before the task and load it from there.
- A task names its `form`. Every action needs a route and a button with the same `decision`.
- For a change of plan after a decision, let the page store the wish and start again. Branch on it at the top, or use a second workflow. Undo what the first decision used up, such as budget or stock.

More: [all step types, deadlines and loops](../../k2-workflows/references/smartbox-flow.md).

## Style

Add `style/palette.json` and `style/design.css` from `k2-style-profiles/assets/shell`, and decide both for this app. Set `"shell":{"nav":"side"}` in `app.json` for a sidebar. See [layout choices](../../k2-style-profiles/references/shell.md).

## Remove

`k2app.ps1 remove CODE` takes away everything this folder deployed, including stored records. Ask first unless the request covers it.
