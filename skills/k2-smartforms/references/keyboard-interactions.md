# Client-side validation and modal tests

Run one reviewed keyboard action per test page. Use a trusted development manifest and an authenticated browser. The generated service-case project includes intake-validation.json. From a new solution directory run in PowerShell 7:

```powershell
& "$HOME/.codex/skills/k2-smartforms/scripts/Test-K2Runtime.ps1" -Manifest ./case-forms.json -Journey interaction -InteractionFile ./intake-validation.json -Confirm
```

For a local preview add `-PreviewAssets PATH` pointing at a trusted folder of CSS and JavaScript you have reviewed for the signed-in session. It must supply all source filenames from the deployed style-profile-manifest.json beside the Form manifest. The runner matches the same Style Profile, HTTPS origin and exact hosted targets. It substitutes assets only in the test page and records hashes. Missing assets fail the run. Compare the original run, the preview and a fresh original run. No deployment occurs. Preview code runs with the signed-in user's browser privileges during page initialization.

Inspect the Form's initialization, focus, blur and action rules first. Use only local client interactions with synthetic inputs. Initialization runs online. After load the test disables networking on its page and intercepts requests before focusing the trigger. Blocked requests fail the check. This is unsuitable for server-rendered dialogs, external windows, service workers, downloads and actions that require persistence. Do not rely on browser interception as an authorization boundary.

Supply a manifest Form name and unique CSS selectors. Enter activates the focusable trigger. A validation test identifies actual invalid inputs, including text areas inside invalid wrappers. It checks the first invalid field for focus, every matched control for aria-invalid and a live region for a text update. For example:

```json
{
  "form":"ABC.Report a Case",
  "trigger":".runtime-form [name='Create Button']",
  "invalid":".runtime-form input.invalid,.runtime-form .invalid textarea",
  "liveRegion":".k2-case-error-count",
  "corrections":[
    {"field":"[name='Subject Text Box']","example":"Synthetic subject"},
    {"field":"[name='Details Text Area']","example":"Synthetic description"}
  ]
}
```

Optional corrections need a named live region. Use text fields only. Expect one fewer error after each Tab, an announcement while errors remain and no stale alert at the end. Check native-only projects separately. The optional English service Style Profile adds semantics to native validation on Report a Case. It leaves business rules in K2. Respect existing ARIA attributes and adapt to the project's language.

For a modal use a separate contract:

```json
{
  "form":"ABC.Request",
  "trigger":"#preview",
  "dialog":"#preview-dialog",
  "dismiss":"button.cancel",
  "returnTo":"#preview"
}
```

Dismiss is scoped to the modal. Omit it for Escape. Omit returnTo for the original opener. The runner checks modal name and semantics, focus entry, reverse and forward Tab boundaries, close and focus restoration. A timeout or server dependency is inconclusive. Verify real screen reader output, order, nested dialogs and error wording manually. A DOM update alone cannot establish what was spoken.
