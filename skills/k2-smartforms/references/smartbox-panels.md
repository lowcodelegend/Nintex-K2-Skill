# Native SmartBox panels and cross-View rules

Every SmartBox step targets a hosted responsive capture View with `methods:[]` and `commandPanel.method:"Load"`. For a second object put a useful input, such as an audit reason, on its own Load panel. Check role grants for Load and the actual operation. Set commandFlow.view to the primary panel. Use separate Views for charts. Omit commandFlow on plain lists. A worklist tab alone cannot fill the required views array.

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
  "verification":{"runtimeBaseUrl":"https://localhost/Runtime"}
}
```

## Views

- Use 1–3 cells per row. Each control needs a unique name across the Form, kind and label. Inputs, DataLabel (dynamic) and files generate captions. Reserve Label for headings and guidance. TextBox and TextArea support maxLength. Limit hint to 50 characters and accessibleName to 255.
- Button styles are `mainaction`, `normal`, `quietaction` and `destructiveaction`. DropDown needs 2–40 distinct `choices`. FilePostBack upload needs allowedTypes (e.g. `"txt,pdf,png"`) and maxFileKiB (e.g. 512). For download use `readOnly:true` and omit those limits.
- List each bound property in its panel’s properties. Include list keys. Hide a key with `selectionOnly:["JobId"]`. For a native Query use `defaultListMethod:"List"`. Set `formDrivenList:true` for filtered children. For a Query parameter, set `formListParameter:"ParentKey"` and use its exact name in refresh.
- Map every child in Init.refresh. For strictly positive parent IDs use `{"source":"Init","refresh":{"LAB.Lines":"ParentKey=#0"}}`. On selection or Create bind the actual key and refresh with `"ParentKey=dlbKey"`. Repeat the no-match on clear. Test A, B and no parent. Authorize at the service.
- A project header is a capture View with a string `projectTitle`, one readable property, methods and options empty, no commandPanel. Give reused Views appropriate method rights. Use explicit View titles or a documented reason per untitled View. For tabs omit no-tabs, put each View in exactly one tab and list them in that order in views. Use `{"name":"Open","views":["LAB.Jobs list"]}`. A worklist tab uses views:[] and `"worklist":{"processFolder":"LAB.Jobs WFs","rows":20,"refreshIntervalSeconds":300,"openTaskInNewWindow":true,"showToolbar":true,"enableSearch":true,"actions":["viewWorkflow","release"]}`.

## Rules and workflow

- Check `k2schema.ps1 k2forms PanelControl` or `SmartBoxStep` in the [CLI schema](../assets/schemas/k2forms.schema.json). Command panels use TextBox for ISO dates. Verify persistence. DatePicker is unavailable.
- Share keys via `hiddenVariables` on a hosted panel View. Form variables and `hiddenProperties` cannot bind steps. SmartBox Start needs `LaunchTicket`. SQL Execute also uses `RecordKey` for reload. Panels replace property controls. Omit `defaultValues`. Persist initial state in Create step inputs, e.g. `"Phase":"#Draft"`. Enforce protected transitions on the server.
- Use one Init and exactly one rule per panel button. An action-only panel may use `{"source":"Init"}` to keep normal initialization with no extra read. Task Forms still load the task. Every button or selection must act. Source can also be a list View name or a DropDown. K2 also fires a DropDown change on page load, so that rule needs `current`, a Text hidden variable holding the value in force that no other output fills. It runs only when both differ. Use steps with view, method, inputs, outputs. Inputs map property to control name, `#literal` or `@` plus the exact selected column name, e.g. `@JobId` for `JobId` (list-source rules only). Outputs map property to control or hidden variable. Step methods are Load, Create, Save and Delete. Use `refresh` for a list or Query. Omit system-bound inputs. Writes need a button and guidance. List every mandatory control in `required`, including any compulsory upload. Load the selection into the editor. Bind keys to Save and Delete. Do not set generated keys on Create.
- Map every required property on Create and Save, even unchanged fields. Load values users cannot edit. Save requires the key. Steps run in order, then workflow action, transfers and refresh. Transfers map target to source. Clear with `"#"`. Drive visibleWhen or enabledWhen via boolean hidden variables and `"#true"` or `"#false"`. Test both states. Enforce permissions separately. Refresh maps list name to `""`, `"JobId=dlbKey"` or a Query parameter. Use `showTab` within a Form or a navigation-only button with `navigate` and a full Form name. After an action it runs only on success.
- For workflow Start supply `process:"LAB.Jobs WFs\\LAB.Route job"` and `outputs:{"LaunchTicket":"dlbKey","FolioText":"txtTitle"}` on the commandFlow. Set `start:true` on the submit rule only. Include the already persisted LaunchTicket control in required. K2 sends its value as LaunchRef.
- For each task Form use commandFlow with `task:true`, process and `activity` matching the exact workflow task name. Include a Text hidden variable `dlbWorkflowWork`. The Form loads LaunchRef into it before Init rules. Use Load with that field to obtain the authoritative version. A task action button rule sets `confirm:true` and `decision` to one action name (Approve, Query, Decline, Respond or Withdraw). Save any required context before the action. The task link carries SN and WorkId.
- Prefer native [charts](visual-controls.md) for a grouped Query. Set the capture View defaultListMethod to List. Match ChartClick to a ListClick summary for dynamic categories. See [keyboard routes](dashboard-design.md). Check [navigation](tabs-search.md) and [layout](form-layout.md).

For fixed categories, pair ChartClick with a Load panel and a DropDown plus Apply or preset buttons. On GetList refresh `{"APP.Items":"Region=ddlRegion"}` or `{"APP.Items":"Region=#North"}` and reset with `{"APP.Items":""}`. For a parameterized List set `formListParameter:"RegionIn"` on the target. Use `method:"List"` and `filterParameter:"RegionIn"` on ChartClick. Omit `fields`. Refresh with `RegionIn=@Region` from a summary list rule or `RegionIn=ddlRegion` from Apply.

Add a read-only Reset button. Match Init and Reset to the Query's all-permitted-rows value, e.g. `RegionIn=#Any` if the Query explicitly accepts Any. Use `RegionIn=#` only for a supported blank. Test chart, keyboard, reset, focus and denied rows in Runtime.

Run `k2forms.ps1 validate --manifest forms.json` before deploying. Live planning needs the SmartObjects.
