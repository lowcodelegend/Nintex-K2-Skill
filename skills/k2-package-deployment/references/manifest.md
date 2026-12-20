# Package manifest

The manifest records intent; live K2 metadata remains authoritative.

```json
{
  "schemaVersion": 1,
  "name": "ABC application release",
  "source": {
    "host": "localhost",
    "port": 5555,
    "integrated": true,
    "securityLabel": "K2"
  },
  "package": {
    "rootCategoryPath": "K2 Skills\\ABC.Application",
    "outputFile": "release\\ABC.Application.kspx",
    "configFile": "release\\ABC.Application.package.xml",
    "description": "ABC application release",
    "validate": true,
    "includeDependencies": true,
    "artifacts": [],
    "excludeTypes": [],
    "smartObjectData": [
      {
        "smartObject": "ABC_Status",
        "classification": "reference",
        "action": "auto",
        "reason": "Governed status vocabulary"
      }
    ]
  },
  "deployment": {
    "packageFile": "release\\ABC.Application.kspx",
    "configFile": "release\\ABC.Application.deploy.xml",
    "target": {
      "host": "k2-target.example",
      "port": 5555,
      "integrated": true,
      "securityLabel": "K2"
    },
    "resolutions": []
  }
}
```

## Fields

- `schemaVersion` must be `1`.
- Paths are relative to the manifest directory unless absolute.
- `source` and `deployment.target` default to integrated `localhost:5555`, security label `K2`.
- For non-integrated access use `domain`, `userName`, and `passwordEnvironmentVariable`; never store a password.
- `package.rootCategoryPath` is required and should be the solution-owned root category. Rootless explicit-item creation produced empty packages on the validated K2 build.
- `package.catalogScope` defaults to `environment`. Use `project` when all SmartObjects belong to the selected root, as in the Builder trials. It resolves category GUIDs in batches of 64 and verifies each live name and definition ID. Missing, conflicting or external SmartObjects stop the plan. Review cross-project dependencies using environment scope. This option changes discovery cost and checks. It grants no access and never selects data rows.
- `package.validate` and `package.includeDependencies` default to `true`.
- Explicit types are `SmartObject`, `View`, `Form`, `Workflow`, `StyleProfile` and `Control`. They supplement the required category. Use the registered lowercase tag for a modern Control. Dependency selection is package-wide.
- `excludeTypes` accepts the same type values and excludes that entire artifact type.
- `smartObjectData.classification` is `reference`, `transactional`, `environment`, or `unknown`.
- `smartObjectData.action` is `auto`, `include`, or `exclude`. `auto` includes only a live packageable SmartBox reference dataset.
- Use `action: "include"` for explicitly selected synthetic demo/sample datasets even when their classification is `transactional`; live native SmartBox eligibility is still required. For example: `{ "smartObject": "ABC_Request", "classification": "transactional", "action": "include", "reason": "User-selected synthetic demo examples; ALL current rows" }`. This does not enable row filtering or import workflow instances. Keep environment-specific configuration and operational history outside that selection unless separately reviewed.
- `deployment.resolutions` entries require `name`, `namespace`, and one of `Default`, `Deploy`, `Exclude`, or `UseExisting`; optional `targetName` and `targetNamespace` map a reference.

The wrapper refuses an `include` data action when live inspection does not prove native SmartBox eligibility.
Generated deployment plans force the default `SmartObjectData` action to `Exclude` and service instances/environment fields to `UseExisting`. Add an explicit reviewed resolution to deploy packaged SmartBox data.

## Unplaced asset controls

K2 cannot infer an unplaced control from a URL. Add the [profile and its assets](../../k2-style-profiles/references/packaged-assets.md) to `package.artifacts`. Name any placed control explicitly too. Compare the exact definition names and namespaces in the generated native configuration.

```json
[
  { "type": "StyleProfile", "name": "ABC.Workspace" },
  { "type": "Control", "name": "abc-profile-assets" }
]
```

Use `python -I -B -S scripts/inspect_profile_archive.py APP.kspx profile.json abc-profile-assets.zip` on an existing local archive. This checks the reviewed control ZIP bytes and the profile's ordered resource links. It reads without extracting. A local plan cannot establish inclusion or importability. Verify the target handler and registered files after an authorized import.
