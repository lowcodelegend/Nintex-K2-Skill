# Test the expense grader

To check a CLI fix without paying for another generation, revalidate a single saved attempt. Supply an existing project code, task and attempt number. Use the built source tools or pass a trusted installed folder with `--skills`.

```powershell
python -B tests/benchmark/recheck_attempt.py EACQ workflow 2
```

This checks the sealed run and file hashes, then compares recorded and current diagnostics. It prints unscored JSON. A wording change can appear as one removed and one added message. The original grade stays intact. This command never calls a model or deploys to K2.

For corrections, compare `seconds` and `usage` with `correction_changes`. The comparison separates unchanged bytes, formatting, reordered object keys, changed values or array order, additions and removals. Invalid JSON and changed notes are unclassified. Reordering keys can matter to a reader. Only the original files and validators determine the grade.

## Regression tests

Run from the repository root with Python 3.11 or newer. The default tests use temporary files and simulated clients. They make no changes to K2.

```powershell
python -B -m unittest discover -s tests/benchmark -v
```

On the developer VM, include request capture and the offline HTML report.

```powershell
$env:K2_TEST_OPENCODE = '1'
$env:K2_TEST_REPORT = '1'
$env:NODE_PATH = "$HOME\.cache\k2-runtime\node_modules"
python -B -m unittest discover -s tests/benchmark -v
```

The OpenCode test checks relative and absolute writes inside the output folder and a denied write outside it using a loopback server for each model profile. It also checks the request body and verifies that cached input and reasoning tokens are each counted once using known response totals. The Playwright test opens the local report in Edge with external requests blocked. It checks filtering, differences, correction history, text escaping and phone width.

To challenge the live checks, point `K2_TEST_CAPTURE` at a private, retired application with the full two-person journey. Run the same tests. The sensitivity test changes one observation at a time in memory, expects a failed assertion, rechecks the original archive and reports a skip for any check without a passing observation. A separate synthetic unit test covers the change-history actor and rejects a literal alias, a different editor and an unrelated row with a matching reason. These tests cannot add benchmark points.

When changing a check, use a positive control and a deliberately broken variant. Include changes that still pass validation, such as a balanced file with reversed posting keys or an edit targeting a different line. Confirm that unrelated checks keep their original results. Keep original deliveries and receipts immutable. Use a new reference after changing the protocol or grading logic.

For an actual run see the [expense claims benchmark](../../benchmark/README.md). The [fixed template regression](../regression/expense-template/README.md) exercises the shared generator separately.
