"""OpenCode v2, confined to the benchmark's LM Studio provider and read-only agent."""
import json
import os
from pathlib import Path
import re
import shutil
import subprocess
import time

from measure import REPORTED, since, tokens
from evidence import bytes_of
from setup_opencode import MODELS, PROVIDER, AGENT, CONTEXT, OUTPUT, PREFERENCES


def client():
    if os.name == "nt":
        binary = shutil.which("opencode.exe")
        shim = shutil.which("opencode.cmd")
        if binary:
            return [binary]
        if shim:
            native = Path(shim).resolve().parent / "node_modules/@opencode/cli/bin/opencode.exe"
            if native.is_file():
                return [str(native)]
    elif shutil.which("opencode"):
        return [shutil.which("opencode")]
    raise ValueError("Install the OpenCode 2 CLI or use the file-based protocol.")


def usage(part):
    """OpenCode step counters separate cached input and model reasoning from fresh input and answer."""
    if not isinstance(part, dict):
        return {}
    cache = part.get("cache")
    if not isinstance(cache, dict):
        cache = {}
    counts = {}
    def valid(n):
        return type(n) is int and 0 <= n <= 10**12
    fresh, read, write = part.get("input"), cache.get("read"), cache.get("write")
    visible, reasoning = part.get("output"), part.get("reasoning")
    if all(map(valid, [fresh, read, write])):
        counts.update(input_tokens=fresh + read + write, cached_input_tokens=read)
    if valid(visible) and valid(reasoning):
        counts.update(output_tokens=visible + reasoning, reasoning_output_tokens=reasoning)
    return tokens(counts)


def extract(stream):
    steps, tools, final = [], {}, []
    errors = invalid = failures = retries = starts = stops = 0
    running = False
    truncated = 0
    for line in stream.splitlines():
        if not line.strip():
            continue
        try:
            event = json.loads(line)
            part = event.get("part", {})
            kind = event["type"]
            if not isinstance(part, dict):
                raise ValueError
        except (ValueError, TypeError, KeyError, AttributeError):
            invalid += 1
            continue
        if kind == "step_start":
            starts += 1
            if running or stops:
                invalid += 1
            running, final = True, []
        elif kind == "text" and running and isinstance(part.get("text"), str):
            final.append(part["text"])
        elif kind == "tool_use":
            name = part.get("tool")
            if name not in {"read", "glob", "grep"}:
                errors += 1
                continue
            tools[name] = tools.get(name, 0) + 1
            state = part.get("state")
            if not isinstance(state, dict) or state.get("status") != "completed":
                failures += 1
        elif kind == "step_finish":
            if not running:
                invalid += 1
            running = False
            steps.append(usage(part.get("tokens")))
            if part.get("reason") == "stop":
                stops += 1
            elif part.get("reason") == "length":
                # OpenCode can continue a truncated generation inside the same session.
                # Keep its cost, discard its text and still require one final stop.
                truncated += 1
            elif part.get("reason") != "tool-calls":
                errors += 1
        elif kind == "error":
            errors += 1
        elif kind == "retry":
            retries += 1
    counts = {k: sum(t[k] for t in steps) for k in REPORTED if steps and all(k in t for t in steps)}
    meta = dict(usage=counts, tools=tools, toolFailures=failures, reconnects=retries,
                completedTurns=stops, failedEvents=errors, unparsedLines=invalid,
                steps=len(steps), lengthStops=truncated)
    if starts != len(steps) or stops != 1 or errors or invalid or not final:
        return None, meta
    return "".join(final), meta


def command(prefix, provider, model, message):
    # A fixed title prevents the extra title-generation request missing from CLI usage events.
    return prefix + ["run", "--standalone", "--archived", "--title", "K2 expense claims",
                     "--format", "json", "--agent", AGENT, "--model", provider + "/" + model, message]


def ask(work, model, effort, timeout, request):
    if model not in MODELS or effort:
        raise ValueError("Use a configured LM Studio model ID without a Codex effort.")
    prefix = client()
    version = subprocess.run(prefix + ["--version"], capture_output=True, timeout=20, check=True)
    label = version.stdout.decode("utf-8", errors="replace").strip()
    label = label.removeprefix("opencode ").removeprefix("v")
    if not re.fullmatch(r"2\.[0-9]+\.[0-9]+(?:[-+][a-zA-Z0-9.-]+)?", label):
        raise ValueError("OpenCode 2 is required.")
    args = command(prefix, PROVIDER, model, bytes_of(work / request).decode("utf-8-sig"))
    started = time.monotonic()
    record = dict(provider=PROVIDER, model=model, kind="opencode", client="opencode " + label, timeout=timeout,
                  profile=dict(context=CONTEXT, output=OUTPUT, requested=PREFERENCES[model]))
    try:
        result = subprocess.run(args, stdin=subprocess.DEVNULL, cwd=work, capture_output=True,
                                timeout=timeout, shell=False)
        answer, metrics = extract(result.stdout)
        record.update(metrics, exit=result.returncode)
        if result.returncode or answer is None:
            record["issue"] = "OpenCode did not complete one response. Check the agent, model and provider."
            answer = None
    except subprocess.TimeoutExpired as exc:
        _, partial = extract(exc.stdout or b"")
        record.update(partial, timedOut=True, issue="OpenCode reached the time limit.")
        answer = None
    record["seconds"] = since(started)
    return answer, record
