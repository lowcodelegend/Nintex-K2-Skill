---
name: k2-sql-smartobjects
description: Build or maintain SQL Server models, SQL Service Instances and generated K2 SmartObjects, including constraints, reporting, lookups, approvals and child relationships.
---

# K2 SQL

[Look up k2sql fields](../k2-builder/references/manifest-lookup.md)

For data first, ask about app plans. Offer [discovery](../k2-builder/references/composition.md). Choose [documents and host](../k2-builder/references/documents-and-hosts.md) independently. Consider SmartBox reporting extensions.

Start new models with [data-first access](../k2-builder/references/data-first.md). Write and validate k2-data-access.json with the SQL manifest. Decide row scope, parent inheritance, lifecycle and trusted methods before generating CRUD.

For new apps requiring business roles default to [K2-managed access](../k2-builder/references/native-access.md). Bind Caller to ConnectedUserFQN and enforce ownership separately. For live roles on new dedicated SQL services see [native role methods](references/native-role-methods.md).


Use SQL for relational integrity, reports and procedures. Simple K2-owned CRUD may use SmartBox. Resolve the builder profile and follow project feedback instructions. Keep SQL deployment, K2 authentication and broker runtime permissions separate. Never change a K2 system database.

## Model

Start with [manifest](references/manifest.md) and [SQL design](references/sql-design.md). Use stable single keys for mutable tables, views for projections and explicit procedure result shapes. For repeated data, index each required type-compatible parent FK and give children separate keys. Declare masterDetails and test identity propagation.

- Use governed foreign keys for controlled choices, including country codes. Reuse existing sources or provide business-admin maintenance. See [reference data](references/reference-data.md) for reusable seeds. Keep [matrix routing](references/approval-matrices.md) authoritative over saved totals.
- Map every editable database invariant into formConstraints and pass constraints, lookup and required-input metadata to SmartForms. SQL defaults alone do not make a NOT NULL broker input optional. Check literal Create defaults against live method inputs.
- [Connection and property overrides](references/sql-connection.md) cover service configuration and SQL-resident files. Store complete K2 File XML in `varchar(max)` and override the generated string to File.
- Use systemValueMappings with ConnectedUserFQN for table Create or personal procedure inputs. Attempt a conflicting caller value and test separate reporters. Restrict raw methods separately. See the builder service-case assets for scoped procedures and rollback tests.

For legacy claims fixtures use the sibling builder [role access](../k2-builder/references/role-access.md) recipe for procedure-level roles, field projections and ownership checks.

## Execute

Use `scripts/k2sql.ps1 COMMAND --manifest FILE` through `k2env.ps1 invoke` for explicit labels. See [CLI](references/cli.md). Run doctor and plan. Check database identity, scripts, grants, service instance, generated names, Data category and verification assertions. Use integrated SQL and minimum grants including VIEW DEFINITION for discovery. Keep credentials outside files.

Authorized `deploy --confirm` applies scripts, refreshes the instance, generates SmartObjects and verifies. Inspect live methods and test representative reads and writes. Report identifiers, constraints and unresolved access. Preserve deleteRemoved=false unless deletion and dependencies were reviewed. For authorized `cleanup --confirm` remove dependents first. Use `--drop-database` only for a separately authorized disposable application database.
