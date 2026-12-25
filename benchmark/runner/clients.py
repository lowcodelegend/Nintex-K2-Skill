"""OpenCode v2, confined to the benchmark's LM Studio provider and scoped file-writing agent."""
import json
import os
from pathlib import Path
import re
import shutil
import subprocess
import tempfile
import time


from measure import REPORTED, since, tokens
from setup_opencode import MODELS, PROVIDER, AGENT, AGENT_STEPS


def opencode():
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


def is_web(name):
    return isinstance(name,str) and re.match(r"web(_?search|_?fetch)",name,re.I) is not None


def web_claim(text):
    """The agent's own closing statement. Only yes, no or None leaves this function."""
    found=re.findall(r"web used\W{0,6}(yes|no)\b",text or "",re.I)
    return found[-1].lower() if found else None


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


def extract_open(stream,*,step_limit=AGENT_STEPS):
    steps, tools = [], {}
    errors = invalid = failures = retries = starts = stops = 0
    running = visible = called = False
    truncated = continuations = 0
    tool_rounds = 0
    settled = True
    last_reason = None
    web = 0
    unlisted = {}
    claim = None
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
            # OpenCode can inject a continuation after a reasoning-only stop. Its
            # usage is real. Only a stop with no text and no tool may be resumed.
            if stops==1 and not running and not visible and not called:
                stops=0
                continuations+=1
            if running or stops:
                invalid += 1
            running, visible, called = True, False, False
        elif kind == "text" and running and isinstance(part.get("text"), str):
            visible=visible or bool(part["text"].strip())
            claim=web_claim(part["text"]) or claim
        elif kind == "tool_use":
            called=True
            name = part.get("tool")
            if name not in {"read", "glob", "grep", "edit", "write", "apply_patch", "patch", "list", "k2schema_lookup"}:
                # Web use breaks an instruction, not the run. A refused call changed
                # nothing. Record both. Any other completed tool still interrupts.
                state = part.get("state")
                refused = isinstance(state,dict) and state.get("status")=="error"
                label = name if isinstance(name,str) else "unknown"
                unlisted[label] = unlisted.get(label,0)+1
                web += int(is_web(name))
                if refused:
                    failures += 1
                elif not is_web(name) or not isinstance(state,dict) or state.get("status")!="completed":
                    errors += 1
                continue
            tools[name] = tools.get(name, 0) + 1
            state = part.get("state")
            if not running or not isinstance(state,dict) or state.get("status") not in ("completed","error"):
                settled=False
            if not isinstance(state, dict) or state.get("status") != "completed":
                failures += 1
        elif kind == "step_finish":
            if not running:
                invalid += 1
            running = False
            steps.append(usage(part.get("tokens")))
            last_reason=part.get("reason")
            if part.get("reason") == "stop":
                stops += 1
            elif part.get("reason") == "length":
                # OpenCode can continue a truncated generation inside the same session.
                # Keep its cost, discard its text and still require one final stop.
                truncated += 1
            elif part.get("reason") == "tool-calls":
                tool_rounds+=1
                if not called:
                    settled=False
            else:
                errors += 1
        elif kind == "error":
            errors += 1
        elif kind == "retry":
            retries += 1
    counts = {k: sum(t[k] for t in steps) for k in REPORTED if steps and all(k in t for t in steps)}
    peaks={k:max(t[k] for t in steps if k in t) for k in ("input_tokens","reasoning_output_tokens","output_tokens")
           if any(k in t for t in steps)}
    meta = dict(usage=counts, tools=tools, toolFailures=failures, reconnects=retries,
                peakRequest=peaks,schemaCalls=tools.get("k2schema_lookup",0),
                completedTurns=stops, failedEvents=errors, unparsedLines=invalid,
                webCalls=web, webClaim=claim, unlistedTools=unlisted,
                steps=len(steps), lengthStops=truncated,emptyContinuations=continuations)
    # A normal client exit after exactly the configured tool rounds can end
    # without a text stop. A length continuation adds an event, not a tool round.
    # Expose it for a bounded correction only. Never report a successful finish.
    meta["stepLimit"]=bool(tool_rounds==step_limit and last_reason=="tool-calls" and settled
                           and starts==len(steps) and not (running or stops or errors or invalid))
    if starts != len(steps) or stops != 1 or errors or invalid:
        return False, meta
    return True, meta


def session_usage(prefix,work,stream,observed):
    """OpenCode can meter internal requests omitted from its JSON step events.

    Obtain totals for this one disposable run. Never print or persist the export,
    a session identifier, individual messages or client error output.
    """
    try:
        ids={event["sessionID"] for line in stream.splitlines() if line.strip()
             for event in [json.loads(line)] if "sessionID" in event}
        if len(ids)!=1:
            return None
        sid=ids.pop()
        if not isinstance(sid,str) or not re.fullmatch(r"ses_[A-Za-z0-9_-]{10,96}",sid):
            return None
        # Don't reload any of the author's workspace configuration.
        with tempfile.TemporaryDirectory(prefix="k2-usage-") as scratch:
            result=subprocess.run(prefix+["session","export",sid,"--standalone"],cwd=scratch,
                stdin=subprocess.DEVNULL,capture_output=True,timeout=15,shell=False)
        if result.returncode:
            return None
        info=json.loads(result.stdout)["info"]
        if (info["id"]!=sid or info["title"]!="K2 independent authoring" or
                os.path.normcase(os.path.normpath(info["location"]["directory"]))!=
                os.path.normcase(os.path.abspath(work))):
            return None
        counted=usage(info["tokens"])
        if (not all(k in counted for k in REPORTED) or
                any(counted[k]<observed.get(k,0) for k in REPORTED)):
            return None
        return {k:counted[k] for k in REPORTED}
    except (KeyError,TypeError,ValueError,OSError,RecursionError,subprocess.SubprocessError):
        return None


def local_command(prefix, provider, model, message):
    # A fixed title prevents the extra title-generation request missing from CLI usage events.
    return prefix + ["run", "--standalone", "--archived", "--title", "K2 independent authoring",
                     "--format", "json", "--agent", AGENT, "--model", provider + "/" + model, message]




def codex():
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


def lookup_settings(command):
    # Invocation-local TOML overrides. Never edit a user or project configuration file.
    values={"command":command[0],"args":command[1:],"enabled_tools":["lookup"],"required":True}
    return [v for key,value in values.items() for v in ("-c","mcp_servers.k2schema."+key+"="+json.dumps(value,ensure_ascii=False))]


def cloud_command(work, provider, model, effort,lookup=None):
    if not re.fullmatch(r"[a-zA-Z0-9][a-zA-Z0-9._:/@+-]{0,139}", model):
        raise ValueError("Supply a model ID, without flags.")
    if not re.fullmatch(r"[a-zA-Z][a-zA-Z0-9_-]{0,39}", provider):
        raise ValueError("Use openai, lmstudio, ollama or one named provider.")
    args = codex() + ["--ask-for-approval", "never", "exec", "--sandbox", "workspace-write",
                       "--ephemeral", "--skip-git-repo-check", "--no-subagents",
                       "--disable", "apps", "--disable", "memories", "--disable", "multi_agent_v2",
                       "-c", 'web_search="disabled"', "-c", 'shell_environment_policy.inherit="core"',
                       "--cd", str(work), "--color", "never", "--json", "--model", model]
    if provider != "openai":
        raise ValueError("Use the baseline provider with Codex or a configured local model with OpenCode.")
    if effort:
        if effort not in {"minimal", "low", "medium", "high", "xhigh"}:
            raise ValueError("Unsupported effort.")
        args += ["-c", f'model_reasoning_effort="{effort}"']
    if lookup:
        args+=lookup_settings(lookup)
    return args + ["-"]


def extract_cloud(stream):
    # No raw tool commands, filesystem content, provider details or reasoning enter the report.
    counts, turns, messages = {}, [], []
    failed_tools = reconnects = schema_calls = 0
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
                if kind=="mcp_tool_call" and item.get("server")=="k2schema" and item.get("tool")=="lookup":
                    schema_calls+=1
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
                   schemaCalls=schema_calls, webCalls=counts.get("web_search",0),
                   webClaim=web_claim(messages[-1]) if messages else None, unlistedTools={},
                   completedTurns=completed, failedEvents=failed, unparsedLines=invalid)
    if completed != 1 or failed or invalid or not messages:
        return False, metrics
    return True, metrics




def invoke(work, request, provider, model, timeout, effort="medium",*,lookup=None):
    """Every task starts with a new ephemeral context and the candidate's own files."""
    local = provider == "opencode"
    if local and model not in MODELS:
        raise ValueError("Use a configured LM Studio model key.")
    if not local and provider != "codex":
        raise ValueError("Expected codex or opencode.")
    prefix = opencode() if local else codex()
    label = subprocess.run(prefix+["--version"], capture_output=True, check=True, timeout=15).stdout.decode().strip()
    tag = "opencode " + label.removeprefix("opencode ").removeprefix("v") if local else label
    if not re.fullmatch(r"opencode 2[.][0-9.]+|codex-cli [a-zA-Z0-9.+-]+", tag):
        raise ValueError("Unrecognized coding client version.")
    if local:
        args = local_command(prefix, PROVIDER, model, request)
        body = None
        extract = extract_open
    else:
        args = cloud_command(work, "openai", model, effort,lookup)
        body = request.encode()
        extract = extract_cloud
    start = time.monotonic()
    try:
        res = subprocess.run(args, cwd=work, input=body, stdin=subprocess.DEVNULL if local else None,
                             capture_output=True, timeout=timeout, shell=False)
        ok, counters = extract(res.stdout)
        status = "completed" if ok and res.returncode == 0 else "failed"
        if local and res.returncode==0 and counters.get("stepLimit"):
            status="step_limit"
    except subprocess.TimeoutExpired as exc:
        _, counters = extract(exc.stdout or b"")
        status = "timeout"
    elapsed=since(start)
    extra={}
    if local:
        observed=counters.get("usage",{})
        counted=session_usage(prefix,work,res.stdout,observed) if status in ("completed","step_limit") else None
        extra["stepLimit"]=status=="step_limit"
        extra["usageSource"]="steps" if counted is None else "session"
        if counted is not None:
            counters["usage"]=counted
            if "total_tokens" in observed:
                extra["sessionExtraTokens"]=counted["total_tokens"]-observed["total_tokens"]
    return dict(status=status, client=tag, seconds=elapsed,**extra,
                peakRequest=counters.get("peakRequest",{}),schemaCalls=counters.get("schemaCalls"),
                usage=counters.get("usage", {}), toolCalls=sum(counters["tools"].values()),
                toolFailures=counters.get("toolFailures"), steps=counters.get("steps"),
                reconnects=counters.get("reconnects"), lengthStops=counters.get("lengthStops"),
                emptyContinuations=counters.get("emptyContinuations"),
                unparsedLines=counters.get("unparsedLines"), failedEvents=counters.get("failedEvents"),
                tools=counters.get("tools"), webCalls=counters.get("webCalls"),
                webClaim=counters.get("webClaim"), unlistedTools=counters.get("unlistedTools"))
