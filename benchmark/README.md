# Expense claims benchmark

**Can a coding agent build a working K2 application from a business request?** Start with the [four-paragraph request](Expenses.md). Each agent authors its own SmartBox schema, method permissions, Queries, workflow graph, native SmartForms, rules and local accounting mappings. The operator supplies environment bindings, test users and a common file writer.

[Delivery format](Delivery.md) / [50 business checks](Checks.md) / [Runner](runner/)

## What counts

- **50 points for the authored project.** Inspect the actual native files, exercise workflow branches on synthetic data and test accounting mappings against an independent set of expected results. The expression evaluator uses an isolated, in-memory SQLite connection. It cannot certify native execution.
- **50 points for the deployed application.** K2 and two browser sessions provide evidence of access, saved drafts, real receipts, changing limits, assignments, corrections, history, mobile interaction and reconciled payments. A manifest validation by itself earns no points.
- Each requirement is worth two points. A broken requirement has a failed assertion. An unverified requirement lacks evidence. Both earn zero. A completed invalid delivery can earn partial implementation credit. Interrupted clients and accepted projects awaiting deployment have no overall percentage.
- The agent gets four successive tasks. Each starts in a new context with the same selected skill references and its own latest files. Up to two corrections per task receive the structural and native CLI errors, with field hints where available. Each correction names the affected files. If a correction leaves their contents unchanged, the next retry says so. Remaining issues carry into the next task without adding attempts. Valid work supplied early can pass revalidation unchanged. The last task checks all files together. The model never gets private test cases, the rubric, live credentials or an application generator in its packet.
- No operator fixes to candidate files, interactive help or replaying uncertain writes. A changed protocol or toolchain means a fresh run. Live failures remain visible after cleanup.

### Interpreting a failure

This measures the agent and the K2 toolchain together. Check the first failing file and field before attributing an error to the model. The solution name matches the category leaf. A scoped component can have a different title. The Query helper supports 64 single-source definitions, each with up to 32 outputs and 20 Number, Decimal or Text parameters. The accounting mapping accepts an optional `schemaVersion` of 1.

The observer uses `records.claim` or a separately mapped `records.draft` for editing. D5 checks chart wiring and a keyboard route. J2 verifies filtering and reset through both paths in Runtime. A missing observation earns no credit and stays distinct from an observed failure. The local writer handles file I/O and replay, with the candidate responsible for its mapping and payment identity.

## Live-build test

[Latest results](results.md)

The scored benchmark above gives an agent four guided tasks. The live-build test asks one unattended agent for a whole application, with the [short request](live/Prompt.md) a person would type. It measures whether the skills lead to a working, deployed result.

- The request never mentions testing, accounts or known weak points. The runner replaces the code `AEXP` with one that names the model: `QWEA` is the first Qwen run, `SONB` the second Sonnet run.
- [Project notes](live/Agents.md) supply the accounts and permission to deploy. Every model gets the same text. It names no fields, pages or tabs.
- After the build, with the clock stopped, a [hand-off request](live/Handoff.md) in the same session asks for three test courses and a file that names the controls. The agent never sees it while building. The report says how long it took and names any item it added or removed.
- The agent works in its own folder with a private copy of the packaged skills. OpenCode refuses to open other folders with its file tools. A shell can still reach them, so the report names any other home folder that appeared in a command.
- [Browser checks](live/checks.cjs) run afterwards with two accounts: several attendees in one booking, an approval, a decline, a booking without attendees, one that exactly fills a date, one that does not fit, and a cancellation that offers the places to the next booking. Two more look at the result: each attendee is a record of their own, and the course date reads the same on every page. The test date is a day that is also a month number, so a page that swaps them is found. A server whose accounts read dates in a different order swaps them too. The runner asks `k2env.ps1 validate`; on such a server a swapped date is shown but not counted. A step that could not run is reported as not run. If managers decide on an ordinary page instead of a K2 task, the same checks use that page and say so.
- The report also lists script errors on the start page and the task list page, and which native parts (page, headers, fields, buttons and others) look different from the same page without the application's style files. This is information, not a score. Judge the design from the screenshots.
- The report counts how many of the application's fields have the same name and type as in the most similar bundled manifest. A high share suggests that the agent copied an example instead of designing. Renamed fields are not counted. This is not a score.

```powershell
$l = '.\benchmark\live_build.py'
python -B $l run qwen/qwen4-35b-a3b@q8_0 --origin $origin --skills PACKAGED_SKILLS --accounts $actors --confirm
python -B $l run claude-sonnet-5-6 --skills PACKAGED_SKILLS --accounts $actors --confirm
python -B $l handoff CODE --confirm    # only to ask again; run does this by itself
python -B $l check CODE --confirm      # add --saved only with permission for this run
python -B $l report
python -B $l remove CODE               # lists items; add --confirm to remove them
```

The checks leave tasks that the build left open alone. If the agent used another code than the one it was given, add `--used-code CODE`. It is accepted only if this run reserved it. The report also gives a normalised time: the measured tool time plus output tokens at a fixed 100 per second. Use it to compare models on different hardware. It doesn't count prompt reading, so compare input tokens too.

A local server gets one prompt at a time. No model can start helper agents, and OpenCode summarises a long conversation only when it is due, not in the background. Sessions share one context window on the server, and once it is full whole prompts may be read again from the start. `run.json` records the reasoning effort. Use `--effort` to change it for one run, for any model.

The runner loads a local model through the LM Studio API and waits for it, even if a gateway drops the request. It stops if another model is loaded, because sharing the GPU spoils the timing. Add `--unload` to unload every other model on that server first. A `claude-` model runs in Claude Code with your sign-in, only the packaged suite and Claude Code's built-in skills, and the same project notes. It can use files inside the run folder and a shell, and refuses anything else.

Add `--reset` to restart the K2 website pool and the K2 Server service before the run, so no model inherits memory use from the one before. It then deploys and removes a small example, so K2's cold start is not counted in the run's time. The clock starts after both. This interrupts everyone using that K2 server for a few minutes and needs an elevated prompt. A run needs 3 GB of free memory. If something outside the model cuts off an OpenCode run, continue it with `resume CODE --origin URL --reason TEXT`. The report counts working time only and shows the interruption.

Use an extracted release package for `--skills`, so the test covers what users install. A build has a three-hour limit. The agent has full shell access under your account, so use a disposable development server. `remove` works only on a code that had no items before the run. Files, event logs and screenshots stay in `K2LiveBuild` under your home folder. Results from the two benchmarks are not comparable.

## Run on your developer VM

Use Windows with Python 3.11+, PowerShell 7.5+, Windows PowerShell 5.1, Node.js 22+, Playwright Core, dedicated Edge profiles, a [built and installed suite](../README.md#install) from version 1.13.0 onwards and a [validated local profile](../docs/setup.md#first-connection). Keep the two Runtime accounts distinct from the engine and deployment account. The private actors file contains just the three qualified names under `owner`, `peer` and `engine`. The owner is also the policy administrator. The peer handles both approval roles.

From the repository root, run each agent once with a **fresh code**. Use confirmed operations only on a disposable local K2 system. Examples assume the default skills root and authenticated dedicated profiles.

```powershell
$b = '.\benchmark\k2bench.py'
$actors = "$HOME\K2Qualification\two\actors.json"
$target = @('--environment','nintex-local','--accounts',$actors)
python -B $b run EACA --provider codex --model gpt-6.3-astra --effort medium
python -B $b plan EACA @target
python -B $b test EACA @target --confirm --retire
python -B $b score EACA --details
python -B $b baseline EACA
```

Use `--saved` on the live command only with the approved [dedicated sign-in helper](../skills/k2-smartforms/references/browser-verification.md). Stop on rejection or MFA. If preflight stops **before** the browser journey, sign in and run `exercise CODE @target --confirm` once, followed by `retire CODE @target --confirm`. Retirement checks ownership, consumers, user activity and the released code. Inspect partial SDK writes before cleanup. If publishing stops partway through Forms, reconcile exact names, IDs, versions, checkouts and consumers before removing any newly created UI. Retirement checks that all declared Forms and Views are absent before it removes the remaining data. Keep accounts, receipts, screenshots and results in a private folder outside Git.

### Local models

Install OpenCode 2 and point it at your own trusted LM Studio HTTPS origin. The launcher creates a temporary project configuration for every attempt. Global provider settings are unchanged. Use a dedicated developer account with no unrelated plugins, MCP services or credentials. The coding clients run locally and are not a hostile-code sandbox.

```powershell
$origin = 'https://your-lm-studio-host'
python -B $b models
python -B .\benchmark\runner\setup_opencode.py $origin
python -B $b run EACQ --provider opencode --model qwen/qwen4-35b-a3b@q8_0 --origin $origin --live @target --confirm --retire
python -B $b report EACQ
```

The v2 protocol includes generated CLI manifest schemas for optional lookup. The runner returns field paths alongside validation errors and rechecks edited dependencies. Schema hints never earn points or independently reject a working submission. A changed packet, effort or grader needs a separate series.

Add `--schema-lookup` to `run` to give either agent a read-only field lookup. The runner checks all six CLI contracts before starting. It omits the full schema files from that agent's workspace to avoid duplicate reads. Pass a CLI name and optionally group related fields within the installed tool's limit (currently eight paths, 200 characters). For example, `{"cli":"k2forms","at":"PanelControl.kind,PanelControl.style"}`. The tool cannot read project files or call K2. File handoffs and runs without the flag include searchable schemas. Use the same setting for every participant.

The local runner checks the active context and warms one model before timing. All of them use a 256,000-token client window, a maximum output of 65,536 per response, up to 60 OpenCode steps per attempt and the same two-hour total authoring budget as Codex. Keep the server context at least 256,000. Run one model at a time.

After a clean OpenCode exit at exactly 60 finished tool rounds, the runner checks the saved files and reports `step_limit`. Any remaining correction can finish the task. This gives no extra time or attempts. A truncated generation can add a separate event. An unfinished final turn cannot authorize deployment. A crash, timeout or malformed stream still interrupts the run, as does an unlisted tool that completes. A refused call is recorded as a tool failure and the attempt continues.

The prompt tells agents not to use the web and to close with `Web used: yes` or `Web used: no`. OpenCode can still reach any web tools configured on the machine. Web use does not stop a run or change its score. The attempts export lists `web_calls`, `web_claim` and `web_statement` (accurate, false or missing), and the report counts false statements. Check these before comparing models. Codex runs have web search turned off.

Keep just the requested JSON files in `out/`. The runner reports misnamed files and extra text notes, including temporary copies, for correction. It excludes them from native validation and blocks acceptance until they are removed. Executables, links and changes outside `out/` still interrupt the attempt.

| Model | Local ID | Request |
|---|---|---|
| Qwen 4 35B A3B Q8 | `qwen/qwen4-35b-a3b@q8_0` | low, temperature 1, top-p 0.95, top-k 20 |
| Mistral 5 Nano Preview 95B A7B | `mistralai/mistral-5-nano-preview` | low, temperature 1, top-p 1, min-p 0.005 |
| Muse Glimmer 1.5 30B NVFP4 | `unsloth/muse-glimmer-1.5-30b-gguf/muse-glimmer-1.5-30b-nvfp4.gguf` | low, temperature 1, top-p 0.95, top-k 64 |
| Muse Glimmer 1.5 30B Q8_0 | `muse-glimmer-1.5-30b@q8_0` | low, temperature 1, top-p 0.95, top-k 64 |

For an isolated Qwen diagnostic, try `--effort none`. The local Chat Completions endpoint accepted `none` and rejected `off` in a small tool-call test. Verify compatibility on the target server before using it. Keep this diagnostic separate from comparisons.

The default requested effort is low for every local model. Qwen can ignore its level in a long build, so compare several runs before judging it. Pass `--effort low` for a cloud model that should match. LM Studio ignores the effort field for these Glimmer files, so the runner sends their level as an instruction line that their chat template reads. For a fair comparison run every model at the same named level. Low and high are the only two that Glimmer, Mistral and Qwen all have. The same name does not mean the same amount of reasoning, so report reasoning tokens too. To isolate effort, run a separate series with a supported `--effort` value. The model setup script reports advertised options. The warm-up captures the quantization and loaded context when available. A server accepting a field does not prove the underlying model used it. Check the actual quantization, MTP, GPU and dynamic MoE cache settings in LM Studio. Record these for each series. Codex and OpenCode are different agent stacks. Compare the end-to-end systems, and avoid extrapolating hardware results.

### Other agents

Use `prepare CODE --model NAME` to issue a file packet. Give the agent just the indicated prompt and workspace. Use `submit CODE --seconds N --usage FILE` after each attempt. The optional usage JSON can contain `input_tokens`, `cached_input_tokens`, `output_tokens`, `reasoning_output_tokens` and `total_tokens` for that attempt only. Follow the next packet until delivery, then run the same K2 tests. Self-reported files form a separate comparison group.

## Time, retries and tokens

The HTML report shows results side by side. Select a model for evidence, filter to disagreements and expand the attempts to see the actual CLI feedback. Each completed attempt gets a running implementation subtotal using only the files saved so far. Corrections show the checks gained or lost. Only the final delivery can earn live points. JSON and four CSV files contain run, task, attempt and check data. The task export combines all attempts for each of the four stages. A ≥ symbol in the report marks a partial token count. In the CSV files, `observed_*` fields retain available counters when complete counts are unavailable. First-pass success counts the four task validators. Each correction consumes time and tokens. Tool failures and reconnects are separate from failed attempts. OpenCode can automatically continue a reasoning-only response. Its tokens and time stay in the same attempt. The attempts export records `empty_continuations`. Input includes cached tokens. Output includes reported reasoning. Totals stay unknown if a provider omits a required counter. Multi-step usage adds all calls, so it can exceed the context window. Where reported, compare peak input per request and peak reasoning per response separately. They may come from different steps. The schema call count measures tool invocations and excludes reads of schema files.

Elapsed time includes gaps between manual commands. Active time sums measured task durations. Authoring time includes validation. Model time sums client calls. The local warm-up is reported separately. Use `--live --confirm --retire` on `run` for an uninterrupted attempt. Defaults store results under `$HOME\K2Benchmark\independent`. Set global `--home` or `--skills` before the subcommand to change paths.

For completed OpenCode attempts, the runner checks the matching local session total. This can include context management that the step stream omits. The attempt CSV records `usage_source` and `session_extra_tokens`. The extra count is already in the total. If the export is unavailable, mismatched or smaller, the runner retains the observed step counters. The session export stays in memory. Only counts reach the report.

## Recalibration

`baseline CODE` stores a completed, cleaned-up agent run as the reference, even when imperfect. `baseline CODE --replace` appends a new reference after skill changes. Previous evidence is preserved. Scores remain absolute percentages. A verified result additionally needs all critical checks and verified removal. `report CODE1 CODE2` includes the reference automatically. Use `--without-baseline` for an isolated group. Reports reject mismatched skill builds, test protocols, graders, time or correction limits. File hashes detect drift and do not attest the identity of a third-party author.

The pilot covers one claimant and one reviewer. It cannot establish full multi-claimant isolation, a third independent Finance user or atomic writes across SmartObjects. Files and receipts are synthetic. No SQL Server application database, email, real ledger or external document service is used. See [the runner tests](../tests/benchmark/) for offline controls.
