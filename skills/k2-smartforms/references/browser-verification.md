# Attended Runtime browser verification

Use this path when the K2 Runtime requires interactive OIDC, forms authentication, MFA, or Conditional Access. Keep management verification and Runtime verification separate: `k2forms verify` proves deployed definitions and route reachability; attended browser evidence proves rendering and user behavior.

## Keyboard and accessible names

Install `axe-core@4.10.3` alongside playwright-core in the local runtime cache. Run `Test-K2Runtime.ps1 -Manifest FILE -Journey accessibility` on authorized Forms whose load and focus rules are safe. It opens each default screen, tests selected naming, contrast and ARIA rules and samples up to 40 Tab stops. Output contains rule counts and focus positions. Review incomplete results, repeats and limits manually. Check every state, dialogs, error announcements and reading order separately. Findings fail the check. Never equate a clean sample with compliance. Use isolated page routes for previewing generated assets before changing a retained app.

For error announcements, field correction and modal focus use the [client interaction journey](keyboard-interactions.md).

## Shared Runtime runner

For an application you designed, use the [project browser helper](project-browser.md).

Use the SmartForms scripts for any K2 skill that produces or consumes a Runtime screen. Confirm trusted manifest, environment, synthetic data and test scope. Install Node with playwright-core in the approved tool environment. The runner also detects the local cache installed with `npm install --prefix "$HOME/.cache/k2-runtime" playwright-core@1.66.1 --ignore-scripts`.

```powershell
./scripts/Test-K2Runtime.ps1 -Manifest ./case-forms.json -Journey case -Code APP -EvidenceDirectory ./new-evidence
./scripts/Test-K2Runtime.ps1 -Manifest ./case-forms.json -Journey submit-resolve -Code APP -Confirm
```

- Auto reconnects to the dedicated session for the same origin. For Windows authentication set verification.runtimeAuthentication to Integrated or pass -Authentication Integrated after checking the site. K2 management and Runtime login may differ. Integrated runs headless with the normal browser identity. No login overrides. For OIDC or MFA use -Launch after requesting attended sign-in. A blocked launch needs the one-line shortcut below. Complete reauthentication in Edge. The runner waits on navigation. On interrupted writes reconcile first.
- The default inspect journey opens declared Forms and checks visible Runtime controls. The case journey expects the unchanged service-case recipe. It checks three widths, invalid input, example values, category guidance, header navigation and schedule AJAX counts. Empty validation deliberately clicks Submit. Only use the case journeys on disposable data with permission to write. Keep screenshot files local. A new evidence directory prevents accidental overwrite.
- submit-resolve also creates a unique test case, confirms the disabled button, opens the native Worklist, verifies the exact row ID and generated subject, then resolves its task. Verify SQL history and workflow status afterwards. On a failure after persistence use -Journey resume-resolve -CaseId N -TestSubject 'Runtime test <digits>' -Code APP -Confirm only after confirming exactly one pending task. Never replay Submit after uncertain completion. A saved case without a process requires explicit reconciliation.
- Only the newly registered extender error triggers a bounded retry on a clean GET. Do not recycle shared services as a default. Treat HTTP 200 errors, login pages, missing controls, blank data and unverified task actions separately.

## Keycloak and interactive sign-in

For approved dedicated Keycloak profiles see [saved Edge sign-in](saved-sign-in.md). Use the paired launcher for two identities. The ordinary launcher remains interactive.

Prefer the normal approved integrated browser when it already authenticates. Otherwise launch a separate Edge profile in the attended desktop session. For a standard HTTPS landing page use this shortcut from the skill root.

```powershell
./scripts/Start-K2RuntimeSignIn.ps1 -RuntimeUrl 'https://k2.example/Runtime/Form/APP.Case/'
$session="$env:LOCALAPPDATA/K2Skills/Sessions/attended-dev.json"
./scripts/k2forms-runtime-browser.ps1 Wait -SessionPath $session -ExpectedSelector '.runtime-form .view' -ExpectedText 'Request help'
```

Use the same SessionPath for Status, Capture and Stop. Prefer a screen-specific selector. A Keycloak login document can have the exact Runtime URL and HTTP 200. Wait rejects password, one-time code and Keycloak pages. Capture requires visible controls and supplied assertions before taking a screenshot. Do not take evidence during a redirect. Use only a dedicated dev identity and synthetic rows. If automatic approval rejects launch, explain why, supply a short operator-run command, and continue SDK tests. Never request passwords or reuse the operator’s everyday browser profile.

## Start and authenticate

Run the browser helper in the signed-in user's Windows session, never from a Windows service:

```powershell
scripts/k2forms-runtime-browser.ps1 Start `
  -RuntimeUrl 'https://k2.example/Runtime/Form/APP.Case/' `
  -AllowedAuthHost 'login.example.com'
```

The helper starts visible Edge with a dedicated profile and a DevTools endpoint bound to `127.0.0.1`. The user completes OIDC and MFA directly in Edge. Do not ask for, record, or automate credentials.

The MCP or service wrapper may launch or monitor a user-session helper, but it must not attempt interactive login from Windows service Session 0. Never expose the DevTools port beyond loopback.

After login:

```powershell
scripts/k2forms-runtime-browser.ps1 Wait
scripts/k2forms-runtime-browser.ps1 Status
```

`Wait` attaches only after a page returns to the recorded Runtime origin. The readiness check rejects a detected sign-in screen before collecting evidence. `Status` removes query strings and fragments and flags external hosts that were not declared with `-AllowedAuthHost`.

## Capture evidence

Exercise the normal Form manually. Capture each material checkpoint with assertions that do not disclose page content:

```powershell
scripts/k2forms-runtime-browser.ps1 Capture `
  -Checkpoint 'create-reload' `
  -ExpectedSelector 'body' `
  -ExpectedText 'Saved' `
  -ExpectedUserText 'K2Admin' `
  -ConfirmManualAction
```

The helper writes a PNG and adjacent JSON under the current user's local application data unless `-Output` selects another `.png` path. Treat screenshots as potentially sensitive. Never commit browser profiles, screenshots, cookies, tokens, or session material.

`operatorAttested=true` means the user confirmed that the named action happened before capture. DOM checks remain boolean evidence; the JSON never contains body text, cookies, headers, query strings, or fragments. If the application does not visibly render the principal, omit `-ExpectedUserText` and record the identity through an approved application-specific user indicator.

Capture at least:

- authenticated initial render and the visible expected identity when available;
- Create followed by reload/read of the persisted record;
- list selection and detail loading;
- Update followed by reload;
- Delete plus confirmation and absence;
- lookup population, validation messages, and responsive layouts;
- workflow start, Worklist population, task open/action, and final state where applicable.

Run `Stop` when finished. It closes only Edge processes using the recorded dedicated profile and retains that profile for approved session reuse. OIDC expiry is expected: start the browser again and let the user reauthenticate. Do not extend a session by copying cookies or tokens.

## Evidence interpretation

Do not promote a route redirect, screenshot, or technical DOM assertion into a behavioral pass by itself. Manual checkpoints require the corresponding action, post-action assertions and `operatorAttested=true`. For automated runs retain assertions and verify durable effects separately. Report missing checkpoints as skipped errata.

For unattended CI, run management verification only unless an approved interactive Windows runner and dedicated test identity are available. OAuth client credentials, device-code tokens, injected headers, and authentication bypasses do not substitute for a real SmartForms Runtime user session.

Anonymous Forms do not reuse this authenticated profile. For an anonymous Form with native Calendar controls, follow [anonymous-calendar-runtime.md](anonymous-calendar-runtime.md): use a disposable cookie-free browser profile, inspect only the exact culture request, and never save a HAR or screenshot that contains the anonymous token value.

For two accounts use separate `-SessionName attended-dev` and `-SessionName attended-peer` on both sign-in and test scripts. Confirm different Runtime identities with isolated test records. Test allow, deny and restoration by behavior, including HTTP 200 denial pages. Stop both dedicated sessions when finished. For the current service fixture, run `-Journey measure` for timing and layout samples and `-Journey edit-detail -Confirm` for a real staged child save and reopen. Reconcile any interrupted write before retry.
