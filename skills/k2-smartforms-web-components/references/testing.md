# Control tests

Use the script directory of this skill. Python 3.10+ and Node.js on Windows PATH run offline package checks. The pinned CSS parser and its licenses ship under scripts/vendor. Edge with playwright-core is required for browser tests. The wrapper uses NODE_PATH or the existing K2 Runtime tools directory. Use trusted code only in browser rehearsals. The parser and Node syntax check do not execute package scripts.

## Before registration

```powershell
& ./scripts/validate-control.ps1 -Source ./orders -Tag orders-chart
& ./scripts/Test-ControlBrowser.ps1 -Source ./orders,./shipping
& ./scripts/package-control.ps1 -Source ./orders -Output ./orders-chart.zip
& ./scripts/new-smartforms-placement.ps1 -Source ./orders -Output ./placement.json
& ./scripts/validate-control.ps1 -Package ./orders-chart.zip -MatchSource ./orders -Placement ./placement.json -Tag orders-chart
& ./scripts/k2controls.ps1 check-package --tag orders-chart --package ./orders-chart.zip
```

Use the actual Form plan instead of placement.json when available. A single source is enough to test the host. Include other controls that may appear on the same page to exercise both orders. The offline test blocks network calls. It loads styles with zero controls first, then registers twice, connects two instances, compares unrelated elements at 360, 768 and 1280 px, and removes the instances. Supply local fixtures for application-specific behavior.

Use `Test-ControlBrowser.ps1 -SelfTest` for both templates, the known failure calibration, repeated assignments, rendering failures, disconnects, keys, Gantt date, progress and refresh behavior. With playwright-core available, `node scripts/test-gantt.cjs ROWS.json` can also test a sanitized real SmartObject array. The release build runs the tests in scripts/test_control_validation.py and the browser self-test.

## After registration

Open a fresh Designer landing page with the approved SmartForms browser session. Use the profile's HTTPS origin. The local VM also permits the explicit localhost Designer URL. For integrated authentication pass -SessionName integrated. For OIDC use the dedicated attended-dev or attended-peer profile, sign in through Edge and repeat on expiry. Never save authentication state in artifacts.

```powershell
& ./scripts/Test-ControlBrowser.ps1 -DesignerUrl https://host/Designer/ -Tag orders-chart,shipping-chart
```

This read-only check opens and closes a new tab. It verifies the registered tags, requested stylesheets, parsed browser selectors, asset failures and the surrounding page with and without those sheets. It expects the landing shell and linked control CSS used on the tested server. For other builds, inspect equivalent evidence manually. Missing evidence is inconclusive.

For new controls also place, save, reopen and inspect the control and rule mapping on a disposable View. For an in-place repair preserve existing versions. Compare dependency IDs and checked-in definitions. Retry Designer in a clean tab and test every consuming Form in signed-in Runtime, including a second control when relevant.

Check keyboard, focus, 200% zoom, long content, mobile width, read-only, disabled, empty, loading, error, refresh and malformed rows. Verify list counts against authorized data, rule events exactly once and invalid input stopped before persistence. Inspect actual styles, resource status and browser exceptions. End the release on unexpected page changes, unstyled controls, stale results or failed assets. Keep sanitized evidence and report untested paths.
