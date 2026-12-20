# Dedicated Edge sign-in for Keycloak

Use PowerShell 7.2+ and Node 22+ in Program Files on an authorised Windows test desktop. Reuse an existing authenticated session when possible. Only use automatic submission with permission for the specific test identities. Never access saved passwords, tokens or cookies. Keep MFA and account selection in Edge.

The trusted user-local file `$env:LOCALAPPDATA/K2Skills/Keycloak.json` is separate from app manifests. Check its four public settings against the approved K2 sign-in flow. Do not derive trust from an arbitrary redirect. Example for a standard Runtime path:

```json
{
  "landing": "https://k2.example.test/Runtime/Form/APP.Home/",
  "realm": "https://id.example.test/realms/Example/",
  "clientId": "Example",
  "callback": "https://k2.example.test/Runtime/account/signin-oidc"
}
```

From the SmartForms skill root:

```powershell
./scripts/Start-K2SavedSignIn.ps1 -Which Owner -UseSavedSignIn
./scripts/Start-K2SavedSignIn.ps1 -Which Peer
./scripts/Start-K2SavedSignIn.ps1 -Which Both -UseSavedSignIn
```

Omit the switch for manual sign-in. Owner maps to attended-dev on loopback port 9346 and Peer maps to attended-peer on 9347. Each invocation opens a landing tab or a fresh dedicated window. It never submits a pre-existing tab on reconnect. Automatic mode allows one click only on the pinned Keycloak login form when both fields match Edge autofill. Treat `rejected`, `attend` or `mfa` as a handoff to the operator. Do not retry rejected logins. Check each result's `ready` property before proceeding. A ready page proves rendering only. Check the expected identities and permissions separately before any writes. Run Test-K2Runtime.ps1 with the matching SessionName after authentication.

For an approved read-only Runtime pass run `./scripts/Test-K2Runtime.ps1 -Manifest FORMS -SessionName attended-dev -Journey inspect -UseSavedSignIn`. The same option supports accessibility and attended-peer. The saved landing must belong to that Runtime. Stop on an uncertain result and resume without the switch after manual sign-in. Check the effective identity before a separate write journey. Never loop sign-in or replay a write.

Fresh dedicated Edge launches request --hide-crash-restore-bubble. This is best effort and leaves Edge policy and everyday profiles unchanged. Do not close an active test session just to pick up a flag. For offline checks run `node scripts/test-keycloak-autofill.cjs` and `./scripts/k2forms-runtime-browser.ps1 SelfTest`.
