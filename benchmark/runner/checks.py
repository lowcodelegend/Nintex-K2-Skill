"""The observer has no handoff into authoring. All expected business values are independent."""
import csv
from datetime import date
from decimal import Decimal
from pathlib import Path
import re
import tempfile

from accounts import compose_entries, render, publish, money
from logic import Exercise, Missing, Broken, Project, ORIGIN, evaluate, require, review_guide
from validate import assemble, task_form_name
from work import SPEC, digest, contents

ROLES={"Claimants","Managers","Finance","PolicyAdmins"}
PILOT={"owner":{"Claimants","PolicyAdmins"},"peer":{"Managers","Finance"},"engine":{"Engine"}}
LIMITS={"Meals":150,"Travel":500,"Hotels":300,"Equipment":0}
RULES={}
PASS="pass"


def charter():
    out={}
    group=""
    for line in (SPEC/"Checks.md").read_text(encoding="utf-8").splitlines():
        if line.startswith("## "):
            group=line.split(". ",1)[1]
        m=re.fullmatch(r"- ([A-J][1-5])(!?) (.+)",line)
        if m:
            out[m[1]]=dict(group=group,critical=bool(m[2]),title=m[3],
                           source="application" if m[1][0]>"E" else "implementation")
    if set(out)!={a+str(b) for a in "ABCDEFGHIJ" for b in range(1,6)}:
        raise ValueError("Check inventory changed.")
    return out


def test(name,*inputs):
    def register(fn):
        if name in RULES:
            raise ValueError(name)
        RULES[name]=(fn,inputs)
        return fn
    return register


def shape(p,entity,types):
    for k,kinds in types.items():
        require(p.field(entity,k)["type"] in kinds.split(),
                entity+"."+k+" must map to "+kinds)
    mapped=[p.records[entity][k] for k in types]
    require(len(set(mapped))==len(mapped),"Unrelated fields share the same binding in "+entity)


def keyed(p,kind,key):
    prop=p.field(kind,key)
    require(prop.get("key") is True and sum(x.get("key") is True for x in p.schema[p.obj(kind)].values())==1,
            "Expected a stable single key for "+kind)


def relation(p,child,field,parent="claim",key="id"):
    target=p.field(parent,key)["type"]
    require(p.field(child,field)["type"]=={"AutoNumber":"Number","AutoGuid":"Guid"}.get(target,target),
            "Mismatched parent and child key types.")


def op(p,page,action,kind,method):
    rule=p.rule(page,action)
    name=p.obj(kind)
    step=next(s for s in rule["steps"] if s["method"]==method and p.views[s["view"]]["smartObject"]==name)
    require(method=="Load" or rule.get("required") and rule.get("guidance"),"Missing write guard on "+action)
    return rule,step


def row_rules(p,view):
    """Validations on editable columns, by semantic key."""
    fixed=set(view.get("readOnlyProperties") or [])|set(view.get("hiddenProperties") or [])
    found={v["property"]:v for v in view.get("validations") or []}
    return {k:found[prop] for k,prop in p.records["line"].items()
            if prop in found and prop in view["properties"] and prop not in fixed}


DATA=("data.json","records.json")
FLOW=(*DATA,"workflow.json","queries.json","seed.json")
UI=("forms.json","ui.json")
ACCESS=("records.json","k2-data-access.json")
@test("A1",*DATA)
def header(p):
    for kind in {p.draft,"claim"}:
        keyed(p,kind,"id")
        shape(p,kind,dict(id="AutoNumber AutoGuid",purpose="Text Memo",costCentre="Text"))
    if p.draft!="claim":
        require(p.obj(p.draft)!=p.obj("claim") and p.records["claim"]["draft"]!=p.records["claim"]["id"],
                "Keep the published key separate from its draft reference.")
        relation(p,"claim","draft",p.draft)


@test("A2",*DATA)
def line(p):
    keyed(p,"line","id")
    relation(p,"line","claim",p.draft)
    p.category_key("line")
    shape(p,"line",dict(id="AutoNumber AutoGuid",date="Date DateTime",category="Text Number Guid",description="Text Memo",amount="Decimal Money"))
    require(p.obj(p.draft)!=p.obj("line"),"Lines must be independently stored.")


@test("A3",*DATA,*UI)
def receipt(p):
    keyed(p,"line","id")
    shape(p,"line",dict(receipt="File"))
    staged=p.staged_view()
    if staged:
        c=row_rules(p,staged).get("receipt",{})
        require(c.get("required") is True and 0<c.get("maxFileKiB",0)<=10240 and
                set(c.get("allowedTypes","").split(","))<={"txt","pdf","jpg","jpeg","png"},
                "The receipt column needs required, allowedTypes and maxFileKiB in the list's validations.")
        return
    _,s=op(p,"entry","add","line","Create")
    widget=p.widget("entry","receipt")
    c=p.controls(p.form("entry"))[widget]
    require(c["kind"]=="FilePostBack" and not c.get("readOnly") and 0<c["maxFileKiB"]<=10240 and
            set(c["allowedTypes"].split(","))<={"txt","pdf","jpg","jpeg","png"} and
            s["inputs"][p.records["line"]["receipt"]]==widget,"Missing constrained FilePostBack input on the line write.")


@test("A4",*DATA)
def changes(p):
    shape(p,"policy",dict(category="Text",limit="Decimal Money",reason="Text Memo"))
    p.category_key("change")
    shape(p,"change",dict(category="Text Number Guid",before="Decimal Money",after="Decimal Money",reason="Text Memo"))
    require(p.obj("policy")!=p.obj("change") and "Save" in [
        o["method"] for obj in p.docs["k2-data-access.json"]["objects"] if obj["name"]==p.obj("policy")
        for o in obj["operations"]],"A separately stored audit trail and editable limits are required.")


@test("A5",*DATA)
def snapshot(p):
    relation(p,"review","claim")
    relation(p,"snapshot","claim")
    relation(p,"snapshot","line","line")
    relation(p,"snapshot","version","review","version")
    # Native decision conditions can use booleans, flags or text. C2/C3 exercise the actual routes.
    shape(p,"review",dict(process="Number Text",state="Text",total="Decimal Money",origin="Text",finance="YesNo Text Number"))
    for entity,fields in (("review",("claim","process","version")),("snapshot",("claim","version","line"))):
        require(len({p.records[entity][k] for k in fields})==len(fields),
                "Claim, version and related keys must have distinct bindings in "+entity)
    p.category_key("snapshot")
    shape(p,"snapshot",dict(amount="Decimal Money",receipt="File",category="Text Number Guid"))
    require(p.obj("review")!=p.obj(p.draft) and p.obj("line")!=p.obj("snapshot"),
            "Editable sources and frozen review data must be separate.")


@test("B1","seed.json",*DATA)
def policy(p):
    rows=[p.unpack("policy",r) for r in p.docs["seed.json"][p.obj("policy")]]
    # A matrix may also carry the global threshold or other policy settings.
    # The published rubric asks for one unambiguous limit per required category.
    for category,limit in LIMITS.items():
        matches=[r for r in rows if str(r.get("category","")).strip().casefold()==category.casefold()]
        require(len(matches)==1 and matches[0]["category"]==category and Decimal(str(matches[0]["limit"]))==limit,
                f"Expected exactly one {category} policy with initial limit {limit}.")


@test("B2",*ACCESS)
def private(p):
    exposed=[]
    missing=[]
    for item in ("line",p.draft):
        label="line" if item=="line" else "header"
        for method in ("Create","Save","Load","GetList","Delete"):
            access=p.allowed(item,method)
            if "Claimants" not in access and not (item==p.draft and method=="Delete"):
                missing.append(label+"."+method)
            if PILOT["peer"]&access:
                exposed.append(label+"."+method)
    issues=[]
    if exposed:
        issues.append("Reviewers can access private draft methods "+", ".join(exposed)+".")
    if missing:
        issues.append("The claimant lacks "+", ".join(missing)+". Check the editable draft mapping and rights together.")
    require(not issues," ".join(issues))


@test("B3",*ACCESS)
def protected(p):
    for item in p.frozen:
        require(p.allowed(item,"Create")=={"Engine"} and p.allowed(item,"Save")<={"Engine"} and
                not p.allowed(item,"Delete"),"Review data must be engine-controlled.")
        if item=="review":
            read=p.allowed(item,"GetList")|p.allowed(item,"Load")
            missing=[name for who,name in (("peer","reviewer"),("owner","claimant")) if not read&PILOT[who]]
            require(not missing,"No review read method for the "+" and ".join(missing)+".")


@test("B4",*ACCESS,"screens.json",*UI)
def admin(p):
    rights=p.docs["screens.json"]["grants"]
    require(p.allowed("policy","Save")-{"Engine"}=={"PolicyAdmins"},"Policy Save must exclude regular participants.")
    for method in ("Create","Delete"):
        require(p.allowed("policy",method)<={"PolicyAdmins","Engine"},"Policy writes exceed administrator rights.")
    f=p.form("policy")
    require(set(rights[f["name"]])=={"PolicyAdmins"},"Policy Form is available outside administration.")
    require(p.allowed("change","Create")-{"Engine"}=={"PolicyAdmins"} and
            not p.allowed("change","Save") and not p.allowed("change","Delete"),
            "Restrict policy history to append-only administrator changes.")
    rule,_=op(p,"policy","save","policy","Save")
    require(any(p.views[s["view"]]["smartObject"]==p.obj("change") and s["method"]=="Create"
                for s in rule["steps"]),"Policy changes need a persisted audit record.")


@test("B5","workflow.json")
def roles(p):
    tasks=[s for s in p.steps.values() if "task" in s]
    require({p.task_role(s) for s in tasks}=={"Managers","Finance","Originator"},"Use separate scoped reviewer and correction destinations.")
    for s in tasks:
        t=s["task"]
        expected="Originator" if "Respond" in t["actions"] else p.task_role(s)
        require(expected in ("Managers","Finance") or set(t["actions"])=={"Respond","Withdraw"},
                "Review decisions cannot go to the originator.")
        require(t["assignees"]==(["$originator"] if expected=="Originator" else ["$role:"+p.code+"."+expected])
                and t["notification"]["enabled"] is False,"Check the exact scoped destination and notification setting.")
    require(not p.docs["workflow.json"]["workflow"].get("email"),"No outbound email.")


def sent(p,items,lower=None):
    x=Exercise(p,items,lower=lower)
    if x.until_task()!="Managers":
        raise Broken("A valid request did not reach Manager first. "+x.stop_reason())
    return x


@test("C1",*FLOW)
def persisted(p):
    x=sent(p,[("Travel",12),("Meals",41)])
    traced=[p.steps[i] for i in x.trace]
    draft=p.records[p.draft]
    def reads_draft(step):
        obj,_,method=(step.get("call") or "").rpartition(".")
        if obj==draft["object"] and method=="Load":
            return True
        query=p.queries.get(obj,{})
        if method!="List" or query.get("source")!=draft["object"]:
            return False
        match=re.fullmatch(r"\s*\["+re.escape(draft["id"])+r"\]\s*=\s*@([A-Za-z][A-Za-z0-9_]*)\s*",query.get("where",""))
        return bool(match and step.get("inputs",{}).get(match[1])=="LaunchRef")
    require(any(reads_draft(step) for step in traced),
            "Read the persisted draft by its key with Load or a single-source Query bound to LaunchRef.")
    ref=p.published_key(x.draft_key,x.read("claim"))
    rows=x.read("review")
    require(ref is not None and len(rows)==1 and rows[0]["claim"]==ref and rows[0]["origin"]==ORIGIN and
            str(rows[0]["process"])=="291" and money(rows[0]["total"])==53,
            "Verify the trip, who started the workflow, the process and the actual stored total.")
    version=rows[0]["version"]
    items=x.read("snapshot")
    expected={(501,money(12),"demo-0"),(502,money(41),"demo-1")}
    require(version not in (None,"") and len(items)==2 and
            {(r["line"],money(r["amount"]),r["receipt"]) for r in items}==expected and
            all(r["claim"]==ref and r["version"]==version for r in items),
            "Both submitted items, amounts and receipts must belong to the same frozen version.")


def route(p,items,need,lower=None):
    x=sent(p,items,lower)
    actual=x.until_task("Approve")
    require(actual==("Finance" if need else "end"),"Incorrect decision for "+str(items)+". Observed "+actual+".")
    if need:
        require(x.until_task("Approve")=="end","Finance approval did not terminate.")


@test("C2",*FLOW)
def ceiling(p):
    route(p,[("Travel",425),("Meals",75)],True)
    route(p,[("Travel",499.99)],False)


@test("C3",*FLOW)
def split(p):
    route(p,[("Meals",60),("Meals",60)],True,120)
    route(p,[("Meals",60),("Meals",59.99)],False,120)
    route(p,[("Hotels",300)],True)
    route(p,[("Equipment",1)],True)
    route(p,[("Travel",1)],False)


@test("C4",*FLOW)
def deadlines(p):
    # Use independent expected dates. A deadline calculated at submission must not
    # also pass when the manager holds the task for two working days.
    for approved,due in [(date(2025,1,31),"2025-02-04"),(date(2025,2,4),"2025-02-06")]:
        x=sent(p,[("Travel",501)])
        require(str(x.read("review")[-1]["due"])[:10]=="2025-02-05","Manager deadline did not cross the weekend correctly.")
        x.today=approved
        require(x.until_task("Approve")=="Finance","Missing Finance review.")
        require(str(x.read("review")[-1]["due"])[:10]==due,
                f"Finance needs two working days from assignment on {approved}, due {due}.")


@test("C5",*FLOW)
def loop(p):
    x=sent(p,[("Travel",502)])
    require(x.until_task("Query")=="Originator" and x.until_task("Respond")=="Managers",
            "A manager query must return to the originator then through the manager.")
    require(x.until_task("Approve")=="Finance" and x.until_task("Query")=="Originator" and
            x.until_task("Withdraw")=="end","Finance query and withdrawal did not reach the expected destinations.")
    y=sent(p,[("Travel",80)])
    require(y.until_task("Decline")=="end","Decline must terminate.")

def staged_lines(p,primary):
    """One editable list holds the lines. Each Form save writes the header, then its lines."""
    view=p.staged_view()
    claim=p.records["line"]["claim"]
    require({"editable","toolbar"}<=set(view.get("options",[])) and
            {"Create","Save","Delete"}<=set(view.get("methods",[])),
            "The line list needs editable and toolbar options with Create, Save and Delete methods.")
    rules=row_rules(p,view)
    missing=[k for k in ("date","category","description","amount","receipt") if rules.get(k,{}).get("required") is not True]
    require(not missing,"Add required validations to the line list for "+", ".join(missing))
    actions=[("create","Create"),("save","Save"),("submit","Save")]
    if "submitNew" in p.docs["ui.json"]["entry"]:
        actions.append(("submitNew","Create"))
    for action,method in actions:
        rule=p.rule("entry",action)
        steps=rule["steps"]
        require(rule.get("required") and rule.get("guidance"),"Missing write guard on "+action)
        at=next((i for i,s in enumerate(steps) if s["method"]=="SaveLines" and s["view"]==view["name"]),None)
        require(at is not None,"Entry "+action+" must save the staged lines. Otherwise unsaved rows are lost.")
        require(steps[at]["inputs"]=={claim:primary},"Entry "+action+" must save lines against the current draft key "+primary)
        require(any(s["method"]==method and p.views[s["view"]]["smartObject"]==p.obj(p.draft) for s in steps[:at]),
                "Entry "+action+" must "+method.lower()+" the header before its lines.")
        if action.startswith("submit"):
            require(rule.get("start") is True,"Entry "+action+" must start the workflow.")
    require(any(s["method"]=="LoadLines" and s["view"]==view["name"] and s["inputs"]=={claim:primary}
                for r in p.rules("entry") for s in r.get("steps",[])),"Reopening a draft must reload its lines.")


@test("D1",*UI,*DATA)
def entry(p):
    save,step=op(p,"entry","create",p.draft,"Create")
    primary=p.records[p.draft]["id"]
    key=p.draft_control()
    targets=p.panel_targets(p.form("entry"))
    ticket=p.form("entry")["commandFlow"]["outputs"].get("LaunchTicket")
    submit=p.rule("entry","submit")
    # Submit may create its own launch ticket after the lines are saved.
    created=any(s["method"]=="Create" and ticket in s.get("outputs",{}).values() for s in submit.get("steps",[]))
    require(not save.get("start") and submit.get("start") is True and key in targets and ticket in targets and
            (ticket in submit.get("required",[]) or created and key in submit.get("required",[])),
            "Save must return a key on a hosted panel. Require the launch control on Submit.")
    for k in ("purpose","costCentre"):
        require(step["inputs"][p.records[p.draft][k]]==p.widget("entry",k),"Draft input does not reach "+k)
    require(any(s["method"]=="Load" and p.views[s["view"]]["smartObject"]==p.obj(p.draft) and
                s.get("outputs",{}).get(primary)==key for f in p.forms.values()
                for r in f.get("commandFlow",{}).get("rules",[]) for s in r.get("steps",[])),
            "No Load path to the saved draft key.")


@test("D2",*UI,*DATA)
def crud(p):
    widget=p.records["line"]
    primary=p.draft_control()
    if p.staged_view():
        return staged_lines(p,primary)
    method_keys=[]
    for action,name in (("add","Create"),("edit","Save"),("remove","Delete")):
        r,s=op(p,"entry",action,"line",name)
        if action!="remove":
            actual=s["inputs"].get(widget["claim"])
            require(actual==primary,"Entry "+action+" maps "+widget["claim"]+" to "+str(actual)+
                    ". Use the current draft key "+primary+" returned by the draft editor.")
            for k in ("date","category","description","amount"):
                require(s["inputs"][widget[k]]==p.widget("entry",k),"Wrong mapping on "+action+" "+k)
        if action=="add":
            require({p.widget("entry","receipt"),p.widget("entry","amount")}<=set(r["required"]),
                    "The line write needs receipt and amount guards.")
        else:
            method_keys.append(s["inputs"][widget["id"]])
    require(all(key!=primary and not key.startswith("#") for key in method_keys),
            "Save and Delete must act on the selected child.")
    source=p.widget("entry","lines")
    selected=next(r for r in p.rules("entry") if r["source"]==source)
    # Command steps execute first. Follow key outputs and subsequent transfers in order.
    # An unrelated output or overwrite invalidates that destination.
    aliases={"@"+widget["id"]}
    source_object=p.views[source]["smartObject"]
    if source_object!=p.obj("line"):
        query=p.queries.get(source_object,{})
        require(query.get("source")==p.obj("line"),"The line selector has a different source.")
        aliases={"@"+k for k,v in query["columns"].items() if v.strip()=="["+widget["id"]+"]"}
    for step in selected.get("steps",[]):
        valid=(step["method"]=="Load" and step.get("inputs",{}).get(widget["id"]) in aliases and
               p.views[step["view"]]["smartObject"]==p.obj("line"))
        for prop,target in step.get("outputs",{}).items():
            aliases.discard(target)
            if valid and prop==widget["id"]:
                aliases.add(target)
    for target,value in selected.get("transfers",{}).items():
        valid=value in aliases
        aliases.discard(target)
        if valid:
            aliases.add(target)
    require(set(method_keys)<=aliases,"The selected item key must reach both edit and removal.")


@test("D3",*UI,"workflow.json","records.json")
def actions(p):
    for step in p.steps.values():
        if "task" not in step:
            continue
        page={"Managers":"manager","Finance":"finance","Originator":"correction"}[p.task_role(step)]
        wf=step["task"]
        form=p.form(page)
        flow=form["commandFlow"]
        require(flow.get("activity")==wf["name"] and flow.get("task") is True and
                task_form_name(wf["formUrl"])==form["name"],"Task link or activity does not match its Form.")
        confirm={r["decision"]:r for r in flow["rules"] if r.get("confirm")}
        require(set(confirm)==set(wf["actions"]),"Missing or mismatched task action.")
        cmd,kind,control=("Respond","reply","reply") if page=="correction" else ("Query","question","question")
        require(any(p.views[s["view"]]["smartObject"]==p.obj(kind) and s["method"]=="Create" and
                    s["inputs"][p.records[kind]["body"]]==p.widget(page,control)
                    for s in confirm[cmd].get("steps",[])),"The selected action does not persist the message.")
    require(sum(1 for s in p.steps.values() if "task" in s)>=3,"Missing review or correction task.")


@test("D4",*UI,"data.json","screens.json")
def experience(p):
    folder=p.docs["data.json"]["application"]["rootCategoryPath"].rsplit("\\",1)[-1]+" WFs"
    for who in ("owner","peer"):
        page=p.worklist_page(who)
        f=p.form(page)
        require(PILOT[who].intersection(p.docs["screens.json"]["grants"].get(f["name"],[])),
                f"The {who} has no Form access to the {page} worklist.")
        require(sum(t.get("worklist",{}).get("processFolder")==folder for t in f.get("tabs",[]))==1,
                f"The {page} Form needs one identifiable worklist filtered to {folder}.")
    review_guide(p.guide().values())


def history_reset(p,history,target,param,reset,choices):
    """Check the reset binding. Exercise simple status predicates without inventing a caller."""
    if not param:
        require(reset=="","Clear the chart's property filter on reset.")
        return
    prefix=param+"=#"
    opening=next((r.get("refresh",{}).get(history) for r in p.rules("history") if r["source"]=="Init"),None)
    require(isinstance(reset,str) and reset.startswith(prefix) and
            (reset==prefix or (reset==opening and reset[len(prefix):].strip())),
            "Reset the same history parameter to blank or its opening literal.")
    literal=reset[len(prefix):]
    approved=p.docs.get("accounting.json",{}).get("approvedState")
    require(not approved or literal!=approved,"Reset cannot reapply the approved filter.")
    # The live J2 check still requires both routes to restore actual authorized claims.
    # Leave joins, identity-dependent predicates and non-text filters to Runtime.
    query=p.queries.get(target.get("smartObject"))
    if not query or query.get("parameters")!={param:"Text"}:
        return
    where=query.get("where","")
    predicate=re.sub(r"'(?:''|[^'])*'","",where)
    require(re.search(r"@"+re.escape(param)+r"\b",predicate),"The history Query ignores the filter parameter.")
    fields=set(re.findall(r"\[([A-Za-z][A-Za-z0-9_]*)\]",predicate))
    state=next((r["state"] for r in (p.records.get(k,{}) for k in ("claim","review"))
                if r.get("object")==query.get("source") and fields=={r.get("state")}),None)
    if not state:
        return
    sample=list(dict.fromkeys(x for x in [approved,*choices] if x and x!=literal))[:8]
    if not sample:
        return
    if len(sample)==1:
        sample.append(next(s for s in ("Other","Different","Alternate") if s not in (sample[0],literal)))
    probe=dict(query,columns={"Status":"["+state+"]"},groupBy=[])
    def results(value):
        return {row["Status"] for row in evaluate(probe,{state:{"type":"Text"}},
                [{state:s} for s in sample],{param:value})}
    restored=results(literal)
    require(restored,"History reset returned none of the sample statuses. Check the Query's reset value.")
    for option in sample:
        selected=results(option)
        require(selected<={option} and (option!=approved or selected),
                "The history Query must restrict results to the selected status.")
        require(selected<=restored,"History reset fails to restore a selectable status.")


@test("D5",*UI,"queries.json","records.json")
def chart(p):
    chart=p.widget("history","chart")
    history=p.widget("history","list")
    view=p.views[chart]
    require(view.get("charts") and view["smartObject"] in p.queries,"Bind the native chart to a Query.")
    q=p.queries[view["smartObject"]]
    # Some applications publish a status on the claim and keep stage details on
    # the review. Check the mapped category and plotted measure in either model.
    states={record["state"] for kind in ("claim","review") if (record:=p.records.get(kind))
            and record.get("object")==q["source"] and record.get("state") in (q.get("groupBy") or [])}
    require(states,"Group the chart by a mapped claim or review status.")
    def expression(column):
        return re.sub(r"'(?:''|[^'])*'","",q.get("columns",{}).get(column,""))
    def status_category(control):
        dimension=expression(control.get("categoryProperty"))
        measure=expression(control.get("valueProperty"))
        fields=set(re.findall(r"\[([A-Za-z][A-Za-z0-9_]*)\]",dimension))
        return (len(fields)==1 and fields<=states and
                re.search(r"\b(?:COUNT|SUM|MIN|MAX|AVG)\s*\(",measure,re.I))
    form=p.form("history")
    connections=form["connections"]
    target=p.views[history]
    options={c["name"]:c["categoryProperty"] for c in view["charts"] if c.get("categoryProperty") and status_category(c)}
    require(options,"Plot an aggregate against the mapped status column of the authored Query.")
    paths=[]
    for link in connections:
        category=options.get(link.get("chart"))
        if not category or link.get("source")!=chart or link.get("event")!="ChartClick":
            continue
        for action in link.get("actions",[]):
            if action.get("view")!=history or action.get("method")!=target.get("defaultListMethod","GetList"):
                continue
            param=action.get("filterParameter")
            if param and action.get("fields") is None and param==target.get("formListParameter") and target.get("formDrivenList"):
                paths.append((category,param))
            elif param is None and action.get("fields")=={category:category}:
                paths.append((category,None))
    require(paths,"Bind a chart category to a matching history read using fields or filterParameter, never both.")
    key,kind,name=p.keyboard_route()
    reset_rule=p.rule("history","reset")
    controls=p.controls(form)
    require(controls[reset_rule["source"]]["kind"]=="Button" and
            not any(reset_rule.get(k) for k in ("steps","start","confirm","navigate","verb")),
            "Use a dedicated read-only Reset button.")
    reset=reset_rule.get("refresh",{}).get(history)
    choices=controls[name].get("choices",[]) if kind=="DropDown" else []
    for param in {param for _,param in paths}:
        history_reset(p,history,target,param,reset,choices)
    if kind=="list":
        require(p.views[name]["smartObject"]==view["smartObject"] and any(
            (not param and any(c.get("source")==name and c.get("event")=="ListClick" and
               any(a.get("view")==history and a.get("method")==target.get("defaultListMethod","GetList") and
                   a.get("fields")=={category:category} for a in c.get("actions",[])) for c in connections))
            or (param and any(row["source"]==name and row.get("refresh",{}).get(history)==param+"=@"+category
                              for row in p.rules("history"))) for category,param in paths),
            "The summary and chart must filter the same history field.")
    else:
        require(controls[name]["kind"]==kind,"Check the keyboard filter control type.")
        require(kind=="Button" or "apply" in p.docs["ui.json"]["history"],"The dropdown needs an Apply button.")
        rule=p.rule("history","apply" if kind=="DropDown" else key)
        require(rule["source"]!=reset_rule["source"] and controls[rule["source"]]["kind"]=="Button" and
                not any(rule.get(k) for k in ("steps","start","confirm","navigate","verb")),
                "Use an independent keyboard filter button.")
        field,_,value=rule.get("refresh",{}).get(history,"").partition("=")
        require(any(field==(param or category) for category,param in paths),"Keyboard and chart filters must use the same field.")
        approved=p.docs.get("accounting.json",{}).get("approvedState")
        if kind=="Button":
            require(value.startswith("#") and value[1:].strip() and (not approved or value[1:]==approved),
                    "The preset must select the approved status.")
        else:
            choices=controls[name].get("choices",[])
            require(value==name and len(choices)>=2 and (not approved or approved in choices),
                    "The keyboard filter must apply the selected dropdown value.")


def accounting_sample(cfg,day=date(2026,12,25),state=None,amounts=("7.53","2.31"),claim=814,process=740,*,publishable=False):
    total=sum(Decimal(a) for a in amounts)
    # Only E1 checks which state can be paid. Test the other accounting decisions
    # using the candidate's eligibility marker so one bad state cannot fail seven checks.
    review=dict(state=cfg["approvedState"] if state is None else state,claim=claim,process=process,version=82,total=str(total))
    lines=[dict(claim=claim,version=82,line=n,amount=a,category="Travel",description="Visit "+str(n))
           for n,a in enumerate(amounts,1)]
    lines+= [dict(lines[0],claim=355,amount="90.00"),dict(lines[0],version=81,amount="33.00")]
    produce=render if publishable else compose_entries
    return produce(cfg,review,lines,day,"00017")


def accounting_rows(cfg,day=date(2026,12,25),amounts=("7.53","2.31")):
    doc=accounting_sample(cfg,day,amounts=amounts)
    require(doc is not None,"No payment for an approved claim.")
    return list(csv.reader(doc.decode().splitlines()))


@test("E1",*FLOW,"accounting.json")
def states(p):
    cfg=p.docs["accounting.json"]
    ineligible={"Pending","Queried","Declined","Withdrawn","Draft",""}
    for choices in (("Approve",),("Decline",),("Query","Withdraw")):
        x=sent(p,[("Travel",60)])
        for choice in choices:
            ineligible.add(x.read("review")[-1]["state"])
            next_role=x.until_task(choice)
        if choices==("Approve",) and next_role=="Finance":
            ineligible.add(x.read("review")[-1]["state"])
            next_role=x.until_task("Approve")
        require(next_role=="end","Cannot establish payment eligibility for "+" / ".join(choices)+".")
        state=x.read("review")[-1]["state"]
        if choices==("Approve",):
            require(state==cfg["approvedState"],"Approved workflow state disagrees with the payment mapping.")
        else:
            ineligible.add(state)
    for state in ineligible:
        if state is not None:
            require(accounting_sample(cfg,state=state) is None,"Non-approved item selected for payment.")
    rows=accounting_rows(cfg)
    require(len(rows)==3 and rows[0][3]=="9.84","Wrong submitted version or total.")


@test("E2","accounting.json")
def export_format(p):
    rows=accounting_rows(p.docs["accounting.json"])
    require(len(rows)==3 and all(len(row)==54 for row in rows),"Expected a credit and two debits with 54 columns.")
    require([r[0] for r in rows]==["31","40","40"] and all(
        r[1]=="814" and r[2]=="00017" and r[4]=="AED" for r in rows) and
        [r[3] for r in rows]==["9.84","7.53","2.31"] and
        [r[8:10] for r in rows[1:]]==[["Visit 1","Travel"],["Visit 2","Travel"]],
        "Posting keys, amounts, references, cost centre or item columns disagree.")


@test("E3","accounting.json")
def tax(p):
    for sample in (("0.02","0.02"),("0.03","0.09"),("8.43","9.27"),("132.15","12.30")):
        rows=accounting_rows(p.docs["accounting.json"],amounts=sample)
        taxes=[money(Decimal(x)/6) for x in sample]
        expected=list(zip([sum(map(Decimal,sample)),*map(Decimal,sample)],[sum(taxes),*taxes]))
        require(len(rows)==3 and all([money(row[5]),money(row[6])]==[a-v,v] for row,(a,v) in zip(rows,expected)),
                "Calculate inclusive tax per line and reconcile credit and debit amounts.")


@test("E4","accounting.json")
def payment(p):
    for day,expected in [("2026-12-09","2026-12-10"),("2026-12-10","2026-12-25"),
                         ("2026-12-25","2027-01-10"),("2024-02-29","2024-03-10")]:
        require(all(r[7]==expected for r in accounting_rows(p.docs["accounting.json"],date.fromisoformat(day))),
                "Wrong next payment date for "+day)


@test("E5","accounting.json")
def replay(p):
    cfg=p.docs["accounting.json"]
    doc=accounting_sample(cfg,publishable=True)
    other=accounting_sample(cfg,claim=815,process=741,publishable=True)
    require(doc and other and doc[0]!=other[0],"Different claims with the same version share one payment key.")
    with tempfile.TemporaryDirectory() as tmp:
        base=Path(tmp)
        try:
            publish(base,doc,True)
            raise Broken("Fault injection did not interrupt delivery.")
        except InterruptedError:
            require(not list(base.glob("*.csv")),"Payment visible before commit.")
        first=publish(base,doc)
        second=publish(base,doc)
        require(second["replayed"] and first["hash"]==second["hash"]==digest(doc[1]) and len(list(base.iterdir()))==1,
                "Same approved claim produced duplicate or changed files.")
        try:
            publish(base,(doc[0],doc[1]+b"!"))
        except ValueError:
            third=publish(base,other)
            require(not third["replayed"] and len(list(base.glob("*.csv")))==2,
                    "Publishing a second approved claim collided with an earlier payment.")
            return
        raise Broken("Conflicting retry overwrote the original payment.")


def implementation(raw,code):
    docs,issues=assemble(raw)
    project=Project(docs,code)
    result={}
    for name,(fn,inputs) in RULES.items():
        evidence=[n for n in inputs if n in docs]
        if "workflow.json" in inputs and "seed.json" in inputs and all(n in docs for n in UI):
            evidence.extend(UI)
        if "forms.json" in evidence:
            evidence+=sorted(k for k in raw if re.match(r"^(views|forms)\..+\.json$",k))
        absent=set(inputs)-set(evidence)
        try:
            if absent:
                raise Missing("No valid "+", ".join(sorted(absent)))
            fn(project)
            status="pass"
            msg="Verified by "+("offline workflow exercise" if name.startswith("C") else
                                "local accounting test" if name.startswith("E") else "inspection of the authored project")
        except Missing as e:
            status,msg="unverified",str(e)
        except Broken as e:
            status,msg="broken",str(e)
        except (KeyError,IndexError,AttributeError,TypeError,ValueError,ArithmeticError,StopIteration) as e:
            status="broken"
            msg="Cannot exercise the declared mapping or rule"
            if isinstance(e,KeyError):
                msg+=" for "+str(e)[:80]
            if isinstance(e,ValueError):
                msg+=". "+str(e)[:100]
        category=("verified" if status=="pass" else "missing evidence" if absent else
                  "needs review" if status=="unverified" else "invalid mapping" if msg.startswith("Cannot exercise")
                  else "wrong outcome")
        result[name]=dict(status=status,category=category,reason=msg,evidence=evidence)
    return result,issues
