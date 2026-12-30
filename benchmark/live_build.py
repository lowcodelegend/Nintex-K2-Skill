"""Live-build benchmark. One short request, one unattended agent, one deployed K2 application."""
import argparse
import ctypes
from datetime import datetime, timezone
import json
import os
from pathlib import Path
import re
import shutil
import subprocess
import sys
import time

HERE = Path(__file__).resolve().parent
sys.path.insert(0, str(HERE/"runner"))
from clients import opencode, usage
import pages
from setup_opencode import AGENT, MODELS, PROVIDER, STRENGTH_FILE, configuration, preferences, strength
from warm_model import warm

LIVE = HERE/"live"
ROOT = Path.home()/"K2LiveBuild"
SAMPLE = "AEXP"
WARM = "WARM"
CLAUDE_EFFORTS = ("low", "medium", "high", "xhigh", "max")
SPEED = 100  # output tokens per second used for the normalised time
CODE = re.compile(r"[A-Z]{4}")
SHELLS = {"bash", "shell", "powershell"}
FREE_GB = 3
CLAUDE = re.compile(r"claude-[a-z0-9-]+")
FAMILIES = ("qwen", "glimmer", "mistral", "sonnet", "opus", "haiku", "fable")


def now():
    return datetime.now(timezone.utc).isoformat(timespec="seconds")


def read(path):
    return json.loads(Path(path).read_text(encoding="utf-8-sig"))


def write(path, value):
    Path(path).write_text(json.dumps(value, indent=1)+"\n", encoding="utf-8")


def free_gb():
    """Free physical memory on Windows. None elsewhere."""
    if os.name != "nt":
        return None
    class Status(ctypes.Structure):
        _fields_ = [("length", ctypes.c_ulong), ("load", ctypes.c_ulong)]+[(n, ctypes.c_ulonglong) for n in
                    ("total", "free", "commit", "commitFree", "virtual", "virtualFree", "extended")]
    status = Status(length=ctypes.sizeof(Status))
    ctypes.windll.kernel32.GlobalMemoryStatusEx(ctypes.byref(status))
    return round(min(status.free, status.commitFree)/2**30, 1)


def enough_memory():
    free = free_gb()
    if free is not None and free < FREE_GB:
        raise ValueError(f"Only {free} GB of memory is free; {FREE_GB} GB is needed. A long-running K2 website process (w3wp) can hold several GB.")
    return free


def free_code(model, taken):
    """Three letters of the model family, then A to Z. QWEA is the first Qwen run."""
    family = next((f for f in FAMILIES if f in model.lower()), None)
    if not family:
        raise ValueError("Supply --code for this model.")
    for last in "ABCDEFGHIJKLMNOPQRSTUVWXYZ":
        if family[:3].upper()+last not in taken:
            return family[:3].upper()+last
    raise ValueError("Every code for this model is in use. Remove old runs.")


def reset(profile):
    """Restart the K2 website pool and K2 Server, so no run inherits memory use from the one before."""
    result = shell(["pwsh", "-NoProfile", "-NonInteractive", "-File", str(LIVE/"reset.ps1"), "-Runtime", profile["urls"]["Runtime"].rstrip("/")+"/",
                    "-Port", str(profile["k2"]["ManagementPort"]), "-Confirmation", "confirm"], timeout=900)
    if result.returncode:
        raise ValueError("The server reset failed. "+(result.stderr or result.stdout).strip()[-400:])
    return json.loads(result.stdout.strip().splitlines()[-1])


def warm_server(environment, skills, connection, folder):
    """Deploy and remove a small example, so the first deployments of a run do not pay for K2's cold start. Never timed as part of a run."""
    clock = time.monotonic()
    shutil.copytree(LIVE/"sample", folder)
    for path in folder.glob("*.json"):
        value = json.loads(path.read_text(encoding="utf-8-sig").replace("EQP", WARM))
        if "k2" in value:
            value["k2"].update(connection)
        if path.stem == "workflow":
            value.pop("dataAccessManifest", None)
            for step in value["workflow"]["smartBoxFlow"]["steps"]:
                if step.get("task"):
                    step["task"]["assignees"] = ["$originator"]
        write(path, value)
    run = dict(skills=str(skills), environment=environment, connection=str(folder/"connection.json"), record=str(folder), code=WARM)
    write(folder/"connection.json", dict(k2=connection))
    if inventory(run, "before.json")["items"]:
        raise ValueError(f"The warm-up code {WARM} already has items on the server. Remove them first.")
    data, forms, flow = (str(folder/(n+".json")) for n in ("data", "forms", "workflow"))
    try:
        for script, *rest in (("k2-smartbox-smartobjects/scripts/k2smartbox.ps1", "deploy", "--manifest", data, "--confirm"),
                              ("k2-builder/scripts/Invoke-K2SmartBoxQueries.ps1", "Deploy", data, "confirm"),
                              ("k2-smartforms/scripts/k2forms.ps1", "deploy", "--manifest", forms, "--confirm"),
                              ("k2-workflows/scripts/k2wf.ps1", "deploy", flow, "--activate", "--confirm")):
            k2env(skills, "invoke", "--name", environment, "--command", str(skills/script), *rest)
    finally:
        if inventory(run, "after.json")["items"]:
            k2env(skills, "invoke", "--name", environment, "--command", str(LIVE/"remove.ps1"),
                  "Apply", run["connection"], WARM, str(folder/"after.json"), str(skills), "confirm")
    shutil.rmtree(folder)
    return round(time.monotonic()-clock)


def prompt(code):
    """The agreed request. Only the application code changes between runs."""
    return (LIVE/"Prompt.md").read_text(encoding="utf-8").strip().replace(SAMPLE, code)


def notes(environment, people):
    text = (LIVE/"Agents.md").read_text(encoding="utf-8")
    for key, value in dict(environment=environment, **people).items():
        text = text.replace("{"+key+"}", value)
    return text


def settings(origin, model, home, effort=None):
    """Full tools inside the run folder. File tools cannot open other folders. Shell reads are reported.

    No helper agents: their sessions share one local context window, and once it is full the server rereads every prompt."""
    config = configuration(origin, model, effort)
    outside = [dict(action="external_directory", resource="*", effect="deny")]
    for folder in (Path(os.environ.get("TEMP", home/"tmp")), Path("C:/inetpub")):
        outside.append(dict(action="external_directory", resource=folder.as_posix()+"/*", effect="allow"))
    config["agents"] = {AGENT: dict(mode="primary", description="Build the requested application.",
        permissions=[dict(action="*", resource="*", effect="allow"),
                     dict(action="question", resource="*", effect="deny"),
                     dict(action="subagent", resource="*", effect="deny"), *outside])}
    return config


def claude_command(model, request, project_notes, folder, session=None, effort=None):
    """Claude Code with this folder's skills only. Anything not allowed here is refused without a prompt."""
    # A full path: a relative rule follows the agent's own cd and then refuses files in the run folder.
    drive, rest = str(folder).replace("\\", "/").split(":", 1)
    mine = f"//{drive.lower()}{rest}/**"
    tools = ["Bash", "PowerShell", "Skill", "Glob", "Grep", f"Read({mine})", f"Edit({mine})", f"Write({mine})", "TodoWrite", "WebFetch", "WebSearch"]
    return [shutil.which("claude") or "claude", "-p", request, "--model", model, "--output-format", "stream-json", "--verbose",
            "--setting-sources", "project",
            # OpenCode reads AGENTS.md by itself. Project files were not loaded in a Claude Code trial with these options.
            "--append-system-prompt", project_notes, "--strict-mcp-config", "--permission-mode", "dontAsk",
            "--tools", ",".join(t.split("(")[0] for t in tools), "--allowedTools", ",".join(tools),
            *(["--effort", effort] if effort else []), *(["--resume", session] if session else [])]


def clean_environment():
    """A clean session: nothing inherited from a Claude session that started this script, and no saved memory."""
    env = {k: v for k, v in os.environ.items() if not k.startswith(("CLAUDECODE", "CLAUDE_CODE_"))}
    env["CLAUDE_CODE_DISABLE_AUTO_MEMORY"] = "1"
    return env


def session_of(lines):
    """The one session in an event file, for either client."""
    ids = set()
    for line in lines:
        try:
            event = json.loads(line)
        except ValueError:
            continue
        ids |= {event[k] for k in ("sessionID", "session_id") if event.get(k)}
    if len(ids) != 1:
        raise ValueError("The build has no single session to continue.")
    return ids.pop()


def test_date(now):
    """A day about two months ahead that is also a month number, so a page that swaps them is found."""
    month = (now.month+1)%12+1
    return f"{now.year+(month<now.month):04d}-{month:02d}-{4 if month != 4 else 6:02d}"


def handoff(run, minutes=20):
    """Ask for test rows and control names after the build, in the same session. Never timed, and never shown during the build."""
    record, work = Path(run["record"]), Path(run["work"])
    session = session_of((record/"events.jsonl").read_text(encoding="utf-8", errors="replace").splitlines())
    run["date"] = test_date(datetime.now())
    write(record/"run.json", run)
    request = (LIVE/"Handoff.md").read_text(encoding="utf-8").strip().replace("{date}", run["date"])
    if CLAUDE.fullmatch(run["model"]):
        command, env = claude_command(run["model"], request, notes(run["environment"], run["people"]), work, session, run["effort"] if run.get("effort") in CLAUDE_EFFORTS else None), clean_environment()
    else:
        command = opencode()+["run", "--standalone", "--session", session, "--format", "json", "--agent", AGENT, "--auto",
                              "--model", PROVIDER+"/"+run["model"], request]
        env = dict(os.environ, OPENCODE_DISABLE_CLAUDE_CODE_SKILLS="1")
    clock = time.monotonic()
    with open(record/"handoff.jsonl", "ab") as out, open(record/"client.log", "ab") as log:
        child = subprocess.Popen(command, cwd=work, env=env, stdin=subprocess.DEVNULL, stdout=out, stderr=log)
        try:
            child.wait(timeout=minutes*60)
        except subprocess.TimeoutExpired:
            # Only this run's own process tree.
            subprocess.run(["taskkill", "/T", "/F", "/PID", str(child.pid)], capture_output=True)
            child.wait(timeout=30)
    def held(name):
        return {(i["kind"], i["name"]) for i in read(record/name)["items"]}
    inventory(run, "handed.json")
    run["handoff"] = dict(seconds=round(time.monotonic()-clock), changed=sorted(" ".join(i) for i in held("built.json") ^ held("handed.json")))
    write(record/"run.json", run)


def claude_events(lines):
    """Turn Claude Code's stream into the event shape used for the other models."""
    seen, calls, out = {}, {}, []
    for line in lines:
        try:
            event = json.loads(line)
        except ValueError:
            continue
        message = event["message"] if isinstance(event.get("message"), dict) else {}
        blocks = message.get("content") if isinstance(message.get("content"), list) else []
        if event.get("type") == "assistant":
            seen[message.get("id")] = message.get("stop_reason")
            for block in blocks:
                if block.get("type") == "tool_use":
                    calls[block["id"]] = block
                elif block.get("type") == "text":
                    out.append(dict(type="text", part=dict(text=block["text"])))
        elif event.get("type") == "user":
            for block in blocks:
                if block.get("type") == "tool_result" and block.get("tool_use_id") in calls:
                    call = calls[block["tool_use_id"]]
                    out.append(dict(type="tool_use", part=dict(tool=call["name"].lower(), state=dict(
                        status="error" if block.get("is_error") else "completed", input=call.get("input")))))
        elif event.get("type") == "result":
            used = event.get("usage") or {}
            # The closing event holds the totals. Reasoning is not reported separately.
            total = dict(input=used.get("input_tokens", 0), output=used.get("output_tokens", 0), reasoning=0,
                         cache=dict(read=used.get("cache_read_input_tokens", 0), write=used.get("cache_creation_input_tokens", 0)))
            empty = dict(input=0, output=0, reasoning=0, cache=dict(read=0, write=0))
            out += [dict(type="step_finish", part=dict(reason="tool-calls", tokens=empty)) for _ in range(len(seen)-1)]
            out.append(dict(type="step_finish", part=dict(reason=event.get("subtype"), tokens=total)))
    return [json.dumps(e) for e in out]


def shell(args, **options):
    return subprocess.run(args, capture_output=True, text=True, encoding="utf-8", errors="replace", **options)


def k2env(skills, *args, check=True):
    result = shell(["pwsh", "-NoProfile", "-NonInteractive", "-File", str(skills/"k2-builder/scripts/k2env.ps1"), *args], timeout=600)
    if check and result.returncode:
        raise ValueError("k2env "+args[0]+" failed. "+(result.stderr or result.stdout).strip()[-600:])
    return result.stdout


def used_code(run):
    """The code the agent really used. It differs only when check was told so."""
    return run.get("usedCode", run["code"])


def inventory(run, name):
    """Everything on the server that carries this code."""
    skills = Path(run["skills"])
    k2env(skills, "invoke", "--name", run["environment"], "--command", str(LIVE/"remove.ps1"),
          "Plan", run["connection"], used_code(run), str(Path(run["record"])/name), str(skills))
    return read(Path(run["record"])/name)


def summarize(lines, folder):
    """Counters only. Prompts, reasoning and command text stay in the private event file."""
    total, tools, errors, outside, texts, builds = {}, {}, 0, set(), [], set()
    others = re.compile(re.escape(str(Path(folder).parent.parent).replace("\\", "/"))+r"/([A-Z][A-Z0-9]{1,5})/", re.I)
    steps = 0
    home = re.escape(str(Path.home()).replace("\\", "/"))
    mine = str(folder).replace("\\", "/").lower()
    last = None
    for line in lines:
        try:
            event = json.loads(line)
        except ValueError:
            continue
        part = event.get("part") or {}
        kind = event.get("type")
        if kind == "step_finish":
            steps += 1
            last = part.get("reason")
            for key, value in usage(part.get("tokens")).items():
                total[key] = total.get(key, 0)+value
        elif kind == "text" and part.get("text"):
            texts.append(part["text"])
        elif kind == "tool_use":
            name = part.get("tool", "unknown")
            tools[name] = tools.get(name, 0)+1
            state = part.get("state") or {}
            errors += int(state.get("status") == "error")
            named = re.sub(r"\\+", "/", json.dumps(state.get("input") or {}))
            builds.update(c.upper() for c in others.findall(named) if c.upper() != Path(folder).parent.name.upper())
            if name in SHELLS:
                command = str((state.get("input") or {}).get("command", "")).replace("\\", "/")
                for found in re.findall(home+r"/[^\s\"';|)]+", command, re.I):
                    # Name only the first folder. The rest can hold private file names.
                    if not found.lower().startswith(mine):
                        outside.add(found[len(str(Path.home()))+1:].split("/")[0])
    return dict(steps=steps, lastReason=last, usage=total, tools=tools, toolErrors=errors,
                homeFoldersNamedInShell=sorted(outside), otherBuildsRead=sorted(builds)), texts[-1] if texts else ""


def start(args):
    skills = args.skills.resolve(strict=True)
    hosted = CLAUDE.fullmatch(args.model) is not None
    if not hosted and args.model not in MODELS:
        raise ValueError("Choose a claude- model or one of "+", ".join(MODELS))
    if hosted and args.effort not in (None, *CLAUDE_EFFORTS):
        raise ValueError("Choose an effort from "+", ".join(CLAUDE_EFFORTS))
    if not hosted:
        preferences(args.model, args.effort)
    if not hosted and not args.origin:
        raise ValueError("Supply --origin for a local model.")
    people = {k: v for k, v in read(args.accounts).items() if k in ("owner", "peer")}
    if len(people) != 2 or len({v.lower() for v in people.values()}) != 2:
        raise ValueError("Supply two different accounts, owner and peer.")
    profile = json.loads(k2env(skills, "show", "--name", args.environment, "--summary", "--output", "json"))
    reserved = {r["Code"] for r in profile["reservedShortCodes"]}
    code = args.code or free_code(args.model, reserved | {p.name for p in ROOT.glob("*")})
    if not CODE.fullmatch(code) or code in (SAMPLE, WARM) or code in reserved or (ROOT/code).exists():
        raise ValueError("Use a free four-letter code.")
    fresh = reset(profile) if args.reset else None
    base = ROOT/code
    work, record = base/"work", base/"record"
    record.mkdir(parents=True)
    k = profile["k2"]
    connection = dict(host=k["Host"], port=k["ManagementPort"], integrated=k["IntegratedAuthentication"], securityLabel=k["SecurityLabel"],
                      userName=k["UserName"], passwordEnvironmentVariable=k["PasswordEnvironmentVariable"])
    write(record/"connection.json", dict(k2=connection))
    if fresh:
        fresh["warmSeconds"] = warm_server(args.environment, skills, connection, base/"warm")
    free = enough_memory()
    run = dict(schema=1, code=code, model=args.model, environment=args.environment, people=people, runtime=profile["urls"]["Runtime"],
               freeGbAtStart=free, reset=fresh, skills=str(skills), connection=str(record/"connection.json"), record=str(record), work=str(work),
               suite=read(skills.parent/"release/skills.json")["suiteVersion"] if (skills.parent/"release/skills.json").exists() else args.suite)
    if inventory(run, "before.json")["items"]:
        raise ValueError("That code already has items on the server.")
    shutil.copytree(skills, work/(".claude/skills" if hosted else ".opencode/skills"), ignore=shutil.ignore_patterns("obj", "__pycache__"))
    (work/"AGENTS.md").write_text(notes(args.environment, people), encoding="utf-8")
    if not hosted:
        write(work/"opencode.json", settings(args.origin, args.model, Path.home(), args.effort))
        run["effort"] = preferences(args.model, args.effort)["reasoning_effort"]
        if strength(args.model, args.effort):
            (work/STRENGTH_FILE).write_text(strength(args.model, args.effort)+"\n", encoding="utf-8")
    print(code, "ready for", args.model, flush=True)
    if hosted:
        env = clean_environment()
        run["effort"] = args.effort or "default"
        command = claude_command(args.model, prompt(code), notes(args.environment, people), work, effort=args.effort)
    else:
        run["warm"] = warm(args.origin, args.model, lambda n: None, unload=args.unload)
        env = dict(os.environ, OPENCODE_DISABLE_CLAUDE_CODE_SKILLS="1")
        command = opencode()+["run", "--standalone", "--archived", "--title", "K2 live build "+code, "--format", "json",
                          "--agent", AGENT, "--auto", "--model", PROVIDER+"/"+args.model, prompt(code)]
    run["started"] = now()
    execute(run, command, env, args.minutes, hosted)


def interruption(run, lines):
    """Session ID and working seconds of a run that was cut off before it could record its own end."""
    events = [json.loads(line) for line in lines if line.startswith("{") and line.rstrip().endswith("}")]
    ids = {e["sessionID"] for e in events if e.get("sessionID")}
    if run.get("status") or len(ids) != 1:
        raise ValueError("Only an OpenCode run that was cut off can be resumed.")
    return ids.pop(), round(events[-1]["timestamp"]/1000-datetime.fromisoformat(run["started"]).timestamp())


def resume(args):
    """Continue a run that something outside the model stopped. The report marks it."""
    run = load(args.code)
    free = enough_memory()
    lines = (Path(run["record"])/"events.jsonl").read_text(encoding="utf-8", errors="replace").split("\n")
    session, before = interruption(run, lines)
    stage = dict(reason=args.reason, secondsBefore=before, stepsBefore=summarize(lines, run["work"])[0]["steps"], freeGbAtStart=free)
    stage["warm"] = warm(args.origin, run["model"], lambda n: None, unload=args.unload)
    stage["resumed"] = now()
    run["interrupted"] = stage
    command = opencode()+["run", "--standalone", "--session", session, "--format", "json", "--agent", AGENT, "--auto",
                          "--model", PROVIDER+"/"+run["model"], "The session was interrupted. Continue."]
    execute(run, command, dict(os.environ, OPENCODE_DISABLE_CLAUDE_CODE_SKILLS="1"), args.minutes, False, before)


def execute(run, command, env, minutes, hosted, before=0):
    """Run the client to its end and record the result. Seconds count working time only."""
    record, work = Path(run["record"]), Path(run["work"])
    write(record/"run.json", run)
    clock = time.monotonic()
    mode = "ab" if before else "wb"
    with open(record/"events.jsonl", mode) as out, open(record/"client.log", mode) as log:
        child = subprocess.Popen(command, cwd=work, env=env, stdin=subprocess.DEVNULL, stdout=out, stderr=log)
        try:
            run["exit"] = child.wait(timeout=minutes*60-before)
            run["status"] = "finished" if run["exit"] == 0 else "failed"
        except subprocess.TimeoutExpired:
            run["status"] = "timeout"
            # Only this run's own process tree.
            subprocess.run(["taskkill", "/T", "/F", "/PID", str(child.pid)], capture_output=True)
            child.wait(timeout=30)
    run["seconds"] = before+round(time.monotonic()-clock)
    run["finished"] = now()
    lines = (record/"events.jsonl").read_text(encoding="utf-8", errors="replace").split("\n")
    run["counts"], closing = summarize(claude_events(lines) if hosted else lines, work)
    (record/"closing.md").write_text(closing, encoding="utf-8")
    write(record/"run.json", run)
    inventory(run, "built.json")
    if run["status"] != "timeout":
        handoff(run)
    report([run["code"]])


def load(code):
    if not CODE.fullmatch(code):
        raise ValueError("Expected a run code.")
    return read(ROOT/code/"record/run.json")


def wrong_code(run, code, locators):
    """Accept another code only if this run reserved it itself and its own hand-off file names it."""
    rows = json.loads(k2env(Path(run["skills"]), "show", "--name", run["environment"], "--output", "json"))["SolutionCodes"]
    begin, end = (datetime.fromisoformat(run[k]) for k in ("started", "finished"))
    if not re.fullmatch("[A-Z]{3,4}", code) or not all(str(p).startswith(code+".") for p in locators["processes"]) or not any(
            row["Code"] == code and begin <= datetime.fromisoformat(row["RegisteredUtc"][:19]+"+00:00") <= end for row in rows):
        raise ValueError("This run did not reserve that code.")


def tool_seconds(lines):
    """Time in which at least one tool was running. Calls that overlap count once."""
    spans, open_calls = [], {}
    for line in lines:
        try:
            event = json.loads(line)
        except ValueError:
            continue
        part = event.get("part") or {}
        times = (part.get("state") or {}).get("time") or {}
        if part.get("type") == "tool" and times.get("end"):
            spans.append((times["start"]/1000, times["end"]/1000))
        message = event.get("message")
        if isinstance(message, dict) and event.get("timestamp"):
            at = datetime.fromisoformat(str(event["timestamp"]).replace("Z", "+00:00")).timestamp()
            for block in message.get("content") or []:
                if isinstance(block, dict) and block.get("type") == "tool_use":
                    open_calls[block["id"]] = at
                elif isinstance(block, dict) and block.get("tool_use_id") in open_calls:
                    spans.append((open_calls.pop(block["tool_use_id"]), at))
    total = last = 0
    for begin, end in sorted(spans):
        begin = max(begin, last)
        if end > begin:
            total, last = total+end-begin, end
    return total


def normalised(tools, output):
    """Measured tool time plus writing time at one fixed speed, so hardware speed does not decide the result."""
    return tools+output/SPEED


def button_names(locators, work):
    """Replace a button caption by its control name when the application's own manifests give exactly one."""
    names, captions = set(), {}
    def walk(value):
        if isinstance(value, dict):
            if value.get("kind") == "Button" and value.get("name"):
                names.add(value["name"])
                captions.setdefault(str(value.get("label") or value.get("text")), set()).add(value["name"])
            value = list(value.values())
        if isinstance(value, list):
            for item in value:
                walk(item)
    for path in Path(work).glob("**/*.json"):
        if not {".opencode", ".claude", "node_modules", "evidence"} & set(path.relative_to(work).parts):
            try:
                walk(json.loads(path.read_text(encoding="utf-8-sig")))
            except (ValueError, OSError):
                continue
    def fix(text):
        found = captions.get(text, set())
        return next(iter(found)) if text not in names and len(found) == 1 else text
    paged = locators.get("approval") or {}
    for part in (locators["book"], *([locators["cancel"]] if locators.get("cancel") else []), *(paged[k] for k in ("approve", "decline") if k in paged)):
        for step in part["steps"]:
            if step.get("click"):
                step["click"] = fix(step["click"])
    for key in ("approve", "decline") if locators.get("decide") else ():
        locators["decide"][key] = fix(locators["decide"][key])
    return locators


def words(name):
    """Compare names without the application code, case or punctuation."""
    return re.sub(r"[^a-z0-9]", "", re.sub(r"^[A-Z]{3,4}[._]", "", str(name)).lower())


def fields(folder):
    """Fields of every SmartObject in the manifests of a folder, as one set of (name, type) per manifest file."""
    found = {}
    for path in Path(folder).rglob("*.json"):
        if {".opencode", ".claude", "node_modules", "evidence"} & set(path.relative_to(folder).parts):
            continue
        try:
            value = json.loads(path.read_text(encoding="utf-8-sig"))
        except (ValueError, OSError):
            continue
        objects = value.get("smartObjects") if isinstance(value, dict) else None
        if isinstance(objects, list):
            all_fields = [(words(p.get("name")), str(p.get("type")).lower()) for o in objects if isinstance(o, dict)
                          for p in o.get("properties") or [] if isinstance(p, dict)]
            if all_fields:
                found[path] = (len(objects), all_fields)
    return found


def overlap(work, skills):
    """How many of the application's fields also occur in the most similar bundled manifest. Information, not a score."""
    own = fields(work)
    if not own:
        return None
    objects, mine = max(own.values(), key=lambda v: len(v[1]))
    best = (0, "")
    for path, (_, theirs) in fields(skills).items():
        left, hits = list(theirs), 0
        for field in mine:
            if field in left:
                left.remove(field)
                hits += 1
        best = max(best, (hits, path.relative_to(skills).as_posix()))
    return dict(objects=objects, fields=len(mine), shared=best[0], example=best[1])


def other_code(run, locators):
    """The shorter code an agent chose for itself, taken from its start page. None if it kept the one it was given."""
    found = re.match(r"([A-Z]{3,4})\.", (locators.get("start") or {}).get("form") or "")
    return found.group(1) if found and found.group(1) != used_code(run) else None


def unfiltered_inbox(locators, work):
    """True when the application's task list shows the tasks of every application. Its rows cannot be told apart reliably."""
    form = (locators.get("inbox") or {}).get("form")
    for path in Path(work).glob("**/*.json") if form else []:
        if {".opencode", ".claude", "node_modules", "evidence"} & set(path.relative_to(work).parts):
            continue
        try:
            forms = read(path)["application"]["forms"]
            lists = [t["worklist"] for f in forms if f.get("name") == form for t in f.get("tabs") or [] if t.get("worklist")]
        except (ValueError, KeyError, TypeError, AttributeError):
            continue
        if lists:
            return not any(w.get("processFolder") for w in lists)
    return False


def browser(args):
    run = load(args.code)
    record = Path(run["record"])
    found = [p for p in Path(run["work"]).rglob("locators.json") if not {".opencode", ".claude"} & set(p.parts)]
    if len(found) != 1:
        raise ValueError("The agent left no single locators.json. The browser checks cannot run.")
    args.used_code = args.used_code or other_code(run, read(found[0]))
    if args.used_code:
        wrong_code(run, args.used_code, read(found[0]))
        run["usedCode"] = args.used_code
        write(record/"built.json", inventory(run, "built-"+args.used_code+".json"))
        write(record/"run.json", run)
    if args.saved:
        script = "& '"+str(Path(run["skills"])/"k2-smartforms/scripts/Start-K2SavedSignIn.ps1")+"' -Which Both%s | ForEach-Object { $_.ready }"
        # The second look never signs in. It only covers a page that was still loading.
        if not any(shell(["pwsh", "-NoProfile", "-NonInteractive", "-Command", script % switch], timeout=240).stdout.split() == ["True", "True"]
                   for switch in (" -UseSavedSignIn", "")):
            raise ValueError("Edge sign-in did not finish. Sign in by hand, then run check without --saved.")
    out = record/("checks-"+datetime.now().strftime("%m%d%H%M%S"))
    out.mkdir()
    locators = button_names(read(found[0]), run["work"])
    if unfiltered_inbox(locators, run["work"]):
        del locators["inbox"]
        print("note     The task list in the application is not filtered. The checks opened each task by its link.")
    write(out/"locators.json", locators)
    # The repository's tool, so that older packaged suites are judged the same way.
    swaps = bool(run.get("date")) and "reads dates" in shell(["pwsh", "-NoProfile", "-NonInteractive", "-File",
        str(LIVE.parents[1]/"skills/k2-builder/scripts/k2env.ps1"), "validate", "--name", run["environment"]], timeout=600).stderr
    write(out/"request.json", dict(serverSwaps=swaps, code=used_code(run), environment=run["environment"], people=run["people"], runtime=run["runtime"],
        skills=run["skills"], connection=run["connection"], locators=str(out/"locators.json"), out=str(out), stamp=out.name[-6:],
        built=str(record/"built.json"), **({"date": run["date"]} if run.get("date") else {})))
    modules = os.environ.get("NODE_PATH") or str(Path.home()/".cache/k2-runtime/node_modules")
    result = subprocess.run(["node", str(LIVE/"checks.cjs"), str(out/"request.json")], env=dict(os.environ, NODE_PATH=modules), timeout=1500)
    if result.returncode:
        raise ValueError("The browser checks stopped. See the message above.")
    run["checks"] = str(out/"checks.json")
    write(record/"run.json", run)


def facts(run):
    """What the server holds after the build, whatever the agent reported."""
    built = Path(run["record"])/"built.json"
    items = read(built)["items"] if built.exists() else []
    kinds = {}
    for item in items:
        kinds[item["kind"]] = kinds.get(item["kind"], 0)+1
    return kinds


def score(checks):
    """Passed and counted checks. A fault of the server is shown but not counted."""
    counted = [c for c in checks.values() if c["result"] != "server"]
    return sum(c["result"] == "pass" for c in counted), len(counted)


def look_line(page):
    """Which native parts the application's own style files change, against the same page without them."""
    if page.get("problem"):
        return f"{page['form']}: {page['problem']}"
    changed = [k for k, v in page["parts"].items() if v]
    plain = [k for k, v in page["parts"].items() if not v]
    return (f"{page['form']}: {len(changed)} of {len(page['parts'])} parts styled"
            + (f", K2 default: {', '.join(plain)}" if plain else "")
            + (f". Style files not found: {', '.join(page['missing'])}" if page.get("missing") else "")
            + (f". {page['errors']} page script error(s): {page['firstError']}" if page["errors"] else ""))


def report(codes):
    for code in codes or sorted(p.name for p in ROOT.iterdir() if (p/"record/run.json").exists()):
        run = load(code)
        kinds, counts = facts(run), run.get("counts", {})
        used = counts.get("usage", {})
        print(f"\n{code}  {run['model']}  {run.get('status', 'running')}  {run.get('seconds', 0)//60} min  "
              f"{counts.get('steps', 0)} steps  output {used.get('output_tokens', 0):,} tokens")
        events = Path(run["record"])/"events.jsonl"
        if run.get("seconds") and events.exists():
            tools = tool_seconds(events.read_text(encoding="utf-8").splitlines())
            print(f"  Time: {run['seconds']} s real, {tools:.0f} s in tools, "
                  f"{normalised(tools, used.get('output_tokens', 0)):.0f} s normalised at {SPEED} output tokens/s")
        same = overlap(run["work"], run["skills"])
        if same:
            print(f"  Data model, not scored: {same['objects']} objects, {same['fields']} fields. "
                  f"{same['shared']} also occur in {same['example'] or 'no bundled manifest'}")
        for line in pages.lines(run["work"]):
            print("  "+line)
        if run.get("handoff"):
            print(f"  Test hand-off, not timed: {run['handoff']['seconds']} s"
                  + (". Changed the application: "+", ".join(run["handoff"]["changed"]) if run["handoff"]["changed"] else ""))
        if used_code(run) != code:
            print(f"  The agent used the code {used_code(run)} instead of {code}")
        print("  On K2: "+(", ".join(f"{n} {k}" for k, n in sorted(kinds.items())) or "nothing"))
        if run.get("interrupted"):
            print(f"  Interrupted after {run['interrupted']['secondsBefore']//60} min and resumed: {run['interrupted']['reason']}")
        if counts.get("homeFoldersNamedInShell"):
            print("  Named outside its folder in shell commands: "+", ".join(counts["homeFoldersNamedInShell"]))
        if counts.get("otherBuildsRead"):
            print("  NOT COMPARABLE: it opened the folders of other builds: "+", ".join(counts["otherBuildsRead"]))
        checks = read(run["checks"]) if run.get("checks") else None
        if checks:
            print("  Browser: %d of %d" % score(checks))
            for c in checks.values():
                if c["result"] != "pass":
                    print(f"    {c['result']}: {c['name']}. {c['detail']}")
        else:
            print("  Browser: not run")
        look = Path(run["checks"]).with_name("look.json") if checks else None
        if look and look.exists():
            for page in read(look):
                print("  Look, not scored: "+look_line(page))


def remove(args):
    run = load(args.code)
    if read(Path(run["record"])/"before.json")["items"]:
        raise ValueError("The code was in use before this run. Remove it by hand.")
    name = "removal-"+datetime.now().strftime("%m%d%H%M%S")+".json"
    plan = inventory(run, name)
    for item in plan["items"]:
        print(item["kind"], item["name"])
    if plan["problems"]:
        raise ValueError("Resolve first: "+"; ".join(plan["problems"]))
    if not args.confirm:
        print("Listed only. Add --confirm to remove these items.")
        return
    skills = Path(run["skills"])
    if plan["items"]:
        k2env(skills, "invoke", "--name", run["environment"], "--command", str(LIVE/"remove.ps1"),
              "Apply", run["connection"], used_code(run), str(Path(run["record"])/name), str(skills), "confirm")
    profile = json.loads(k2env(skills, "show", "--name", run["environment"], "--summary", "--output", "json"))
    for row in profile["reservedShortCodes"]:
        if row["Code"] == used_code(run):
            k2env(skills, "release-short-code", "--name", run["environment"], "--code", row["Code"], "--solution", row["SolutionName"], "--confirm")
    run["removed"] = now()
    write(Path(run["record"])/"run.json", run)
    print("Removed", run["code"], "from K2. Its files stay in", ROOT/run["code"])


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    commands = parser.add_subparsers(dest="command", required=True)
    p = commands.add_parser("run", help="Build one application with one model")
    p.add_argument("model")
    p.add_argument("--origin", help="LM Studio address. Not used for claude- models")
    p.add_argument("--effort", help="Reasoning effort, instead of the model's default")
    p.add_argument("--unload", action="store_true", help="Unload every other model on the LM Studio server first")
    p.add_argument("--skills", type=Path, required=True, help="Skills folder of a packaged suite")
    p.add_argument("--accounts", type=Path, required=True)
    p.add_argument("--environment", default="nintex-local")
    p.add_argument("--code")
    p.add_argument("--suite", default="unknown")
    p.add_argument("--reset", action="store_true", help="Restart the K2 website pool and K2 Server first. Stops everyone's K2 work for a few minutes")
    p.add_argument("--minutes", type=int, default=180)
    p.add_argument("--confirm", action="store_true", help="The agent will deploy to this K2 server")
    p = commands.add_parser("resume", help="Continue an OpenCode run that something outside the model cut off")
    p.add_argument("code")
    p.add_argument("--origin", required=True)
    p.add_argument("--reason", required=True, help="What stopped it. Shown in the report")
    p.add_argument("--unload", action="store_true")
    p.add_argument("--minutes", type=int, default=180, help="Limit for the whole run, including the first part")
    p.add_argument("--confirm", action="store_true")
    p = commands.add_parser("handoff", help="Ask again for test rows and control names after a finished build")
    p.add_argument("code")
    p.add_argument("--confirm", action="store_true")
    p = commands.add_parser("check", help="Run the browser checks on a finished build")
    p.add_argument("code")
    p.add_argument("--used-code", help="The code the agent used, if it did not keep the one it was given")
    p.add_argument("--saved", action="store_true", help="Use saved Edge sign-in. Get permission for each run.")
    p.add_argument("--confirm", action="store_true")
    p = commands.add_parser("report")
    p.add_argument("codes", nargs="*")
    p = commands.add_parser("remove", help="List or remove one run from K2")
    p.add_argument("code")
    p.add_argument("--confirm", action="store_true")
    args = parser.parse_args()
    try:
        if args.command in ("run", "resume", "handoff", "check") and not args.confirm:
            raise ValueError("This writes to K2. Add --confirm.")
        dict(run=start, resume=resume, handoff=lambda a: handoff(load(a.code)), check=browser, remove=remove, report=lambda a: report(a.codes))[args.command](args)
    except (ValueError, OSError, KeyError, subprocess.SubprocessError) as error:
        sys.exit(str(error))


if __name__ == "__main__":
    main()
