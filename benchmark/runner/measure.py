"""Resource accounting for the benchmark. A requirement is not a unit of execution."""
from collections import Counter
import math
import re
import time

from work import read

FIELDS = ("input_tokens", "cached_input_tokens", "output_tokens", "reasoning_output_tokens")
REPORTED = (*FIELDS, "total_tokens")
COLUMNS = (*FIELDS, "uncached_input_tokens", "total_tokens")
FAILURES = ("failed", "timeout", "invalid")


def since(start):
    return round(time.monotonic() - start, 4)


def tokens(usage, *, strict=False):
    """Normalize per-turn deltas only. Cached and reasoning counts are subsets."""
    if not isinstance(usage, dict) or strict and set(usage).difference(REPORTED):
        raise ValueError("Expected a flat usage object with supported token fields.")
    data = {}
    for name in REPORTED:
        if name in usage:
            n = usage[name]
            if type(n) is not int or not 0 <= n <= 10**12:
                if strict:
                    raise ValueError("Token counts must be nonnegative integers.")
                continue
            data[name] = n
    for sub, total in ((FIELDS[1], FIELDS[0]), (FIELDS[3], FIELDS[2])):
        if sub in data and total in data and data[sub] > data[total]:
            if strict:
                raise ValueError("A token subset cannot exceed its parent count.")
            data.pop(sub)
    # Some local adapters substitute zero counters for omitted usage.
    if data.get("input_tokens") == data.get("output_tokens") == 0:
        return {"total_tokens": data["total_tokens"]} if data.get("total_tokens") else {}
    if "total_tokens" in data:
        total = data["total_tokens"]
        known = sum(data.get(k, 0) for k in ("input_tokens", "output_tokens"))
        if known > total or ("input_tokens" in data and "output_tokens" in data and known != total):
            if strict:
                raise ValueError("Total tokens disagree with the supplied breakdown.")
            data.pop("total_tokens")
        elif total == 0:
            data.pop("total_tokens")
    if "input_tokens" in data and "cached_input_tokens" in data:
        data["uncached_input_tokens"] = data["input_tokens"] - data["cached_input_tokens"]
    if "input_tokens" in data and "output_tokens" in data:
        data["total_tokens"] = data["input_tokens"] + data["output_tokens"]
    return data


def task(kind, name, seconds, status="passed", **extra):
    return dict(kind=kind, task=name, seconds=seconds, status=status, attempt=1, **extra)


def load_tasks(path):
    """Allow only a small per-attempt usage log, never an agent transcript or grader instructions."""
    if path is None:
        return []
    data = read(path, 256 * 1024)
    if (not isinstance(data, dict) or set(data) != {"tasks"} or not isinstance(data["tasks"], list)
            or not 1 <= len(data["tasks"]) <= 200):
        raise ValueError("Supply a metrics file with 1 to 200 sequential task attempts.")
    rows = []
    last = {}
    for x in data["tasks"]:
        if not isinstance(x, dict) or set(x) - {"task", "status", "seconds", "usage"}:
            raise ValueError("Only task, status, seconds and usage are allowed per attempt.")
        name, status, seconds = x.get("task"), x.get("status"), x.get("seconds")
        if (not isinstance(name, str) or not re.fullmatch("[a-z][a-z0-9-]{0,47}", name)
                or status not in ("passed", *FAILURES)
                or type(seconds) not in (int, float) or not 0 <= seconds <= 604800 or not math.isfinite(seconds)):
            raise ValueError("Use a short task ID, a supported status and a duration in seconds.")
        if last.get(name) == "passed":
            raise ValueError("Only repeat a failed task. Give each distinct task its own ID.")
        last[name] = status
        rows.append(task("model", name, round(seconds, 4), status, usage=tokens(x.get("usage", {}), strict=True)))
    return rows


def usage_summary(models):
    totals, observed, reported = {}, {}, {}
    for name in COLUMNS:
        values = [x["usage"][name] for x in models if name in x.get("usage", {})]
        reported[name] = len(values)
        observed[name] = sum(values) if values else None
        totals[name] = observed[name] if len(values) == len(models) else None
    return dict(usage=totals, observed=observed, reported=reported)


def duration(rows):
    if not rows or any(row["seconds"] is None for row in rows):
        return None
    return round(sum(x["seconds"] for x in rows), 4)


def aggregate(tasks, *, origin, wall=None, whole=True):
    """Count attempts once. Failure events, failed tools and assertions are separate quantities."""
    seen, previous = Counter(), {}
    rows = []
    for t in tasks:
        key = (t["kind"], t["task"])
        seen[key] += 1
        rows.append(dict(t, attempt=seen[key], retry=previous.get(key) in FAILURES))
        previous[key] = t["status"]
    models = [x for x in rows if x["kind"] == "model"]
    k2 = [x for x in rows if x["kind"] == "k2"]
    failed = [x for x in rows if x["status"] in FAILURES]

    def tools(name):
        return sum(x[name] for x in models) if models and all(x.get(name) is not None for x in models) else None
    return dict(version=1, origin=origin, tasks=rows, wallSeconds=wall,
                activeSeconds=duration(rows) if whole and models else None,
                modelSeconds=duration(models), k2Seconds=duration(k2), modelAttempts=len(models) or None,
                retries=sum(t["retry"] for t in rows),
                failedAttempts=len(failed), modelFailures=sum(x["kind"] == "model" for x in failed) if models else None,
                modelRetries=sum(t["retry"] for t in models) if models else None,
                toolCalls=tools("toolCalls"), toolFailures=tools("toolFailures"), reconnects=tools("reconnects"),
                **usage_summary(models))
