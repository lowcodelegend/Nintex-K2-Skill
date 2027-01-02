"""Check every skill with NVIDIA SkillEvaluator. No skill text is sent to a language model.

  python build/evaluate-skills.py FOLDER_WITH_SKILLS [--json result.json]

Exit code 0: nothing new to fix. 1: a problem. 3: SkillEvaluator is not installed.
Findings that a person has read and accepted, with the reason, are in nvidia-reviewed.json.
"""
import argparse, concurrent.futures, fnmatch, json, os, pathlib, shutil, subprocess, sys, tempfile

HERE = pathlib.Path(__file__).resolve().parent
INSTALL = "python -m pip install skillevaluator=={}"


def accepted(finding, rules):
    """The reason this finding was accepted, or None. Both the check and the file must match."""
    file = str(finding.get("file_path") or "").replace("\\", "/")
    name = str(finding.get("check_name") or "")
    for rule in rules:
        check = rule["check"]
        same = name.startswith(check[:-1]) if check.endswith("*") else name == check
        if same and fnmatch.fnmatchcase(file, rule["file"]):
            return rule["reason"]
    return None


def judge(report, rules, minimum):
    """Problems, accepted serious findings and the quality score of one SkillEvaluator report."""
    problems, known = [], 0
    for result in report["results"]:
        findings = result.get("findings") or []
        serious = [f for f in findings if f.get("severity") in ("high", "critical")]
        for f in serious:
            if accepted(f, rules):
                known += 1
            else:
                problems.append("{}: {} in {}".format(f.get("check_name"), " ".join(str(f.get("message")).split())[:160], f.get("file_path")))
        if result.get("status") == "failed" and not serious:
            problems.append("{} failed without naming a finding.".format(result.get("validator")))
    summary = report.get("quality_summary") or []
    score = summary[0]["overall_score"] if summary else None
    if score is None:
        problems.append("No quality score was reported.")
    elif score < minimum:
        problems.append("Quality score {} is below {}.".format(score, minimum))
    return problems, known, score


def run(tool, skill, rules, minimum):
    with tempfile.TemporaryDirectory(prefix="k2-eval-") as out:
        # Gitleaks is a separate program, so the secrets check is left out. PII and security checks stay on.
        done = subprocess.run([tool, "tier1", str(skill), "--no-llm", "--skip", "code-integrity", "-r", "json", "-o", out],
                              capture_output=True, text=True, encoding="utf-8", errors="replace",
                              env={**os.environ, "PYTHONIOENCODING": "utf-8"}, timeout=900)
        reports = list(pathlib.Path(out).rglob("*.json"))
        if len(reports) != 1:
            return {"skill": skill.name, "problems": ["SkillEvaluator wrote no report: " + (done.stderr or done.stdout)[-300:]]}
        report = json.loads(reports[0].read_text(encoding="utf-8"))
    problems, known, score = judge(report, rules, minimum)
    return {"skill": skill.name, "score": score, "reviewed": known, "partial": report.get("incomplete_scans") or [], "problems": problems}


def main():
    p = argparse.ArgumentParser(description="Check every skill with NVIDIA SkillEvaluator.")
    p.add_argument("folder", type=pathlib.Path)
    p.add_argument("--json", type=pathlib.Path)
    a = p.parse_args()
    policy = json.loads((HERE / "nvidia-reviewed.json").read_text(encoding="utf-8"))
    wanted = policy["evaluator"]
    tool = shutil.which("skillevaluator")
    if not tool:
        print("NVIDIA SkillEvaluator is not installed. Install it with: " + INSTALL.format(wanted))
        return 3
    version = subprocess.run([tool, "--version"], capture_output=True, text=True).stdout
    if wanted not in version.split() and not version.strip().endswith(wanted):
        print("This check needs SkillEvaluator {}, found: {}. Install it with: {}".format(wanted, version.strip(), INSTALL.format(wanted)))
        return 1
    skills = sorted(d for d in a.folder.iterdir() if (d / "SKILL.md").is_file())
    if not skills:
        print("No skills found in this folder.")
        return 1
    with concurrent.futures.ThreadPoolExecutor(4) as pool:
        rows = list(pool.map(lambda s: run(tool, s, policy["reviewed"], policy["minimumQuality"]), skills))
    for r in rows:
        print("{:30} quality {:>5}  reviewed {:>2}  {}".format(r["skill"], r.get("score") or "-", r.get("reviewed", 0), "PROBLEM" if r["problems"] else "ok"))
        for text in r["problems"]:
            print("    " + text)
    bad = any(r["problems"] for r in rows)
    if a.json:
        a.json.write_text(json.dumps({"tool": "NVIDIA SkillEvaluator", "version": wanted, "passed": not bad, "skills": rows}, indent=2) + "\n", encoding="utf-8")
    if any(r.get("partial") for r in rows):
        print("Note: the security scan can read PowerShell and compiled files only in part.")
    return 1 if bad else 0


if __name__ == "__main__":
    sys.exit(main())
