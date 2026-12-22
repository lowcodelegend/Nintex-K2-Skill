"""Expense claims. One project brief, four native authoring tasks and 50 independent checks."""
import argparse
from contextlib import contextmanager
import tempfile
from datetime import datetime,timezone
from pathlib import Path
import subprocess
import sys

sys.dont_write_bytecode=True
sys.path.insert(0,str(Path(__file__).resolve().parent/"runner"))

import author
import handoff
import live
import report
from observer import ObserverError
from setup_opencode import MODELS,PREFERENCES,CONTEXT,OUTPUT,preferences
from warm_model import warm
from work import HOME, code_for, private, read, write


def parser():
    p=argparse.ArgumentParser(description=__doc__)
    p.add_argument("--home",type=Path,default=HOME,help="Private results directory outside this repository")
    p.add_argument("--skills",type=Path,default=Path.home()/".codex"/"skills",help="Installed K2 skills root")
    sub=p.add_subparsers(dest="cmd",required=True)
    def project(name,help):
        x=sub.add_parser(name,help=help)
        x.add_argument("code",type=code_for,help="Distinct three or four letter uppercase project code")
        return x
    def operator(x,plan=False):
        x.add_argument("--environment",help="Validated local K2 profile name")
        x.add_argument("--accounts",type=Path,help="Private JSON with owner, peer and engine FQNs")
        if not plan:
            x.add_argument("--confirm",action="store_true",help="Allow the explicit changes requested in this command")
            x.add_argument("--saved",action="store_true",help="Allow approved dedicated Edge sign-in helper")
    def options(x):
        x.add_argument("--model",help="Exact CLI model ID")
        x.add_argument("--effort",help="Requested reasoning effort. Defaults to medium for Codex and high for OpenCode.")
        x.add_argument("--timeout",type=int,default=7200,help="All authoring tasks and validator rounds combined, in seconds")
        x.add_argument("--corrections",type=int,choices=(0,1,2),default=2,help="Maximum feedback rounds per task")
    sub.add_parser("models",help="Show the available local profiles and requested settings")
    run=project("run","Start a fresh coding-agent build")
    options(run)
    run.add_argument("--provider",choices=("codex","opencode"),default="codex")
    run.add_argument("--schema-lookup",action="store_true",help="Use read-only field lookup as the sole CLI schema source for this build")
    run.add_argument("--origin",help="Trusted HTTPS origin of the LM Studio server")
    run.add_argument("--live",action="store_true",help="Also deploy and exercise this accepted submission")
    run.add_argument("--retire",action="store_true",help="Remove the deployment after collecting evidence")
    operator(run)
    options(project("prepare","Issue a fresh task packet for a file-based model"))
    submit=project("submit","Check the current handoff, issue a correction or progress to the next task")
    submit.add_argument("--seconds",type=float,required=True,help="Time spent on this agent attempt")
    submit.add_argument("--usage",type=Path,help="JSON with just this attempt's reported token counts")
    operator(project("plan","Validate and perform a read-only preview against K2"),plan=True)
    test=project("test","Deploy a fresh accepted project and exercise it as both accounts")
    operator(test)
    test.add_argument("--retire",action="store_true",help="Clean up after collecting evidence")
    operator(project("exercise","Start the browser journey after a preflight interruption, before any UI writes"))
    operator(project("retire","Remove a reserved fresh project and verify release of its namespace"))
    score=project("score","Inspect a run without touching a server")
    score.add_argument("--details",action="store_true",help="Show all check results")
    compare=sub.add_parser("report",help="Write an offline HTML, JSON and CSV comparison")
    compare.add_argument("codes",type=code_for,nargs="+")
    compare.add_argument("--output",type=Path,help="A new private directory")
    compare.add_argument("--without-baseline",action="store_true")
    base=project("baseline","Append a verified reference capture without overwriting history")
    base.add_argument("--replace",action="store_true")
    return p


@contextmanager
def client_workspace(provider):
    """Use one spelling of the temporary Windows root for OpenCode's confined file tools."""
    original=tempfile.tempdir
    try:
        if provider=="opencode":
            # An 8.3 directory name makes the agent's absolute write path appear external,
            # even though a relative path resolves to the same file. Keep out/* as the only grant.
            tempfile.tempdir=str(Path(tempfile.gettempdir()).resolve(strict=True))
        yield
    finally:
        tempfile.tempdir=original


def require_native_suite(skills):
    """Reject an older installation before warming a GPU or starting a paid model."""
    needed=("k2-builder/scripts/Resolve-K2ProjectQueries.ps1","k2-builder/scripts/Test-K2ManifestSchema.ps1",
            "k2-builder/scripts/manifest-contracts.ps1","k2-builder/assets/schemas/k2build.schema.json",
            "k2-builder/assets/schemas/queries.schema.json","k2-builder/assets/schemas/data-access.schema.json",
            "k2-smartbox-smartobjects/assets/schemas/k2smartbox.schema.json",
            "k2-smartforms/assets/schemas/k2forms.schema.json","k2-workflows/assets/schemas/k2wf.schema.json",
            "k2-builder/references/smartbox-methods.md",
            "k2-workflows/references/smartbox-flow.md",
            "k2-smartforms/references/smartbox-panels.md",
            "k2-smartbox-smartobjects/references/project-queries.md")
    missing=[path for path in needed if not (skills/path).is_file()]
    if missing:
        raise ValueError("Install the independent SmartBox tools from suite 1.13 or later, or pass "
                         "--skills PATH before the command. Missing "+", ".join(missing)+".")
    from work import toolchain
    toolchain(skills)


def main(argv=None):
    p=parser()
    a=p.parse_args(argv)
    if a.cmd=="models":
        for key,value in MODELS.items():
            print(value,"  ",key,"  ",PREFERENCES[key])
        print("Client context",CONTEXT,"  Maximum output",OUTPUT)
        return 0
    home=private(a.home)
    skills=a.skills.absolute()
    if a.cmd in ("run","prepare"):
        require_native_suite(skills)
    if a.cmd=="report":
        rows,reference=report.compare(home,a.codes,not a.without_baseline)
        for r in rows:
            report.summary(r)
        default=home/"reports"/datetime.now(timezone.utc).strftime("%Y%m%d-%H%M%S")
        print(report.write_report(a.output or default,rows,reference))
        return 0
    base=home/"runs"/a.code
    if a.cmd=="score":
        r=report.score(base)
        report.summary(r)
        if a.details:
            for key,v in r["results"].items():
                print(key,v["status"],v["reason"])
        return 0
    if a.cmd=="baseline":
        print(report.baseline(home,a.code,replace=a.replace))
        return 0
    if a.cmd=="prepare":
        if not a.model:
            p.error("--model is required for a manual handoff")
        handoff.prepare(home,a.code,skills,a.model,a.effort or "unspecified",a.corrections,a.timeout)
        return 0
    if a.cmd=="submit":
        handoff.submit(base,skills,a.seconds,read(a.usage) if a.usage else None)
        if (base/"authored.json").exists():
            report.summary(report.score(base))
        return 0
    operator_run=a.cmd!="run" or a.live
    if not operator_run and (a.retire or a.confirm or a.saved or a.accounts or a.environment):
        p.error("Add --live to authorize deployment or omit the server options.")
    if operator_run:
        if not a.environment or not a.accounts:
            p.error("--environment and --accounts are required for local K2")
        if a.cmd!="plan" and not a.confirm:
            p.error("Add --confirm to authorize this operation on the developer VM.")
        users=a.accounts.absolute()
        live.identities(users)
        args=(base,skills,a.environment,users)
        if a.cmd=="plan":
            return 0 if live.launch(*args,plan=True) else 1
        if a.cmd=="retire":
            return 0 if live.retire(*args,confirm=True) else 1
        if a.cmd=="exercise":
            return 0 if live.exercise(*args,saved=a.saved,confirm=True) else 1
    if a.cmd=="run":
        if base.exists():
            p.error("Choose a new code. Evidence is never overwritten.")
        warmup=None
        if a.provider=="opencode":
            if not a.origin or a.model not in MODELS:
                p.error("For OpenCode supply --origin and a configured --model. Use 'models' for exact IDs.")
            preferences(a.model,a.effort)
            warmup=warm(a.origin,a.model,lambda fraction:print(f"Loading {fraction:g}%",flush=True))
            print("Warm-up",warmup["warmupSeconds"],"seconds. Active context",warmup["settings"]["context_length"])
        elif a.origin:
            p.error("--origin is reserved for OpenCode")
        with client_workspace(a.provider):
            author.build(home,a.code,skills,a.provider,a.model or "gpt-6.3-astra",a.corrections,a.timeout,
                         a.effort,a.origin,schema_lookup=a.schema_lookup)
        if warmup:
            write(base/"warmup.json",warmup)
        if not a.live or not read(base/"authored.json")["accepted"]:
            report.summary(report.score(base))
            return 0 if read(base/"authored.json")["accepted"] else 2
    ok=live.launch(*args,saved=a.saved,confirm=True)
    if a.retire and (base/"live"/a.code/"evidence"/"reserve.ok.json").exists():
        ok=live.retire(*args,confirm=True) and ok
    report.summary(report.score(base))
    return 0 if ok else 1


if __name__=="__main__":
    try:
        sys.exit(main())
    except (ValueError,OSError,RuntimeError,ObserverError,subprocess.SubprocessError) as exc:
        sys.exit("Stopped. "+str(exc))
