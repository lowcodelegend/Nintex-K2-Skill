---
name: k2-builder
description: "Use when building, changing, checking or removing a K2 Five application. Start here for a new app: data, pages, approval, roles and style. Not for a single specialist repair."
---

# K2 application builder

For a new app: plan, build, compare with the plan. A new app needs only this page, the file guide and the sample named below. [Other work](references/other-work.md) is for SQL data, method rights, existing solutions, ready-made examples and a first connection to a server.

## 1. Plan before you open anything else

The request is short. Work out what the people doing this work would expect, and write the answers in `PROGRESS.md`:

- **People.** Who asks, who decides, who keeps the app running, who only looks something up?
- **Their work.** Follow each person once when all goes well and once when plans change. What do they see first? What do they choose, and from what? How do they notice that something waits for them, learn the outcome and find it again later?
- **Records.** What is stored about each thing? What does it have many of? Those are records of their own. Which rules need a stored limit, a count or a date, and what happens exactly at the limit?
- **Pages.** For every job, the clicks from that person's first page to the result. Every list, limit or setting the app relies on needs a page where someone maintains it.
- **The request.** Copy each sentence and name the page or workflow step that delivers it.

In an attended build, ask about choices that change the result. Otherwise choose and note the default.

## 2. What K2 does differently

- **K2 reads one object at a time.** A list, drop-down, query or page panel cannot look up a name in another object. Store the name people know next to the key: `SupplierName` beside `SupplierId`. This applies to every record that people choose, read or approve.
- A drop-down shows one text. Give records that look alike a text that tells them apart.
- A workflow starts from a page button, receives one record key and runs in the background. It reads what is stored, not what the page shows. Status changes a moment later.
- Several people work at the same time. Let the workflow check rows, limits and remaining amounts from stored records at the moment they matter, including after a decision. Count rows with a query. A typed number proves nothing.
- A Date that a rule copies into a text or label arrives in UTC and can name the day before. Where people read a date outside a list, also store it as text, such as `2027-03-14`.
- New data is open to every K2 user. Leave it open unless the request limits it: the first grant shuts out everyone not listed, including the account that runs workflows.
- A person who must decide gets a task, through a role of the app or `$originator`, and a page that lists their tasks.

## 3. Build

Read the [file guide](references/custom-smartbox.md) and the small app in `assets/supply-order`. It shows the wiring: choose a stored record, add rows, send, and approve with the rows visible. Take the wiring, not its pages or fields.

One script does the rest. Run it in the project folder with PowerShell 7.3 or later: `pwsh -File PATH/k2-builder/scripts/k2app.ps1 check`.

| Command | Result |
|---|---|
| `check` | Checks all files offline. Run it after each file you write |
| `show` | Every page and workflow as text. `-Live` adds stored rows |
| `deploy` | Publishes what is new or changed. `-AllowIis` for the hosted style files |
| `rows OBJECT Field=Value` | Stored records or query results |
| `start KEY` | Runs the workflow on a stored record and prints what the task page shows |
| `remove CODE` | Takes the whole app away, records included |

It uses the stored connection to K2 and reserves the code itself. Its messages say what to change, so there is no need to read the scripts. When it prints `STOPPED`, correct your own file and run the same command again. It continues where it stopped. Read each NOTE: it names something people will run into.

Write data and queries first, then pages and workflow, then the style. Deploying needs permission for that server.

## 4. Compare, then finish

1. Start the workflow on a stored record that nobody decided yet. Read the record and the task page that `start` prints.
2. Run `show -Live`. Read it as each person in the plan. Can they do their job from what is on the page? Does every list, drop-down and task say what it is about?
3. Take the request sentence by sentence and find each one in that output. Build what is missing, deploy and read it again.

Something the request asks for is never a known limit. List as limits only what nobody asked for. Report the start page, who can do what, the defaults you chose and what you did not test, such as signed-in use in a browser.
