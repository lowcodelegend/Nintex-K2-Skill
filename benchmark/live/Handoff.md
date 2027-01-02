The build is finished and its time is recorded. Do two more things so the browser tests can use the application. Don't change its pages, workflow, style or data structure, and don't fix anything you notice now.

1. Add test rows with the same method as your demo rows. Add three courses, each with one course date on {date} (year-month-day; give a time of 09:00 only if your dates have a time): `Check A` with 10 places, `Check B` with 3 places and `Check C` with 2 places. No bookings on them.
2. Write `locators.json` in the project folder. It tells the tests how a person uses your application. Replace every `<...>` with exact names from your manifests, or remove what doesn't apply.

```json
{
  "processes": ["<workflow folder>\\<workflow name>"],
  "start": {"form": "<first page of the person who books>"},
  "choices": {"Check A": {"<word>": "<text shown on the page>"}, "Check B": {}, "Check C": {}},
  "book": {"form": "<form>", "steps": []},
  "attendee": {"list": "<view>", "columns": {"<column heading>": "<value>"}},
  "cancel": {"form": "<form>", "steps": []},
  "inbox": {"form": "<form with the manager's task list>", "tab": "<tab>"},
  "decide": {"form": "<form the task opens>", "approve": "<button>", "decline": "<button>", "comment": "<text control>"},
  "records": {"object": "<booking SmartObject>", "key": "<property>", "status": "<property>",
    "confirmed": "<status after approval>", "waiting": "<status on the waiting list>", "declined": "<status>"},
  "waitingList": {"object": "<SmartObject>", "key": "<property>", "status": "<property>", "waiting": "<status>"}
}
```

- `steps` is what the person does after the page opens, in order, up to and including the button that sends it. Each step is one of: `{"tab": "<caption>"}`, `{"select": "<text in the row>", "in": "<list view>"}`, `{"fill": "<control name>", "with": "<text or choice>"}`, `{"click": "<button control name, not its caption>"}` and `{"attendees": true}` where the attendees are entered.
- In `book`, use `{course}` for the course name. If another control needs a different text for that course, such as its date, name it in `choices` and use that word in braces. `{number}` is the number of attendees and `{person}` is the person who books. If one text box holds all attendees, fill it with `{people}`: their full names, one on each line. If the person types the booking's reference, use `{reference}`. Start with the first step on that form, not with the button that opens it.
- `form` in `cancel` is the page where the person finds the booking. If a second page opens from there, keep that first page as `form` and include the steps that select the booking and open the second page.
- In `cancel`, use `{reference}` for the booking's key, or for the reference if you typed `{reference}` in `book`. If the page doesn't show the key, use `{course}`. Use `{note}` if you also typed `{note}` into a text control in `book`: it is a unique text.
- `list` is the attendee list on the form in `book`. Attendee values can use `{person}` for a full name, `{email}` and `{number}`. If attendees have separate controls instead of an editable list, write `{"controls": {"<control name>": "<value>"}, "add": "<button>"}`.
- In `decide`, use `comment` only if the manager must type something before deciding.
- If the manager decides on an ordinary page and K2 creates no task, replace `inbox` and `decide` with `"approval": {"pending": "<status>", "approve": {"form": "<form>", "steps": []}, "decline": {"form": "<form>", "steps": []}}`. Use `{reference}` for the booking's key.
- Leave out `waitingList` if the waiting list is only a status of the booking.
