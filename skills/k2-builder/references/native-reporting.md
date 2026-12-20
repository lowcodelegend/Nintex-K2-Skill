# Native reporting recipe

Ask what decision the dashboard supports. Suggest status distribution, period trends, outstanding work, authorised totals or overdue work only when relevant. Avoid large transactional list downloads and per-row lookups.

K2 5.10 [Query methods](https://help.nintex.com/en-US/nintexautomation/userguide/5.10/Content/Create/SmartObjects/AdvancedSmartObjectsQueryMethods.htm) read a single source SmartObject. A reporting SmartObject can host separate methods. Recheck on upgrade. Test caller scope before aggregation. For cross-object calculations consider authoritative snapshots, independent metrics, supported projections, a dedicated SQL extension or SQL-owned storage. ADO.NET capabilities alone do not establish Designer support.

1. Specify a report JSON file such as
```json
{"source":"AST_Record","method":"ByCategory","reportingObject":"AST_Reports","output":"Total","group":"Category","view":"AST.By Category","aggregate":"COUNT","title":"Assets by category"}
```
2. Run Builder scripts/New-K2DashboardQuery.ps1 REPORT. Use absolute paths via k2env invoke with REPORT MANIFEST Validate for live SDK metadata or REPORT MANIFEST Read for a read-only result shape and row count. The second argument is an application manifest with a validated K2 connection. Use COUNT, SUM, MIN, MAX or AVG and field for values. Omit group for a single metric. The helper accepts simple identifiers and an already scoped source.
3. Add the query to the specified Advanced SmartObject using Designer's Query method wizard. Verify the published method, numeric outputs, zero rows, permissions, execution identity and result correctness against source data for two users. SDK query reads alone do not publish a method.
4. Incorporate the returned View in the Forms manifest after checking the target's [Dynamic Chart](https://help.nintex.com/en-US/nintexautomation/userguide/current/Content/Create/K2Designer/Controls/DynamicChart/DynamicChart.htm) registration and SmartObject mapping. Add the reporting endpoint to the access contract. Check native labels, summary, keyboard alternative and drill-down scope. Analyse package references and revalidate on target.
