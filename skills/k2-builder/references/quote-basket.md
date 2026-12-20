# Multi-line quotation and safe recovery

For an editable quote with repeated lines, conditional sections, catalogue pricing and submission use this variant of [quotation](quotation.md). Work from k2-builder with the local profile, an unused code, PowerShell 7 and a new private directory. Keep the project manifests and both database identity receipts.

```powershell
$q=@{Code='BQA';EnvironmentName='nintex-local';Directory='C:\K2Apps\BQA'}
& ./scripts/new-quotation.ps1 @q -Mode Deploy -MultiLine -Confirm
& ./scripts/new-quotation.ps1 @q -Mode Verify
& ./scripts/new-quotation.ps1 @q -Mode Exercise -Confirm
& ./scripts/new-quotation.ps1 @q -Mode Reconcile
```

For adaptation use Generate -MultiLine in a separate folder first. Deploy generates a new project. The exercise is for an empty, disposable project and an authenticated English Runtime with decimal point input. Connect the dedicated session using the shared SmartForms browser tools. Never run against live orders. The test deliberately drops the response to one submission in the test tab. Reconcile performs a local read-only operator check across the project. Do not give it to end users.

## Native Form contract

- Start with CODE.Request. Keep the shared header, inherited debug parameter, editor, saved-lines list and summary. The Form's quoteBasket property identifies all three business Views. quoteSummary is a dedicated capture layout. Use the generated field and section names. Renaming a key requires updating its C# binding and tests.
- Family filters the item list. Item filters the specification. Save line inserts a specification or replaces its quantity. Choose a saved specification to remove it. Mobile requires a destination and five or more units require ten characters of instructions. SQL discards hidden delivery inputs for desk products.
- After each change K2 maps the authoritative price calculation, revision, next request key and stage from the summary method. The result controls editability and shows the justification section when the draft reaches 100. Submission requires at least ten characters at that threshold. Refresh quote reloads saved state. Unsaved editor values are separate.
- Keep actions synchronous. Execute one command, map outputs, apply control rules, refresh lines. A failed refresh after a committed command is a recovery case. Never infer rollback from stale screen content.

## Data and failure contract

The private CODE.QuoteStore holds catalogue and business tables. Only CODE.Quotations is published to K2. Its read-only projections and procedures provide the entry fields, choices and caller-scoped data. Restrict direct SQL access. Keep ConnectedUserFQN mappings on EditQuote and QuoteLines. Apply appropriate project permissions before exposing a real deployment.

Use one quote per connected user in this development pattern. Each line command is a separate transaction. Submission locks that saved quote. A new order after submission needs a separate authorized order identifier and lifecycle. Adapt the limits, currency and product rules per application.

- EditQuote uses the submitted revision and a unique request token. It serializes writes for the owner, verifies catalogue relationships, snapshots prices, recalculates totals and records a receipt in the transaction. An exact replay returns current state. A changed payload with the same key fails. A stale revision fails even with a new key.
- After any uncertain write run Reconcile. Compare stage, line count, amount, aggregate, revision and receipts. Inspect specific receipts for ambiguous results. Refresh from the server before deciding what to do. Never automatically repeat Submit or generate a replacement key to bypass a conflict.
- Run `./scripts/test-quote-basket.ps1 -Confirm` for the isolated SQL regression. It creates and drops two uniquely named databases and tests a late injected failure, concurrent writers, duplicate requests, cross-owner reads and final-state rejection. Exercise also checks two browser tabs, conditional guidance, add, remove, replacement, response loss and a fresh read at 360 pixels.
- For authorized teardown verify both database identity receipts. Retire owned Forms and Views first. Remove SQL SmartObjects, service, facade database and root category through k2sql cleanup. Check the private store's service_broker_guid against private-id.txt before dropping that exact disposable database. Release the short code last.
