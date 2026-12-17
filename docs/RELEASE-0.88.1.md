# K2 Skills 0.88.1

This patch includes SmartForms CLI 0.55.1 in the full Windows x64 suite.

## Fix

List search verification follows each native result target ID to its primary View field and checks the system name. Previously a display label such as Show ID could cause a valid ShowId mapping to fail. Missing, duplicate and misdirected mappings now identify the affected property. Existing listSearch manifests need no changes.

## Verification

A disposable JSSP broker reproduced the previous failure with echoed required inputs and empty SelectReturnProperties. Both SearchShows(Query) and ListCast(ShowId) passed deployment, Designer hydration and live verification with the input column either visible or omitted. K2 client calls returned the expected fixture rows. Capture GetShow and a SQL List search also passed. The fixture used deterministic local data. The external TVMaze API was outside this test.

The workflow importer remains at 0.19.0-spike.4. See the 0.88.0 upgrade notes for importer configuration and publication in Designer.
