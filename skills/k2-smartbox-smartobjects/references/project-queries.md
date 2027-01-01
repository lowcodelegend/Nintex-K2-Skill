# Native single-source project Queries

`k2app.ps1` in `k2-builder` checks and deploys these files. To run them directly, write `queries.json` beside `data.json`. Use the builder's `Resolve-K2ProjectQueries.ps1 -Manifest data.json` for a local read-only check. For a scoped synthetic project use `Invoke-K2SmartBoxQueries.ps1 Plan data.json` after its SmartBox objects exist. This checks metadata and executes a typed zero-key probe. Discover the target's capabilities. Do not query K2 system tables.

```json
{"code":"LAB","queries":[
  {"name":"LAB_ByState","source":"LAB_Job","parameters":{},"groupBy":["State"],"columns":{"State":"[State]","Jobs":"COUNT(*)"}},
  {"name":"LAB_Cost","source":"LAB_Part","parameters":{"ParentKey":"Number","Limit":"Decimal"},
   "where":"[JobId]=@ParentKey","columns":{"Cost":"COALESCE(SUM([Price]),0)","Route":"CASE WHEN COUNT(*)>0 AND SUM([Price])>=@Limit THEN 'Review' ELSE 'Standard' END"}},
  {"name":"LAB_Clock","source":"LAB_Job","where":"[JobId]=@JobKey","parameters":{"JobKey":"Number"},"columns":{"Due":"WORKDAY(4)"}}
]}
```

For a limit per category, scope rows by parent and category before summing. Check for matching rows before comparing a total with zero. Test an absent category, a split total just below the limit, equality and a changed limit. Match `>=` or `>` to the business rule.

Inspect fields with `k2schema.ps1 queries Query`. Each definition creates a SmartObject exposing method `List`. Only one scoped SmartBox `GetList` source per query. Enter column expressions without SELECT, AS aliases or FROM. Output names are the column keys. Optional where is an expression. Optional groupBy is an array of plain source properties. Wrap property references in square brackets. Use `@Name` for every declared Number, Decimal or Text parameter. Bind text as a parameter, e.g. `"where":"[State]=@Target","parameters":{"Target":"Text"}`. Never interpolate values. The [builder contract](../../k2-builder/assets/schemas/queries.schema.json) supports up to 64 definitions per file, 1–32 columns and up to 20 parameters each. Avoid reserved parameter names like Ref and Free. Zero parameters still require `parameters:{}`.

Use arithmetic, comparisons, IS NULL, AND, OR, NOT, IN, BETWEEN, CASE WHEN THEN ELSE END, COUNT, SUM, MIN, MAX, AVG, COALESCE, ISNULL, NULLIF, ROUND, ABS, LEN, TRIM, CAST AS DATE, DATEADD, DATEDIFF and GETDATE. Plain single-quoted text literals only. `WORKDAY(n)` as an entire column projects the date n weekdays after today, 1 to 30, weekends excluded. For a per-task deadline call it when that task starts, using only that task's allowance. Test an earlier task that finishes late. For keyset iteration use an aggregate such as `COALESCE(MIN([PartId]),0)` with a parent filter and `[PartId]>@Previous`. A workflow call needs exactly one row. For a scalar total use `COALESCE(SUM([Price]),0)` without `groupBy`. With grouping, an absent group returns **no row**, even with COALESCE. Use grouping for charts. Test empty, single and multiple matches.

Include every query in the access contract's `reports`, e.g. `{"name":"LAB_Cost","source":"LAB_Part","method":"List","sourceMethod":"GetList"}`. Readers need the underlying GetList grant, including the Engine role for workflow calls. A Load grant alone is insufficient. Review the actual rights and returned data. Bind Forms to the resulting List outputs. See [whole-object access](../../k2-builder/references/smartbox-methods.md).

Use distinct input parameter and output column names, ignoring case. For example, expose Category and filter with @CategoryIn. Update any calling bindings when renaming an input.

K2 refuses a column whose outermost part is arithmetic, a minus sign or brackets. Wrap it: `ROUND([Budget]-[Spent],0)` for a number, `TRIM([Town]+' - '+[Street])` to join texts. K2 cannot join a text with a date or number, so store such a label. Arithmetic inside a function, a CASE or `where` works. The local check reports this. Number inputs arrive as text, so start a sum of inputs with a number or column, e.g. `0+@Taken+@Seats<=[Capacity]`. Compare a Date with a Text parameter such as `2027-02-26`.

To change a deployed query, edit `queries.json` and run `Invoke-K2SmartBoxQueries.ps1 Update data.json confirm`. Plan lists what changed. The query keeps its ID. If you rename a column or parameter, redeploy the Views and workflows that use it. Queries are placed in `<root>\Queries`. Update moves older ones there. Cleanup also works after an edit.
 Run native Plan to verify both metadata and execution for every expression.
