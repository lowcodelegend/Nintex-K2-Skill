"""Run immutable, independently authored native projects in a single-use local namespace."""
from datetime import date
import json
import re
import subprocess
import time

from accounts import render,publish
from author import verify,check_inputs
from journey import run as journey
from logic import Project
from measure import since
from observer import sessions,ObserverError
from validate import assemble,materialize,validate,sanitized
from work import HERE, ARTIFACTS, contents, digest, fingerprint, files, inventory, now, plain, read, write


def script_id():
    names=("live.py","live.ps1","observe.ps1","journey.py","runtime.cjs","observer.py","safety.py","accounts.py")
    return fingerprint({n:digest(contents(HERE/n).replace(b"\r\n",b"\n")) for n in names})


def identities(path):
    data=read(path)
    if (set(data)!={"owner","peer","engine"} or
            any(not isinstance(v,str) or not re.fullmatch(r"[^:\s]+:[^:\r\n]{1,220}",v) for v in data.values())
            or len({s.casefold() for s in data.values()})<3):
        raise ValueError("Provide exactly three distinct qualified names in the private actors file.")
    return fingerprint(data)


def assets(folder):
    return {n:digest(contents(plain(folder/n),32*1024*1024)) for n in sorted(item.name for item in folder.iterdir())
            if n!="evidence" and not n.startswith("cleanup-policy.json")}


def check_bound(folder,docs):
    """Only the deployment profile and the Runtime host may differ from the source."""
    trial=read(folder/"trial.json")
    url=trial["runtime"]
    for file in ARTIFACTS:
        doc=read(folder/file)
        original=docs[file].copy()
        if file in ("forms.json","data.json","workflow.json"):
            doc.pop("k2")
            original.pop("k2",None)
        if file in ("forms.json","solution.json"):
            actual=doc["verification"].pop("runtimeBaseUrl")
            if actual!=url:
                raise ValueError("Runtime binding changed.")
            if "verification" in original:
                original["verification"]=dict(original["verification"])
                original["verification"].pop("runtimeBaseUrl",None)
            elif not doc["verification"]:
                doc.pop("verification")
        if file=="workflow.json":
            for step in doc["workflow"]["smartBoxFlow"]["steps"]:
                if "task" in step:
                    task=step["task"]
                    if not task["formUrl"].startswith(url+"/Form/"):
                        raise ValueError("Unexpected task binding.")
                    task["formUrl"]="https://localhost/Runtime"+task["formUrl"][len(url):]
        if doc!=original:
            raise ValueError("Additional change during binding in "+file)


def run_sdk(operation,folder,skills,environment,accounts):
    if operation not in ("Plan","Deploy","Snapshot","Retire"):
        raise ValueError("Unexpected operation.")
    args=["pwsh","-NoProfile","-NonInteractive","-File",str(HERE/"live.ps1"),"-Operation",operation,
          "-Directory",str(folder),"-Skills",str(skills),"-EnvironmentName",environment,"-Accounts",str(accounts)]
    if operation!="Plan":
        args.append("-Confirm")
    print(f"{folder.name}  {operation}",flush=True)
    start=time.monotonic()
    receipt=dict(started=now(),operation=operation)
    # Never interrupt an uncertain mutation with an arbitrary process timeout.
    p=subprocess.run(args,capture_output=True,stdin=subprocess.DEVNULL)
    receipt.update(exit=p.returncode,seconds=since(start),finished=now())
    if p.returncode:
        failed=sorted((folder/"evidence").glob("*.failed.json"),key=lambda f:f.stat().st_mtime)
        receipt["stage"]=read(failed[-1])["action"] if failed else "preflight"
        # The native wrappers pass the specific CLI error through stdout, then emit
        # a generic exit code on stderr. Retain only diagnostic lines from stdout.
        detail=[s.strip() for s in p.stdout.decode("utf-8",errors="replace").splitlines()
                if s.strip().startswith(("ERROR:","FAILED:"))]
        detail.extend(p.stderr.decode("utf-8",errors="replace").splitlines())
        # Keep diagnostics local. Do not pass host metadata or SDK output back to any model.
        omit=re.compile(r"(?i)https?://|[a-z]+:[^\s]+[@\\]|password|token|principal|credential|user(name)?|login|identity:|^at ")
        safe=[sanitized(s)[:220] for s in detail if s.strip() and not omit.search(s)][:4]
        receipt["diagnostics"]=safe
        print("  Stopped at "+receipt["stage"]+". Inspect the project before cleanup.",flush=True)
        for line in safe:
            if line.startswith(("ERROR:","FAILED:")):
                print("  "+line,flush=True)
    name=operation.lower()
    index=len(list(folder.parent.glob(name+"-*.json")))+1
    write(folder.parent/f"{name}-{index}.json",receipt)
    return p.returncode==0


def context(base,skills,environment,accounts,*,retiring=False):
    run,result,turns=verify(base)
    if not result["accepted"] or (base/"calibration.json").exists():
        raise ValueError("Use a fresh accepted, unmodified project. Calibration results are excluded.")
    if not re.fullmatch("[A-Za-z0-9_-]{2,60}",environment):
        raise ValueError("Use a local environment profile name.")
    check_inputs(base,skills,check_protocol=not retiring)
    raw=files(base/"source")
    docs,errors=assemble(raw)
    if errors:
        raise ValueError("The project cannot be assembled.")
    if not retiring and validate(raw,run["code"],"delivery",skills):
        raise ValueError("The project failed final CLI validation. Preserve it for diagnosis.")
    binding=dict(code=run["code"],suite=run["tools"],source=fingerprint(result["source"]),profile=environment,
                 actors=identities(accounts))
    return docs,binding


def publish_local(folder,docs):
    """Run the authored mappings only against actual completed K2 versions. No network or K2 writes."""
    ev=folder/"evidence"
    start=time.monotonic()
    report=dict(code=folder.name,exports=[],skipped=[],failed=[],utc=now(),action="accounting")
    target=ev/"exports"
    target.mkdir()
    p=Project(docs,folder.name)
    state=read(ev/"state.json")["tables"]
    instances={x["number"]:x for x in read(ev/"history.json")["instances"]}
    cfg=docs["accounting.json"]
    def rows(kind):
        return [p.unpack(kind,row) for row in state[p.obj(kind)]]
    try:
        claims=rows("claim")
        details=rows("snapshot")
        for r in rows("review"):
            i=instances.get(int(r["process"]))
            if not i or i["state"]!="Completed" or not i["completed"] or not i["decisions"] or i["decisions"][-1]["action"]!="Approve":
                report["skipped"].append(r["claim"])
                continue
            try:
                c=next(c for c in claims if c["id"]==r["claim"])
                doc=render(cfg,r,details,date.fromisoformat(i["completed"]),c["costCentre"])
                if not doc:
                    report["failed"].append(r["claim"])
                    continue
                fault=False
                try:
                    publish(target,doc,interrupt=True)
                except InterruptedError:
                    fault=True
                first=publish(target,doc)
                second=publish(target,doc)
                conflict=False
                try:
                    publish(target,(doc[0],doc[1]+b"!"))
                except ValueError:
                    conflict=True
                report["exports"].append(dict(claim=r["claim"],version=r["version"],process=r["process"],
                    injected=fault,first=first,again=second,conflict=conflict))
            except (ValueError,KeyError,TypeError,StopIteration,ArithmeticError):
                report["failed"].append(r.get("claim"))
    except (ValueError,KeyError,TypeError,StopIteration,ArithmeticError):
        report["failed"].append("mapping")
    report["seconds"]=since(start)
    report["status"]="failed" if report["failed"] else "ok"
    write(ev/"accounting.json",report)


def launch(base,skills,environment,accounts,*,plan=False,saved=False,confirm=False):
    if not plan and not confirm:
        raise ValueError("Live deployment requires --confirm.")
    docs,binding=context(base,skills,environment,accounts)
    folder=base/("preview" if plan else "live")/base.name
    folder.parent.mkdir(exist_ok=False)
    write(folder.parent/"binding.json",dict(**binding,runner=script_id(),started=now()))
    materialize(folder,docs)
    ok=run_sdk("Plan" if plan else "Deploy",folder,skills,environment,accounts)
    write(folder.parent/"assets.json",assets(folder))
    if (folder/"trial.json").exists():
        check_bound(folder,docs)
    if not ok or plan:
        return ok
    return exercise(base,skills,environment,accounts,saved=saved,confirm=confirm)


def validated(base,skills,environment,accounts,retiring):
    docs,binding=context(base,skills,environment,accounts,retiring=retiring)
    folder=plain(plain(base/"live")/base.name)
    before=read(folder.parent/"binding.json")
    if (any(before[k]!=v for k,v in binding.items()) or read(folder.parent/"assets.json")!=assets(folder)
            or not retiring and before["runner"]!=script_id()):
        raise ValueError("Different accounts, source, profile, project inventory or runner.")
    check_bound(folder,docs)
    return folder,docs


def exercise(base,skills,environment,accounts,*,saved=False,confirm=False):
    if not confirm:
        raise ValueError("Runtime interaction requires --confirm.")
    folder,docs=validated(base,skills,environment,accounts,False)
    ev=folder/"evidence"
    if (not (ev/"read-ui.ok.json").exists() or (ev/"scenario.json").exists() or
            (ev/"retire-release.ok.json").exists()):
        raise ValueError("Run the browser journey only once after verified deployment, before cleanup.")
    sessions(skills,folder,saved)
    started=time.monotonic()
    status="completed"
    try:
        journey(folder,skills,environment,accounts,docs,saved)
    except ObserverError as exc:
        status="interrupted"
        print("  Observer interruption. "+str(exc),flush=True)
    finally:
        write(folder.parent/"browser.json",dict(status=status,seconds=since(started),finished=now()))
    if not run_sdk("Snapshot",folder,skills,environment,accounts):
        return False
    publish_local(folder,docs)
    seal(folder)
    return status=="completed"


def seal(folder):
    write(folder.parent/"capture.json",dict(code=folder.name,binding=digest(contents(folder.parent/"binding.json")),
          assets=fingerprint(read(folder.parent/"assets.json")),evidence=inventory(folder/"evidence"),finished=now()))


def captured(base):
    results=base/"live"
    if not results.exists():
        return None
    folder=plain(plain(results)/base.name)
    if not (results/"capture.json").exists():
        return None
    record=read(results/"capture.json")
    current=inventory(folder/"evidence")
    if (record["code"]!=base.name or record["binding"]!=digest(contents(results/"binding.json")) or
            record["assets"]!=fingerprint(read(results/"assets.json")) or
            any(current.get(n)!=h for n,h in record["evidence"].items()) or
            any(not n.startswith(("retire-","check-")) for n in current.keys()-record["evidence"].keys())):
        raise ValueError("Live evidence or project binding changed.")
    return folder


def retire(base,skills,environment,accounts,*,confirm=False):
    if not confirm:
        raise ValueError("Removal of the fresh project requires --confirm.")
    folder,docs=validated(base,skills,environment,accounts,True)
    ev=folder/"evidence"
    if (ev/"retire-release.ok.json").exists():
        raise ValueError("Already retired.")
    if not (ev/"reserve.ok.json").exists():
        raise ValueError("There is no successful reservation. Inspect partial progress first.")
    if not captured(base):
        if (ev/"reporting.ok.json").exists() and not (ev/"observe.ok.json").exists():
            if not run_sdk("Snapshot",folder,skills,environment,accounts):
                return False
        seal(folder)
    ok=run_sdk("Retire",folder,skills,environment,accounts)
    if ok:
        if not (ev/"retire-release.ok.json").exists():
            raise ValueError("Missing live availability check.")
        write(folder.parent/"retirement.json",dict(finished=now(),code=folder.name,verified=True,
                     receipts={k:v for k,v in inventory(ev).items() if k.startswith("retire-")}))
    return ok
