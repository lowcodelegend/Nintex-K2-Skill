"""Manual handoff uses the same files, feedback limit and CLI validators, with separately labeled costs."""
from datetime import datetime
import shutil

from author import initialize, check_inputs, record_turn, finish, verify, turn_prompt
from measure import tokens
from work import TASKS, now, files, make_turn, write, read, inspect_turn


def issue(base,run,stage,ordinal,raw,diagnostics):
    location=base/"handoff"/(stage+"-"+str(ordinal))
    location.mkdir(parents=True)
    workspace=location/"workspace"
    stamp=make_turn(workspace,base/"packet",run["files"],raw,"file",None)
    (location/"prompt.txt").write_text(turn_prompt(base,run,stage,ordinal,diagnostics),encoding="utf-8")
    write(location/"issued.json",dict(stage=stage,attempt=ordinal,created=now(),packet=stamp))
    print("Use "+str(location/"prompt.txt")+" with only "+str(workspace)+".")
    return location


def prepare(home,code,skills,model,effort="unspecified",corrections=2,timeout=7200):
    base,run=initialize(home,code,skills,"file",model,corrections,timeout,effort)
    return issue(base,run,"data",1,{},None)


def submit(base,skills,seconds,usage=None):
    if (base/"authored.json").exists():
        raise ValueError("Already complete.")
    run=check_inputs(base,skills)
    if run["provider"]!="file" or not 0<=seconds<=run["timeout"]:
        raise ValueError("Use the file provider and report elapsed authoring seconds.")
    raw,receipts={},[]
    spent=0
    for i,stage in enumerate(TASKS,1):
        errors=receipts[-1]["errors"] if receipts else None
        for ordinal in range(1,run["corrections"]+2):
            turn=base/f"{i}-{stage}-{ordinal}"
            if turn.exists():
                row=read(turn/"receipt.json")
                receipts.append(row)
                spent+=row["client"]["seconds"]
                raw=files(turn/"files")
                if row["status"]=="passed":
                    break
                errors=row["errors"]
                continue
            location=base/"handoff"/(stage+"-"+str(ordinal))
            issued=read(location/"issued.json")
            if (issued["stage"]!=stage or issued["attempt"]!=ordinal or
                    (location/"prompt.txt").read_text(encoding="utf-8")!=turn_prompt(base,run,stage,ordinal,errors)):
                raise ValueError("Changed prompt or task order.")
            if spent+seconds>run["timeout"]:
                raise ValueError("The reported active authoring budget was exceeded.")
            updated=inspect_turn(location/"workspace",issued["packet"])
            result=dict(status="completed",client="file",seconds=seconds,usage=tokens(usage or {},strict=True))
            turn.mkdir()
            shutil.copyfile(location/"prompt.txt",turn/"request.txt")
            raw,row=record_turn(turn,run,skills,stage,ordinal,raw,updated,result)
            receipts.append(row)
            if row["errors"] and ordinal<=run["corrections"]:
                return issue(base,run,stage,ordinal+1,raw,row["errors"])
            if stage!="delivery":
                return issue(base,run,list(TASKS)[i],1,raw,row["errors"])
            finish(base,run,raw,receipts,(datetime.fromisoformat(now())-datetime.fromisoformat(run["started"])).total_seconds())
            verify(base)
            return base
    raise ValueError("No open turn.")
