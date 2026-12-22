#!/usr/bin/env python3
"""Regression test for the fixed SmartBox expense template. For model evaluations use benchmark/."""
import sys
sys.dont_write_bytecode = True

import argparse
import os
from pathlib import Path
import re
import subprocess
import time

from agent import HERE, create_packet, parse_answer, run_agent, save, utc, validate_packet
from bridge import card, inventory, optional_review, release_info, run_tool
from evidence import Evidence, bytes_of, digest, plain, read
from report import write_report
from measure import aggregate, load_tasks, original_metrics, rollup, series, since, step_tasks, task
from scoring import Baselines, clean, key, read_card, review, source_id

DEFAULT_HOME = Path.home() / "K2Benchmark"
DEFAULT_SKILLS = Path(os.environ.get("CODEX_HOME", Path.home() / ".codex")) / "skills"
PROTECTED = {"CPR", "LON", "RQB", "KUEC", "QBM", "CARE", "EHC", "CON", "NUL", "PRN", "AUX"}


def site(code):
    if not re.fullmatch("[A-Z]{3,4}", code) or code in PROTECTED:
        raise ValueError("Supply a fresh 3-4 letter uppercase project code. Reference projects are protected.")
    return code


def private(path):
    # The Git repository contains the protocol, never local results or model submissions.
    path = Path(os.path.abspath(path))
    if path.is_relative_to(HERE.parents[2]) or path == Path.home() or path == Path(path.anchor):
        raise ValueError("Choose a private subdirectory outside the skills repository.")
    ancestor = path
    while not ancestor.exists():
        ancestor = ancestor.parent
    plain(ancestor)
    return path


def location(args):
    return args.home / "runs" / site(args.code)


def label_time():
    return utc().split("+")[0].replace("-", "").replace(":", "").replace(".", "")


def prepare(args):
    started, created = time.monotonic(), utc()
    path = location(args)
    model, provider = clean(args.model, 140), key(args.provider)
    if args.action == "agent" and provider == "k2-lmstudio":
        from setup_opencode import MODELS
        if model not in MODELS or args.effort:
            raise ValueError("Use an exact model key listed in setup_opencode.py without --effort.")
    client = "opencode" if provider == "k2-lmstudio" else "codex"
    mode = "file" if args.action == "prepare" else client + ("-split" if args.split_tasks else "")
    release = release_info(args.skills)
    prior = []
    if args.retry_of:
        earlier = recorded_source(args.home, args.retry_of)
        old = earlier["metadata"]
        if (old["provider"], old["model"], old["mode"], old.get("revision")) != (provider, model, mode, release["revision"]):
            raise ValueError("Only link a retry of the same provider, model, mode and release.")
        prior = series(old)
        if any(row["code"] == args.code for row in prior) or len(prior) >= 100:
            raise ValueError("Use a fresh code and at most 100 linked attempts.")
        args.attempt = old.get("attempt", 1) + 1
    work = path / "packet"
    path.mkdir(parents=True, exist_ok=False)
    packet = create_packet(work, args.skills, args.code, split=mode.endswith("-split"))
    if prior and any(old.get(k) != packet[k] for k in ("prompt", "context", "protocol")):
        raise ValueError("A different prompt, context or protocol requires a new comparison.")
    info = dict(code=args.code, created=created, build=release, packet=packet, rubric=source_id(),
                model=model, provider=provider, attempt=args.attempt, priorRuns=prior, support=args.support, mode=mode,
                prepareSeconds=since(started))
    save(path / "attempt.json", info)
    print("Prepared", work / "request.md")
    return info


def submit(args):
    path = plain(location(args))
    info = read(path / "attempt.json")
    if info["code"] != site(args.code) or info["build"] != release_info(args.skills):
        raise ValueError("The installed release or assigned code changed during this attempt.")
    if (path / "submitted.json").exists() or (path / "started.json").exists():
        raise ValueError("A previous response exists. Use a new attempt and project code.")
    work = path / "packet"
    validate_packet(work, info["packet"])
    meta = dict(code=info["code"], model=info["model"], provider=info["provider"], mode=info["mode"],
                attempt=info["attempt"], support=info["support"], revision=info["build"]["revision"],
                priorRuns=info["priorRuns"], suite=info["build"]["suite"], **info["packet"])
    rows = [task("runner", "Prepare packet", info["prepareSeconds"])]
    record = dict(metadata=meta, invalid=False, noResult=False, tasks=rows)
    if args.action == "agent":
        save(path / "started.json", {"started": utc()})
        raw, stats, calls, issue = run_agent(work, info, effort=args.effort, timeout=args.timeout, retries=args.retries)
        validate_packet(work, info["packet"])
        meta.update(stats)
        rows.extend(calls)
        record["origin"] = info["mode"].split("-")[0]
        if issue:
            invalid = calls[-1]["status"] == "invalid"
            record.update(issue=issue, invalid=invalid, noResult=not invalid, ended=utc())
            save(path / "submitted.json", record)
            grade_own(args)
            return 2 if invalid else 3
    else:
        if info["mode"] != "file":
            raise ValueError("Do not amend a CLI attempt. Prepare a fresh file-based attempt.")
        raw = bytes_of(args.answer, 32768)
        rows.extend(load_tasks(args.metrics))
        record["origin"] = "operator" if args.metrics else "unavailable"
    started = time.monotonic()
    record.update(received=utc(), answerHash=digest(raw))
    try:
        answer = parse_answer(raw, args.code)
    except ValueError as exc:
        record.update(issue=str(exc), invalid=True)
    else:
        save(path / "brief.json", answer)
        record["briefHash"] = digest(bytes_of(path / "brief.json"))
        valid = run_tool("Check", args.skills, inputs=inputs(path, record), log=path / "check.private.log")
        if not valid:
            record.update(invalid=True, issue="The installed K2 contract rejected this submission. Inspect check.private.log.")
    rows.append(task("runner", "Validate brief", since(started), "invalid" if record["invalid"] else "passed"))
    record["ended"] = utc()
    save(path / "submitted.json", record)
    if record["invalid"]:
        grade_own(args)
        return 2
    print("Accepted model input. No deployment has occurred.")
    print("Review", path / "brief.json")
    return 0


def inputs(path, submitted):
    data = submitted["metadata"]
    return dict(Code=site(data["code"]), Brief=path / "brief.json", InputHash=submitted["briefHash"],
                Revision=data["revision"])


def validated(args, live=False):
    path = plain(location(args))
    info = read(path / "attempt.json")
    source = read(path / "submitted.json")
    meta = source["metadata"]
    if (info["code"] != args.code or meta["code"] != args.code or info["build"]["revision"] != meta["revision"] or
            any(info[k] != meta[k] for k in ("model", "provider", "support", "mode", "attempt"))):
        raise ValueError("Incorrect project identity.")
    validate_packet(path / "packet", info["packet"])
    if live and (source["invalid"] or source["noResult"]):
        raise ValueError("A valid model brief is required.")
    if source.get("briefHash") and digest(bytes_of(path / "brief.json")) != source["briefHash"]:
        raise ValueError("Model input changed after submission.")
    if live and info["build"] != release_info(args.skills):
        raise ValueError("Use the same installed release for candidate generation and execution.")
    return path, info, source


def execute(args, retire=False):
    path, info, record = validated(args, live=True)
    code = site(args.code)
    project = path / code
    if not re.fullmatch(r"[A-Za-z0-9][A-Za-z0-9_.-]{0,60}", args.environment):
        raise ValueError("Specify a named local K2 development environment.")
    accounts = plain(args.accounts)
    if accounts.is_relative_to(path / "packet") or not accounts.is_file():
        raise ValueError("Keep the account map outside the candidate packet.")
    actors = read(accounts, 8192)
    if set(actors) != {"owner", "peer", "engine"} or any(not isinstance(x, str) or not re.fullmatch(
            r"[^:\s]+:[^:\r\n]{1,240}", x) for x in actors.values()) or len({x.casefold() for x in actors.values()}) != 3:
        raise ValueError("Supply distinct owner, peer and engine K2 names only.")
    flags = dict(directory=project, inputs=inputs(path, record), live=(args.environment, accounts))
    binding = digest(bytes_of(accounts) + b"\0" + args.environment.encode())
    if retire:
        done = read(path / "finished.json")
        if not args.confirm or not done["success"] or read(path / "deployed-at.json")["binding"] != binding:
            raise ValueError("Use --confirm, the same target and a completed benchmark. Inspect interrupted work separately.")
        if done["files"] != inventory(project):
            raise ValueError("The project changed since verification. Inspect it before removing anything.")
        ok = run_tool("Retire", args.skills, log=path / "retirement.private.log", **flags, confirm=True)
        if not ok:
            raise ValueError("Retirement stopped. Inspect retirement.private.log and K2 ownership before any further action.")
        print("Confirmed retirement of", code, "and retained the score and original evidence.")
        return 0
    if project.exists() or (path / "deployed-at.json").exists():
        raise ValueError("A deployment already started. Never replay it. Inspect original receipts or use grade.")
    if info["rubric"] != source_id():
        raise ValueError("The rubric changed during preparation. Start a fresh attempt.")
    stamp = "preview-" + label_time()
    started = time.monotonic()
    previewed = run_tool("Preview", args.skills, log=path / (stamp + ".private.log"), **flags)
    row = task("runner", "Preflight" if args.confirm else "Preview", since(started), "passed" if previewed else "failed")
    save(path / (stamp + ".json"), row)
    if not previewed:
        raise ValueError("Preview rejected. Check the private preview log. No live write requested.")
    print(f"Preview passed for {code} on {args.environment}. This creates native SmartBox objects, roles, Forms and Views, "
          "runs two accounts and starts workflow instances. Accounting uses local test files.")
    if not args.confirm:
        print("No K2 changes. Use --confirm to run this reviewed project once.")
        return 0
    if not args.saved_sign_in:
        print("Using the existing two dedicated browser sessions.")
    print("Running the application and browser tests. Private log in", path, flush=True)
    save(path / "deployed-at.json", dict(started=utc(), binding=binding, savedSignIn=args.saved_sign_in))
    previous = [read(file) for file in sorted(path.glob("preview-*.json"))]
    stopped = {}
    started = time.monotonic()
    ok = run_tool("Apply", args.skills, log=path / "application.private.log", **flags,
                  saved=args.saved_sign_in, confirm=True, timing=stopped)
    seconds = since(started)
    verification = time.monotonic()
    store = inventory(project) if project.is_dir() else {}
    # Save the original independent validation result before the installed suite advances.
    gate = {"status": "incomplete"}
    if project.is_dir():
        captured = Evidence(project, code=code, release=info["build"], original=record["briefHash"], captured=store)
        gate = optional_review(captured, args.skills)
    save(path / "finished.json", dict(success=ok, finished=utc(), applySeconds=seconds, stopped=stopped,
                                     verifySeconds=since(verification), previews=previous,
                                     submissionHash=digest(bytes_of(path / "submitted.json")),
                                     files=store, validation=gate))
    result = grade_own(args)
    if not ok:
        print("Runner stopped. Inspect application.private.log before diagnosis. Do not replay a live operation.")
        return 4
    return result


def select_baseline(args):
    if args.baseline == "none":
        return None
    registry = Baselines(args.home)
    return registry.get(args.baseline) if args.baseline else registry.active()


def render(args, cards, default):
    output = private(args.out or default)
    base = select_baseline(args)
    write_report(output, cards, base)
    if base:
        print("Compared with", base["name"], str(base["card"]["percent"])+"%")
    return output


def grade_own(args):
    path, info, src = validated(args)
    folder = path / args.code
    output = path / "result"
    issues = [src["issue"]] if src.get("issue") else []
    meta = src["metadata"]
    original = finished = None
    gate = {"status": "incomplete"}
    if not (src["invalid"] or src["noResult"]):
        if not (path / "deployed-at.json").exists():
            raise ValueError("No application run yet. Preview or run the candidate first.")
        if (path / "finished.json").is_file():
            finished = read(path / "finished.json")
            if digest(bytes_of(path / "submitted.json")) != finished["submissionHash"]:
                raise ValueError("Submission or task data changed after execution.")
            current = inventory(folder) if folder.is_dir() else {}
            original = finished["files"]
            gate = finished["validation"]
            if args.action == "grade" and gate["status"] == "passed" and not args.reverify:
                meta["note"] = "Regraded from unchanged receipts and original K2 validation."
            if any(current.get(name) != value for name, value in original.items()):
                raise ValueError("Evidence changed after capture. No new score recorded.")
            if not finished["success"]:
                issues.append("Execution stopped. Inspect the private log before attributing the interruption.")
            if not finished["success"] and set(current) != set(original):
                raise ValueError("New post-interruption evidence. Use the original score, never an assisted continuation.")
        else:
            raise ValueError("No runner exit record. Inspect the active process and logs before grading.")
    p = Evidence(folder if folder.is_dir() else path, code=args.code, release=info["build"],
                 original=src.get("briefHash"), captured=original,
                 submission=path / "brief.json" if src.get("briefHash") else None)
    if p.suite and p.suite != meta["suite"]:
        raise ValueError("Mixed releases.")
    if getattr(args, "reverify", False):
        gate = optional_review(p, args.skills)
    meta["metrics"] = original_metrics(info, src, p, finished)
    if meta.get("priorRuns"):
        meta["series"] = rollup(meta)
    result = card(meta, p, gate, issues, unscored=src["noResult"], blocked=src["invalid"])
    render(args, [result], output if not output.exists() else path / ("regrade-" + label_time()))
    return 0


def recorded_source(home, name):
    if re.fullmatch("[A-Z]{3,4}", name):
        return read_card(home / "runs" / site(name) / "result")
    return read_card(name)


def entry():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--home", type=Path, default=DEFAULT_HOME, help="Private results directory.")
    parser.add_argument("--skills", type=Path, default=DEFAULT_SKILLS, help="Installed release root.")
    tasks = parser.add_subparsers(dest="action", required=True)
    for action, help_text in (
        ("agent", "Give a fresh Codex CLI session or OpenCode agent a read-only task."),
        ("prepare", "Prepare a packet for another coding agent."),
        ("submit", "Import that agent's single JSON answer."),
        ("test", "Preview. With --confirm deploy, run K2 tests and score."),
        ("grade", "Recheck an existing attempt against the current rubric."),
        ("retire", "Remove the verified disposable project with explicit --confirm.")):
        task = tasks.add_parser(action, help=help_text)
        task.add_argument("code", help="Fresh three- or four-letter uppercase project code.")
        if action in ("prepare", "agent"):
            task.add_argument("--model", required=True, help="Model ID or file-based operator label.")
            task.add_argument("--provider", default="file" if action == "prepare" else None, required=action == "agent",
                              help="openai for Codex, k2-lmstudio for OpenCode, or a configured Codex provider.")
            series_args = task.add_mutually_exclusive_group()
            series_args.add_argument("--attempt", type=int, default=1, help="Manual label only, with no prior totals.")
            series_args.add_argument("--retry-of", help="Earlier result code or file. Sum costs, never replay previous writes.")
            task.add_argument("--support", choices=("none", "host", "assisted"), default="none")
        if action == "agent":
            task.add_argument("--timeout", type=int, default=480, help="Seconds per agent call, 30 to 3600.")
            task.add_argument("--split-tasks", action="store_true", help="Measure separate design, workflow and policy turns.")
            task.add_argument("--retries", type=int, choices=(0, 1, 2), default=0,
                              help="Extra attempts per malformed JSON response only. Never replay K2 operations.")
            task.add_argument("--effort", choices=["minimal", "low", "medium", "high", "xhigh"])
        if action == "grade":
            task.add_argument("--reverify", action="store_true", help="Also rerun the original installed receipt validator.")
        if action == "submit":
            task.add_argument("--answer", required=True, type=Path)
            task.add_argument("--metrics", type=Path, help="Optional per-attempt model timing and token counts.")
        if action in ("test", "retire"):
            task.add_argument("--environment", required=True)
            task.add_argument("--accounts", required=True, type=Path)
            task.add_argument("--confirm", action="store_true", help="Allow the selected K2 operation.")
        if action == "test":
            task.add_argument("--saved-sign-in", action="store_true", help="Only for previously approved dedicated browser sign-in.")
    cmd = tasks.add_parser("score", help="Evaluate a separate instrumented K2 SmartBox expense directory.")
    cmd.add_argument("directory", type=Path)
    cmd.add_argument("--model", required=True)
    cmd.add_argument("--provider", default="import")
    cmd.add_argument("--input", type=Path, required=True, help="Original model brief.")
    cmd.add_argument("--metrics", type=Path, help="Optional independent model task metrics.")
    cmd.add_argument("--prompt", type=Path, required=True)
    cmd.add_argument("--support", choices=("unknown", "none", "host", "assisted"), default="unknown")
    cmd = tasks.add_parser("compare", help="Compare scored runs by project code, result folder or JSON file.")
    cmd.add_argument("results", nargs="+")
    cmd = tasks.add_parser("review", help="Preserve reviewer-discovered defects as a separate score.")
    cmd.add_argument("result")
    cmd.add_argument("--defects", type=Path, required=True, help="JSON object mapping passed requirement IDs to observed defects.")
    cmd.add_argument("--reviewer", required=True, help="Anonymous reviewer tag.")
    cmd = tasks.add_parser("baseline", help="Create or switch immutable named reference scores.")
    bases = cmd.add_subparsers(dest="operation", required=True)
    create = bases.add_parser("set", help="Select a completed reference. Preserves previous baseline and actual score.")
    create.add_argument("name")
    create.add_argument("result")
    create.add_argument("--note", required=True)
    bases.add_parser("use", help="Return to a named reference.").add_argument("name")
    bases.add_parser("list", help="Show all saved baselines.")
    for name, action in tasks.choices.items():
        if name not in ("baseline", "retire", "prepare"):
            action.add_argument("--out", type=Path, help="New private report directory. Never overwritten.")
            action.add_argument("--baseline", help="Named baseline or none. Defaults to the active baseline.")
    args = parser.parse_args()
    args.home = private(args.home)
    if getattr(args, "out", None) and private(args.out).exists():
        raise ValueError("Choose a new report directory.")
    if getattr(args, "attempt", 1) < 1:
        raise ValueError("Attempt numbers start at one.")
    if args.action == "agent" and not 30 <= args.timeout <= 3600:
        raise ValueError("Use 30 through 3600 seconds for the model turn.")
    if args.action in ("agent", "prepare"):
        prepare(args)
        if args.action == "prepare":
            return 0
    if args.action in ("agent", "submit"):
        return submit(args)
    if args.action in ("test", "retire"):
        return execute(args, retire=args.action == "retire")
    if args.action == "grade":
        return grade_own(args)
    registry = Baselines(args.home)
    if args.action == "baseline":
        if args.operation == "set":
            registry.set(args.name, recorded_source(args.home, args.result), args.note)
        elif args.operation == "use":
            registry.select(args.name)
        selected = registry.active()
        if not selected:
            print("No baseline selected. Absolute scores still work.")
        for name in registry.list():
            item = registry.get(name)
            c = item["card"]
            star = "*" if selected and name == selected["name"] else " "
            print(f"{star} {name}  {c['percent']}%  {c['metadata']['code']}  {c['rubric']}  {item['note']}")
        return 0
    if args.action == "review":
        results = [review(recorded_source(args.home, args.result), read(args.defects), args.reviewer)]
    elif args.action == "compare":
        results = [recorded_source(args.home, name) for name in args.results]
    else:
        proof = Evidence(args.directory, original=digest(bytes_of(args.input)), submission=args.input)
        if proof.root_error:
            raise ValueError("Select an instrumented synthetic SmartBox expense and original input from that run.")
        info = dict(code=proof.code, mode="import", provider=key(args.provider), model=clean(args.model, 140),
                    prompt=digest(bytes_of(args.prompt)), support=args.support, note="Operator-supplied provenance")
        info["metrics"] = aggregate(load_tasks(args.metrics) + step_tasks(proof),
                                    origin="operator" if args.metrics else "unavailable", whole=False)
        results = [card(info, proof, optional_review(proof, args.skills))]
    render(args, results, args.home / "reports" / (args.action + "-" + label_time()))
    return 0


if __name__ == "__main__":
    for stream in (sys.stdout, sys.stderr):
        if hasattr(stream, "reconfigure"):
            stream.reconfigure(errors="replace")
    try:
        sys.exit(entry())
    except (OSError, ValueError, KeyError, TypeError, subprocess.SubprocessError) as exc:
        print("Benchmark stopped.", str(exc), file=sys.stderr)
        sys.exit(1)
