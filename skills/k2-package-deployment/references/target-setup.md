# What a package leaves for the target

A successful `Deploy-Package` proves only that definitions arrived. Plan the rest as part of the release. Ask first: does the target already hold this application, and is the release a promotion between maintained environments or a self-contained installer for a new server?

## Inventory

| Item | In the package | Add on the target |
|---|---|---|
| SmartObjects, Views, Forms, HTML5 workflows, categories | Yes | Compare counts and names after deployment |
| Style Profile, modern controls and their files | Yes, when selected | Name unplaced controls [explicitly](manifest.md#unplaced-asset-controls). Fetch one served file |
| SmartBox rows | Only as chosen whole [datasets](smartbox-data.md) | Load curated samples with SmartObject methods |
| SQL databases, procedures, rows | No | Scripts, before the Service Instance |
| SQL Service Instance | Referenced | Register with the source GUID, then deploy with UseExisting |
| Service account rights in SQL | No | Login, user, read, write and Execute as the application needs |
| Roles | Without members | Create or fill, then read back |
| Form and View permissions | No | Grant and break inheritance as designed |
| Workflow Start and View rights | No | Grant per process, normally to named groups. Open Start to everyone only for a demo or a request that any employee may raise. For that use the unlabelled group `Everyone` through UpdateGroupPermissions. The per-process group call stores it with a label that matches nobody |
| Translated texts | Keys only | Export, then [import](#translations) |
| Languages and the default language | No | Check before the first deployment |
| Environment fields | Referenced | Set target values |
| Addresses typed into rules, controls or task links | Yes, still naming the source | [Rewrite or replace](#source-addresses) |
| Running instances, open tasks, history | No | Start new work, or finish it on the source |

## Order

1. Check the target and change nothing: K2 build, rights of the installing account, SQL version and rights, name collisions, default language, workflow account and Runtime address. Report every problem at once.
2. Languages and default language.
3. Database, service account rights, Service Instance with a refresh.
4. Roles and members.
5. Package.
6. Workflow rights, then Form and View permissions.
7. Translations.
8. Sample or reference rows.
9. Verification.

Record each completed step per application, so a repeated run continues instead of colliding with its own work. Repeat steps that depend on settings, such as role members, because the settings may have been corrected. Refuse to overwrite an artifact the installer did not create unless the user chose an update.

## Translations

K2 stores a page's texts during deployment only when a default language is set. Without one the deployment succeeds and stores nothing. The import then fails with `No matching keys found in default locale ''`. A new server may have no default.

- Read `ManagementSite_DefaultLanguage`. Set it before deploying if it is empty, with the user's agreement on a shared server. Keep an existing value. Add missing locales to `ManagementSite_TranslationLanguage`.
- Keep the default-language rows in the import file. The import accepts a key whose default text is in the file or already stored, so such a file also repairs pages deployed earlier. If the target default differs from the source, supply the same texts under the target's locale.
- The tested import needs the columns Key, Value, Locale, Source and Description, in UTF-8 without a byte-order mark. The export has a mark. Read the returned `Errors` value, since the call itself does not fail. Clear the translation caches afterwards.

## Source addresses

Navigation rules, buttons and workflow task links can hold the full Runtime address. Prefer an environment field or relative address at design time. Before release run:

```text
python -I -B -S scripts/inspect_package_bindings.py APP.kspx --forbid https://source.example
```

It lists addresses, K2 identities and host values per package part and exits 1 while a forbidden text remains. If values must change, edit a copy of the archive before deployment, keep every other byte, and count the changed parts against the expected number. A rehearsal on the source host cannot reveal a leftover address.

## Accounts

- Workflows call SmartObjects as the workflow account, often not the K2 service account. Give it the application's engine role. `administratorFQN` in the host settings is a starting point and can be out of date. Confirm that K2 resolves it, and prove it with a started workflow.
- A new SQL Service Instance defaults to impersonation on the tested build. Copy the source's authentication choice explicitly. The wrong choice deploys cleanly and fails at the first read.
- Fixed account names and security labels in SQL, rules and recipients belong in settings.

## Running the commands

- Package and deploy one application at a time. Parallel packaging produced unusable archives on the tested build.
- K2 can write its connection string, password included, to output and to its own log beside the package. Run the command in a child process, filter the output, and remove or protect that log.
- Host Server memory can grow across many deployments. Check it between applications and agree any restart.

## Prove it

1. Rehearse with a disposable application under its own code: package, remove completely, install, then run its normal live test. Removal exposes dependencies that an update hides. Include one SQL and one SmartBox application if the release has both.
2. On the target read one SQL-backed SmartObject through K2, open a page as an ordinary user, start one workflow and complete its task, and view one translated page.
3. Report separately what was rehearsed on the source host and what ran on a second server. The first install elsewhere is a trial. Differences in configuration appear only there.
