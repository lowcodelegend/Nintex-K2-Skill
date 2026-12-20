# Deployment manifest

- [Categories, database, K2, property overrides and verification](sql-connection.md)

## Minimal structure

```json
{
  "name": "Expense application data",
  "application": {
    "rootCategoryPath": "K2 Skills\\EXP.Expense Approval"
  },
  "database": {
    "server": "localhost",
    "name": "ExpenseApp",
    "integratedSecurity": true,
    "createIfMissing": true,
    "runtimePrincipal": "DOMAIN\\k2svc",
    "scripts": ["sql/001_schema.sql", "sql/002_api.sql"]
  },
  "k2": {
    "host": "localhost",
    "port": 5555,
    "integrated": true,
    "securityLabel": "K2",
    "serviceInstance": {
      "systemName": "ExpenseAppSql",
      "displayName": "Expense App SQL",
      "authenticationMode": "service-account",
      "useNativeSqlExecution": true
    },
    "smartObjects": {
      "createNew": true,
      "updateExisting": true,
      "deleteRemoved": false
    }
  },
  "verification": {
    "sqlObjects": [
      { "type": "table", "schema": "app", "name": "Expense" },
      { "type": "view", "schema": "app", "name": "OpenExpense" },
      { "type": "procedure", "schema": "app", "name": "Expense_Submit" }
    ],
    "queries": [
      { "name": "status seed", "sql": "SELECT COUNT(*) FROM app.Status", "expectedScalar": "4" }
    ],
    "smartObjectServiceObjects": ["app-Expense", "app-OpenExpense", "app-Expense_Submit"],
    "minimumGeneratedSmartObjects": 3,
    "smokeTestListMethods": true
  }
}
```

Paths in `database.scripts` are relative to the manifest. Scripts run in order; lines containing only `GO` or `GO n` separate batches. Each script runs in its own transaction.

For standard country data, reuse an existing governed enterprise SmartObject or copy the bundled ISO 3166-1 catalog instead of recreating rows. See [reference-data.md](reference-data.md) for the copier, SQL/verification additions, FK contract, and matching SmartForms lookup snippet.

## Approval matrices

Declare reusable routing rules in the root `approvalMatrices` array. Each entry creates its `schema.table` and `schema.resolverProcedure`, seeds rules idempotently by `(MatrixCode, RuleKey)`, automatically adds both SQL verification expectations, and includes both objects in SmartObject generation. See [approval-matrices.md](approval-matrices.md) for threshold, dimension, stage, priority, identity, and terminal-result semantics.

## Master-detail relationships

Declare SQL-authored one-to-many contracts in the root `masterDetails` array:

```json
"masterDetails": [
  {
    "name": "EXP.Claim Lines",
    "masterSchema": "EXP",
    "masterTable": "ExpenseClaim",
    "masterKey": "ExpenseClaimId",
    "detailSchema": "EXP",
    "detailTable": "ExpenseLine",
    "detailKey": "ExpenseLineId",
    "detailForeignKey": "ExpenseClaimId",
    "deleteBehavior": "cascade",
    "requireIdentityMasterKey": true,
    "requireForeignKeyIndex": true
  }
]
```

The CLI does not invent the tables; keep their DDL in the ordered scripts. It automatically adds both tables and generated service objects to verification, then proves primary keys, the master identity, exact FK type compatibility, referential delete behavior, and a leading FK index. `deleteBehavior` accepts `restrict`, `no-action`, or `cascade`; the first two both verify SQL Server `NO_ACTION`.

## Form constraint handoff

Declare every SQL invariant that applies to user-editable SmartForms input in root `formConstraints`:

```json
"formConstraints": [
  {
    "smartObject": "EXP_ExpenseClaimsSql_EXP_ExpenseLine",
    "property": "Description",
    "schema": "EXP",
    "table": "ExpenseLine",
    "column": "Description",
    "required": true,
    "minLength": 10,
    "maxLength": 300,
    "sourceConstraints": ["CK_EXP_ExpenseLine_Description"]
  },
  {
    "smartObject": "EXP_ExpenseClaimsSql_EXP_ExpenseLine",
    "property": "Amount",
    "schema": "EXP",
    "table": "ExpenseLine",
    "column": "Amount",
    "required": true,
    "minimum": 0,
    "exclusiveMinimum": true,
    "sourceConstraints": ["CK_EXP_ExpenseLine_Amount"]
  }
]
```

Supported semantics are `required`, `minLength`, `maxLength`, `format` (`email`, `phone`, `url`, or `guid`), custom `pattern`, `minimum`, `maximum`, `exclusiveMinimum`, `exclusiveMaximum`, and `mustBeTrue`. `sourceConstraints` lists the exact named SQL checks for traceability. This array declares only form-facing rules; it does not create SQL constraints or replace the DDL. SQL verification confirms that each mapped column exists, bounded character lengths match `maxLength`, non-null fields without a database default are required, and every named source check exists on the mapped table. `$k2-builder` requires every matching editable SmartForms View property to carry the same validation values and checks `sourceConstraint` against this list.
