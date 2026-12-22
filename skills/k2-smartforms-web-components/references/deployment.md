# Registration and recovery

Require Nintex Automation K2 5.9+ with modern custom controls and the appropriate rights. Use Control Administrators for Management operations. See [Nintex Management](https://help.nintex.com/en-US/nintexautomation/userguide/current/Content/K2-Management-Site/CustomControls/CustomControlsManagement.htm). Use the modern ZIP format. Never install a DLL, use legacy control utilities or write to the K2 database.

## Standalone on the selected target

Run [validation and rehearsals](testing.md) first. Use the selected builder profile with k2env invoke and explicit connection flags. These examples assume an authorized integrated connection to localhost. Use the profile's protected environment variable for explicit authentication.

```powershell
$ctl = './scripts/k2controls.ps1'
& $ctl doctor
& $ctl list
& $ctl deploy --tag orders-chart --package ./orders-chart.zip --confirm
& $ctl verify --tag orders-chart --package ./orders-chart.zip
```

A create stops on a tag collision. The command validates the actual ZIP bytes before connecting, calls UploadDraft and RegisterControl through the K2 system CustomControlManagement SmartObject and reads back the registered ID and ZIP. The local validation budgets are 32 MiB ZIP, 64 MiB expanded, 1 MiB manifest and 512 members. The target can impose lower limits.

## Existing controls

Inspect direct usage and dependent Forms before any edit. For an approved update use the existing GUID and a fresh backup path. The following illustrates a compatible change only.

```powershell
& $ctl inspect --tag orders-chart
& $ctl backup --tag orders-chart --expected-id $id --backup ./before-review.zip
& $ctl deploy --tag orders-chart --expected-id $id --package ./candidate.zip --backup ./before-write.zip --confirm
& $ctl verify --tag orders-chart --expected-id $id --package ./candidate.zip
```

The live ZIP is available in the List method's ZipFile field on the tested server. An update or deletion automatically saves the previous ZIP and SHA-256 before writing. The default directory is `%LOCALAPPDATA%\K2Skills\ControlBackups\<GUID>`. Existing backup files are never replaced. The updater checks dependencies and checkouts, rechecks the identity and registered bytes after draft upload and checks the registered ZIP after saving. These checks cannot lock out other administrators. Coordinate a change window. Refresh Management before comparing a UI download.

For production, heed Nintex's warning about editing a control with live instances. Prefer a parallel tag and explicit migration for breaking resource, event, method, property or data changes. Verify on an authorized separate target before promotion. Use K2 Package and Deployment for application promotion where applicable. Inspect the actual packaged dependencies and resources with the package skill. Independently validate each source ZIP. Manual Management and P&D operations do not run this CLI's safeguards. See [Nintex considerations](https://help.nintex.com/en-US/nintexautomation/userguide/5.9.1/Content/Create/K2Designer/Controls/CustomControl/CustomControls.htm).

## Profile links

`inspect` checks visible Style Profiles for named resource links even with zero dependency rows. Use `check-removal --tag TAG --expected-id GUID` for a read-only test. A control can serve CSS or JavaScript without appearing on a Form. Switch or detach all such links before replacing or deleting it, then recheck. The one exception is a revision of a `code-profile-assets` carrier under its own `CODE.Workspace` profile, named with `--linked-profile GUID`. Also inspect consumers outside the visible K2 inventory. [Packaged profiles](../../k2-style-profiles/references/packaged-assets.md) use a generated contract and exact filename URLs.

## Verification and recovery

Refresh the landing page and run the [Designer and Runtime checks](testing.md). A metadata match alone cannot establish these results. If a resource returns 500, compare the requested hash against the previous version. Retry in a fresh tab without browser caching and check server logs. A stale compiled Form on this dev target requested the previous hashes after registration. With verified stale evidence and authorization, clear only the affected application cache, then verify fresh resources and each consumer. The [Nintex cache reference](https://help.nintex.com/en-us/k2five/devref/current/Content/Controls/Debug-Ctrls.htm) is legacy documentation. Verify applicability first. This server responded to `/Runtime/CacheControl.ashx?m=clear`. Avoid routine cache clearing, IIS recycling and service restarts.

Keep target, tag, ID, time, dependent versions, hashes and sanitized evidence. Restore a verified compatible ZIP with the same guarded update procedure when authorized. If the original caused a host failure, keep it offline for diagnosis and use a corrected build. For intentional deletion remove all consumers, recheck usage and run `cleanup --tag orders-chart --expected-id GUID --confirm`. The command backs up the control and refuses dependencies. Confirm absence and recheck Designer.
