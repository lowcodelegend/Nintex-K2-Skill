# Give an app one consistent layout

Use `-Layout Shell` for an app with several pages. It keeps native K2 Forms, Views, rules, lists, charts and the Worklist, and gives them a header with navigation, page headings, sections, aligned columns, status words and a phone layout. Without it the Forms still work.

The shell supplies structure and has no look of its own. Copy `design.css` and `palette.json` from `assets/shell` and decide both for this application: who uses it, how often, and what they must notice first. Leave out palette colours you do not change. The build stops while a rule is empty or the accent is still grey. Start each selector with `__APP__`.

With `k2app.ps1` put both files in the `style` folder and the keys below under `shell` in `app.json`. A page's `title` and `intro` and a list's `empty` text come from `forms.json`. Without it, write the keys to `shell.json` and run:

```powershell
& ./scripts/New-K2WorkspaceProfile.ps1 -Forms forms.json -Output profile -Layout Shell -Shell shell.json -Palette palette.json -Design design.css
```

Lists, charts, panels and the header are recognised. Add a key only for a choice the manifest cannot express. Unknown names stop the build.

| Key | Use |
|---|---|
| mark | One to three letters beside the app name |
| logo | A small SVG beside shell.json, used instead of the letters |
| nav | `top` (default) or `side`, a menu down the left of a wide screen |
| density | `normal`, `compact` for a data-heavy desk, or `roomy` for the public. Sets spacing only |
| width | `normal`, `wide`, or `narrow` for one reading column |
| pages | Title and one-line intro per Form. `tabs: false` hides a tab strip that only holds the Worklist |
| views | Per View: `kind`, `area` (queue, top, main or aside), `empty` text, `hideEmpty`, `status`. Lists also take `match` and `matrix` |
| tones, pills | Words that need another colour (`{"Blocked":"bad"}` for any column, or `{"Status":{"Blocked":"bad"}}` for one), and the fields shown as status words |
| weights, wide, narrow | Column widths by property |
| task | List `view` and the property with the K2 task title. A click on a row then opens the native task. For record pages add `button`, which navigates to that list's page, and `source`, a label holding the K2 task title. The shell hides the label and opens the task |
| activity | The `what` and `note` properties of a history list |

| Kind | Shows |
|---|---|
| hero | One welcome message and the main action |
| cards | Two to four figures |
| record | Reference, title and facts of the open record |
| figures | A panel of values shown large, such as a live budget. A long value or a sentence shows as text |
| steps | Stages in order with their state |
| tracker | Large numbered stages across the page, for someone following their own case |
| activity | History as a timeline |
| list, panel, chart | The native View in a section |
| tiles | A list drawn as a grid of cards, for a catalogue, service desk or portfolio. The wide columns head each card |
| stack | A list drawn as large one-per-row cards, for checklists and phone-first work |
| plain | The View with no section box, such as a New button. A record card puts its first quiet button in the corner |

## Layouts

- Workbench: add a second view of the record list to the record Form, `area: queue`, with `match` naming the label that begins with the open record's reference. A row click links to the same Form with that record's key.
- Matrix: `"matrix": {"rows": "Area", "cols": "Severity", "order": ["Low","High"], "title": "..."}` counts the list's loaded rows and filters on click. Raise the page size so every row is loaded, or say it counts this page.
- Tracker: put the steps list first on the record Form with `kind: tracker`, and keep stages to about five.
- Vary layouts between applications in one portfolio. Colour and logo alone read as the same product.

## Rules learned on K2 5.1

- Never move or wrap native rows. K2 shows and sizes a View through its original parents, and a moved list stays hidden. Place rows with CSS grid.
- K2 sizes chart text against a small root. Change labels through the chart's own options, not CSS, or the text overlaps.
- K2 hides a control but keeps its cell. Check for gaps when a panel shows fewer fields.
- Override borders only together with a visible invalid state.
- A record page must show the way forward. When the current person has open work on the record, name it and offer a button that opens the task. Return that from the server for this person only.
- Match a figure to the list below it by using the same filter in both.

## Check

Take full-page pictures of every page, for every role, at 1440 and 390 pixels. Look at an empty list, a long title, one overdue record, a refused page and a new record. Check that nothing is cut off, repeated or empty. Then open each task from the list and from the native Worklist. Check Designer as in [packaged assets](packaged-assets.md).

Several languages: [translate the shell](shell-languages.md).
