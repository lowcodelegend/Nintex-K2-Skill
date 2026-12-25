"""Independent agent authoring, immutable per-turn input, output and native diagnostics."""
from pathlib import Path
import tempfile
import time

from clients import invoke
from measure import aggregate, task, since
from setup_opencode import AGENT_STEPS, CONTEXT, MODELS, OUTPUT, configuration, preferences, lookup_command, check_lookup
from validate import validate
from work import (HERE, SPEC, TASKS, code_for, contents, digest, files, fingerprint, inspect_turn, inventory,
                  make_turn, now, plain, private, put, read, snapshot, task_prompt, toolchain, write)

PROTOCOL="independent-smartbox-2"
SOURCES=("work.py","author.py","clients.py","measure.py","setup_opencode.py","validate.py","validate.ps1",
         "accounts.py","safety.py","Expenses.md","Delivery.md","Checks.md")


def protocol_id():
    return fingerprint({n:digest(contents((SPEC if n.endswith(".md") else HERE)/n).replace(b"\r\n",b"\n")) for n in SOURCES})


def initialize(home,code,skills,provider,model,corrections,timeout,effort=None,origin=None,*,schema_lookup=False):
    start=time.monotonic()
    code=code_for(code)
    base=private(home)/"runs"/code
    if provider not in {"codex","opencode","file"} or not model or len(model)>150:
        raise ValueError("Use codex, opencode or file with a model identifier.")
    if corrections not in (0,1,2) or not 60<=timeout<=14400:
        raise ValueError("Use 0–2 corrections and a 60–14400 second authoring budget.")
    if provider=="opencode":
        if model not in MODELS:
            raise ValueError("Use one of the configured LM Studio IDs.")
        configuration(origin,model,effort)
        profile=dict(context=CONTEXT,output=OUTPUT,steps=AGENT_STEPS,requested=preferences(model,effort))
        effort=profile["requested"]["reasoning_effort"]
    else:
        effort=effort or ("medium" if provider=="codex" else "unspecified")
        profile=None
    if schema_lookup:
        if provider=="file":
            raise ValueError("File handoffs include the searchable CLI schemas.")
        check_lookup(skills)
    identity=toolchain(skills)
    base.mkdir(parents=True,exist_ok=False)
    public=snapshot(base/"packet",skills,lookup=schema_lookup)
    suite=skills/"k2-builder"/"release-info.json"
    stamp=read(suite) if suite.is_file() else {}
    run=dict(protocol=PROTOCOL,version=protocol_id(),started=now(),rubric=digest(contents(SPEC/"Checks.md").replace(b"\r\n",b"\n")),code=code,provider=provider,model=model,
             effort=effort,profile=profile,timeout=timeout,corrections=corrections,tools=identity,
             suite=stamp.get("suite","source"),revision=stamp.get("revision"),development=stamp.get("development",True),
             prompt=public["Expenses.md"],packet=fingerprint(public),files=public,schemaLookup=schema_lookup)
    run["preparation"]=since(start)
    write(base/"run.json",run)
    print(f"{code}  {provider}  {model}  {effort}  {identity[:12]}",flush=True)
    return base,run


def check_inputs(base,skills,check_protocol=True):
    base=plain(base)
    run=read(base/"run.json")
    if (run["code"]!=base.name or run["protocol"]!=PROTOCOL or
            (check_protocol and run["version"]!=protocol_id()) or
            run["packet"]!=fingerprint(inventory(base/"packet")) or run["tools"]!=toolchain(skills)):
        raise ValueError("Code, authoring protocol, skills or packet changed. Keep this capture and use a new code.")
    return run


def digest_files(raw):
    return {name:digest(b) for name,b in raw.items()}


def turn_prompt(base,run,stage,ordinal,errors):
    prompt=task_prompt(run["code"],stage,errors,lookup=bool(run.get("schemaLookup")),first_attempt=ordinal==1)
    if ordinal>2 and errors:
        last=read(base/f"{list(TASKS).index(stage)+1}-{stage}-{ordinal-1}"/"receipt.json")
        if last["status"]=="invalid" and last["source"]==last["prior"]:
            return ("No files in out/ changed during the last correction. Compare the specific mappings or settings "
                    "in the diagnostic with the saved files. Save the smallest valid fix and check it on disk. "
                    "Keep the access controls and business requirements intact. "+prompt)
    return prompt


def run_turn(base,run,skills,stage,ordinal,raw,errors,budget,origin=None,driver=invoke):
    turn=base/f"{list(TASKS).index(stage)+1}-{stage}-{ordinal}"
    turn.mkdir()
    lookup=lookup_command(skills) if run.get("schemaLookup") else None
    prompt=turn_prompt(base,run,stage,ordinal,errors)
    (turn/"request.txt").write_text(prompt,encoding="utf-8")
    print(f"  Starting {stage} attempt {ordinal}. {budget}s left in the authoring budget.",flush=True)
    t=time.monotonic()
    with tempfile.TemporaryDirectory(prefix="k2-author-") as temp:
        packet=Path(temp)/"workspace"
        expected=make_turn(packet,base/"packet",run["files"],raw,run["provider"],origin,run["model"],run["effort"],lookup)
        options={"lookup":lookup} if lookup and run["provider"]=="codex" else {}
        result=driver(packet,prompt,run["provider"],run["model"],budget,run["effort"],**options)
        try:
            after=inspect_turn(packet,expected)
        except ValueError as exc:
            write(turn/"interrupted.json",dict(client=result["client"],seconds=result["seconds"],
                                               usage=result["usage"],reason="workspace integrity"))
            raise ValueError("Unexpected agent files or changes outside the output area.") from exc
    return record_turn(turn,run,skills,stage,ordinal,raw,after,result,setup=max(0,since(t)-result["seconds"]))


def record_turn(turn,run,skills,stage,ordinal,before,after,result,setup=0):
    put(turn/"files",after)
    if not (turn/"request.txt").is_file():
        raise ValueError("Missing prompt capture.")
    started=time.monotonic()
    step_limit=result["status"]=="step_limit" and run["provider"]=="opencode" and result.get("stepLimit")
    problems=validate(after,run["code"],stage,skills) if result["status"]=="completed" or step_limit else []
    # A previous stage may already have supplied the complete next artifact.
    # Required files and all dependencies still pass through validation on every turn.
    elapsed=since(started)
    errors=problems[:]
    if step_limit:
        # Same attempt allowance and wall clock. The current files passed the
        # workspace boundary, but a missing final response is never an acceptance.
        errors.append(f"OpenCode reached the {AGENT_STEPS}-step limit. Continue from saved files. "+
                      ("Fix the listed issues first." if problems else "File checks passed. Finish with a short handoff."))
        status="invalid"
    else:
        status=("invalid" if errors else "passed") if result["status"]=="completed" else result["status"]
    verdict=dict(stage=stage,attempt=ordinal,status=status,errors=errors,source=digest_files(after),
                 prior=digest_files(before),client=result,setup=round(setup,4),validation=elapsed,
                 request=digest(contents(turn/"request.txt")))
    write(turn/"receipt.json",verdict)
    print(f"  {stage} {ordinal}  {status}  {result['seconds']}s  "
          f"{result['usage'].get('total_tokens','?')} tokens  {len(errors)} diagnostics",flush=True)
    return after,verdict


def rows_for(receipts):
    rows=[]
    for r in receipts:
        m=r["client"]
        fields={k:m[k] for k in ["usage","steps","toolCalls","toolFailures","reconnects","lengthStops","emptyContinuations",
                                "peakRequest","schemaCalls","usageSource","sessionExtraTokens","stepLimit",
                                "webCalls","webClaim","unlistedTools"] if k in m}
        rows.append(task("model",r["stage"],m["seconds"],r["status"],**fields))
        if r["setup"]:
            rows.append(task("runner","Workspace "+r["stage"],r["setup"]))
        if r["status"] in ("passed","invalid"):
            rows.append(task("runner","CLI "+r["stage"],r["validation"],diagnostics=len(r["errors"])))
    return rows


def finish(base,run,raw,receipts,wall,stop=None):
    put(base/"source",raw)
    notes={stage:[v["status"] for v in receipts if v["stage"]==stage] for stage in TASKS}
    result=dict(run=digest(contents(base/"run.json")),finished=now(),elapsed=wall,stop=stop,
                stages=notes,source=digest_files(raw),receipts=[fingerprint(v) for v in receipts],
                accepted=not stop and notes["delivery"][-1:]==["passed"] and all(notes.values()))
    write(base/"authored.json",result)
    print("Authoring complete." if result["accepted"] else "No deployment. Inspect diagnostics and partial credit.",flush=True)
    return result


def verify(base):
    run=read(base/"run.json")
    result=read(base/"authored.json")
    if (base.name!=code_for(run["code"]) or result["run"]!=digest(contents(base/"run.json")) or
            run["protocol"]!=PROTOCOL or run["packet"]!=fingerprint(inventory(base/"packet"))):
        raise ValueError("Changed run inputs.")
    previous={}
    receipts=[]
    for idx,stage in enumerate(TASKS,1):
        errors=None
        for ordinal,status in enumerate(result["stages"][stage],1):
            folder=plain(base/f"{idx}-{stage}-{ordinal}")
            row=read(folder/"receipt.json")
            if (row["stage"]!=stage or row["attempt"]!=ordinal or row["status"]!=status or
                    row["source"]!=digest_files(files(folder/"files")) or row["prior"]!=previous or
                    ordinal>run["corrections"]+1 or (ordinal>1 and not errors)
                    or row["request"]!=digest(contents(folder/"request.txt"))):
                raise ValueError("Turn files, order or receipt changed.")
            receipts.append(row)
            errors=row["errors"]
            previous=row["source"]
    valid=not result["stop"] and result["stages"]["delivery"][-1:]==["passed"] and all(result["stages"].values())
    if (result["accepted"] is not valid or result["receipts"]!=[fingerprint(v) for v in receipts] or result["source"]!=previous or
            result["source"]!=digest_files(files(base/"source"))):
        raise ValueError("The archived candidate differs from the last authored files.")
    return run,result,receipts


def build(home,code,skills,provider,model,corrections=2,timeout=7200,effort=None,origin=None,driver=invoke,*,schema_lookup=False):
    base,run=initialize(home,code,skills,provider,model,corrections,timeout,effort,origin,schema_lookup=schema_lookup)
    start=time.monotonic()
    raw,receipts={},[]
    stop=None
    for stage in TASKS:
        errors=receipts[-1]["errors"] if receipts else None
        for ordinal in range(1,corrections+2):
            remaining=int(timeout-(time.monotonic()-start))
            if remaining<1:
                stop="budget exhausted"
                break
            raw,row=run_turn(base,run,skills,stage,ordinal,raw,errors,remaining,origin,driver)
            receipts.append(row)
            if row["status"]=="passed":
                break
            if row["status"]!="invalid":
                stop=row["status"]
                break
            errors=row["errors"]
        if stop:
            break
    wall=since(start)
    check_inputs(base,skills)
    if len({x["client"]["client"] for x in receipts})>1:
        raise ValueError("Coding client changed during the run.")
    finish(base,run,raw,receipts,wall,stop)
    verify(base)
    return base
