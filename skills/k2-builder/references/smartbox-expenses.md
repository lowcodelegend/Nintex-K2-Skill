# Expense claims with SmartBox

Use `scripts/Invoke-K2SmartBoxClaims.ps1` for a fresh synthetic pilot with one claimant and a separate reviewer. The two accounts have different rights. The claimant also manages policy for this pilot. The reviewer covers both Manager and Finance. Keep the K2 engine identity separate. No SQL instance, broker, external ledger or email. All business data and native File values belong to SmartBox. A local accounting adapter exercises the export contract.

## Pilot limits are not SmartBox limits

This pilot is one fixed example. It has one claimant, one reviewer account and no email. Native SmartBox apps can have more users and roles, notifications, other screens and different rules. If a request needs something the pilot lacks, build a [custom solution](../SKILL.md#custom-solutions) on SmartBox. Do not drop the requirement, and do not switch to SQL for that reason. The pilot stages its expense lines, with Save draft as an option. In a custom app [do the same](../../k2-smartforms/references/detail-design.md#stage-lines-by-default).

## Brief

Pass one UTF-8 JSON object to `-Brief`. Supply **only** the following top-level keys. All are required. Use exact field names and casing. No example data, identities, code, explanations or generated IDs in the brief.

| Key | Shape |
|---|---|
| shortCode, title | Assigned 3–4 uppercase letters and a plain English application title, 2–45 letters, digits, spaces or hyphens |
| pattern, synthetic | `"smartbox-expenses"` and Boolean `true` |
| applicationDesign | Object with `storage` (native store), `access` (named business roles), `documents` and `uiHost` (K2), and Boolean `styleProfile` for a separate custom profile. Use lower-case choices from smartbox, roles and k2. Start in native Modern with no custom profile. |
| model | Four nested objects of property name to native SmartBox type, as below |
| methods | Object with keys `add`, `open`, `edit`, `remove`, `list`, each set to the corresponding standard SmartBox method name. Use the SmartBox skill, including its update convention. |
| currency, financeFrom, requireDocument | Uppercase currency code, inclusive overall threshold as decimal string, Boolean. `true` requires a receipt on every line, `false` makes it optional |
| approvalMatrix | Array of objects with just `category` and `financeFrom`. Use exact category names and decimal strings including zero for unconditional Finance. Example row `{"category":"Car hire","financeFrom":"280.00"}`. Set one row at the overall threshold and one lower positive limit. No row can override the overall threshold upwards. |
| workflow | Object with `managerDays`, `financeDays` (whole working days 1–30), `correction` (native K2 originator expression), `resumeAt` (Manager or Finance), `combine` (SumByCategory or PerLine), `match` (Any or All), `freeze` (Boolean for in-flight routing) and `notify` (Boolean for email). The pilot supports only correction to the originator, fresh Manager review, grouped inclusive checks, the strictest applicable limit, a frozen route and email off. |
| report | One native Query described by `source` (model object), `method` (list method), `group` (property) and `aggregate` (COUNT for records). Choose the object with one row per submitted claim and the business status dimension. |
| accounting | Object with `columns` (integer width), `headerKey`, `lineKey` (two-digit strings), `postingDays` (two ascending integer days of month), `vatPercent` (decimal string) and `mode` set to `"local"`. Values are test policy only. |

For `model` use all four object names exactly. Each value is an object like `{"AssetId":"AutoNumber","Department":"Text"}`. Choose types using [SmartBox property rules](../../k2-smartbox-smartobjects/references/manifest.md). These are business columns. The builder supplies correlation, audit, query, attachment and history bindings. Do not add the project code to names.

- **Claim** holds ClaimId (generated integer key), Purpose and CostCentre (short strings that preserve leading zeroes).
- **Line** holds LineId (generated integer receipt number), ClaimId (parent key), ExpenseDate (date without time), Category and Description (short strings), Amount (currency with fractional units) and Receipt (native uploaded file).
- **Policy** holds Category (unique short string key), FinanceFrom (currency) and Reason (short change explanation).
- **Review** holds ClaimId (the original integer key supplied by the workflow), ProcessId (integer), Status and Stage (short strings), Total (currency) and NeedsFinance (Boolean).

Keep generated and supplied keys distinct. SmartBox does not enforce a foreign key merely because the property name matches. Use a private draft area and separate workflow-owned snapshots. Read method permission assignments after writing them. Test calls as the two actual users and report missing protection. A Form rule or list filter alone cannot protect data. This bounded trial is not an atomic multi-user expense ledger.

## Operator

Use the validated environment and an existing private identity file with owner, peer and engine. Review a preview before confirming. The benchmark runner handles receipt capture and retirement. Keep the private working directory, sign-in and export files outside the model workspace. Never replay an uncertain submission. Verify live process state and keys before any recovery.
