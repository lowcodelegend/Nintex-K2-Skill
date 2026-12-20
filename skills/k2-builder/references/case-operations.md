# Service case extensions and removal

## Adapt by process

| Process | Parent and children | Decision and checks |
|---|---|---|
| IT incident | Ticket, updates, affected services | Resolve or withdraw, preserve requester and service target |
| Complaint | Complaint, contacts, investigations | Remedy or close, restrict sensitive notes and test reopening policy |
| Onboarding | Hire, equipment, parallel activities | Ready or blocked, verify dependencies, missing assignees, late tasks |
| Claims | Claim, expense lines, evidence | Approve or decline, calculate totals on server, route by authority matrix |
| Field repair | Work order, visits, parts | Complete or cancel, show dated work in Gantt, validate stock concurrency |

These are adaptation plans. The supplied app implements the common two-outcome service case. For stage loops use the workflow lifecycle and matrix references. Keep deadlines, reminders, escalations, exception handling and working calendars explicit. The template measures elapsed UTC hours. Use separate guarded transactions for atomic multi-row writes when partial native saves are unacceptable.

## Remove only disposable builds

Verify the recorded process and zero active/error instances. In the generated directory use k2env invoke for every SDK command. For a dedicated disposable form only, run k2wf cleanup case-workflow.json --delete-deployed --defer-smartforms-integration --confirm followed by k2forms cleanup --manifest case-forms.json --manifest-only --confirm. Then remove the exact registered tag with k2controls inspect --tag CODE-case-gantt and k2controls cleanup --tag CODE-case-gantt --expected-id GUID --confirm (lowercase code and profile connection flags), k2style cleanup --manifest style-profile-manifest.json --assets --confirm, and k2access.ps1 remove-role ABSOLUTE_ACCESS_JSON confirm. Confirm the database is disposable before k2sql cleanup --manifest case-sql.json --drop-database --delete-root-category --confirm. Verify remaining shared dependencies and release the short code. Preserve user data by omitting --drop-database.
