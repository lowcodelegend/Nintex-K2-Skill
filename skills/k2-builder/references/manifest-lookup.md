# Look up a CLI manifest

Start with the guide for your current manifest. Check unfamiliar fields together and save the first file early. Open other guides only for a specific question.

The installed Builder includes `scripts/k2schema.ps1` for PowerShell 7.5. With a schema lookup tool, pass the command as `cli` and the optional field or type as `at`. In file-only sessions search for the type in the specialist's `assets/schemas/<cli>.schema.json`. No full-schema read is needed.

```powershell
./k2schema.ps1 k2forms                              # root
./k2schema.ps1 k2forms application.views           # array element
./k2schema.ps1 k2forms 'PanelControl.kind,PanelControl.style'
./k2schema.ps1 k2wf -Types
./k2schema.ps1 k2wf workflow.smartBoxFlow.steps -Json
./Test-K2ManifestSchema.ps1 -Cli k2forms -Manifest ./forms.json
```

Follow a dotted path or use a type name. Skip array indexes. `application.views[0].type` and `application.views.type` both work. Group related paths for the same CLI in one comma-separated `at` string (up to eight paths, 200 characters total). Reuse earlier results. `-Json` returns one object or an ordered array for several paths.

`*` marks required members. A single field reports `(required)` when mandatory. Brackets indicate arrays. Dictionaries describe their values. Use `types` for the index, then query a type directly, e.g. `PanelRow` or `types.PanelRow`. A leading `View` can resolve to `ViewDefinition` for lookup. In the manifest use the actual field name and casing. For example, `connections.actions` contains `ViewCall` entries. Check inferred script fields against their reader.

| For | CLI names |
|---|---|
| Solution, access, single-source Queries | k2build, data-access, queries |
| Data | k2smartbox, k2sql |
| Forms, workflows | k2forms, k2wf |
| Style Profile, Web Component | k2style, k2controls |
| .NET and JavaScript brokers, deployment | k2broker, k2jssp, k2package |

For an error such as `workflow.smartBoxFlow.steps[3].inputs.State`, look up `k2wf BoxStep.inputs`. The final key is your SmartObject property. Use the returned `at` value to look up an issue from `Test-K2ManifestSchema.ps1`. A mixed lookup reports missing fields alongside valid answers. Follow suggested paths only if they match your intent. Retry just the missing path.

Correct the indicated field, then run the actual CLI validator. Check names, grants, mappings and behavior independently. An unrecognized option can be silently ignored.

For an approved local tool host, start the installed script with `-Stdio`. Restrict exposure with `-Only 'k2forms,k2wf'`. The single `lookup` tool accepts installed contracts only. It takes no manifest contents, paths, credentials or K2 profile. Keep the shell disabled for restricted agents.
