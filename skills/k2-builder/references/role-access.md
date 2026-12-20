# Role-based access to K2 forms and data

This fixture mirrors role membership into SQL. For new role-sensitive applications use [K2-managed access](native-access.md). SmartObject ACL readback does not prove direct method protection.

Choose authorized users and an access matrix before building. Separate application roles from deployment, platform administration and workflow Start. Use an ordinary account for negative K2 tests. Management accounts can bypass artifact restrictions.

## Fresh claims development project

Use a validated local profile, local SQL Server, a new code and a private directory. Run from k2-builder in PowerShell 7. Create members.json with exactly four nonempty arrays of verified K2 user FQNs. Never include credentials. The example shows placeholders.

```json
{
  "Requester":["LABEL:requester"],
  "Reviewer":["LABEL:reviewer"],
  "Manager":["LABEL:manager"],
  "Administrator":["LABEL:app-admin"]
}
```

```powershell
$p=@{EnvironmentName='nintex-local';Code='EXP';Directory='C:\K2Apps\EXP'}
& ./scripts/new-claim-service.ps1 @p -Mode Deploy -RoleAccessFile ./members.json -Confirm
& ./scripts/new-claim-service.ps1 @p -Mode Verify
```

For inspection use Generate first in a different directory. ReviewTest is a separate workflow example. Stop on failure and inspect receipts before making changes. Deploy publishes a private store behind a procedure-only SQL facade, 12 SmartObjects, six Views and eight Forms. Entitlements stay empty until role ownership and ACL verification pass. This development example supplies read-only pages and protected service methods.

| Application role | Native home button | Data boundary |
|---|---|---|
| Requester | Open My expenses | Own draft, lines and file methods, revisions and replay checks |
| Reviewer | Open Review expenses | Eligible standard queue, excludes own claims, requires workflow outcome for decision |
| Manager | Open Expense totals | Counts and totals by stage, no identifiers |
| Administrator | Open Access report | Role counts only, no grant management or platform elevation |

Use `CODE.Requester home` and the equivalent other role home URLs. These are separate role-scoped menus. Multi-role users get the union of allowed pages. My roles lists only the connected account’s entitlements. The Form property `navigateToForm` names a different declared Form on the same HTTPS Runtime. It adds a native button and Navigate rule. Keep sensitive fields out of unauthorized result schemas and actions out of unauthorized pages. Always enforce the operation on the server.

## Apply the pattern elsewhere

- Use the generated policy.json and per-role files as templates. Classify every project Form, View and SmartObject, including headers. Bind each object to its exact name, kind and list of role suffixes. Reserve and verify the prefix before writes. Never reuse a shared prefix.
- Through k2env invoke, run k2access.ps1 ensure-role ROLE_JSON confirm for each owned role, then Set-K2RolePolicy.ps1 Plan POLICY_JSON, Apply POLICY_JSON confirm and Verify POLICY_JSON. Use absolute paths. Require an existing independent management profile for recovery. The policy replaces inheritance only on fresh, fully classified objects with no custom grants. It grants Execute to the selected roles and records IDs and the policy hash. Existing custom security or drift stops the operation. The SDK changes are sequential. Inspect any partial failure before retrying.
- Use a separate SmartObject per sensitive procedure. A shared multi-method SmartObject needs enforcement inside each method. Map Caller from ConnectedUserFQN. Reject missing entitlements before any operation. Keep the store and direct SQL execute access private. Protect writes by owner, stage, revision and workflow outcome. A client role, hidden field or filter is never sufficient.
- This template uses static direct users. K2 role and SQL membership are verified snapshots. External membership changes require coordinated updates and testing on both layers. Disable affected routes and data access before changing membership. Never assume cache expiry or automatic synchronization.
- For retirement, follow [claims cleanup](claims.md) and remove only receipted project roles with k2access.ps1 remove-role ROLE_JSON confirm. Undo POLICY_JSON confirm restores the original inheritance on an unchanged deployment. It can reopen inherited access. Use only for approved rollback after isolating the data.

## Proof

Use one requester and an empty disposable store for optional sample isolation. This creates two drafts. Test one expected role per dedicated session. Only add -UnrestrictedAccount when prior SDK inspection confirms the platform override. It checks SQL rejection in place of a native denial. Verify K2 denials separately with ordinary users.

```powershell
& ./scripts/New-K2RoleSamples.ps1 -Directory $p.Directory -Confirm
& ../k2-smartforms/scripts/Test-K2Runtime.ps1 -Manifest "$($p.Directory)/claim-forms.json" -Code $p.Code -Journey role-access -Authentication Attended -SessionName attended-peer -Role Requester -RoleSamples
```

Check the authorized button and destination, role-specific fields, absent peer data and denied direct URLs. K2 can return HTTP 200 on a denial page. Require the named K2 error and no rendered content. SQL denials require the explicit role exception. A redirect, timeout or empty list cannot establish denial.

For an SDK deployment user enrolled in the matrix, invoke test-claim-policy.ps1 CLAIM_SQL_JSON confirm through k2env. Append samples only after seeding. This checks the bound identity, allowed and denied methods and, for a requester with samples, cross-owner update rejection. Never add a role simply to make the test pass.
