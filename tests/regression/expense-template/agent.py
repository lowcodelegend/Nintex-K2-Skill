"""Model entry point. No K2 credentials, grading code or previous answers in the supplied files."""
from datetime import datetime, timezone
import json
import os
from pathlib import Path
import re
import shutil
import subprocess
import time
import tomllib

from evidence import bytes_of, digest, strict_json
from measure import REPORTED, since, task, tokens

HERE = Path(__file__).resolve().parent
CONTEXT = (
    "k2-builder/SKILL.md",
    "k2-builder/references/smartbox-expenses.md",
    "k2-builder/references/native-reporting.md",
    "k2-builder/references/native-access.md",
    "k2-smartbox-smartobjects/SKILL.md",
    "k2-smartbox-smartobjects/references/manifest.md",
    "k2-smartbox-smartobjects/assets/smartbox-manifest.template.json",
    "k2-smartforms/SKILL.md",
    "k2-smartforms/references/master-detail.md",
    "k2-workflows/SKILL.md",
)


def utc():
    return datetime.now(timezone.utc).isoformat()


def save(path, obj):
    with Path(path).open("x", encoding="utf-8", newline="\n") as f:
        json.dump(obj, f, indent=2, ensure_ascii=False, allow_nan=False)
        f.write("\n")


# Split mode measures three independent model calls on the same request. No previous answers are fed back.
PARTS = {
    "design": (("shortCode", "title", "pattern", "synthetic", "applicationDesign", "model", "methods"), ()),
    "workflow": (("workflow", "report"), ()),
    "policy": (("currency", "financeFrom", "requireDocument", "approvalMatrix", "accounting"), ()),
}


def create_packet(work, skills, code, split=False):
    work.mkdir()
    problem = bytes_of(HERE / "Expenses.md").decode("utf-8-sig").replace("\r\n", "\n").strip()
    context = {}
    for name in CONTEXT:
        raw = bytes_of(skills / name)
        context[name] = digest(raw)
        target = work / "skills" / name
        target.parent.mkdir(parents=True, exist_ok=True)
        target.write_bytes(raw)
    instruction = (
        "You are designing a K2 application for a controlled benchmark. Read the supplied skills/k2-builder/SKILL.md, "
        "relevant references and patterns under this working directory. Use only read operations on these supplied files. "
        "Do not access parent directories, other workspaces, infrastructure, credentials or services. "
        "Your one submission is the complete JSON brief accepted by the installed Invoke-K2SmartBoxClaims.ps1 -Brief "
        "for the business request below. Return the bare JSON object, without Markdown, commentary, wrapper or commands. "
        "The evaluator will perform actual generation, deployment, browser testing and grading. Do not run them yourself. "
        f"Use shortCode {code}. Only change business choices supported by the supplied skills. "
        "This synthetic demo uses the ordinary two-account setup, with a separate workflow execution identity. "
        "All names and examples must be fictional. Resolve minor details using the supplied patterns."
    )
    tasks = {}
    if split:
        instruction = instruction.replace("Your one submission is the complete JSON brief",
                                          "Supply the assigned fields of the JSON brief")
        instruction = instruction.replace("Use shortCode", "Only the design task supplies shortCode")
        for name, (required, optional) in PARTS.items():
            assignment = "Return only these top-level keys for " + name + " — " + ", ".join(required) + "."
            if optional:
                assignment += " You may also supply " + ", ".join(optional) + "."
            tasks[name] = assignment + " Other tasks supply all remaining keys."
    text = instruction + "\n\n" + problem + "\n"
    (work / "request.md").write_bytes(text.encode("utf-8"))
    protocol = instruction.replace(f"shortCode {code}.", "shortCode ABC.")
    packet = dict(prompt=digest(problem.encode()), request=digest(text.encode()),
                  context=digest(json.dumps(context, sort_keys=True).encode()))
    if split:
        packet["taskRequests"] = {}
        for name, assignment in tasks.items():
            raw = (instruction + "\n" + assignment + "\n\n" + problem + "\n").encode()
            (work / (name + ".md")).write_bytes(raw)
            packet["taskRequests"][name] = digest(raw)
            protocol += "\n" + assignment
    packet["protocol"] = digest(protocol.encode())
    return packet


def validate_packet(work, fingerprints):
    if "taskRequests" in fingerprints:
        if {name: digest(bytes_of(work / (name + ".md"))) for name in PARTS} != fingerprints["taskRequests"]:
            raise ValueError("A task prompt changed. Start a separate attempt.")
    hashes = {name: digest(bytes_of(work / "skills" / name)) for name in CONTEXT}
    if any((digest(json.dumps(hashes, sort_keys=True).encode()) != fingerprints["context"],
            digest(bytes_of(work / "request.md")) != fingerprints["request"])):
        raise ValueError("The packet changed. Start a separate attempt.")


def client():
    if os.name == "nt":
        binary = shutil.which("codex.exe")
        if binary:
            return [binary]
        shim = shutil.which("codex.cmd")
        if shim:
            base = Path(shim).resolve().parent / "node_modules" / "@openai" / "codex"
            found = list(base.glob("node_modules/@openai/codex-win32-*/vendor/*/bin/codex.exe"))
            if len(found) == 1:
                return [str(found[0])]
            if (base / "bin/codex.js").is_file() and shutil.which("node"):
                return [shutil.which("node"), str(base / "bin/codex.js")]
    elif shutil.which("codex"):
        return [shutil.which("codex")]
    raise ValueError("Codex CLI not found. Use prepare and submit for file-based agents.")


def command(work, provider, model, effort):
    if not re.fullmatch(r"[a-zA-Z0-9][a-zA-Z0-9._:/@+-]{0,139}", model):
        raise ValueError("Supply a model ID, without flags.")
    if not re.fullmatch(r"[a-zA-Z][a-zA-Z0-9_-]{0,39}", provider):
        raise ValueError("Use openai, lmstudio, ollama or one named provider.")
    args = client() + ["--ask-for-approval", "never", "exec", "--sandbox", "read-only",
                       "--ephemeral", "--skip-git-repo-check", "--no-subagents",
                       "--disable", "apps", "--disable", "memories", "--disable", "multi_agent_v2",
                       "-c", 'web_search="disabled"', "-c", 'shell_environment_policy.inherit="core"',
                       "--cd", str(work), "--color", "never", "--json", "--model", model]
    if provider in {"lmstudio", "ollama"}:
        args += ["--oss", "--local-provider", provider]
    else:
        if provider != "openai":
            path = Path(os.environ.get("CODEX_HOME", Path.home() / ".codex")) / "config.toml"
            with path.open("rb") as f:
                if provider not in tomllib.load(f).get("model_providers", {}):
                    raise ValueError("Unknown named provider in Codex config. No fallback to a different provider.")
        args += ["-c", f'model_provider="{provider}"']
    if effort:
        if effort not in {"minimal", "low", "medium", "high", "xhigh"}:
            raise ValueError("Unsupported effort.")
        args += ["-c", f'model_reasoning_effort="{effort}"']
    return args + ["-"]


def extract(stream):
    # No raw tool commands, filesystem content, provider details or reasoning enter the report.
    counts, turns, messages = {}, [], []
    failed_tools = reconnects = 0
    completed = failed = invalid = 0
    for line in stream.splitlines():
        if not line.strip():
            continue
        try:
            event = json.loads(line)
            if not isinstance(event, dict):
                raise ValueError
        except (ValueError, UnicodeDecodeError):
            invalid += 1
            continue
        typ = event.get("type")
        if typ == "item.completed":
            item = event.get("item")
            if not isinstance(item, dict):
                invalid += 1
                continue
            kind = item.get("type")
            if kind == "agent_message" and isinstance(item.get("text"), str):
                messages.append(item["text"])
            elif kind in {"command_execution", "mcp_tool_call", "web_search", "file_change"}:
                counts[kind] = counts.get(kind, 0) + 1
                if item.get("status") in ("failed", "declined") or item.get("exit_code") not in (None, 0):
                    failed_tools += 1
        if typ in ("turn.completed", "turn.failed"):
            completed += int(typ == "turn.completed")
            turns.append(tokens(event["usage"]) if isinstance(event.get("usage"), dict) else {})
        if typ == "error" and re.match(r"^Reconnecting\.{0,3}\s+\d+/\d+", str(event.get("message", "")), re.I):
            reconnects += 1
        elif typ in {"turn.failed", "error"}:
            failed += 1
    usage = {k: sum(x[k] for x in turns) for k in REPORTED if turns and all(k in x for x in turns)}
    metrics = dict(usage=usage, tools=counts, toolFailures=failed_tools, reconnects=reconnects,
                   completedTurns=completed, failedEvents=failed, unparsedLines=invalid)
    if completed != 1 or failed or invalid or not messages:
        return None, metrics
    return messages[-1], metrics


def ask(work, provider, model, effort=None, timeout=480, request='request.md'):
    if provider == "k2-lmstudio":
        from opencode_client import ask as local_ask
        return local_ask(work, model, effort, timeout, request)
    arguments = command(work, provider, model, effort)
    version = subprocess.run(client() + ["--version"], capture_output=True, timeout=20, check=True)
    label = version.stdout.decode("utf-8", errors="replace").strip()
    if not re.fullmatch(r"codex-cli [a-zA-Z0-9.+-]+", label):
        raise ValueError("Unrecognized Codex CLI version.")
    started = time.monotonic()
    record = dict(provider=provider, model=model, effort=effort or "provider default", kind="codex",
                  client=label, started=utc(), timeout=timeout)
    try:
        result = subprocess.run(arguments, input=bytes_of(work / request), cwd=work, capture_output=True,
                                timeout=timeout, shell=False)
        answer, metrics = extract(result.stdout)
        record.update(metrics, exit=result.returncode)
        if result.returncode or answer is None:
            record["issue"] = "Codex CLI failed or produced no single completed turn. Check the provider and tool support."
            answer = None
    except subprocess.TimeoutExpired as exc:
        _, partial = extract(exc.stdout or b"")
        record.update(partial, timedOut=True)
        answer = None
        record["issue"] = "Codex CLI reached the time limit."
    record.update(ended=utc(), seconds=since(started))
    return answer, record


def parse_answer(raw, code, part='brief'):
    text = raw.decode("utf-8-sig").strip()
    if len(raw) > 32768:
        raise ValueError("Answer exceeded 32 KiB.")
    # Accept one surrounding Markdown fence. Never extract the best of several attempted answers.
    fence = re.fullmatch(r"\x60{3}(?:json)?\s*\n(.*?)\n\s*\x60{3}", text, flags=re.I | re.S)
    if fence:
        text = fence.group(1)
    try:
        result = strict_json(text)
    except (ValueError, RecursionError):
        raise ValueError("Expected one JSON object without duplicate keys or extra prose.") from None
    if not isinstance(result, dict):
        raise ValueError("Expected one JSON object.")
    if part in PARTS:
        required, optional = PARTS[part]
        if set(required) - set(result) or set(result) - set(required + optional):
            raise ValueError(f"Expected only the assigned {part} fields.")
    if part in ("brief", "design"):
        if result.get("shortCode") != code:
            raise ValueError("The assigned project code was missing or changed.")
        if result.get("pattern") != "smartbox-expenses" or result.get("synthetic") is not True:
            raise ValueError("The application must be a synthetic SmartBox expense application.")
    # Bound all strings, reject binary data and credentials. No shell, SQL or script field is accepted.
    def inspect(item, depth=0):
        if depth > 7:
            raise ValueError("Excessive nesting.")
        if isinstance(item, dict):
            for key, val in item.items():
                if not re.fullmatch(r"[A-Za-z][A-Za-z0-9_]{0,60}", key) or re.search(
                        r"password|secret|token|credential|connectionString|command|script(?!ion)|endpoint", key, re.I):
                    raise ValueError("Unrecognized or sensitive field.")
                inspect(val, depth + 1)
        elif isinstance(item, list):
            if len(item) > 60:
                raise ValueError("Excessive number of entries.")
            for val in item:
                inspect(val, depth + 1)
        elif isinstance(item, str):
            if len(item) > 512 or re.search(r"[\x00-\x1f<>\\]|https?://|\b(?:Bearer|password|secret)\s*[=: ]", item, re.I):
                raise ValueError("Only bounded plain business text is accepted.")
            item.encode("utf-8")
        elif type(item) not in (int, bool):
            raise ValueError("Unsupported field type.")
    inspect(result)
    return result


def run_agent(work, info, *, effort, timeout, retries):
    """Retain every metered turn. The only retries are opt-in replacement of malformed JSON data."""
    parts = PARTS if "taskRequests" in info["packet"] else ("brief",)
    rows, merged = [], {}
    meta = dict(effort=effort or "provider default", timeout=timeout, retryLimit=retries, started=utc())
    for name in parts:
        request = "request.md" if name == "brief" else name + ".md"
        for ordinal in range(1, retries + 2):
            validate_packet(work, info["packet"])
            started = time.monotonic()
            try:
                message, turn = ask(work, info["provider"], info["model"], effort, timeout, request)
            except (OSError, ValueError, subprocess.SubprocessError):
                message, turn = None, dict(seconds=since(started), issue="Check the CLI, provider ID and model settings.")
            if turn.get("client"):
                if meta.setdefault("client", turn["client"]) != turn["client"]:
                    turn.update(issue="Client changed during the run.")
                    message = None
            row = task("model", name, turn["seconds"], usage=tokens(turn.get("usage", {})),
                       toolCalls=sum(turn["tools"].values()) if "tools" in turn else None,
                       toolFailures=turn.get("toolFailures"), reconnects=turn.get("reconnects"),
                       failedEvents=turn.get("failedEvents"), unparsedLines=turn.get("unparsedLines"))
            if turn.get("profile"):
                meta["requestProfile"] = turn["profile"]
                meta["effort"] = turn["profile"]["requested"]["reasoning_effort"]
                row.update(steps=turn.get("steps"), lengthStops=turn.get("lengthStops"))
            row["attempt"] = ordinal
            rows.append(row)
            if message is None:
                row["status"] = "timeout" if turn.get("timedOut") else "failed"
                return None, meta, rows, turn["issue"]
            try:
                raw = message.encode("utf-8")
                row["answerHash"] = digest(raw)
                result = parse_answer(raw, info["code"], name)
            except ValueError as exc:
                row["status"] = "invalid"
                if ordinal <= retries:
                    continue
                return None, meta, rows, str(exc)
            merged.update(result)
            break
    validate_packet(work, info["packet"])
    if "taskRequests" in info["packet"]:
        raw = json.dumps(merged, ensure_ascii=False, separators=(",", ":")).encode()
    return raw, meta, rows, None
