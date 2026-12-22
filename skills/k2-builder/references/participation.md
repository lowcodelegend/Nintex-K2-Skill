# Rules on who may take part

Use when steps need different people, one person must follow work through, or people linked to a record must stay out of it. Ask in every new approval app whether submitters may decide their own requests. Record the answer. Skip this for data-only apps and ordinary role checks.

Add an optional participation array to k2-data-access.json. Each entry governs one ProtectedService object. List its business steps, map relations to server-maintained Object.Field sources and add named rules.

~~~json
"participation":[{"object":"EXP_Requests","steps":["Review","Pay"],
  "relations":{"submitter":"EXP_Requests.OwnerFqn"},
  "rules":[
    {"name":"review-not-pay","kind":"different","steps":["Review","Pay"]},
    {"name":"no-own-request","kind":"exclude","relations":["submitter"],"steps":["Review","Pay"]}]}]
~~~

| Option | Choices | Default |
|---|---|---|
| kind | different, same, exclude | State it |
| applies | view, assign, act | assign and act |
| span | record, or only the current round | record |
| repeat | allow, or block the same person repeating a step in a later round | allow |
| whenNoneEligible | hold, or fallback with a declared role | hold |

Only exclude can restrict viewing, and it then covers the whole record. An assignment rule must also cover act because a task can outlive the facts that allowed it.

## Generate and connect

Run scripts/New-K2ParticipationSql.ps1 -Access k2-data-access.json -OutFile participation.sql. Review it and add it to the project's owned SQL. It makes no connection. Reapplying it needs a migration.

1. Write RecordRelation in the transaction that changes its source field, for every named person.
2. Expand groups to individual users on the server and pass them in order to AssignParticipant. Create one task for the returned user. Never assign the K2 task to the original group.
3. Pass Replaces for reassignment or delegation. Disable native Redirect and Delegate where they would bypass this call.
4. On Hold, keep the work unassigned and alert an administrator. On Fallback, expand the returned role and call again with IsFallback 1.
5. Call RecordParticipantAction in the transaction that saves the decision. Take the person from ConnectedUserFQN, or from ResolveActor with [demo personas](demo-personas.md), never a Form field.
6. Call CheckParticipation with view in detail reads. Apply the same exclusion as a set filter in lists, counts, exports and file reads.

## Verify

Run scripts/test-participation.ps1, adding -SqlServer for session-local rule checks. In the app prove an allowed and a refused person for each rule, a relation added after assignment, a reassignment and an exhausted candidate list. These checks do not prove the live identity mapping, K2 task ownership or native Redirect settings.
