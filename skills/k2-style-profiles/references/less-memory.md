# Less compiler memory and asset hosting

Prefer native Forms, native profile settings for colours, then [package-carried resources](packaged-assets.md) for approved workspace CSS or JavaScript. If an internal K2 resource URL is unsuitable, use an existing approved HTTPS host. Avoid changing IIS for each app. An IIS virtual directory is [configuration](https://learn.microsoft.com/en-us/iis/configuration/system.applicationhost/sites/site/application/virtualdirectory). Writing directly to a physical site root can also expose assets on other sites using that root.

## Measure one operation

Run `./scripts/Get-K2StyleMemory.ps1` in PowerShell 7 on the IIS server. Select another pool with `-Pool`. Add `-LocalSql` only when permitted to read the local default SQL instance. It reports counts and memory, never raw command lines, connection details or SQL text. The script makes no settings or process changes.

Compare a quiet baseline, the operation itself and the first fresh Designer and Runtime loads. Keep the worker IDs and start times. Distinguish resident memory from private committed bytes. Record SQL [low-memory flags](https://learn.microsoft.com/en-us/sql/relational-databases/system-dynamic-management-views/sys-dm-os-process-memory-transact-sql) and [waiting grants](https://learn.microsoft.com/en-us/sql/relational-databases/system-dynamic-management-views/sys-dm-exec-query-memory-grants-transact-sql). A new pool process, unrelated writes or a cold cache can invalidate a comparison.

On a self-hosted dev VM, a single IIS worker retained 29 K2 Node processes running `less_minify.js`. Six earlier IIS mapping additions or removals each coincided with four starts during wider activity. Registering a carrier, switching a profile and opening its Forms kept the count at 29. Removing one superseded mapping and reopening Designer and Runtime took it to 31. These observations support avoiding configuration churn. They do not establish a product defect, a fixed increment or a universal threshold.

## Recovery

When SQL grants stall, pause new deployments. Record the current stage. Check whether any write committed before retrying. Use authorized operational procedures. Never patch K2 scripts, disable Less, kill individual children or schedule restarts as part of generating an app.

On this dev VM an operator used [EmptyWorkingSet](https://learn.microsoft.com/en-us/windows/win32/api/psapi/nf-psapi-emptyworkingset) once on the verified pool worker under measured physical pressure. The queue cleared and the operation continued. Trimming [resident pages](https://learn.microsoft.com/en-us/windows/win32/memory/working-set) can cause later page faults and leaves private commitments in place. It is a temporary intervention. If a pool restart is justified, coordinate downtime, drain active requests, then check both sites, sessions, workers, SQL and the last durable app operation. Never assume that a stalled publish failed.
