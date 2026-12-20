# K2 development skills 0.89.0

19 December 2026 · Local Windows server · K2 5.1021.26324.1

**Result** — A fresh SQL-backed service case app went from generated files through real K2 deployment, publication, worklist action and database verification. The last run used the installed package. Neither the HTTP redirect checks nor the isolated component test establishes that the full signed-in UI works.

[Proof prompt](PROVE-K2-0.89.0.md) · [Selected live output](K2-0.89.0-evidence.txt) · [Build and adaptation guide](../skills/k2-builder/references/service-case.md) · [Installed bundle](../dist/0.89.0/k2-skills-0.89.0-win-x64.zip)

## What changed

| Installed component | Changes and evidence |
|---|---|
| Builder 0.29.0 / environment 0.11.0 | Generate, customize, apply, deploy, resume, verify and exercise a service case from a validated environment. Per-app code, manifests, hosted assets, control package, checkpoints, evidence and Runtime links. Bound the existing importer in nintex-local after checking its method. Added explicit workflow activation to general builder deployment. |
| SQL SmartObjects 0.9.0 | ConnectedUserFQN mapping for table-backed inputs as well as procedure parameters. A spoofed reporter was replaced with the authenticated caller. The sample supplies six relational tables, an aggregate view and two personal procedures. |
| SmartForms 0.56.0 | Fixed SQL master-key resolution and shared validation reuse. Added constrained demo text, lookup selection and in-place helper reconciliation with task visibility. Moved extended design checks into a load-on-demand reference. |
| Workflows 0.19.0 | Handles singular and plural importer methods. Added opt-in publication of an exact draft, native Start/Task bindings, explicit Start checks via the builder, action-specific outcomes, silent test workflows and a primary-item start option. Form restore compares the backup and saved definition, accounting for volatile inherited IDs. |
| Web Components 0.5.0 | Gantt with accessible selection, UTC dates, invalid-input guards, read-only mode and scoped data. A package whose tag differed from the registration name failed before upload. |
| Style Profiles 0.15.1 | Included unchanged as a dependency. The recipe applies a generated teal palette and verifies three hosted assets over HTTPS. |

The access tool creates an app-scoped coordinator role with qualified membership and checks a recorded GUID. It refused a conflicting role declaration. It grants the named developer Start for this process. The workflow assigns the task to the originator for self-testing. Membership alone does not grant the role access to forms, records or workflow tasks.

## Verification

- A fresh Deploy succeeded. A separate run exercised Resume after a command-line argument failure. The final installed run used Generate, customized the heat-pump complaint text, then ran Apply, Exercise and Verify. No manual Designer publication was required.
- The final build created nine SmartObjects, ten Views and four Forms. Report a Case uses native Validate → Create → StartProcess. Service Settings maintains service targets. Case Desk has separate activity and contact lists under a case. My Cases combines the personal list, worklist and schedule. K2 returned the customized demo values, Submit case caption and both task-mode visibility rules.
- Designer draft 27 published as runtime 102 version 1. Instance 367 on case 7 reached New → Review → Resolved. Instance 368 on case 8 reached New → Review → Closed. The exercise used real SmartObject calls, the Workflow Client SDK, primary item references and worklist actions. It checked reporter, eight-hour target, contact keys, timeline inclusion and exclusion, and exact history. SQL independently returned both sequences. IDs are historical because the test app was removed.
- The rollback tests covered two simulated reporter values, timestamps, protected targets, invalid transitions, bad date ranges, progress over 100, orphan contacts and blank subjects. An early missing-key test revealed that Read echoes nonexistent IDs. That test task was closed. Retests rejected missing and completed keys, and a valid item completed in instance 364. The CLI guard is a preflight check. Production duplicate prevention belongs in a transaction.
- Turning the demo helper off, on and on again preserved the same integrated Form GUID with versions 2 → 3 → 4 → 4. Workflow verification passed after every change. Exact rollback on another disposable Form removed the integration and preserved its helper. Active checkouts remain protected.
- Structure and connector audits passed before and after importing the final workflow. The packaged CLI tests covered SmartForms validation, master-detail branching, task routing, lifecycle and IPC fixtures. Those fixtures do not establish live multi-stage runtime behavior.
- The Gantt passed isolated headless Edge tests at 320, 768 and 1280 pixels, including keyboard selection, invalid dates, duplicate IDs, literal HTML text and two actual MyTimeline rows. K2 registration and placement passed. The authenticated K2 host callback and whole-page interactions remain unverified.
- The package checksum was verified and all 207 installed files matched their ZIP entries. The source tree is edited locally. No commit, push or upstream submission was made.

## Business use and production limits

The reusable design follows intake-to-outcome work in [Nintex's Bufetat example](https://www.nintex.com/customer-stories/protecting-children-with-faster-more-accurate-processes/), the separation of cases and activities in [Appian case tasks](https://docs.appian.com/suite/help/24.3/creating-tasks-and-task-blocks.html), and time targets in [Microsoft's service-level guidance](https://learn.microsoft.com/en-us/dynamics365/customer-service/use/overview-service-level-agreements). The guide maps this to complaints, field repair, onboarding, claims and IT incidents. These are adaptation patterns. The deployed reference was a two-outcome service application with elapsed UTC hours.

Before business-critical rollout, restrict raw CRUD and admin artifacts, test denial with separate signed-in accounts, protect audit data, define retry and compensation behavior, and confirm whether child saves need an atomic procedure. Configure calendars, escalation, routing and retention explicitly. Validate the integration against the target K2 build. SaveKprx, Designer provider metadata and generated rule XML are version-sensitive. A successful lab deployment does not establish vendor support across builds.

Automatic approval blocked launching interactive Edge under local policy. Authenticated clicks, validation messages, native editable-list saves, worklist deep links, actual Gantt binding inside Runtime and multi-user permissions remain browser acceptance items. The four Runtime routes returned HTTP 302 to authentication.

## Cleanup and existing ticket project

All five disposable service-case databases, registered controls, roles, hosted assets, IIS mappings and their K2 applications were removed. The release retains installation backups and test evidence. Authentication controls were respected.

- ITSD.Submit Ticket was still checked out by KC:k2admin. Its original ticket workflow draft 19 remains unpublished. The earlier standalone demo remains separate. After the owner checks in, compare the current form to the submission manifest and review the old workflow's email events before activation. Use the new reconcile and exact-ID activation paths only after that review.
- One early test Form, ITSD.Development Check (9844eb54-cab3-4027-a66d-4979ffac579e), remains checked out under K2SQL:Administrator from an ambient provider call. The authenticated SDK refused check-in and removal. Its test workflow was deleted. The new integration uses the same configured FormsManager identity for all writes.
- Automatic approval rejected filesystem cleanup as blocked by policy. Five empty folders remain under C:\inetpub with names CSDCaseAssets, ZCXCaseAssets, ZCYCaseAssets, ZCTCaseAssets and ZCVCaseAssets. The ignored .tmp\overnight scratch area and superseded dist\case-upgrade trial output remain marked as retired. Earlier ITSupport probe files were left in place. Use only dist\0.89.0 for this release.

## Reproduce and roll back

Use the [proof prompt](PROVE-K2-0.89.0.md) in a fresh Codex session. Exercise deliberately writes two cases and consumes identity values. Use a fresh development code. The installer updates six skills and leaves other installed skills untouched.

Bundle SHA-256 is `22f29dcc70f52d635515cf2cdb1a9173d392030558174459aac351b5aaf73501`.

For the pre-upgrade binaries, run the repository installer with `-RollbackSkill NAME -BackupId ID -InstallRoot "$HOME\.codex\skills"`. Specify these first backups because the installation was retested. Rolling back skills does not revert an environment profile or application data.

| Skill | Backup ID |
|---|---|
| k2-builder | 20261218T224130617Z-98138e79 |
| k2-workflows | 20261218T224130649Z-a6499b68 |
| k2-smartforms | 20261218T224130630Z-8731f1e4 |
| k2-sql-smartobjects | 20261218T224130639Z-5b750e3a |
| k2-style-profiles | 20261218T224130644Z-492c8f38 |
| k2-smartforms-web-components | 20261218T224130635Z-973ccbbe |
