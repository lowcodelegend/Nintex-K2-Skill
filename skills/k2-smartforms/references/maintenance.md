# Categories, dependencies and List searches

## Naming and categories

Use stable business names such as `Expense Editor`, `Expense List`, and `Expense Management`. Do not add `v1`, `v0.2`, release numbers, dates used as releases, or similar suffixes. K2 assigns and increments its own artifact versions, while stable names preserve form URLs and dependencies.

Set `rootCategoryPath` to the application root, such as `K2 Skills\Expense`. The CLI deploys ordinary artifacts to `<root>\Views` and `<root>\Forms`; artifacts with `area: "admin"` go to `<root>\Admin\Views` and `<root>\Admin\Forms`. Do not create version folders or include these fixed leaves in the configured root.

## Replacement and dependencies

Artifact names are the manifest's ownership boundary. With `replaceExisting: false`, any collision blocks deployment. With replacement enabled, the CLI:

1. rejects managed views used by undeclared forms;
2. deletes declared forms;
3. deletes declared views;
4. generates checked-in views and forms with new GUIDs.

Replacement does not preserve manual Designer edits or old GUIDs. Keep manifests in source control and use disposable/test categories until package export and rollback support are added.

## Manual List searches

Use listSearch for a collection search. Check the effective defaultListMethod against live List metadata, including required properties and required method parameters. Bind search controls in the toolbar outside repeated grid cells. Move the generated grid Execute action to a native button OnClick and retain its grid results. Preserve unrelated Init actions, including dropdown population. Keep automatic List loading when listSearch is absent and all required inputs are satisfied.

Verify the mapping from each placed control to the intended property or parameter, the button event, and the result targets. In Runtime try two different inputs, an empty result, missing required input and a repeated search. Check paging on the target broker. A Designer round trip and a sign-in redirect alone cannot confirm interactive behavior.
