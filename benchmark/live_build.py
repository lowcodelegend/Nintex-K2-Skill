"""Live-build benchmark. One short request, one unattended agent, one deployed K2 application."""
import argparse
from datetime import datetime, timezone
import json
import os
from pathlib import Path
import random
import re
import shutil
import subprocess
import sys
import time

HERE = Path(__file__).resolve().parent
sys.path.insert(0, str(HERE/"runner"))
from clients import opencode, usage
from setup_opencode import AGENT, MODELS, PROVIDER, configuration
from warm_model import warm

LIVE = HERE/"live"
ROOT = Path.home()/"K2LiveBuild"
SAMPLE = "AEXP"
CODE = re.compile(r"[A-Z]{4}")
SHELLS = {"bash", "shell", "powershell"}


def now():
    return datetime.now(timezone.utc).isoformat(timespec="seconds")


def read(path):
    return json.loads(Path(path).read_text(encoding="utf-8-sig"))


def write(path, value):
    Path(path).write_text(json.dumps(value, indent=1)+"\n", encoding="utf-8")


def prompt(code):
    """The agreed request. Only the application code changes between runs."""
    return (LIVE/"Prompt.md").read_text(encoding="utf-8").strip().replace(SAMPLE, code)


def notes(environment, people):
    text = (LIVE/"Agents.md").read_text(encoding="utf-8")
    for key, value in dict(environment=environment, **people).items():
        text = text.replace("{"+key+"}", value)
    return text


def settings(origin, model, home):
    """Full tools inside the run folder. File tools cannot open other folders. Shell reads are reported."""
    config = configuration(origin, model)
    outside = [dict(action="external_directory", resource="*", effect="deny")]
    for folder in (Path(os.environ.get("TEMP", home/"tmp")), Path("C:/inetpub")):
        outside.append(dict(action="external_directory", resource=folder.as_posix()+"/*", effect="allow"))
    config["agents"] = {AGENT: dict(mode="primary", description="Build the requested application.",
        permissions=[dict(action="*", resource="*", effect="allow"),
                     dict(action="question", resource="*", effect="deny"), *outside])}
    return config


def shell(args, **options):
    return subprocess.run(args, capture_output=True, text=True, encoding="utf-8", errors="replace", **options)


def k2env(skills, *args, check=True):
    result = shell(["pwsh", "-NoProfile", "-NonInteractive", "-File", str(skills/"k2-builder/scripts/k2env.ps1"), *args], timeout=600)
    if check and result.returncode:
        raise ValueError("k2env "+args[0]+" failed. "+(result.stderr or result.stdout).strip()[-600:])
    return result.stdout


def inventory(run, name):
    """Everything on the server that carries this code."""
    skills = Path(run["skills"])
    k2env(skills, "invoke", "--name", run["environment"], "--command", str(LIVE/"remove.ps1"),
          "Plan", run["connection"], run["code"], str(Path(run["record"])/name), str(skills))
    return read(Path(run["record"])/name)


def summarize(lines, folder):
    """Counters only. Prompts, reasoning and command text stay in the private event file."""
    total, tools, errors, outside, texts = {}, {}, 0, set(), []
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
            if name in SHELLS:
                command = str((state.get("input") or {}).get("command", "")).replace("\\", "/")
                for found in re.findall(home+r"/[^\s\"';|)]+", command, re.I):
                    # Name only the first folder. The rest can hold private file names.
                    if not found.lower().startswith(mine):
                        outside.add(found[len(str(Path.home()))+1:].split("/")[0])
    return dict(steps=steps, lastReason=last, usage=total, tools=tools, toolErrors=errors,
                homeFoldersNamedInShell=sorted(outside)), texts[-1] if texts else ""


def start(args):
    skills = args.skills.resolve(strict=True)
    if args.model not in MODELS:
        raise ValueError("Choose one of "+", ".join(MODELS))
    people = {k: v for k, v in read(args.accounts).items() if k in ("owner", "peer")}
    if len(people) != 2 or len({v.lower() for v in people.values()}) != 2:
        raise ValueError("Supply two different accounts, owner and peer.")
    profile = json.loads(k2env(skills, "show", "--name", args.environment, "--summary", "--output", "json"))
    code = args.code or next(c for c in ("X"+"".join(random.sample("ABCDEFGHJKLMNPRTUVW", 3)) for _ in range(99))
                             if not (ROOT/c).exists())
    if not CODE.fullmatch(code) or code == SAMPLE or any(r["Code"] == code for r in profile["reservedShortCodes"]):
        raise ValueError("Use a free four-letter code.")
    base = ROOT/code
    work, record = base/"work", base/"record"
    record.mkdir(parents=True)
    k = profile["k2"]
    connection = dict(host=k["Host"], port=k["ManagementPort"], integrated=k["IntegratedAuthentication"], securityLabel=k["SecurityLabel"],
                      userName=k["UserName"], passwordEnvironmentVariable=k["PasswordEnvironmentVariable"])
    write(record/"connection.json", dict(k2=connection))
    run = dict(schema=1, code=code, model=args.model, environment=args.environment, people=people, runtime=profile["urls"]["Runtime"],
               skills=str(skills), connection=str(record/"connection.json"), record=str(record), work=str(work),
               suite=read(skills.parent/"release/skills.json")["suiteVersion"] if (skills.parent/"release/skills.json").exists() else args.suite)
    if inventory(run, "before.json")["items"]:
        raise ValueError("That code already has items on the server.")
    shutil.copytree(skills, work/".opencode/skills", ignore=shutil.ignore_patterns("obj", "__pycache__"))
    (work/"AGENTS.md").write_text(notes(args.environment, people), encoding="utf-8")
    shutil.copy(LIVE/"Locators.md", work/"Locators.md")
    write(work/"opencode.json", settings(args.origin, args.model, Path.home()))
    print(code, "ready for", args.model, flush=True)
    run["warm"] = warm(args.origin, args.model, lambda n: None)
    env = dict(os.environ, OPENCODE_DISABLE_CLAUDE_CODE_SKILLS="1")
    command = opencode()+["run", "--standalone", "--archived", "--title", "K2 live build "+code, "--format", "json",
                          "--agent", AGENT, "--auto", "--model", PROVIDER+"/"+args.model, prompt(code)]
    run["started"] = now()
    write(record/"run.json", run)
    clock = time.monotonic()
    with open(record/"events.jsonl", "wb") as out, open(record/"client.log", "wb") as log:
        child = subprocess.Popen(command, cwd=work, env=env, stdin=subprocess.DEVNULL, stdout=out, stderr=log)
        try:
            run["exit"] = child.wait(timeout=args.minutes*60)
            run["status"] = "finished" if run["exit"] == 0 else "failed"
        except subprocess.TimeoutExpired:
            run["status"] = "timeout"
            # Only this run's own process tree.
            subprocess.run(["taskkill", "/T", "/F", "/PID", str(child.pid)], capture_output=True)
            child.wait(timeout=30)
    run["seconds"] = round(time.monotonic()-clock)
    run["finished"] = now()
    run["counts"], closing = summarize((record/"events.jsonl").read_text(encoding="utf-8", errors="replace").splitlines(), work)
    (record/"closing.md").write_text(closing, encoding="utf-8")
    write(record/"run.json", run)
    inventory(run, "built.json")
    report([code])


def load(code):
    if not CODE.fullmatch(code):
        raise ValueError("Expected a run code.")
    return read(ROOT/code/"record/run.json")


def browser(args):
    run = load(args.code)
    record = Path(run["record"])
    found = [p for p in Path(run["work"]).rglob("locators.json") if ".opencode" not in p.parts]
    if len(found) != 1:
        raise ValueError("The agent left no single locators.json. The browser checks cannot run.")
    if args.saved:
        script = "& '"+str(Path(run["skills"])/"k2-smartforms/scripts/Start-K2SavedSignIn.ps1")+"' -Which Both%s | ForEach-Object { $_.ready }"
        # The second look never signs in. It only covers a page that was still loading.
        if not any(shell(["pwsh", "-NoProfile", "-NonInteractive", "-Command", script % switch], timeout=240).stdout.split() == ["True", "True"]
                   for switch in (" -UseSavedSignIn", "")):
            raise ValueError("Edge sign-in did not finish. Sign in by hand, then run check without --saved.")
    out = record/("checks-"+datetime.now().strftime("%m%d%H%M%S"))
    out.mkdir()
    write(out/"request.json", dict(code=run["code"], environment=run["environment"], people=run["people"], runtime=run["runtime"],
        skills=run["skills"], connection=run["connection"], locators=str(found[0]), out=str(out), stamp=out.name[-6:]))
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


def report(codes):
    for code in codes or sorted(p.name for p in ROOT.iterdir() if (p/"record/run.json").exists()):
        run = load(code)
        kinds, counts = facts(run), run.get("counts", {})
        used = counts.get("usage", {})
        print(f"\n{code}  {run['model']}  {run.get('status', 'running')}  {run.get('seconds', 0)//60} min  "
              f"{counts.get('steps', 0)} steps  output {used.get('output_tokens', 0):,} tokens")
        print("  On K2: "+(", ".join(f"{n} {k}" for k, n in sorted(kinds.items())) or "nothing"))
        if counts.get("homeFoldersNamedInShell"):
            print("  Named outside its folder in shell commands: "+", ".join(counts["homeFoldersNamedInShell"]))
        checks = read(run["checks"]) if run.get("checks") else None
        if checks:
            print(f"  Browser: {sum(c['result']=='pass' for c in checks.values())} of {len(checks)}")
            for c in checks.values():
                if c["result"] != "pass":
                    print(f"    {c['result']}: {c['name']}. {c['detail']}")
        else:
            print("  Browser: not run")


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
              "Apply", run["connection"], run["code"], str(Path(run["record"])/name), str(skills), "confirm")
    profile = json.loads(k2env(skills, "show", "--name", run["environment"], "--summary", "--output", "json"))
    for row in profile["reservedShortCodes"]:
        if row["Code"] == run["code"]:
            k2env(skills, "release-short-code", "--name", run["environment"], "--code", run["code"], "--solution", row["SolutionName"], "--confirm")
    run["removed"] = now()
    write(Path(run["record"])/"run.json", run)
    print("Removed", run["code"], "from K2. Its files stay in", ROOT/run["code"])


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    commands = parser.add_subparsers(dest="command", required=True)
    p = commands.add_parser("run", help="Build one application with one model")
    p.add_argument("model")
    p.add_argument("--origin", required=True)
    p.add_argument("--skills", type=Path, required=True, help="Skills folder of a packaged suite")
    p.add_argument("--accounts", type=Path, required=True)
    p.add_argument("--environment", default="nintex-local")
    p.add_argument("--code")
    p.add_argument("--suite", default="unknown")
    p.add_argument("--minutes", type=int, default=180)
    p.add_argument("--confirm", action="store_true", help="The agent will deploy to this K2 server")
    p = commands.add_parser("check", help="Run the browser checks on a finished build")
    p.add_argument("code")
    p.add_argument("--saved", action="store_true", help="Use saved Edge sign-in. Get permission for each run.")
    p.add_argument("--confirm", action="store_true")
    p = commands.add_parser("report")
    p.add_argument("codes", nargs="*")
    p = commands.add_parser("remove", help="List or remove one run from K2")
    p.add_argument("code")
    p.add_argument("--confirm", action="store_true")
    args = parser.parse_args()
    try:
        if args.command in ("run", "check") and not args.confirm:
            raise ValueError("This writes to K2. Add --confirm.")
        dict(run=start, check=browser, remove=remove, report=lambda a: report(a.codes))[args.command](args)
    except (ValueError, OSError, KeyError, subprocess.SubprocessError) as error:
        sys.exit(str(error))


if __name__ == "__main__":
    main()
