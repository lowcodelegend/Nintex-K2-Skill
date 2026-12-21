"""Immutable result cards and named baselines. Keep raw points separate from change."""
import copy
import json
from pathlib import Path
import re

from agent import HERE, utc, save
from evidence import bytes_of, digest, read, plain


def fingerprint(value):
    return digest(json.dumps(value, sort_keys=True, ensure_ascii=False, allow_nan=False,
                             separators=(",", ":")).encode())


def source_id():
    return fingerprint({name: digest(bytes_of(HERE/name).replace(b"\r\n", b"\n")) for name in
                        ("rubric.py", "evidence.py", "scoring.py", "bridge.py", "runner.ps1", "agent.py",
                         "opencode_client.py", "setup_opencode.py", "measure.py", "Expenses.md")})


def key(text):
    if not isinstance(text, str) or not re.fullmatch(r"[A-Za-z0-9][A-Za-z0-9_-]{0,47}", text):
        raise ValueError("Use a short name with letters, digits, underscores or hyphens.")
    return text


def clean(text, n=300):
    if not isinstance(text, str) or not text.strip() or len(text) > n or re.search(r"[\x00-\x1f]", text):
        raise ValueError("Use short plain text without control characters.")
    return text.strip()


def summarize(card, *, no_result=False, blocked=False):
    rows = card["checks"]
    counts = {k: sum(r["status"] == k for r in rows) for k in ("pass", "broken", "unverified")}
    if sum(counts.values()) != len(rows) or not rows or len({r["id"] for r in rows}) != len(rows):
        raise ValueError("Invalid or duplicate results.")
    groups = list(dict.fromkeys(r["group"] for r in rows))
    totals = {g: sum(r["group"] == g for r in rows) for g in groups}
    passed = {g: sum(r["group"] == g and r["status"] == "pass" for r in rows) for g in groups}
    failures = [r["id"] for r in rows if r["critical"] and r["status"] == "broken"]
    unknown = [r["id"] for r in rows if r["critical"] and r["status"] == "unverified"]
    if no_result:
        verdict = "No model result"
    elif blocked:
        verdict = "Invalid submission"
    elif failures:
        verdict = "Critical failure"
    elif unknown or card["validation"]["status"] != "passed" or card["issues"] or counts["unverified"]:
        verdict = "Incomplete evidence"
    elif counts["broken"]:
        verdict = "Requirements missed"
    else:
        verdict = "All checks verified"
    value = None if no_result else round(100*counts["pass"]/len(rows), 2)
    if value is not None and value.is_integer():
        value = int(value)
    card.update(percent=value, verdict=verdict, counts=counts, groups=passed, groupSizes=totals,
                criticalFailures=failures, criticalUnknown=unknown)
    card.pop("fingerprint", None)
    card["fingerprint"] = fingerprint(card)
    return card


def validate(card):
    if not isinstance(card, dict) or card.get("schema") != 1 or not card.get("gradingId"):
        raise ValueError("Unsupported result format.")
    data = {k: v for k, v in card.items() if k != "fingerprint"}
    if card.get("fingerprint") != fingerprint(data):
        raise ValueError("Result changed since grading. Regrade the source evidence.")
    copy_card = summarize(copy.deepcopy(card), no_result=card["percent"] is None,
                          blocked=card["verdict"] == "Invalid submission")
    if copy_card != card:
        raise ValueError("Invalid totals.")
    return card


def review(card, defects, reviewer):
    """Document observed defects missed by automatic assertions. Never promote a failed or absent observation."""
    prior = validate(card)
    next_card = copy.deepcopy(prior)
    if not isinstance(defects, dict) or not defects or prior["percent"] is None:
        raise ValueError("Supply a JSON object with check IDs and observed defects.")
    mapping = {row["id"]: row for row in next_card["checks"]}
    for number, reason in defects.items():
        if number not in mapping or mapping[number]["status"] != "pass":
            raise ValueError("Manual annotations can only downgrade existing passing checks.")
        row = mapping[number]
        row.update(status="broken", reason="Reviewer observation — " + clean(reason), manual=True)
    next_card.update(created=utc(), prior=prior["fingerprint"], reviewer=key(reviewer))
    return summarize(next_card)


def read_card(location):
    path = Path(location)
    if path.is_dir():
        path /= "score.json"
    return validate(read(path))


def compare(current, base):
    validate(current)
    validate(base)
    if current["gradingId"] != base["gradingId"] or current["rubric"] != base["rubric"]:
        return dict(comparable=False, reason="The rubric or business brief changed. Regrade both saved runs before computing a delta.")
    old = {x["id"]: x for x in base["checks"]}
    if [r["id"] for r in current["checks"]] != list(old):
        raise ValueError("The check IDs do not match the grading version.")
    if base["percent"] is None or current["percent"] is None:
        return dict(comparable=False, reason="A model or provider did not produce a result.")
    changed = {}
    for r in current["checks"]:
        previous = old[r["id"]]["status"]
        now = r["status"]
        if previous != now:
            if now == "unverified":
                label = "Evidence lost" if previous == "pass" else "Now unverified"
            elif previous == "unverified":
                label = "Now verified" if now == "pass" else "New failure"
            else:
                label = "Fixed" if now == "pass" else "Regression"
            changed[r["id"]] = label
    a, b = current["metadata"], base["metadata"]
    variables = [k for k in ("prompt", "protocol", "context", "revision", "mode", "effort", "client", "timeout", "retryLimit", "support", "attempt")
                 if a.get(k) != b.get(k)]
    return dict(comparable=True, delta=round(current["percent"] - base["percent"], 2),
                changes=changed, differentSettings=variables)


class Baselines:
    def __init__(self, home):
        self.directory = Path(home) / "baselines"

    def list(self):
        if not self.directory.exists():
            return []
        return sorted(f.stem for f in plain(self.directory).glob("*.json"))

    def active(self):
        path = self.directory / "selections"
        if not path.exists():
            return None
        entries = sorted(plain(path).glob("*.json"))
        if not entries:
            return None
        entry = read(entries[-1])
        base = self.get(entry["name"])
        if entry["fingerprint"] != base["card"]["fingerprint"]:
            raise ValueError("Baseline selection differs from snapshot.")
        return base

    def get(self, name):
        item = read(self.directory / (key(name) + ".json"))
        validate(item["card"])
        if item["name"] != name or item["fingerprint"] != fingerprint({k:v for k,v in item.items() if k != "fingerprint"}):
            raise ValueError("Changed baseline snapshot.")
        return item

    def set(self, name, candidate, note):
        card = validate(candidate)
        if card["percent"] is None or card["validation"]["status"] != "passed" or card["issues"]:
            raise ValueError("Choose a completed run with independently verified original evidence. Known defects are allowed.")
        if card["gradingId"] != source_id():
            raise ValueError("Regrade this application under the current rubric before creating a baseline.")
        item = dict(name=key(name), created=utc(), note=clean(note), card=card)
        item["fingerprint"] = fingerprint(item)
        self.directory.mkdir(parents=True, exist_ok=True)
        save(plain(self.directory) / (name + ".json"), item)
        return self.select(name)

    def select(self, name):
        item = self.get(name)
        selections = self.directory / "selections"
        selections.mkdir(exist_ok=True)
        prior = sorted(plain(selections).glob("*.json"))
        index = 1 + (int(prior[-1].stem) if prior else 0)
        save(selections / f"{index:08d}.json",
             dict(created=utc(), name=key(name), fingerprint=item["card"]["fingerprint"]))
        return item
