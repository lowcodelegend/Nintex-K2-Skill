# Translate the shell

Offer a language selector in the header whenever an application has translations (ask which ones the application needs). List only languages that K2 has configured and that the app has been translated into:

```json
{"languages": [{"code": "en-US", "name": "English"}, {"code": "fr-FR", "name": "Français"}, {"code": "ar-AE", "name": "العربية"}]}
```

The first entry shows when the Runtime culture matches none. The choice is kept in the browser, applies to every shell application on the server and is passed to K2 as `_ui-culture`. Right-to-left layout follows from K2.

Fixed wording held in application data (statuses, stage names, activity notes, generated sentences) goes in `text` too, with `{}` for a part that varies, such as `"{} approved."`. It is translated on screen only, so rules and saved values keep the original. Name the columns that hold people's own words in `verbatim` (default `Subject`, `Title`).

Use K2's native translation for captions. The shell adds a few words of its own (page titles and introductions, empty-list sentences, matrix titles), which K2 translation never reaches. Give them in shell.json, keyed by two-letter language code and the English words:

```json
{"text": {"fr": {"No licences yet.": "Aucune licence pour le moment."}}}
```

The shell picks the language from the Runtime culture. Translated column headings are matched by position, so keep the list's columns in the order forms.json declares them. Words stored in the database are application data and need their own translation.
