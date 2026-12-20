# Native quotation project

Use for dependent selections, conditional delivery and a live total without a custom Style Profile. Choose an unused code and a new directory. From the builder folder on the local Windows development machine use PowerShell 7 and a validated profile.

```powershell
$q=@{Code='QTA';EnvironmentName='nintex-local';Directory="$HOME/QTA-Demo"}
./scripts/new-quotation.ps1 @q -Mode Deploy -Confirm
./scripts/new-quotation.ps1 @q -Mode Exercise -Confirm
./scripts/new-quotation.ps1 @q -Mode Verify
```

Generate alone writes manifests and schema for adaptation. Deploy generates afresh, reserves a code, plans, publishes and checks SQL before Views and Form. It expects local K2 and SQL, a new database, and a dedicated project header. Adapt generated files for external frameworks or existing projects. Keep the folder private. Preserve store-id.txt and inspect any partial creation before retrying.

Exercise needs an empty fixture, an English Runtime, decimal point input and access through the shared SmartForms browser runner. It performs an invalid attempt first, then writes one synthetic quote. It checks a three-level cascade, conditional required site, retained field, blank/re-entry arithmetic, one persisted row and server total. An interrupted save requires reconciliation. Never repeat on a nonempty database.

This is a synthetic demonstration with generic table CRUD. Use authorized methods and trusted catalog prices for real orders. Check composite keys and monetary bounds server-side. The displayed amount is informational. Blank number input can display zero. Decide whether retained delivery data is appropriate before adapting.

For cleanup check external dependencies, then retire owned Views and Form, SQL SmartObjects, service, database and category through the specialist tools. Check database identity and release the reservation last. Do not delete external dependencies.
