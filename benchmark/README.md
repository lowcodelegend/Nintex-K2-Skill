# Harbour quality benchmark

Use [one four-paragraph business request](Harbour.md) to compare coding agents or two releases of the K2 skills. Each run produces an offline **Scorecard.html**, three CSV exports and a machine-readable score. Choose a named baseline when you have a reference you like. No model scores or baseline ship with the project.

The `harbour-2` rubric keeps 50 checks. E2 requires both requested breakdowns and tests every interactive Home chart in the native, styled and control versions. Each needs matching pointer and keyboard results after a conflicting search and a working reset. Use a fresh reference run for comparisons with this rubric. Existing baselines stay unchanged.

## What is measured

The standard run gives a fresh agent one read-only turn with the same business request, selected skill documents and examples. It supplies one K2 Builder brief as JSON. The installed skills build the application, drive two real browser sessions and inspect SQL, K2 tasks and Designer. The grader scores the application. It never reads an agent’s claim that a feature works.

This measures the **model and the installed generator together**. Many features come from the chosen pattern. It does not measure the agent’s ability to author every artifact from scratch. For a coding agent running the tools itself, use [independent runs](#independent-runs). Keep the two modes separate when comparing.

| Checks | What they cover |
|---|---|
| A1–A5 | Published Forms, storage, shared header, task routing, concurrency and replay |
| B1–B5 | Nonmember calls, Setup URL, role changes and revocation on an open page |
| C1–C5 | Validation, focus, delayed reads, drafts and master-to-child isolation |
| D1–D5 | Required evidence, two file versions, stored bytes, withdrawal and denied reads |
| E1–E5 | Scoped metrics, all chart filters by click and keyboard, search, native schedule and inbox |
| F1–F5 | Three stages, template changes, holiday, snapshot, insertion, ordering and skip |
| G1–G5 | Delegation, redirect, reminders, escalation, independent work and early closure |
| H1–H5 | Rollback, reopen, cancel, process history, reconciliation and actor checks |
| I1–I5 | Phone, tablet and desktop, contrast samples, script fallback and Gantt |
| J1–J5 | Form editors, Designer isolation, build order, package contents planned and simulated connectors |

**Score = 100 × verified checks ÷ all checks.** Each of the 50 [v1 checks](rubric.py) earns two points. Broken means evidence contradicts the requirement. Unverified means an observation is missing. Both earn zero. Critical failures and missing critical evidence stay visible. A score alone cannot authorize deployment. The visual checks cannot judge taste or certify accessibility. J5 uses simulated external providers. No target promotion or rollback is performed.

## Run one model

From a clean repository checkout on a single-user developer VM, [build, install and validate the environment](../docs/setup.md). Use Python 3.11+, PowerShell 7.2+ and a release installation of the application skills from suite 1.4.0 or later. Set up an authorized SQL database creator, the workflow importer, Edge and two [dedicated sessions](../skills/k2-smartforms/references/saved-sign-in.md).

Use a private local JSON file containing the three different qualified K2 names `owner`, `peer` and `engine`. The owner manages this synthetic project. The peer must be an ordinary Runtime user. The engine is the workflow identity. Keep passwords out of this file. Use an empty project code of three or four uppercase letters for every attempt.

```powershell
$bench = './benchmark/k2bench.py'
$accounts = "$HOME/K2Benchmark/actors.json"
python $bench agent QRA --provider lcpp --model YOUR_MODEL_ID
python $bench test QRA --environment k2-local --accounts $accounts
```

The first command starts Codex CLI with the named provider. The second previews the selected K2 operation. Inspect `$HOME/K2Benchmark/runs/QRA/brief.json`. When ready for real development writes, run once with confirmation.

```powershell
python $bench test QRA --environment k2-local --accounts $accounts --confirm
Invoke-Item "$HOME/K2Benchmark/runs/QRA/result/Scorecard.html"
```

The run creates a local application database, K2 roles, SmartObjects, Forms, workflows, tasks, a Style Profile and controls. It makes temporary membership changes within the project. Sign in to both sessions before confirming. Only add `--saved-sign-in` for explicitly authorized Edge autofill. Run projects sequentially. A timeout may follow a committed action. Inspect the private log and [reconcile state](../skills/k2-builder/references/application-operations.md) before recovery.

### Provider choices

Use `--provider openai`, `--provider lmstudio`, `--provider ollama` or a provider ID already defined in the local Codex config. Replace `lcpp` above with your own ID. The runner passes an explicit model and never substitutes another provider. Check local service availability, tool support and context limits first. See the [Codex CLI reference](https://developers.openai.com/codex/cli/reference/), [custom providers](https://developers.openai.com/codex/config-reference/) and [JSON events](https://developers.openai.com/codex/noninteractive/).

The CLI turn defaults to 480 seconds. Use `--timeout` and optionally `--effort` consistently. The limit covers each model call and its tools. The model receives the request and skill packet. The helper does not supply credentials, the grader or earlier answers. Read-only limits writes. Use trusted hosts, accounts and providers because local read access is a separate concern.

For another coding agent, give it only the new `packet` directory, with `request.md` as the instruction. Save its single answer privately.

```powershell
python $bench prepare QRB --provider local --model YOUR_MODEL_ID
python $bench submit QRB --answer "$HOME/K2Benchmark/answer.json"
```

Use the same `test` commands with QRB. Only the first submitted answer is accepted. Invalid model input delivers no app and earns zero. A failed provider turn is recorded without a score. Keep all attempts. Use `--retry-of QRB` on a fresh project code and `--support assisted` for a repaired attempt. Use `--support host` for infrastructure help.

## Time, retries and tokens

The offline scorecard shows the totals beside the score. Expand **Task timings, attempts and tokens** to see each call and K2 step. `Runs.csv` has a row per application attempt. `Tasks.csv` has a row per task attempt. `Checks.csv` lists the 50 requirements. The immutable JSON score retains all three views. Time and resource use do not change the quality score.

| Measure | Interpretation |
|---|---|
| Elapsed | From preparation to the original verification or failed submission. Includes waiting for review and sign-in. |
| Active | Sum of measured tasks, including retries, preparation, validation, previews and K2 execution. Excludes gaps between commands and later regrading. Waiting inside a task counts towards that task. |
| Model | Time inside each coding agent call, including its tools. The default uses one call for the whole brief. |
| K2 | Up to 15 timed operations across native, Style Profile and Web Component waves. Receipt times drive completed steps. An interrupted step may be timed from the last start message to exit and marked approximate. |
| Retries and failures | Each failed, invalid or timed-out task attempt counts once. A repeat of a failed task is a retry. Failed tool calls and reported provider reconnects have separate counters. Expected negative business tests do not count as failed attempts. Internal provider retries may be invisible. |
| Tokens | Sum of [reported input and output](https://developers.openai.com/codex/noninteractive/). [Cached tokens](https://developers.openai.com/api/docs/guides/prompt-caching/) are part of input. Reasoning tokens are part of output. The K2 runner uses no model tokens. |

Missing measurements appear as a dash in HTML and a blank in CSV. **≥** indicates a known minimum. See the observed totals and reporting counts in `Runs.csv`. A provider that returns zero for both input and output on a completed answer supplies no usable count. Regrades preserve the original measurements.

### Measure individual model tasks

For a more detailed run, add `--split-tasks`. Three fresh turns supply the application design, workflow and evidence policy, and example data. The runner combines disjoint fields into one brief before validation. Compare like modes because each fresh turn reads its own context.

```powershell
python $bench agent QRC --provider lcpp --model YOUR_MODEL_ID --split-tasks
```

The default permits **no retries**. Add `--retries 1` or `--retries 2` to repeat malformed model answers within a task. Timeouts, provider errors, K2 contract failures and live operations stop the run. For a new full attempt with the same model, provider, mode, packet and release, use a new project code and `--retry-of QRC`. The report keeps individual scores and sums measured costs across linked attempts. A manual `--attempt` number is a label only.

### Other agents

With `submit` or `score`, pass `--metrics PATH` for a private JSON file of sequential model calls. Use a short lowercase task ID, status (`passed`, `invalid`, `failed` or `timeout`), seconds and optional per-call token counts. Repeat an ID only to retry a failed task. If a provider reports only a total, use `usage.total_tokens`. Omit unknown fields. Keep K2 execution outside these durations. Do not supply cumulative session counts.

```json
{"tasks":[
  {"task":"design","status":"invalid","seconds":4.5,"usage":{"input_tokens":800,"cached_input_tokens":400,"output_tokens":120}},
  {"task":"design","status":"passed","seconds":5.2,"usage":{"input_tokens":810,"cached_input_tokens":400,"output_tokens":150}}
]}
```

These counts are labelled operator supplied. An independent `score` import has no reliable end-to-end clock. It shows available K2 and model timings separately.

## Set or reset a baseline

A baseline is a named snapshot of an actual verified result. It may contain known defects. It keeps its real percentage. Set a new name after an improvement, then compare or return to an older reference.

```powershell
python $bench baseline set first QRA --note "Initial reviewed application"
python $bench compare QRA QRB
python $bench baseline set revised QRB --note "Updated form and workflow rules"
python $bench baseline list
python $bench baseline use first
```

The active reference applies to subsequent reports. Use `--baseline first` to select a specific reference or `--baseline none` for absolute scores. Open a result by its code, a result directory or an explicit JSON path. Compare shows the absolute percentage, change in percentage points, fixes, regressions and lost evidence. Differences in release, prompt, context or agent settings are flagged.

### When a human spots a missed defect

Save a JSON file mapping check IDs to observed problems, for example `{"I2":"At 375px the chart caption covers a label."}`. Create a separate reviewed result. The command prints the new directory. Use that directory instead of the original code to set the reviewed baseline.

```powershell
python $bench review QRA --reviewer qa1 --defects "$HOME/K2Benchmark/defects.json"
```

Reviewers may downgrade a pass. A new pass needs new evidence. Keep notes anonymous. Turn recurring findings into automated checks in [rubric.py](rubric.py) with stable IDs and regression tests. Version changed expectations. The tool fingerprints the rubric, supporting grader and request. It suppresses deltas across different grading versions.

To regrade after a rubric change, use `python $bench grade QRA` and the same command for each comparison run. This checks original file hashes, reuses the recorded validation result and never replays live actions. Missing observations remain unverified. Use `--reverify` with the exact installed release to repeat its evidence validation. Reapply any human findings separately. When skills change, build a fresh candidate with a new code to measure the improvement. Regrading cannot change a deployed application.

## Independent runs

A supervisor can score another agent's own instrumented [application trial](../skills/k2-builder/references/benchmarks.md). Use the same Harbour prompt, a fresh project and the exact release used by the agent. Require the original brief, receipts, K2 and SQL comparisons, two-account journeys, all three presentation waves and local plans. Capture before manual fixes.

```powershell
python $bench score $projectDirectory --input $originalBrief --prompt $originalPrompt --model YOUR_MODEL_ID --provider YOUR_PROVIDER
```

This is an import of the installed investigation runner's evidence format. Arbitrary existing K2 apps require a matching test adapter. The supervisor must check model identity, independence, scope and interventions. Hashes help detect changes. They cannot prove who authored an answer.

## Cleanup and tests

For a completed disposable project created through this runner, inspect the score first. Then use the original release, environment and account map.

```powershell
python $bench retire QRA --environment k2-local --accounts $accounts --confirm
```

The guarded retirement keeps the report and original receipts. Interrupted deployments require separate inspection. Keep all run folders private. Use the global `--home PATH` and `--skills PATH` options before the subcommand to change roots. The grader runs offline with `python -B benchmark/test_benchmark.py`. No inference or K2 writes are required for unit tests.
