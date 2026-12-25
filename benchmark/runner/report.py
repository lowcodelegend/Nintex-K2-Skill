"""Regrade archived outputs locally. Never run the model, deploy or synthesize missing evidence."""
from datetime import datetime
import csv
import html
import json
from pathlib import Path
import re

import author
from checks import charter,implementation
from live import assets,captured,script_id
from measure import task,aggregate,usage_summary,tokens
from outcomes import application
from validate import assemble
from work import HERE, TASKS, contents, digest, files, fingerprint, inventory, now, plain, private, read, write

VERSION="expense-claims-2"


def web_statement(t):
    """Compare the closing statement with the recorded calls."""
    if t.get("kind")!="model" or t.get("webCalls") is None:
        return None
    if t.get("webClaim") is None:
        return "missing"
    return "accurate" if (t["webClaim"]=="yes")==(t["webCalls"]>0) else "false"


def grader_id():
    return fingerprint({n:digest(contents(HERE/n).replace(b"\r\n",b"\n")) for n in (
        "logic.py","checks.py","accounts.py","outcomes.py","report.py","measure.py")})


def verify_retirement(base):
    receipt=base/"live"/"retirement.json"
    if not receipt.is_file():
        return None
    info=read(receipt)
    actual={k:v for k,v in inventory(receipt.parent/base.name/"evidence").items() if k.startswith("retire-")}
    if (info["code"]!=base.name or info["verified"] is not True or actual!=info["receipts"] or
            "retire-release.ok.json" not in actual):
        raise ValueError("Retirement receipts changed.")
    return info


def elapsed(a,b):
    return round((datetime.fromisoformat(b)-datetime.fromisoformat(a)).total_seconds(),4)


def progress(base,run,turns,tasks):
    """Recheck only the files actually present after each completed turn. No synthetic first version."""
    previous={}
    cache={}
    for turn,t in zip(turns,[v for v in tasks if v["kind"]=="model"],strict=True):
        stage=turn["stage"]
        if (t["task"],t["attempt"])!=(stage,turn["attempt"]):
            raise ValueError("Attempt order changed.")
        if turn["status"] not in ("invalid","passed"):
            continue
        tag=fingerprint(turn["source"])
        if tag not in cache:
            path=base/f"{list(TASKS).index(stage)+1}-{stage}-{turn['attempt']}"/"files"
            checked,_=implementation(files(path),run["code"])
            cache[tag]={name for name,v in checked.items() if v["status"]=="pass"}
        passed=cache[tag]
        t["checkpoint"]=dict(authored=2*len(passed),passed=sorted(passed),
            gained=sorted(passed-previous[stage]) if stage in previous else [],
            lost=sorted(previous[stage]-passed) if stage in previous else [])
        previous[stage]=passed


def metrics(base,run,result,turns,folder,retired):
    rows=[task("runner","Prepare workspace",run["preparation"]),*author.rows_for(turns)]
    # Reconstruct derived counts from the per-attempt counters retained by both clients.
    for row in rows:
        if row["kind"]=="model":
            row["usage"]=tokens(row.get("usage",{}))
    finished=result["finished"]
    live_root=base/"live"
    if live_root.exists():
        events=[]
        for file in (live_root/base.name/"evidence").glob("*.json"):
            if file.name.endswith((".ok.json",".failed.json",".interrupted.json")) or file.name=="accounting.json":
                rec=read(file)
                if rec["code"]!=base.name:
                    raise ValueError("Timing record does not belong to this run.")
                events.append(rec)
        for r in sorted(events,key=lambda e:e["utc"]):
            rows.append(task("k2",r["action"],r["seconds"],"passed" if r["status"]=="ok" else "failed"))
        if folder:
            finished=read(live_root/"capture.json")["finished"]
        elif (live_root/"deploy-1.json").exists():
            finished=read(live_root/"deploy-1.json")["finished"]
        if retired:
            finished=retired["finished"]
    data=aggregate(rows,origin=run["provider"],wall=elapsed(run["started"],finished))
    data["authoringSeconds"]=result["elapsed"]
    # A timed-out request can have earlier completed steps but no final counter.
    # Distinguish the observed lower bound from a complete run total.
    data["partialUsage"]=any(t["kind"]=="model" and t["status"] in ("failed","timeout") for t in rows)
    if data["partialUsage"]:
        data["usage"]={key:None for key in data["usage"]}
    progress(base,run,turns,data["tasks"])
    def requests(items):
        peaks=[row.get("peakRequest",{}) for row in items]
        calls=[row.get("schemaCalls") for row in items]
        return {"peakInput":max((x["input_tokens"] for x in peaks if "input_tokens" in x),default=None),
                "peakReasoning":max((x["reasoning_output_tokens"] for x in peaks if "reasoning_output_tokens" in x),default=None),
                "schemaCalls":sum(calls) if calls and None not in calls else None}
    data.update(requests([row for row in data["tasks"] if row["kind"]=="model"]))
    data["byTask"]={}
    for name in TASKS:
        attempts=[x for x in data["tasks"] if x["kind"]=="model" and x["task"]==name]
        states=result["stages"][name]
        diagnostics=[t["errors"] for t in turns if t["stage"]==name]
        data["byTask"][name]=dict(tries=len(attempts),failed=sum(x["status"]!="passed" for x in attempts),
            diagnostics=diagnostics,first=states[0] if states else "unattempted",last=states[-1] if states else "unattempted",
            seconds=round(sum(x["seconds"] for x in attempts),4) if attempts else None,
            **usage_summary(attempts),**requests(attempts))
        if any(x["status"] in ("failed","timeout") for x in attempts):
            data["byTask"][name]["usage"]={key:None for key in data["usage"]}
    return data


def verify_assets(folder):
    # Some SDK checks read deployment IDs, role receipts and rights beside the
    # evidence folder. Compare the files as well as their sealed manifest.
    if assets(folder)!=read(folder.parent/"assets.json"):
        raise ValueError("Deployment records no longer match the captured asset inventory.")


def score(base):
    base=plain(private(base))
    run,result,turns=author.verify(base)
    if (base/"calibration.json").exists():
        raise ValueError("This retained calibration is excluded from the benchmark.")
    if run["rubric"]!=digest(contents(HERE.parent/"Checks.md").replace(b"\r\n",b"\n")):
        raise ValueError("The test definitions changed.")
    raw=files(base/"source")
    docs,parse_errors=assemble(raw)
    rubric=charter()
    results,issues=implementation(raw,run["code"])
    live=base/"live"
    folder=captured(base)
    retired=verify_retirement(base)
    if folder:
        verify_assets(folder)
        info=read(live/"binding.json")
        if not result["accepted"] or (info["source"],info["suite"],info["code"])!=(
                fingerprint(result["source"]),run["tools"],run["code"]):
            raise ValueError("The deployed work and accepted model output differ.")
    note="K2 was not run." if result["accepted"] else "No accepted native delivery. No Runtime evidence."
    results.update(application(folder,docs,base.name,note))
    if set(results)!=set(rubric):
        raise ValueError("Rubric mismatch.")
    failed=[k for k,v in results.items() if v["status"]=="broken"]
    unknown=[k for k,v in results.items() if v["status"]=="unverified"]
    blocked=[k for k,v in results.items() if rubric[k]["critical"] and v["status"]!="pass"]
    parts={g:sum(2 for k,v in results.items() if v["status"]=="pass" and rubric[k]["source"]==g)
           for g in ("implementation","application")}
    total=sum(parts.values())
    broker=read(live/"browser.json") if (live/"browser.json").exists() else {}
    interrupted=result["stop"] or broker.get("status")=="interrupted"
    # A model that finishes with invalid artifacts has a measured failure. Interrupted agents have no final grade.
    if interrupted:
        state="incomplete"
    elif not result["accepted"]:
        state="invalid delivery"
    elif not folder:
        state="awaiting deployment" if not live.exists() else "incomplete"
    elif not (folder/"evidence"/"browser-identities.ok.json").exists():
        state="deployment stopped"
    else:
        state="tested"
    certified=state=="tested" and not blocked and retired is not None
    stages=result["stages"]
    client=turns[0]["client"]["client"] if turns else run["provider"]
    successful=[k for k,v in stages.items() if v and v[0]=="passed"]
    captured_runner=read(live/"binding.json")["runner"] if live.exists() else script_id()
    profile={k:run[k] for k in ("code","model","provider","effort","profile","suite","revision","development",
                      "prompt","packet","tools","protocol","version","timeout","corrections","started")}
    profile.update(client=client,schemaLookup=run.get("schemaLookup",False))
    # These identifiers describe the conditions, not who wrote the solution.
    same=fingerprint(dict(benchmark=VERSION,grader=grader_id(),runner=captured_runner,protocol=run["version"],
        skills=run["tools"],packet=run["packet"],corrections=run["corrections"],timeout=run["timeout"],
        schemaLookup=profile["schemaLookup"]))
    timer=metrics(base,run,result,turns,folder,retired)
    return dict(version=VERSION,group=same,grader=grader_id(),runner=captured_runner,profile=profile,points=parts,
       score=total if state not in ("incomplete","awaiting deployment") else None,earned=total,state=state,
       stop=result["stop"] or ("observer interrupted" if interrupted else None),cliAccepted=result["accepted"],
       retired=bool(retired),firstPass=successful,verified=certified,blocked=blocked,failed=failed,unknown=unknown,
       results=results,metrics=timer,parse=issues,authored=digest(contents(base/"authored.json")),
       capture=digest(contents(live/"capture.json")) if folder else None,
       warmup=read(base/"warmup.json") if (base/"warmup.json").is_file() else None)


def baseline(home,code,*,replace=False):
    """Archive real run snapshots, including failures. A comparison anchor is not a perfect answer."""
    reference=score(home/"runs"/code)
    if reference["state"]!="tested" or not reference["retired"] or reference["profile"]["provider"]=="file":
        raise ValueError("A baseline requires an agent capture, a real two-user test and verified cleanup.")
    path=home/"baselines"
    path.mkdir(exist_ok=True)
    existing=sorted(path.glob("*.json"))
    if existing and not replace:
        raise ValueError("A baseline exists. Use --replace to append a new calibration without deleting previous scores.")
    if existing and read(existing[-1])["report"]==reference:
        raise ValueError("That baseline is already current.")
    target=path/f"{len(existing)+1:04d}-{code}.json"
    write(target,dict(created=now(),id=fingerprint(reference),report=reference))
    return target


def latest(home):
    path=home/"baselines"
    rows=sorted(path.glob("*.json"))
    if rows:
        record=read(rows[-1])
        if fingerprint(record["report"])!=record["id"]:
            raise ValueError("Baseline changed.")
        return record["report"]
    return None


def compare(home,codes,use_baseline=True):
    if not codes:
        raise ValueError("Name one or more run codes.")
    rows=[score(home/"runs"/code) for code in dict.fromkeys(codes)]
    base=latest(home) if use_baseline else None
    if base and base["group"]!=rows[0]["group"]:
        raise ValueError("Baseline and runs use different benchmark or skill versions. Use --without-baseline or recalibrate.")
    if base and base["profile"]["code"] not in codes:
        rows.insert(0,base)
    if len({r["group"] for r in rows})!=1:
        raise ValueError("Inconsistent prompt, packet, grader, Runtime runner, toolchain, time or correction settings.")
    if any(r["profile"]["provider"]=="file" for r in rows) and len({r["profile"]["provider"] for r in rows})>1:
        raise ValueError("Keep self-reported manual effort separate from automatically metered comparisons.")
    return rows,base

def sheet(path,names,rows):
    def safe(v):
        if isinstance(v,str) and v.lstrip().startswith(("=","-","+","@")):
            return "'"+v
        return v
    with path.open("x",encoding="utf-8-sig",newline="") as f:
        w=csv.writer(f)
        w.writerow(names)
        for row in rows:
            w.writerow([safe(x) for x in row])


def write_report(directory,rows,baseline=None):
    """Create a portable, offline comparison. Do not include usernames, raw SDK output or task links."""
    directory=private(directory)
    directory.mkdir(parents=True,exist_ok=False)
    rubric=charter()
    base=baseline["profile"]["code"] if baseline else None
    data=dict(created=now(),version=VERSION,baseline=base,checks=rubric,runs=rows)
    write(directory/"results.json",data)
    runs,checks,tasks,stages=[],[],[],[]
    cols=["input_tokens","cached_input_tokens","uncached_input_tokens","output_tokens","reasoning_output_tokens","total_tokens"]
    counted=["observed_"+c for c in cols]
    def cost(bucket):
        return [bucket[tag][c] for tag in ("usage","observed") for c in cols]
    for r in rows:
        p=r["profile"]
        m=r["metrics"]
        key=p["code"]
        runs.append([key,p["model"],p["provider"],p["client"],p["effort"],r["state"],r["score"],
          r["points"]["implementation"],r["points"]["application"],len(r["firstPass"]),r["cliAccepted"],r["verified"],
          r["retired"],len(r["failed"]),len(r["unknown"]),m["modelSeconds"],m["authoringSeconds"],m["k2Seconds"],m["wallSeconds"],
          m["activeSeconds"],m["modelAttempts"],m["modelRetries"],m["modelFailures"],m["toolFailures"],
          (r["warmup"] or {}).get("warmupSeconds"),r["stop"],*cost(m),
          p["suite"],p["tools"],p["version"],r["grader"],r["runner"],r["group"],p.get("schemaLookup",False),
          m["peakInput"],m["peakReasoning"],m["schemaCalls"]])
        for name,s in m["byTask"].items():
            stages.append([key,name,s["first"],s["last"],s["tries"],max(0,s["tries"]-1),
                           s["failed"],s["seconds"],*cost(s),s["peakInput"],s["peakReasoning"],s["schemaCalls"]])
        for name,v in r["results"].items():
            rule=rubric[name]
            checks.append([key,name,rule["source"],rule["group"],rule["title"],rule["critical"],v["status"],
                           2 if v["status"]=="pass" else 0,v["reason"]," | ".join(v["evidence"]),v["category"]])
        for t in m["tasks"]:
            u=t.get("usage",{})
            v=t.get("checkpoint",{})
            errors=m["byTask"][t["task"]]["diagnostics"][t["attempt"]-1] if t["kind"]=="model" else []
            partial=t["kind"]=="model" and t["status"] in ("failed","timeout")
            tasks.append([key,t["kind"],t["task"],t["attempt"],t["status"],t["retry"],t["seconds"],
                t.get("toolCalls"),t.get("toolFailures"),t.get("reconnects"),t.get("lengthStops"),t.get("emptyContinuations"),
                *(None if partial else u.get(k) for k in cols),*(u.get(k) for k in cols),v.get("authored")," ".join(v.get("gained",[])),
                " ".join(v.get("lost",[]))," | ".join(errors),t.get("peakRequest",{}).get("input_tokens"),
                t.get("peakRequest",{}).get("reasoning_output_tokens"),t.get("schemaCalls"),
                t.get("usageSource"),t.get("sessionExtraTokens"),t.get("stepLimit"),
                t.get("webCalls"),t.get("webClaim"),web_statement(t)," ".join(sorted(t.get("unlistedTools") or {}))])
    peaks=["largest_observed_input","largest_observed_reasoning","schema_calls"]
    sheet(directory/"runs.csv",["code","model","provider","client","effort","status","score_percent","authored_of_50",
        "live_of_50","first_pass_of_4","delivery_accepted","verified","retired","broken","unverified","agent_seconds",
        "authoring_seconds","k2_seconds","elapsed_seconds","active_seconds","model_attempts","model_retries","model_failures",
        "tool_failures","warmup_seconds","stop",*cols,*counted,"suite","skills_digest","protocol_digest","grader_digest","runner_digest","comparison_group","schema_lookup",*peaks],runs)
    sheet(directory/"checks.csv",["code","id","source","group","requirement","critical","status","points","reason","evidence","category"],checks)
    sheet(directory/"tasks.csv",["code","task","first_check","last_check","attempts","retries","failed_attempts",
        "agent_seconds",*cols,*counted,*peaks],stages)
    sheet(directory/"attempts.csv",["code","kind","task","attempt","status","retry","seconds","tool_calls","tool_failures",
        "reconnects","length_stops","empty_continuations",*cols,*counted,"authored_so_far_of_50","gained_on_retry","lost_on_retry","feedback",*peaks,
        "usage_source","session_extra_tokens","step_limit","web_calls","web_claim","web_statement","unlisted_tools"],tasks)
    payload=json.dumps(data,ensure_ascii=True,separators=(",",":")).replace("<","\\u003c").replace(">","\\u003e").replace("&","\\u0026")
    output=(HERE/"report.html").read_text(encoding="utf-8").replace("/*CAPTURE*/null",payload)
    (directory/"index.html").write_text(output,encoding="utf-8")
    return directory/"index.html"


def summary(r):
    p=r["profile"]
    m=r["metrics"]
    total=str(r["score"])+"%" if r["score"] is not None else "Unscored"
    print(p["code"],p["model"],r["state"],total,
          " implementation",r["points"]["implementation"],"/ 50   live",r["points"]["application"],"/ 50")
    reported=m["usage"].get("total_tokens")
    observed=m["observed"].get("total_tokens")
    count=reported if reported is not None else (f"at least {observed}" if observed else "unavailable")
    print("  First-pass stages",len(r["firstPass"]),"/ 4   retries",m["modelRetries"],
          "  failed attempts",m["modelFailures"],"  agent seconds",m["modelSeconds"],
          "  total tokens",count)
    print("  Broken",", ".join(r["failed"]) or "none","  Unverified",", ".join(r["unknown"]) or "none")
