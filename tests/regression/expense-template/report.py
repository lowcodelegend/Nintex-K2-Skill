"""Local, standalone comparison. It contains no raw Codex transcript, account map or environment configuration."""
import copy
import csv
import json
from pathlib import Path

from agent import HERE, save
from evidence import plain
from measure import COLUMNS
from scoring import validate, compare


def cell(value):
    value = "" if value is None else str(value)
    return "'" + value if value.lstrip().startswith(("=", "+", "-", "@")) else value


TOKEN_NAMES = ("Input", "Cached input", "Output", "Reasoning output", "Uncached input", "Total tokens")


def export_metrics(dest, runs):
    ids = ["Code", "Model", "Provider", "Suite", "Mode", "Run", "Metric source",
           "Requested effort", "Client context", "Output limit", "Timeout s", "Answer retry limit"]
    files = [("Runs.csv", [*ids, "Elapsed s", "Active s", "Model s", "K2 steps s", "Model attempts",
                           "Task retries", "Failed attempts", "Model retries", "Model failures",
                           "Tool calls", "Failed tools", "Reconnects", *TOKEN_NAMES,
                           *["Observed " + k for k in TOKEN_NAMES], *["Reports for " + k for k in TOKEN_NAMES],
                           "Prior codes", "Linked retries", "Series active s", "Series model s", "Series total tokens"]),
             ("Tasks.csv", [*ids, "Kind", "Task", "Attempt", "Retry", "Status", "Seconds", "Estimated time", "Tool calls",
                            "Failed tools", "Reconnects", "OpenCode steps", "Output limit stops", *TOKEN_NAMES])]
    for file, head in files:
        with (dest / file).open("x", encoding="utf-8-sig", newline="") as f:
            output = csv.writer(f)
            output.writerow(head)
            for run in runs:
                m = run["metadata"]
                t = m.get("metrics", {})
                values = [m["code"], m["model"], m["provider"], m.get("suite"), m["mode"], m.get("attempt"), t.get("origin")]
                profile = m.get("requestProfile", {})
                values += [m.get("effort"), profile.get("context"), profile.get("output"), m.get("timeout"), m.get("retryLimit")]
                if file == "Runs.csv":
                    values += [t.get(k) for k in ("wallSeconds", "activeSeconds", "modelSeconds", "k2Seconds",
                                                   "modelAttempts", "retries", "failedAttempts", "modelRetries",
                                                   "modelFailures", "toolCalls", "toolFailures", "reconnects")]
                    values += [t.get(group, {}).get(k) for group in ("usage", "observed", "reported") for k in COLUMNS]
                    prior = m.get("series", {})
                    values += [" ".join(x["code"] for x in m.get("priorRuns", [])), prior.get("runRetries"),
                               prior.get("activeSeconds"), prior.get("modelSeconds"), prior.get("usage", {}).get("total_tokens")]
                    output.writerow([cell(v) for v in values])
                else:
                    for row in t.get("tasks", []):
                        fields = [row.get(k) for k in ("kind", "task", "attempt", "retry", "status", "seconds", "estimate",
                                                       "toolCalls", "toolFailures", "reconnects", "steps", "lengthStops")]
                        counts = [row.get("usage", {}).get(k) for k in COLUMNS]
                        output.writerow([cell(v) for v in values + fields + counts])


def print_metrics(metadata):
    t = metadata.get("metrics")
    if not t:
        return
    def fmt(val):
        return str(val) if val is not None else "n/a"
    def token_text(name):
        if t["usage"].get(name) is not None:
            return str(t["usage"][name])
        part = t["observed"].get(name)
        return f"at least {part}" if part else "n/a"
    print(f"  Seconds   elapsed {fmt(t['wallSeconds'])}  active {fmt(t['activeSeconds'])}  "
          f"model {fmt(t['modelSeconds'])}  K2 steps {fmt(t['k2Seconds'])}")
    print(f"  Tasks     {t['retries']} observed retries  {t['failedAttempts']} failed attempts  "
          f"{fmt(t['toolFailures'])} failed tools")
    print(f"  Tokens    total {token_text('total_tokens')}  input {token_text('input_tokens')}  "
          f"cached {token_text('cached_input_tokens')}  output {token_text('output_tokens')}")


def bundle(cards, baseline=None):
    snapshots = []
    for card in cards:
        validate(card)
        run = copy.deepcopy(card)
        if baseline:
            run["comparison"] = compare(card, baseline["card"])
        snapshots.append(run)
    selected = None
    if baseline:
        base = baseline["card"]
        selected = dict(name=baseline["name"], percent=base["percent"], note=baseline["note"],
                        code=base["metadata"]["code"], fingerprint=base["fingerprint"])
    return dict(runs=snapshots, baseline=selected)


def write_report(directory, cards, baseline=None):
    if not cards:
        raise ValueError("At least one result is required.")
    dataset = bundle(cards, baseline)
    dest = Path(directory).absolute()
    dest.mkdir(parents=True, exist_ok=False)
    plain(dest)
    # Only the report embeds display annotations. Original score files stay independently checkable.
    template = (HERE / "scorecard.html").read_text(encoding="utf-8")
    blob = json.dumps(dataset, ensure_ascii=True, allow_nan=False, separators=(",", ":"))
    blob = blob.replace("<", r"\u003c").replace(">", r"\u003e").replace("&", r"\u0026")
    (dest / "Scorecard.html").write_text(template.replace("__K2_RESULTS__", blob), encoding="utf-8")
    with (dest / "Checks.csv").open("x", encoding="utf-8-sig", newline="") as f:
        output = csv.writer(f)
        output.writerow(["Attempt", "Model", "Provider", "Release", "Rubric", "Overall %", "Verdict", "Baseline",
                         "Change (pp)", "Area", "Check", "Requirement", "Status", "Critical", "Change", "Reason", "Evidence"])
        for index, run in enumerate(dataset["runs"]):
            name = "score.json" if len(cards) == 1 else f"{index+1:02d}-{run['metadata']['code']}.json"
            save(dest / name, cards[index])
            m = run["metadata"]
            delta = run.get("comparison", {})
            for item in run["checks"]:
                values = [m["code"], m["model"], m["provider"], m.get("suite"), run["rubric"], run["percent"],
                          run["verdict"], baseline["name"] if baseline else "", delta.get("delta"),
                          item["group"], item["id"], item["title"], item["status"], item["critical"],
                          delta.get("changes", {}).get(item["id"], ""), item["reason"], " | ".join(item["evidence"])]
                output.writerow([cell(v) for v in values])
    export_metrics(dest, dataset["runs"])
    if baseline:
        save(dest / "comparison.json", dict(baseline=dataset["baseline"], results=[
            dict(code=run["metadata"]["code"], **run["comparison"]) for run in dataset["runs"]]))
    for result in cards:
        c = result["counts"]
        score = "no score" if result["percent"] is None else f"{result['percent']}%"
        print(f"{result['metadata']['code']}  {score}  {c['pass']} passed / {c['broken']} broken / "
              f"{c['unverified']} unverified  {result['verdict']}")
        print_metrics(result["metadata"])
        for item in result["checks"]:
            if item["status"] == "broken":
                print(f"  {item['id']}  {item['reason']}")
    print(dest / "Scorecard.html")
