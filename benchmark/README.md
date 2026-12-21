# Expense claims benchmark

[Read the four-paragraph request](Expenses.md) · [Inspect the checks](rubric.py) · [See the SmartBox contract](../skills/k2-builder/references/smartbox-expenses.md)

A model reads a small packet of installed K2 skills and supplies a typed design for an expense application. The same trusted builder generates and deploys each accepted design. Two browser sessions exercise the actual Forms and workflow. The grader compares those actions with K2 metadata, SmartBox records, process history and local accounting files.

This measures **how well a model uses the supplied skills and how well the generated app works**. It does not measure independent authoring of K2 XML, arbitrary development or production readiness. The model receives neither the grading source nor the account map in its packet. Run trusted clients on an individual development VM. A read-only agent is not an isolation boundary for an untrusted program.

## Quick start

Run from the repository root with Python 3.11+, PowerShell 7.2+, a clean [installed release](../README.md) from suite 1.12.0 onwards, a named local K2 environment and the two dedicated Edge sessions. Keep an operator-only JSON file outside the model packet with three distinct K2 fully qualified names under `owner`, `peer` and `engine`. No passwords. The owner submits claims and manages policy. The peer is an ordinary Runtime user and performs both reviews. The engine runs the workflow.

```powershell
$bench = '.\benchmark\k2bench.py'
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

The benchmark uses one claimant, whole-object permissions and a separate review store. It does not establish isolation among multiple claimants or atomic writes across SmartObjects. Working days exclude weekends only. Accounting uses synthetic domestic VAT, posting keys 31 and 40 and the next 10th or 25th. The local adapter replays an export and checks its bytes. There is no real payment, email or ledger connection.

## OpenCode with LM Studio

Use [OpenCode 2](https://opencode.ai/docs/cli/) and a trusted [LM Studio server](https://lmstudio.ai/docs/developer/rest/list). The helper checks model IDs and tool support, prints the read-only provider configuration and refuses to overwrite a different custom configuration. Omit `--output` to inspect and merge entries yourself.

```powershell
npm install --global @opencode/cli@2.6.6
python -B .\benchmark\setup_opencode.py https://localai.trials.demome.tech --output "$HOME\.config\opencode\opencode.jsonc"
python -B $bench agent EXPQ --provider k2-lmstudio --model qwen/qwen4-35b-a3b --timeout 900
python -B $bench agent EXPM --provider k2-lmstudio --model mistralai/mistral-5-nano-preview --timeout 900
python -B $bench agent EXPG --provider k2-lmstudio --model unsloth/muse-glimmer-1.5-30b-gguf/muse-glimmer-1.5-30b-nvfp4.gguf --timeout 900
```

Use the same test, review and retirement steps for each accepted design, one app at a time. Keep the request, skill revision, tool permissions and retry budget consistent. Codex and OpenCode have different clients and tools. Report those differences alongside scores.

| Requested lab configuration | Verify at the server |
|---|---|
| Qwen 4 35B A3B | Unsloth Q6, MTP enabled |
| Mistral 5 Nano Preview 95B A7B | LM Studio MXFP4, dynamic MoE caching enabled |
| Meta Muse Glimmer 1.5 30B Dense | Unsloth NVFP4 |

Record the actual model file, load settings, offload, context and cache state with each comparison. An advertised model ID alone cannot verify those settings. The reference host has an RTX Pro 5000 48 GB with approximately 1.3 TB/s memory bandwidth. Comparable performance on 32 GB hardware needs a separate measurement.

## Compare, review and reset the baseline

```powershell
python -B $bench baseline set expenses-v1 EXPA --note "Reviewed first SmartBox release"
python -B $bench compare EXPA EXPQ EXPM EXPG
python -B $bench baseline list
python -B $bench baseline use expenses-v1
```

Only a completed and independently verified run can become a baseline. Create a **new name** after a skill or rubric change. The original percentage stays intact and is never scaled to 100. Regrade unchanged captures with `grade CODE` and pass the new result directory to `baseline set` when appropriate. Use `review CODE --reviewer qa --defects defects.json` to record a downgrade such as `{"I5":"Entry controls overlap at phone width"}`. Prior reports remain unchanged.

- The default is one model call with no automatic answer retries. `--split-tasks` measures three independent calls for design, workflow and policy. Compare like modes. One call has one token count. K2 execution time is measured separately.
- The scorecard tracks wall time, task times, failures, retries and provider-reported input, cached input, output and reasoning tokens. Cached tokens are part of input. Missing counts stay unknown. `--retries 1` allows one retry of malformed model output. `--retry-of CODE` links costs across fresh attempts without repeating K2 writes.
- To use another client, run `prepare CODE --model LABEL`, give it only the packet and run `submit CODE --answer answer.json`. Optional `--metrics metrics.json` accepts `{"tasks":[{"task":"design","status":"passed","seconds":42,"usage":{"input_tokens":950,"cached_input_tokens":200,"output_tokens":240}}]}`. Operator metrics are labelled separately.
- Run `python -B -m unittest discover -s benchmark -p "test_*.py"` for offline tests. With the Runtime Node dependencies on `NODE_PATH`, set `K2_TEST_EDGEREPORT=1` to exercise the scorecard in Edge too. Synthetic fixtures never count as a model score.

## Future, unscored extensions

Add an independent Finance principal, multiple claimants, claims on behalf of others, delegated review and manager-chain fallback with cycle detection. Extend policy with effective dates, annual allowances, incompatible items, mileage, multicurrency, tax codes and reduced reimbursements. Further options include holiday calendars, project-code imports, printable statements, reminders and simulated downstream acknowledgement. Each needs its own test data and evidence before it affects the score.
