# Three short prompts for independent K2 trials

Give each fresh operator one business paragraph and the common paragraph below. Use the same clean installed suite. Keep the source repository, previous answers and evidence out of their context. Supply the authorized environment and private working paths separately. These are developer benchmarks with broad synthetic test permissions. Use targeted discovery for real projects.

### Shared register

Build a shared SmartBox register called Studio inventory. Track title, asset tag, category, room, whole units and replacement cost, all required. Give staff a category chart that opens matching records, search with Cameras and Lighting shortcuts, saved filters and paging. Selecting a row should open focused details. Also offer quick inline corrections and a full edit dialog. Make it comfortable on a phone.

### Expenses

Build Travel reimbursements for itemised claims in AED. Require receipts. Call the steps Team lead and Finance check. Let the lead return or reject with a reason. After approval, send claims of AED 725.50 or more to Finance. Let staff correct and resubmit, track decisions and see a spending dashboard with totals and a native chart by status. Change the existing subject hint to “Trip or client visit” after the first version is built. Use protected SQL, K2 roles and tasks. In this demo the second user covers both review roles.

### Investigation

Build Harbour quality, a role-protected investigation desk with SQL and K2 tasks. Start with Triage, optional Site inspection and Release decision. Managers need to change future templates, add or move stages on an open case, skip optional work, assign independent tasks, delegate, redirect, remind, escalate, reopen and cancel. Include a working-day calendar, participants, history, comments and required versioned files. Show the schedule as a native list and an accessible Gantt. Leave a completed review of a broken shipping seal, reopened then cancelled, plus two unrelated draft cases for inspection.

### Shared instructions

These are synthetic K2 demos. Use the normal two-account test setup and local K2 files wherever needed. Verify native Forms first, then add a polished project Style Profile with scoped CSS and JavaScript, then any requested control. Test both users, including denied actions, compare stored results and inspect Designer. Analyse packages locally. Simulate external storage and embedding for document apps. No outbound messages.

## Test setup

The coordinator supplies the local environment name, a fresh directory, a private identity map, the dedicated browser pair and the installed skills directory. Confirm authorization for the trial's actual writes, test data, local assets, scoped roles and cleanup. The first user manages the demo. The second is an ordinary Runtime reviewer. The execution identity is separate. No external delivery, production service, platform restart or deployment target is implied.

The [Builder runbook](../skills/k2-builder/references/benchmarks.md) describes how to run with release checking and record private evidence. Each prompt starts in an isolated context. A trial is complete only after the operator has reviewed the results against the request. Preserve failures and all interventions. Capture the original command streams privately before printing a concise status, since a filtered log may omit the specific CLI error. Keep an interrupted trial outside the three successful runs and describe it in the handoff. Check committed versions, checkout owners, technical dependencies and external consumers against backups before recovery. Repeat on a fresh namespace after a material change. Retire the two disposable trials after inspection. Keep the requested flagship.

## Check all three together

Use PowerShell 7.2 or later in the **source** repository after the individual runs. Keep the review and paths outside Git. The coordinator records the original prompt and input hashes, operator tags, interventions and business review. The release revision comes from the installed build. Supply three entries in chronological order. Each entry follows this shape.

```json
{
  "schema": 1,
  "revision": "<40-character installed commit>",
  "runs": [
    {
      "kind": "register",
      "code": "ABC",
      "operator": "operator-1",
      "isolated": true,
      "requestMatched": true,
      "prompt": "one/prompt.md",
      "promptSha256": "<uppercase SHA-256>",
      "input": "one/brief.json",
      "output": "one/new-project",
      "questions": [],
      "interventions": [],
      "repairs": []
    }
  ]
}
```

```powershell
./build/review-qualification.ps1 -Review $privateIndex -Output $newReport
```

For each earlier interrupted attempt on this release, also supply an entry in the top-level `interrupted` array with the original `prompt`, `input`, `output` and `retirement` paths, relative to the review directory. The last points to a removal receipt with the project code, UTC time and removal status. A partially applied project may instead have a coordinator receipt with `qualified` false and outcome `interrupted deployment retired` after manual ownership and cleanup checks. The report derives the last completed operation from the original receipts and counts the attempt separately. Include all attempted builds, even when infrastructure might explain the interruption. Operator history and any exact failure cause need separate review.

Record host support as well as operator history. Any change to an input, test, application, task, session or implementation to make a running qualification succeed is an intervention. An assisted or resumed trial cannot pass the joint review. A host-only memory trim that leaves the same worker, runner, inputs, browser sessions and application operations intact can be recorded separately on that run under `infrastructureEvents` with `operation` set to `iis-working-set-trim`, `restarted` false and the observed `utc`. Show host assistance in the report and do not call that run unattended.

The checker compares installed receipts and the three original inputs, enforces sequential runs, repeats each offline evidence check, verifies the expected features and tests retirement receipts. The local report includes feature names, browser events, state checks and simulation boundaries. Operator independence, authority and business fit require separate review. File integrity checks do not establish who wrote a file. See [qualification criteria](l5-delivery.md).

## Portable acceptance report

Run the coordinator checks before sharing any result. `build/test-review-qualification.ps1 -Review $privateIndex` accepts the original and rejects 14 altered copies plus three more when there are interrupted attempts. Both review scripts accept `-SkillsRoot` pointing to a separate extraction of the exact suite under test if the active installation has moved on. It changes no app or source evidence. The independent review includes operator attestations, prompt provenance, the original inputs, the same installed release, individual checks and the retention decision.

To make a portable HTML report, supply the **output** of the joint check. The optional image directory must contain manually reviewed `register.png`, `expense.png` and `investigation.png`. The optional prompts directory must contain the corresponding `.md` files copied byte for byte from each reviewed prompt. Never point either option at an operator directory. Omit both when sharing them would be inappropriate. Pass a plain HTTPS Runtime base only for an internal link to the retained demo.

```powershell
python -B -X utf8 ./build/render-qualification.py $newReport $newHtml --screens $reviewedImages --prompts $reviewedPrompts --runtime $runtimeBase
node ./build/test-qualification-report.cjs $newReport $newHtml
```

The renderer uses Python 3.10 or later and the standard library. The browser check needs Edge and Playwright Core. It loads the HTML offline and checks the counts, keyboard navigation, filters, links, image previews and layout at four widths. Keep all raw run folders, deployment plans, identities and technical logs private. A report describes the release and time of the trials. Re-run after material changes.
