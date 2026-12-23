# K2 Runtime languages

Recommend a language selector in the application header ([shell](../../k2-style-profiles/references/shell.md#other-languages)) as standard. Ask which locales, fallback, right-to-left requirements and language preference apply. Separate platform text, application captions, domain values and user content. For a maintained app prefer native translation for SmartForms. Document any profile-only demo explicitly.

## Native path

1. Read [Localization](https://help.nintex.com/en-US/nintexautomation/UserGuide/current/Content/Localization/Localization.htm) and [Runtime translation](https://help.nintex.com/en-US/nintexautomation/UserGuide/current/Content/Localization/RuntimeTranslation.htm) for the target build. Confirm the default and selected locales in Management. On the tested K2 5.10 server the read-only SmartObject methods were `ManagementSite_DefaultLanguage.GetList` and `ManagementSite_TranslationLanguage.GetList`. Discover actual metadata. Keep environment-wide settings and other applications untouched.
2. Build and check in the native Views and Forms. Inspect Forms Translations for generated keys and their usages. Check older or SDK-generated definitions explicitly. Save and check in a reviewed definition through Designer if keys are absent. A translated pager alone proves only platform localization.
3. Export the existing translations securely. The export covers the environment. Keep it outside source control. Match exact keys and usages to this app. Retain default values, locale codes, sheet structure and headers. Review shared keys, missing labels and conflicts before importing only the approved changes. Import can overwrite existing values. Never match by English caption alone.
4. Rehearse transfer separately from P&D. Native translation values require their own export and import. Verify keys again at the target, retain a rollback export, and compare other apps before and after. Include this work in delivery and support notes.
5. Test the browser or Workspace preference, then use a [test URL](https://help.nintex.com/en-US/nintexautomation/UserGuide/current/Content/ReferenceInfo/QueryStringParameters/QueryStringParameters.htm) such as `?_ui-culture=ar-AE` to isolate one locale. Preserve existing form parameters. Check both with and without the profile. Check RTL, date and number conventions, mixed-script identifiers, grid headers, task actions, dialogs, validation, keyboard focus, missing values and reload. Check changes with unsaved edits.

## Optional presentation

The generated `languages: en-ar` demo uses [the profile catalogue](../../k2-style-profiles/assets/workspace/ar.json), form direction and a browser preference. It does not provision native translations or change a K2 user's settings. Use it for an approved demo or controls the profile owns. Avoid translating the same native control twice. If native keys own the text, use a separate adapter only for remaining custom UI. A language switch cannot change the caller, action codes, permissions or the stored wording of a decision.

Localize display values for controlled vocabularies separately where needed. Preserve machine keys, submitted text, filenames and identities. Verify all business rules with each locale before describing the app as bilingual.
