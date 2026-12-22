# Regression test for the SmartBox expense template

Use this test to catch changes in the fixed expense builder, its deployment and Runtime. For model comparisons use the [independent application benchmark](../../../benchmark/README.md). Keep these scores separate. This folder retains the earlier protocol and clients to reproduce saved evidence.

[Read the four-paragraph request](Expenses.md) · [Inspect the checks](rubric.py) · [See the SmartBox contract](../../../skills/k2-builder/references/smartbox-expenses.md)

A model reads a small packet of installed K2 skills and supplies a typed design for an expense application. The same trusted builder generates and deploys each accepted design. Two browser sessions exercise the actual Forms and workflow. The grader compares those actions with K2 metadata, SmartBox records, process history and local accounting files.

This measures **how well a model uses the supplied skills and how well the generated app works**. It does not measure independent authoring of K2 XML, arbitrary development or production readiness. The model receives neither the grading source nor the account map in its packet. Run trusted clients on an individual development VM. A read-only agent is not an isolation boundary for an untrusted program.

## Quick start

Run from the repository root with Python 3.11+, PowerShell 7.2+, a clean [installed release](../../../README.md) from suite 1.12.0 onwards, a named local K2 environment and the two dedicated Edge sessions. Keep an operator-only JSON file outside the model packet with three distinct K2 fully qualified names under `owner`, `peer` and `engine`. No passwords. The owner submits claims and manages policy. The peer is an ordinary Runtime user and performs both reviews. The engine runs the workflow.

```powershell
$bench = '.\tests\regression\expense-template\k2bench.py'
$accounts = "$HOME\K2Qualification\two\actors.json"
python -B $bench agent EXPA --provider openai --model gpt-6.3-astra --effort medium --timeout 900
python -B $bench test EXPA --environment nintex-local --accounts $accounts
python -B $bench test EXPA --environment nintex-local --accounts $accounts --confirm
Invoke-Item "$HOME\K2Benchmark\runs\EXPA\result\Scorecard.html"
python -B $bench grade EXPA --reverify
python -B $bench retire EXPA --environment nintex-local --accounts $accounts --confirm
```

Use a fresh three- or four-letter code for every build. The first test previews only. The confirmed test repeats preflight, writes to K2 once and records the result. Add `--saved-sign-in` only for approved dedicated browser profiles. Stop on a rejected login. After an interruption inspect the private log and live state before any recovery. Never replay a submission to obtain a better score.

Retirement checks the target, original evidence, object identities and dependencies. It keeps private scores, screenshots and receipts under `$HOME\K2Benchmark`. Restrict access to that folder. It can include identity data and local files. Use global `--home` or `--skills` before the subcommand to override the private report root or installed skills.

## How to read this test

The expense template tests a **shared builder**. The model supplies one typed brief. Ten checks read that brief. The other forty test the resulting K2 application and its evidence. An accepted brief can still specify the wrong category thresholds, deadlines, currency or posting terms. The builder chooses the Forms, layout, task wiring and most access controls. Its 390 px layout check catches regressions in generated Forms. Use the overall percentage for application verification. It cannot rank independent app-building ability.

For a rejected brief, report the passed design checks out of ten, the validation error and the unverified checks separately. A provider failure has no score. Keep the model's first answer distinct from later assisted work.

## What earns points

Each of 50 checks is worth two percentage points. A design alone can earn at most 20%. Missing evidence earns no points. The scorecard separates **passed**, **broken** and **unverified**, flags critical failures and lists the evidence used. A provider failure receives no score. An unusable answer cannot start K2. A parseable rejected brief may still demonstrate some design decisions.

| Area | Examples of evidence |
|---|---|
| K2 design and business rules | SmartBox property types and keys, native File and methods, grouped limits, routing, correction and accounting choices |
| Deployment and access | SmartBox and Query readback, Views, Forms, roles, workflow, denied URLs, denied policy save and method grants |
| Entry, receipts and corrections | Reopen a draft, edit and remove a line, require a receipt, check totals and file contents, query, reply, retain earlier revisions |
| Matrix and workflow | Edit policy with a reason, sum same-category lines, freeze the route, verify both reviewer tasks, withdrawal and terminal states |
| Usability and reconciliation | Filter and reset history from a chart, phone layouts, payment register, approved-only 54-column files, VAT, balance and repeat export |

The test starts with Travel 500, Meals 150, Hotels 300 and Equipment always. Every claim goes to Manager. Finance is required when **any** grouped category reaches its limit **or** the total reaches AED 500. The five journeys exercise exactly 500 split over two lines, 499.99, two Meals of 60 at a temporarily lowered 120 limit, Equipment of 1 and Hotels of 300. Restoring Meals to 150 during review must leave the submitted decision intact.

The regression test uses one claimant, whole-object permissions and a separate review store. It does not establish isolation among multiple claimants or atomic writes across SmartObjects. Working days exclude weekends only. Accounting uses synthetic domestic VAT, posting keys 31 and 40 and the next 10th or 25th. The local adapter replays an export and checks its bytes. There is no real payment, email or ledger connection.

## OpenCode with LM Studio

Use [OpenCode 2](https://opencode.ai/docs/cli/) and a trusted [LM Studio server](https://lmstudio.ai/docs/developer/rest/list). The helper checks model IDs, tool support and maximum context. It can migrate its original 65,536/8,192 configuration. It preserves unrelated settings by refusing to replace a customized file. Omit `--output` to inspect and merge entries yourself.

```powershell
npm install --global @opencode/cli@2.6.6
python -B .\tests\regression\expense-template\setup_opencode.py https://your-lm-studio-host --output "$HOME\.config\opencode\opencode.jsonc"
$lab = 'https://your-lm-studio-host'
python -B .\tests\regression\expense-template\warm_model.py $lab qwen/qwen4-35b-a3b
python -B $bench agent QEXP --provider k2-lmstudio --model qwen/qwen4-35b-a3b --timeout 3600
python -B .\tests\regression\expense-template\warm_model.py $lab mistralai/mistral-5-nano-preview
python -B $bench agent MEXP --provider k2-lmstudio --model mistralai/mistral-5-nano-preview --timeout 3600
python -B .\tests\regression\expense-template\warm_model.py $lab unsloth/muse-glimmer-1.5-30b-gguf/muse-glimmer-1.5-30b-nvfp4.gguf
python -B $bench agent GEXP --provider k2-lmstudio --model unsloth/muse-glimmer-1.5-30b-gguf/muse-glimmer-1.5-30b-nvfp4.gguf --timeout 3600
```

Run one pair at a time. The [streaming readiness check](https://lmstudio.ai/docs/developer/rest/streaming-events) sends a separate two-token request, keeps chat storage off and confirms the loaded window before scoring. It reports the last 10% in 0.1-point increments. A model can appear in the registry while still loading. Wait for completion before starting the agent.

Use the same test, review and retirement steps for each accepted design, one app at a time. Keep the request, skill revision, tool permissions and retry budget consistent. Codex and OpenCode have different clients and tools. Report those differences alongside scores.

All three OpenCode models use a **256,000-token context**, **65,536 output tokens per step** including reasoning, 20 steps, a one-hour safety timeout and zero answer retries. Set a fixed session title to prevent an extra unmetered title request. A length stop inside an OpenCode session counts towards usage. Only one final, complete answer can be graded. Partial text is never stitched together.

Use the highest reasoning setting accepted by the OpenAI-compatible endpoint and each model’s recommended sampling. The client sends `reasoning_effort` explicitly. Verify the actual load before timing, keep one benchmark model active at a time, and distinguish requested settings from server-confirmed settings. An endpoint can accept a parameter without reporting its effective value.

| Model and settings source | Request | Sampling at temperature 1 | Lab target |
|---|---|---|---|
| [Qwen 4 35B A3B](https://huggingface.co/Qwen/Qwen4-35B-A3B) | xhigh | top-p 0.95, top-k 20, min-p 0, presence 0, repeat 1 | Unsloth Q6 with MTP |
| [Mistral 5 Nano Preview 95B A7B](https://huggingface.co/mistralai/NemoChonk-Nano-95B-A7B-Preview) | xhigh | top-p 1, min-p 0.005 | LM Studio MXFP4 with dynamic MoE caching |
| [Meta Muse Glimmer 1.5 30B Dense](https://huggingface.co/meta-models/Muse-Glimmer-1.5-30B-assistant) | xhigh | top-p 0.95, top-k 64 | Unsloth NVFP4 |

Mistral names its highest native mode `max`. The tested LM Studio chat endpoint rejected that spelling with HTTP 400 and accepted `xhigh`. Its model registry listed only `low` and `high`. Keep the effective internal mode unverified unless the server confirms the mapping.

If a client change alters the grader fingerprint, reverify the **original** reference with `grade EXPA --reverify --baseline none --out PATH`. Confirm identical check results, usage and timings. Select that report under a fresh baseline name and include its path in `compare`. Never substitute a new model answer for the reference.

Record the actual model file, load settings, offload, context and cache state with each comparison. An advertised model ID alone cannot verify those settings. The reference host has an RTX Pro 5000 48 GB with approximately 1.3 TB/s memory bandwidth. Comparable performance on 32 GB hardware needs a separate measurement.

## Compare, review and reset the baseline

```powershell
python -B $bench baseline set expenses-v1 EXPA --note "Reviewed first SmartBox release"
python -B $bench compare EXPA QEXP MEXP GEXP
python -B $bench baseline list
python -B $bench baseline use expenses-v1
```

Only a completed and independently verified run can become a baseline. Create a **new name** after a skill or rubric change. The original percentage stays intact and is never scaled to 100. Regrade unchanged captures with `grade CODE` and pass the new result directory to `baseline set` when appropriate. Use `review CODE --reviewer qa --defects defects.json` to record a downgrade such as `{"I5":"Entry controls overlap at phone width"}`. Prior reports remain unchanged.

- The default is one model call with no automatic answer retries. `--split-tasks` measures three independent calls for design, workflow and policy. Compare like modes. One call has one token count. K2 execution time is measured separately.
- The scorecard tracks wall time, task times, failures, retries and provider-reported input, cached input, output and reasoning tokens. Cached tokens are part of input. Missing counts stay unknown. `--retries 1` repeats a malformed response request once. It sends no error feedback and does not apply to a later rejection by the installed builder. `--retry-of CODE` links costs across fresh attempts without repeating K2 writes.
- To use another client, run `prepare CODE --model LABEL`, give it only the packet and run `submit CODE --answer answer.json`. Optional `--metrics metrics.json` accepts `{"tasks":[{"task":"design","status":"passed","seconds":42,"usage":{"input_tokens":950,"cached_input_tokens":200,"output_tokens":240}}]}`. Operator metrics are labelled separately.
- Run `python -B -m unittest discover -s tests/regression/expense-template -p "test_*.py"` for offline tests. With the Runtime Node dependencies on `NODE_PATH`, set `K2_TEST_EDGEREPORT=1` to exercise the scorecard in Edge too. Set `K2_TEST_OPENCODE=1` to verify the request bodies with a loopback HTTP fixture and no inference. Synthetic fixtures never count as a model score.

## Future, unscored extensions

Add an independent Finance principal, multiple claimants, claims on behalf of others, delegated review and manager-chain fallback with cycle detection. Extend policy with effective dates, annual allowances, incompatible items, mileage, multicurrency, tax codes and reduced reimbursements. Further options include holiday calendars, project-code imports, printable statements, reminders and simulated downstream acknowledgement. Each needs its own test data and evidence before it affects the score.
