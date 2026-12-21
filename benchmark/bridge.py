"""Trusted bridge from recorded JSON to the existing K2 application and verification tools."""
import os
import time
import shutil
import subprocess
from pathlib import Path

from agent import HERE, utc
from evidence import plain, digest, bytes_of, strict_json, Broken, Missing, STEPS
from measure import since
from rubric import assess, VERSION
from scoring import summarize, source_id


def monitor(cmd, log, code, timing):
    # The existing K2 runner emits a start line and a completion receipt for each step.
    # A failure has no completion receipt. Only then use time from the last start line through process exit.
    starts = {f"Running {code} {phase} {step}".encode(): f"{phase}.{step}" for phase, step in STEPS}
    last = None
    with subprocess.Popen(cmd, stdin=subprocess.DEVNULL, stdout=subprocess.PIPE, stderr=subprocess.STDOUT) as proc:
        for line in proc.stdout:
            label = starts.get(line.strip())
            if label:
                last = (label, time.monotonic())
            log.write(line)
        status = proc.wait()
    if status and last:
        timing.update(task=last[0], seconds=since(last[1]))
    return status == 0


def run_tool(step, skills, *, log=None, directory=None, inputs=None, live=None, confirm=False, saved=False,
             timing=None):
    exe = shutil.which("pwsh")
    if not exe:
        raise ValueError("Install PowerShell 7.2+ on the K2 development host.")
    cmd = [exe, "-NoLogo", "-NonInteractive", "-NoProfile", "-File", str(HERE / "runner.ps1"),
           "-Step", step, "-SkillsRoot", str(plain(skills))]
    if directory is not None:
        cmd.extend(["-Directory", str(directory)])
    if inputs is not None:
        for k in ("Code", "Revision", "InputHash", "Brief"):
            if k in inputs:
                cmd.extend(["-" + k, str(inputs[k])])
    if live:
        cmd.extend(["-EnvironmentName", live[0], "-Accounts", str(live[1])])
    if confirm:
        cmd.append("-Confirm")
    if saved:
        cmd.append("-UseSavedSignIn")
    if log is not None:
        # A write may have committed before an error. No timeout, retry or invocation of candidate commands.
        with log.open("xb") as output:
            if step == "Apply" and timing is not None:
                return monitor(cmd, output, inputs["Code"], timing)
            result = subprocess.run(cmd, stdin=subprocess.DEVNULL, stdout=output, stderr=subprocess.STDOUT)
        return result.returncode == 0
    result = subprocess.run(cmd, stdin=subprocess.DEVNULL, capture_output=True, timeout=180)
    if result.returncode:
        raise ValueError(f"The installed K2 {step} check failed. Check the selected skills and release.")
    return strict_json(result.stdout.decode("utf-8-sig"))


def release_info(skills):
    build = run_tool("Release", skills)
    if build["mode"] != "release" or tuple(map(int, build["suite"].split("."))) < (1, 12, 0):
        raise ValueError("Use installed K2 suite 1.12.0 or newer for a new application.")
    return build


def inventory(root):
    # Keep the evidence snapshot outside the candidate project. It detects accidental later edits.
    manifest = {}
    base = plain(root)
    for folder, dirs, names in os.walk(base, followlinks=False):
        for child in dirs:
            plain(Path(folder) / child)
        for name in names:
            if not name.endswith((".json", ".csv", ".zip", ".css", ".js", ".log", ".png")):
                continue
            path = plain(Path(folder) / name)
            manifest[path.relative_to(base).as_posix()] = digest(bytes_of(path, 64*1024**2))
    return dict(sorted(manifest.items()))


def optional_review(evidence, skills):
    if evidence.root_error or evidence.opened or not (evidence.path / "qualification.json").is_file():
        return {"status": "incomplete"}
    try:
        gate = run_tool("Verify", skills, inputs={"Code": evidence.code}, directory=evidence.path)
        if gate["revision"] != evidence.revision or gate["code"] != evidence.code:
            raise ValueError("Original release differs.")
        return {"status": "passed", "local": gate["local"], "simulated": gate["simulated"]}
    except (OSError, ValueError, KeyError, TypeError, subprocess.SubprocessError):
        return {"status": "rejected"}


def card(metadata, evidence, gate, issues=(), *, unscored=False, blocked=False):
    evidence.gate = gate
    rows = assess(evidence)
    issues = list(issues) + evidence.issues
    if evidence.root_error and not (blocked or unscored):
        issues.append(str(evidence.root_error))
    if gate["status"] == "rejected":
        issues.append("Independent receipt validation failed. Check the installed release and saved evidence.")
    if evidence.opened:
        issues.append("Last incomplete operation was " + " ".join(evidence.opened) + ".")
    if blocked:
        issues.append("No deployment took place. A valid synthetic submission is required.")
    if evidence.opened == ("native", "Test"):
        try:
            browser = evidence.obj("evidence/journey.json")
            if browser.get("complete") is False and browser.get("stoppedAt"):
                issues.append("First browser interruption at " + str(browser["stoppedAt"])[:140] + ".")
        except (Missing, Broken, AttributeError):
            pass
    meta = dict(metadata)
    meta.update(suite=evidence.suite or meta.get("suite"), revision=evidence.revision or meta.get("revision"))
    return summarize(dict(schema=1, rubric=VERSION, gradingId=source_id(), created=utc(), metadata=meta,
                          validation=gate, issues=issues, checks=rows), no_result=unscored, blocked=blocked)
