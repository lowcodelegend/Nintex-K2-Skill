# Where an application feature belongs

Choose the page from the user's decision, the scope of the data and who is allowed to act. Use the same choices to generate navigation, access rules, [About](about.md) and browser checks. Do not add Settings to an app with nothing to configure.

Two defaults apply unless the user says otherwise:

- **Every setting has a screen.** If the app holds a value that steers behaviour, such as an approval limit or approver, a budget, an allowed supplier or a response time, an app administrator can see and change it on a Settings page. A settings row reachable only by SQL is not finished. State what a change affects and keep in-flight records on the values they started with.
- **The landing page does not hold the entry form.** Home shows work, figures and lists with a New button. Creating and reading one record happen on its own Form. A list row opens it with a link value: `{"source":"APP.Records","navigate":"APP.Record","query":{"RecordId":"@RecordId"}}`, and that Form reads it in Init with `"inputs":{"KeyIn":"?RecordId"}`. The server authorizes the number on every read.

| User's question | Destination | Boundary |
|---|---|---|
| Where do I start or find a case? | Home with search, New and useful updates | Authorized list, caller-specific actions |
| What happens next on this record? | Progress or a focused record action | Selected record, state and role |
| What needs my decision? | Tasks | Filtered worklist and actual assignment |
| Which deadlines or totals need attention? | Named report such as Stage deadlines or Spending report | Read-only across permitted records, filtered before aggregation |
| How should future work run? | Settings with named sections | Dedicated Form and private Views restricted to the policy owner |

## Navigation and access

- For one report use its business name. Group several related reports when users need a choice. Keep report and Settings links out of search and record commands. Use a session row in Modern. A reviewed Style Profile can move those same K2 buttons to the header. Preserve focus, native navigation and hidden states. Avoid full-page links during edits. Offer a clear return to Home.
- Use the smallest real business role with authority to configure the process. Ask who owns the policy if ambiguous. Superuser preview never grants manager rights. Show Settings only from a trusted capability. Protect the dedicated Form, its Views and each operation. Check the logged-in caller and current policy revision on every write. Reserve the shared header for nonprivileged content. Never load private setup data on Home.
- On a manager page explain which submissions, assignments or existing records will change. Group stage changes, holidays and simulations separately. Limit simulations to approved test environments. A report needs the population, ordering, cap, date meaning and next action. Offer the same information in the native table before adding a chart.
- In the protected examples [navigation.ps1](../assets/records/navigation.ps1) selects destinations. The policy builder scopes Settings children from the actual Form. A new business capability needs its own trusted decision, visible entry, protected target, walkthrough and acceptance check.

## Verify

Check the real owner and an ordinary user. Test visibility, keyboard entry, direct URL denial, children, caller-scoped rows, unauthorized writes, stale screens after revocation, return navigation and language restoration. Test one phone and desktop without relying on preview personas. When changing labels, keep field identities and row selection intact. Use disposable data for mutations. Record which checks ran.
