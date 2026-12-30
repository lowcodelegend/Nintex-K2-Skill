# Native SmartBox panels and cross-View rules

Every SmartBox step targets a hosted responsive capture View with `methods:[]` and `commandPanel.method:"Load"`. A second object needs its own Load panel with a useful input. Check role grants for Load and the actual operation. Set commandFlow.view to the primary panel. Omit commandFlow on plain lists. A worklist tab alone cannot fill the required views array.

```json
{
  "schemaVersion":1,"name":"LAB.Jobs","dataAccessManifest":"k2-data-access.json",
  "application":{"rootCategoryPath":"K2 Skills\\LAB.Jobs","solutionCode":"LAB","theme":"Lithium",
    "debugTables":true,"initialization":"server","replaceExisting":false,"checkIn":true,
    "views":[
      {"name":"LAB.Edit job","type":"capture","smartObject":"LAB_Job","properties":["JobId","Title"],
       "methods":[],"options":[],"responsive":true,"semanticButtons":true,
       "hiddenVariables":[{"name":"dlbKey","dataType":"Text"}],
       "commandPanel":{"method":"Load","rows":[
         {"cells":[{"name":"txtTitle","kind":"TextBox","label":"Job title","maxLength":120}]},
         {"cells":[{"name":"btnCreate","kind":"Button","style":"mainaction","label":"Create job"}]}
       ]}},
      {"name":"LAB.Jobs list","type":"list","smartObject":"LAB_Job","properties":["JobId","Title"],
       "methods":[],"options":["toolbar"],"defaultListMethod":"GetList",
       "listSettings":{"toolbarLabel":"Jobs","filtering":false,"paging":true,"pageSize":10,"multiSelect":false}}
    ],
    "forms":[{"name":"LAB.Home","options":["no-tabs"],"views":["LAB.Edit job","LAB.Jobs list"],"behaviors":[],
      "preFill":{"enabled":false,"disabledReason":"Start empty."},
      "viewTitles":{"LAB.Edit job":"New job"},"untitledViews":{"LAB.Jobs list":"Toolbar shows the title."},
      "viewSettings":{"LAB.Edit job":{"collapsible":false},"LAB.Jobs list":{"collapsible":false}},
      "commandFlow":{"smartBox":true,"view":"LAB.Edit job","outputs":{},"rules":[
        {"source":"Init","refresh":{"LAB.Jobs list":""}},
        {"source":"btnCreate","required":["txtTitle"],"guidance":"Enter a job title.",
         "steps":[{"view":"LAB.Edit job","method":"Create","inputs":{"Title":"txtTitle"},"outputs":{"JobId":"dlbKey"}}],
         "refresh":{"LAB.Jobs list":""}}
      ]}}
    ]},
  "verification":{"runtimeBaseUrl":"https://k2.test/Runtime"}
}
```

## Views

- Use 1–3 cells per row. A last-cell button aligns right. Each control needs a kind, label and Form-unique name. Inputs, DataLabel (dynamic) and files generate captions. Use Label for headings and guidance. TextBox and TextArea support maxLength. Limit hint to 50 characters, accessibleName to 255.
- Button styles are `mainaction`, `normal`, `quietaction` and `destructiveaction`. DropDown needs 2–40 fixed `choices`, or `lookup` for stored records: `{"name":"ddlTeam","kind":"DropDown","label":"Team","lookup":"Teams"}` with `"lookups":[{"name":"Teams","smartObject":"LAB_Team","method":"GetList","valueProperty":"TeamId","displayProperty":"Title"}]` under application. It holds the key and starts empty. To offer only some records use a Query (`method:"List"`). For long or detailed sets use a list View as rule source with `@Column`. FilePostBack upload needs allowedTypes (e.g. `"txt,pdf,png"`) and maxFileKiB (e.g. 512). For download use `readOnly:true` without those limits.
- List each bound property in its panel’s properties. Include list keys. Hide a key with `selectionOnly:["JobId"]`, not `hiddenProperties`. For a native Query use `defaultListMethod:"List"`. Set `formDrivenList:true` for filtered children. For a Query parameter, set `formListParameter:"ParentKey"` and use its exact name in refresh.
- For a new parent, [stage its lines](staged-lines.md).
- Map every child in Init.refresh. For strictly positive parent IDs use `{"source":"Init","refresh":{"LAB.Lines":"ParentKey=#0"}}`. On selection or Create bind the actual key and refresh with `"ParentKey=dlbKey"`. Repeat the no-match on clear. Test A, B and no parent. Authorize at the service.
- A project header is a capture View with a string `projectTitle`, one readable property, empty methods and options. Give reused Views appropriate method rights. Title each View or give a reason in untitledViews. For tabs omit no-tabs, put each View in exactly one tab and list them in that order in views. Use `{"name":"Open","views":["LAB.Jobs list"]}`. A worklist tab uses views:[] and `"worklist":{"processFolder":"LAB.Jobs WFs","rows":20,"refreshIntervalSeconds":300,"openTaskInNewWindow":true,"showToolbar":true,"enableSearch":true,"actions":["viewWorkflow","release"]}`.

## Rules and workflow

- Check `k2schema.ps1 k2forms PanelControl` or `SmartBoxStep` in the [CLI schema](../assets/schemas/k2forms.schema.json). Command panels use TextBox for ISO dates. DatePicker is unavailable. Verify persistence. If day and month swap, run `k2env.ps1 validate`.
- Share keys via `hiddenVariables` on a hosted panel View. Form variables and `hiddenProperties` cannot bind steps. SmartBox Start needs `LaunchTicket`. SQL Execute also uses `RecordKey` for reload. Panels replace property controls. Omit `defaultValues`. Persist initial state in Create step inputs, e.g. `"Phase":"#Draft"`. Enforce protected transitions on the server.
- Use one Init and one rule per panel button. An action-only panel may use `{"source":"Init"}` without a read. Task Forms still load the task. Source can also be a list View name or a DropDown. A `lookup` rule runs when a record is chosen or loaded, e.g. to Load its details from a second panel. One with fixed choices needs `current`, a Text hidden variable holding the value in force that no other output fills. It runs only when both differ. Use steps with view, method, inputs, outputs. Inputs map property to control name, `#literal` or, in list-source rules, `@` plus the exact column name, e.g. `@JobId`. A record page opened with `query` reads its key in Init with `?JobId`. Without the key K2 shows an error. Outputs map property to control or hidden variable. Panel step methods are Load, Create, Save and Delete. Use `refresh` for a list or Query. Omit system-bound inputs. Writes need a button and guidance. List every mandatory control in `required`, including any compulsory upload. Load the selection into the editor. Bind keys to Save and Delete. Do not set generated keys on Create.
- Map every required property on Create and Save, even unchanged fields. Load values users cannot edit. Save requires the key. Steps run in order, then workflow action, transfers and refresh. Transfers map target to source, including `@Column`. Clear with `"#"`. Drive visibleWhen or enabledWhen via boolean hidden variables and `"#true"` or `"#false"`. Test both states. Refresh maps list name to `""`, `"JobId=dlbKey"` or a Query parameter. Use `showTab` within a Form or a navigation-only button with `navigate` and a full Form name. After an action it runs only on success.
- For workflow Start supply `process:"LAB.Jobs WFs\\LAB.Route job"` and `outputs:{"LaunchTicket":"dlbKey","FolioText":"txtTitle"}` on the commandFlow. Set `start:true` on the submit rule only. LaunchTicket is the saved record's key. For a new record return it from Create in the same rule. To act on an existing one, such as withdrawing it, load the key first and require it: `{"source":"btnWithdraw","start":true,"required":["dlbKey","txtReason"],"guidance":"Choose a record and enter a reason."}`. The process is folder and name, without category. K2 sends its value as LaunchRef.
- For each task Form use commandFlow with `task:true`, process and `activity` matching the exact workflow task name. Include a Text hidden variable `dlbWorkflowWork`. The Form loads LaunchRef into it before Init rules. Use Load with that field to obtain the authoritative version. A task action button rule sets `confirm:true` and `decision` to one action name (Approve, Query, Decline, Respond or Withdraw). Save any required context before the action. The task link carries SN and WorkId.
- Prefer native [charts](visual-controls.md) for a grouped Query. Set the capture View defaultListMethod to List. Match ChartClick to a ListClick summary for dynamic categories. See [keyboard routes](dashboard-design.md). Check [navigation](tabs-search.md), [layout and parent keys](form-layout.md).

For a chart that filters a list, see [chart filters](visual-controls.md#filter-a-list-from-a-chart).

Before deploying run `k2forms.ps1 validate --manifest forms.json`.
