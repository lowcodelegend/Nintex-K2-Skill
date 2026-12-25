# SmartBox design boundary

Before DDL or publication apply [data-first access](../../k2-builder/references/data-first.md).

For dashboards prefer native [Query methods in K2 5.10](https://help.nintex.com/en-US/nintexautomation/userguide/5.10/Content/Create/SmartObjects/AdvancedSmartObjectsQueryMethods.htm). Each method reads one SmartObject via its List output. Subqueries share that source. Joins and unions are unsupported. Separate metrics can use separate methods on a reporting SmartObject. For cross-object calculations assess a protected projection, a dedicated external reporting/procedure database alongside SmartBox using supported access, or SQL storage. Check caller scope before aggregation and record extra deployment dependencies. Never modify K2 system tables. Recheck limitations on upgrade independently of ADO.NET provider capabilities.

SmartBox stores data inside K2 and suits application-owned records, including approval apps with line items, files, dashboards and history.

## Prefer SmartBox

- prototypes and demonstrations;
- K2-owned records, lookup lists, policies and approval matrices;
- parents with [staged line items](../../k2-smartforms/references/detail-design.md#stage-lines-by-default), where the app handles a partly saved set;
- reports that count or total one object through a native Query;
- File and Image properties;
- environments where provisioning an application database is disproportionate.

## Shared registers

Use the [Builder trial](../../k2-builder/references/benchmarks.md) for a new synthetic shared register. Its publication order is SmartBox, a single-source Query, then the native Forms. Verify both the underlying records and the grouped result. Confirm that a user who can run the Query is allowed to see every represented row. The shared preset deliberately gives both test users access. It cannot prove owner-only privacy.

Choose a stable key, a short display title, a text grouping field and separate Number or Decimal values. Keep a visible route to later pages. Provide the same filters for a keyboard user and a chart user. Verify that selecting a group, editing its membership and deleting the last matching row refresh the records and counts together. For additional editors see [list interaction choices](../../k2-smartforms/references/list-experience.md). Include the Query and its dependency in local package analysis. Exclude operational rows.

## Prefer SQL Server

- foreign keys or deletion rules the database must enforce;
- unique/check constraints, indexes, or several records saved in one transaction;
- joins, views, stored procedures or resolver methods;
- integration with reporting, ETL, APIs, or non-K2 systems;
- material data volume, predictable query tuning, archival, or DBA governance.

SmartObject abstraction does not make the storage choices equivalent. A line item, approval, report or attachment alone does not cross this boundary. If a requirement does, name it, then ask to switch to `$k2-sql-smartobjects`.

## Safe evolution

Keep system names and key types stable. The CLI permits additive properties only when `deployment.updateExisting` is true. The sole supported type correction is an explicitly allowlisted, non-key Number-to-Decimal widening; see [manifest.md](manifest.md). Preserve data and identities and test on a disposable object first. Renames are remove-plus-add operations and are rejected. For other breaking model changes, create a new explicitly named SmartObject and plan data migration outside this skill.

Use native Decimal for fractional values. Number does not accept values such as 6.25. The manifest currently uses native Decimal's default two-place scale; do not promise other scales.

SmartBox exposes its native update method as `Save`. Consumers must bind to `Save`; do not invent an `Update` alias.
