"""Evaluate evidence collected by the independent browser and K2 SDK observer."""
from datetime import date, timedelta
from decimal import Decimal, ROUND_HALF_UP
import csv
import io
from uuid import UUID

from logic import Project, Missing, Broken, require
from work import digest, contents, read

NAMES=("overall","below","split","always","hotel")
D=Decimal
RULES={}


def check(code,*actions):
    def register(fn):
        if code in RULES:
            raise ValueError(code)
        RULES[code]=fn,actions
        return fn
    return register


def one(rows,why):
    require(len(rows)==1,why)
    return rows[0]


def equal_money(a,b):
    return a is not None and b is not None and D(str(a))==D(str(b))


class Proof:
    def __init__(self,folder,docs,code):
        self.base=folder
        self.ev=folder/"evidence"
        self.p=Project(docs,code)
        self.code=code
        self.used=[]
        self.roles={s["task"]["name"]:self.p.task_role(s) for s in self.p.steps.values() if s.get("task")}

    def lookup(self,name):
        f=self.ev/(name+".json")
        if not f.is_file():
            raise Missing("No observation for "+name.removeprefix("sample-").removeprefix("event-").replace("-"," ")+".")
        self.used.append(f.name)
        receipt=read(f)
        require(receipt["code"]==self.code,"Evidence belongs to a different application.")
        return receipt

    def ok(self,*steps):
        for name in steps:
            if (self.ev/(name+".failed.json")).exists():
                failure=self.lookup(name+".failed")
                raise Broken(failure.get("reason","K2 stopped at "+name+"."))
            res=self.lookup(name+".ok")
            require(res["status"]=="ok" and res["action"]==name.removeprefix("browser-"),"Expected a successful "+name+" check.")

    def event(self,name):
        e=self.lookup("event-"+name)
        require(e["event"]==name,"Mismatched observation.")
        return e

    def sample(self,name):
        return self.lookup("sample-"+name)

    def rows(self,kind,state=None):
        if state is None:
            state=self.lookup("state")
        return [self.p.unpack(kind,r) for r in state["tables"][self.p.obj(kind)]]

    def category(self,kind,row,sample):
        # Resolve the key against the policy data recorded at the time of this action.
        if self.p.category_key(kind) is None:
            return row["category"]
        return self.p.category_caption(kind,row,sample["tables"][self.p.obj("policy")])

    def case(self,k):
        return self.lookup("scenario")["claims"][k]

    def draft_ref(self,k):
        item=self.case(k)
        rows=self.rows(self.p.draft,self.sample(k+"-draft"))
        trip=one([r for r in rows if r.get("purpose")==item["title"]],"The created claim could not be identified.")
        require(trip["costCentre"]==item["cost"] and trip["id"] not in (None,""),"Incorrect cost centre or reference.")
        return trip["id"]

    def ref(self,k):
        ref=self.p.published_key(self.draft_ref(k),self.rows("claim",self.sample(k+"-submitted")))
        require(ref is not None,"There is no matching published claim for "+k+".")
        return ref

    def review(self,k,sample=None):
        ref=self.ref(k)
        row=one([r for r in self.rows("review",sample) if r["claim"]==ref],"Expected one review for "+k+".")
        require(row["origin"]=="owner" and int(row["process"])>0,"Wrong process or originator.")
        return row

    def process(self,k):
        row=self.review(k)
        h=self.lookup("history")
        inst=one([i for i in h["instances"] if int(row["process"])==i["number"]],"No matching instance in K2 history.")
        require(inst["origin"]=="owner","K2 history did not identify the claimant.")
        return inst

    def task(self,k,label,role):
        sample=self.sample(k+"-"+label)
        row=self.review(k,sample)
        work=sample["work"]
        expected="owner" if role=="Originator" else "peer"
        task=one([w for w in work["tasks"] if int(w["instance"])==int(row["process"])],
                 "Expected exactly one active task after "+label+" for "+k+".")
        require(self.roles.get(task["task"])==role and task["actor"]==expected,
                "Unexpected destination after "+label+" for "+k+".")
        return row

    def decisions(self,k):
        inst=self.process(k)
        result=[]
        for d in inst["decisions"]:
            role=self.roles.get(d["task"])
            require(role in ("Managers","Finance","Originator") and d["actor"]==("owner" if role=="Originator" else "peer"),
                    "Wrong assignee in "+k+" history.")
            result.append((role,d["action"]))
        return result

    def terminal(self,k,decisions):
        inst=self.process(k)
        require(inst["state"]=="Completed" and inst["completed"] and self.decisions(k)==decisions,
                "Unexpected or unfinished K2 decision path for "+k+".")
        payable=self.p.docs["accounting.json"]["approvedState"]
        require((self.review(k)["state"]==payable)==(decisions[-1][1]=="Approve"),"Unexpected payable state for "+k+".")

    def file(self,r,key):
        expected=self.event("file-"+key)
        require(r and r["bytes"]>0 and all(r[f]==expected[f] for f in ("name","sha256","bytes")),
                "The receipt bytes did not match the actual upload.")


@check("F1","smartbox","read-data")
def verify_data(x):
    x.ok("smartbox","seed","queries","read-data")
    ids=read(x.base/"box-ids.json")
    require(ids["code"]==x.code and set(x.p.schema)=={o["name"] for o in ids["objects"]},"Actual object set differs.")
    guids={UUID(o["id"]) for o in ids["objects"]}
    require(len(guids)==len(x.p.schema),"SmartObjects must have distinct identifiers.")
    require(bool(x.p.queries),"No submitted Queries.")
    q=x.lookup("queries")
    require(len(q["queries"])==len(x.p.queries),"K2 reported a different number of Queries.")
    for item in q["queries"]:
        target=x.p.queries[item["name"]]
        require(UUID(item["id"]) not in guids and item["source"]==target["source"] and item["method"]=="List" and
                set(item["fields"])==set(target["columns"]) and set(item["parameters"])==set(target["parameters"]),
                "Published Query definition differs from the submission.")
        guids.add(UUID(item["id"]))
    return f"{len(ids['objects'])} native objects and {len(q['queries'])} Query methods verified."


@check("F2","forms","workflow","read-ui")
def verify_ui(x):
    x.ok("forms","identify","render","workflow","read-ui")
    inventory=x.lookup("inventory")
    require(inventory["root"]==x.p.app["rootCategoryPath"],"Different deployment folder.")
    for key,expected in [("Form",x.p.forms),("View",x.p.views)]:
        actual={r["name"]:UUID(r["id"]) for r in inventory["artifacts"] if r["kind"]==key}
        require(set(actual)==set(expected) and len(set(actual.values()))==len(expected),"Wrong set of checked-in "+key+"s.")
    return f"{len(x.p.forms)} Forms, {len(x.p.views)} Views and the active workflow verified."


@check("F3","read-security","browser-identities")
def authenticated(x):
    x.ok("read-security","start","reporting","browser-identities")
    sessions=x.event("session")
    require(all(sessions[actor]["identity"]==actor for actor in ("owner","peer")),"Runtime identity mismatch.")
    roles={key:read(x.base/("role-"+key+".json"))["role"] for key in ("Claimants","Managers","Finance","PolicyAdmins","Engine")}
    user={k:v["Users"][0].casefold() for k,v in roles.items()}
    require(len(set(user.values()))==3 and user["Claimants"]==user["PolicyAdmins"] and user["Managers"]==user["Finance"] and
            all(r["name"]==x.code+"."+k and len(r["Users"])==1 for k,r in roles.items()),"Wrong live role separation.")
    require(read(x.base/"rights.json")["startUser"].casefold()==user["Claimants"],"Unexpected Start grant.")
    return "Two verified Runtime sessions, five bound roles, separate engine and verified Start rights."


@check("F4","browser-direct-policy","browser-direct-entry")
def denials(x):
    x.ok("browser-identities")
    for page in ("policy","entry"):
        require(x.event("denial-"+page)["denied"] is True,"Direct access to "+page+" was allowed.")
        x.ok("browser-direct-"+page)
    return "The reviewer was denied both direct URLs."


@check("F5","grants")
def grants(x):
    x.ok("grants")
    actual=x.lookup("permissions")
    grants={(r["subject"],r["object"]):set(r["methods"]) for r in actual["entries"]}
    def methods(who,kind):
        return grants.get((who,x.p.obj(kind)),set())
    require(actual["operatorSaveDenied"] is True,"No verified negative Save probe.")
    for kind in ("line",x.p.draft):
        require(not methods("peer",kind),"The reviewer can access an editable draft object.")
    writes={"Create","Save","Delete","ModifyObject"}
    require(not writes & methods("peer","policy"),"The reviewer may change policy.")
    require(not writes & methods("peer","change") and all(not {"Save","Delete","ModifyObject"} & methods(who,"change")
            for who in ("owner","engine","operator")),"Policy history is mutable or writable by a reviewer.")
    for kind in x.p.frozen:
        require("Create" in methods("engine",kind) and all(not writes & methods(who,kind) for who in ("owner","peer","operator")),
                "A participant has direct decision or submitted-line writes, or the engine cannot create them.")
    return "Live method grants checked for both people and the engine. A read-only operator Save was refused."


@check("G1","browser-overall-entry")
def reopen(x):
    evidence=x.event("reopen")
    require(evidence["id"]==x.draft_ref("overall") and evidence["values"]=={"purpose":True,"costCentre":True},
            "The saved reference, purpose or cost centre failed to reload.")
    return "Closed the original tab and reopened the saved trip from its list."


@check("G2","browser-overall-entry")
def invalid(x):
    for key in ("invalid-header","invalid-receipt"):
        sample=x.sample(key)
        require(not x.rows("line",sample) and not x.rows("review",sample) and not sample["work"]["states"] and
                not sample["work"]["tasks"] and len(x.rows(x.p.draft,sample))==int(key=="invalid-receipt"),
                "The incomplete input created data or started work.")
    return "No header from blank input, no item without a receipt and no task."


@check("G3","browser-overall-entry")
def edited(x):
    ref=x.draft_ref("overall")
    first,second=x.case("overall")["lines"]
    def items(phase):
        rows=x.rows("line",x.sample("overall-"+phase))
        require(all(r["claim"]==ref for r in rows),"Line attached to a different claim.")
        return {r["description"]:r for r in rows}
    original=items("add-0")[first["description"]]
    changed=items("edit")[first["description"]]
    spare=items("add-spare")
    removed=items("remove")
    final=items("add-1")
    require(original["id"]==changed["id"] and equal_money(original["amount"],402) and equal_money(changed["amount"],425) and
            "Remove this item" in spare and list(removed)==[first["description"]] and
            removed[first["description"]]["id"]==original["id"] and len(final)==2,"Row selection, edit or removal failed.")
    for i,line in enumerate((first,second)):
        row=final[line["description"]]
        require(x.category("line",row,x.sample("overall-add-1"))==line["category"] and
                equal_money(row["amount"],line["amount"]) and
                row["date"][:10]==line["date"],"Wrong item category, date or amount.")
        x.file(row["receipt"],"overall-"+str(i))
    return "Added, changed and removed real items. Both retained receipts matched their uploads."


@check("G4","browser-overall-entry")
def total(x):
    e=x.event("total")
    rows=x.rows("line",x.sample("overall-add-1"))
    actual=sum(D(str(r["amount"])) for r in rows if r["claim"]==x.draft_ref("overall"))
    require(actual==500 and e["visible"] and equal_money(e["value"],actual),"Visible total did not reconcile to the two lines.")
    return "AED 500 was visible before submission and matched the saved lines."


@check("G5","browser-overall-send")
def single(x):
    row=x.task("overall","submitted","Managers")
    first=x.sample("overall-submitted")["work"]
    require(len(first["states"])==1 and len(first["tasks"])==1,"More than one process or assignment at submission.")
    instances=x.lookup("history")["instances"]
    reviews=x.rows("review")
    require(len(reviews)==len(instances) and len({r["claim"] for r in reviews})==len(reviews) and
            set(int(r["process"]) for r in reviews)==set(i["number"] for i in instances) and
            x.process("overall")["number"]==int(row["process"]),"Unexpected duplicate process, originator or instance.")
    return "One native process and manager assignment at submission, reconciled against K2 history."


def has_owner_literal(value):
    if isinstance(value,dict):
        return any(has_owner_literal(v) for v in value.values())
    if isinstance(value,list):
        return any(has_owner_literal(v) for v in value)
    return isinstance(value,str) and value.strip().casefold()=="#owner"


@check("H1","browser-lower","browser-restore")
def change(x):
    for key,before,after in (("lowered",150,120),("restored",120,150)):
        sample=x.sample("policy-"+key)
        row=one([r for r in x.rows("policy",sample) if r["category"]=="Meals"],"Missing unique Meals policy.")
        changes=x.rows("change",sample)
        match=one([r for r in changes if x.category("change",r,sample)=="Meals" and equal_money(r["before"],before)
                   and equal_money(r["after"],after)],"No matching policy change history.")
        require(equal_money(row["limit"],after) and x.lookup("scenario")["token"] in (match["reason"] or ""),
                "Limit or policy reason did not persist.")
        raw=sample["tables"][x.p.obj("change")]
        exact=one([r for r in raw if x.p.unpack("change",r)==match],"The policy edit lacks a unique audit row.")
        # The observer uses the alias "owner" when it sees the signed-in identity.
        # A literal alias or a separate row with the same reason cannot identify the editor.
        fields=x.p.schema[x.p.obj("change")]
        actor=x.p.records["change"].get("actor")
        require(any(v=="owner" and (actor is None or k==actor) and fields.get(k,{}).get("systemValue")=="ConnectedUserFQN"
                    for k,v in exact.items()),
                "The change persisted but its history did not identify the policy administrator.")
        require(not has_owner_literal(x.p.form("policy").get("commandFlow",{})),
                "A literal audit alias cannot identify the policy administrator.")
    return "Policy updated and restored with previous limits, reasons and actor."


APPROVE=("Managers","Approve")
PAY=("Finance","Approve")


@check("H2","browser-overall-manager")
def threshold(x):
    pending=x.task("overall","submitted","Managers")
    require(equal_money(pending["total"],500),"The submitted total is not AED 500.")
    sample=x.sample("overall-submitted")
    items=x.rows("snapshot",sample)
    require({x.category("snapshot",r,sample) for r in items if r["claim"]==x.ref("overall")}=={"Travel","Meals"},
            "Expected two categories.")
    x.task("overall","manager-decision","Finance")
    require(x.decisions("overall")[:1]==[APPROVE],"Manager approval did not precede Finance.")
    return "AED 425 Travel plus AED 75 Meals required Finance."


@check("H3","browser-below-manager")
def below(x):
    pending=x.task("below","submitted","Managers")
    require(equal_money(pending["total"],"499.99"),"Wrong below-threshold review total.")
    x.terminal("below",[APPROVE])
    return "AED 499.99 in Travel completed at manager approval."


@check("H4","browser-split-manager","browser-lower","browser-restore")
def split(x):
    for stamp,amount in (("policy-lowered",120),("split-submitted",120),("policy-restored",150),("split-manager-decision",150)):
        rows=x.rows("policy",x.sample(stamp))
        require(any(r["category"]=="Meals" and equal_money(r["limit"],amount) for r in rows),"Wrong limit at "+stamp+".")
    sample=x.sample("split-submitted")
    lines=[r for r in x.rows("snapshot",sample) if r["claim"]==x.ref("split")]
    require(len(lines)==2 and all(x.category("snapshot",r,sample)=="Meals" and equal_money(r["amount"],60) for r in lines),
            "Both meal lines must survive submission.")
    a=x.task("split","submitted","Managers")
    b=x.task("split","manager-decision","Finance")
    require(a["process"]==b["process"] and x.decisions("split")[:1]==[APPROVE],"The pending rule was lost.")
    return "Two AED 60 meals reached Finance under the submitted limit of 120 despite restoration to 150."


@check("H5","browser-always-manager","browser-hotel-manager")
def special(x):
    for key,category,amount in [("always","Equipment",1),("hotel","Hotels",300)]:
        sample=x.sample(key+"-submitted")
        lines=[r for r in x.rows("snapshot",sample) if r["claim"]==x.ref(key)]
        require(len(lines)==1 and x.category("snapshot",lines[0],sample)==category and equal_money(lines[0]["amount"],amount),
                "Expected one initial "+category+" item.")
        x.task(key,"manager-decision","Finance")
        require(APPROVE in x.decisions(key),"Missing prior manager approval.")
    return "Equipment and the exact hotel limit both reached Finance."


def query_seen(x,k,line):
    item=x.event(k+"-question")
    require(item["visible"],"Claimant did not see the assigned question.")
    row=x.task(k,"queried","Originator")
    rows=x.rows("question",x.sample(k+"-queried"))
    require(any(r["claim"]==row["claim"] and r["line"]==line and r["body"]==item["question"] for r in rows),
            "Question was not linked to the selected line.")


@check("I1","browser-always-amend")
def manager_query(x):
    row=x.task("always","submitted","Managers")
    line=one([r for r in x.rows("snapshot",x.sample("always-submitted")) if r["claim"]==row["claim"]],"No selected equipment line.")
    query_seen(x,"always",line["line"])
    require(x.decisions("always")[:1]==[("Managers","Query")],"No manager Query in task history.")
    return "The manager asked about the selected expense and the claimant saw the question."


@check("I2","browser-always-amend")
def respond(x):
    a=x.review("always",x.sample("always-submitted"))
    b=x.task("always","replied","Managers")
    response=x.event("always-answer")
    require(a["process"]==b["process"] and b["version"]!=a["version"] and equal_money(b["total"],"2.25"),
            "Expected the amended amount and version on the same workflow.")
    require(any(r["body"]==response["body"] and r["claim"]==a["claim"] for r in x.rows("reply",x.sample("always-replied"))),
            "The response could not be read back.")
    require(x.decisions("always")[:2]==[("Managers","Query"),("Originator","Respond")],"Unexpected response path.")
    return "The reply and corrected amount returned to the manager in the same instance."


@check("I3","browser-always-amend")
def versions(x):
    x.sample("always-replied")
    snapshots=[r for r in x.rows("snapshot") if r["claim"]==x.ref("always")]
    require(len(snapshots)==2 and len({r["version"] for r in snapshots})==2 and len({r["line"] for r in snapshots})==1,
            "Original and corrected submissions must be distinct versions of the same item.")
    require({D(str(r["amount"])) for r in snapshots}=={D(1),D("2.25")},"Original or corrected amount lost.")
    for row in snapshots:
        x.file(row["receipt"],"always-0")
    return "Both versions retained the actual receipt bytes and correct original and amended amounts."


@check("I4","browser-hotel-finance")
def withdrawn(x):
    row=x.task("hotel","manager-decision","Finance")
    line=one([r for r in x.rows("snapshot",x.sample("hotel-submitted")) if r["claim"]==row["claim"]],"Expected hotel line.")
    query_seen(x,"hotel",line["line"])
    x.terminal("hotel",[APPROVE,("Finance","Query"),("Originator","Withdraw")])
    require(row["claim"] in x.lookup("accounting")["skipped"],"A withdrawn claim reached accounting.")
    return "Finance asked a question, the claimant withdrew and the instance ended without posting."


@check("I5")
def due(x):
    x.sample("overall-manager-decision")
    seen=set()
    for key in NAMES:
        steps=x.process(key)["decisions"]
        if not steps:
            raise Missing("No completed work for "+key+".")
        m=["submitted","replied"]
        for d in steps:
            role=x.roles.get(d["task"])
            if role=="Originator":
                continue
            require(role in ("Managers","Finance"),"Unexpected deadline activity.")
            label=m.pop(0) if role=="Managers" else "manager-decision"
            row=x.task(key,label,role)
            day=date.fromisoformat(d["assigned"])
            days=3 if role=="Managers" else 2
            while days:
                day+=timedelta(days=1)
                days-=int(day.weekday()<5)
            require((row.get("due") or "")[:10]==day.isoformat(),"Wrong working-day due date for "+key+" "+role+".")
            seen.add(role)
    require(len(seen)==2,"No live due dates for both stages.")
    return "Actual assignments and persisted due dates agree on three and two weekdays."


@check("J1","browser-phone")
def mobile(x):
    item=x.event("phone")
    require(item["home"]["fits"] and item["entry"]["fits"] and len(item["home"]["usable"]) and
            set(item["entry"]["usable"])=={"purpose","costCentre","create"},"Phone overflow or unavailable action.")
    return "Home and populated entry fit 390 pixels and the tested controls were usable."


def approved_keys(x):
    for cutoff in ("overall-finance-decision","below-manager-decision","split-finance-decision","always-finance-decision","hotel-withdrawn"):
        x.sample(cutoff)
    approved=[]
    for key in NAMES:
        d=x.decisions(key)
        if x.process(key)["state"]=="Completed" and d and d[-1][1]=="Approve":
            approved.append(key)
    return approved


@check("J2","browser-history")
def chart(x):
    e=x.event("chart")
    names=[x.case(k)["title"] for k in NAMES]
    approved=approved_keys(x)
    require(len(approved) in range(1,len(names)),"Need different terminal outcomes to test chart filtering.")
    require(e["names"]==names and e["before"]==e["after"]==[True]*len(names) and
            e["filtered"]==[k in approved for k in NAMES],"History, chart filter or reset returned the wrong records.")
    if "keyboard" not in e:
        raise Missing("This capture lacks keyboard selection and reset evidence.")
    require(e["keyboard"]==e["filtered"] and e["keyboardReset"]==e["before"],
            "Keyboard selection or reset did not reproduce the chart result.")
    return "Pointer and keyboard selected only approved claims. Both resets restored all five."


@check("J3","browser-guide","browser-overall-manager")
def guidance(x):
    guide=x.event("guide")
    from logic import review_guide
    if "visible" not in guide:
        raise Missing("The guide capture does not identify visible controls.")
    labels=x.p.guide()
    review_guide(labels[name] for name in guide["visible"])
    opened=x.event("overall-manager-decision-opened")
    require(opened["scoped"] and opened["count"]>0 and opened["claim"] and opened["who"]=="peer","No scoped assigned review.")
    return "The reviewer opened matching work from the inbox. The guide covered entry through correction."


@check("J4","browser-register")
def register(x):
    approved=approved_keys(x)
    e=x.event("register")
    require(approved and "hotel" not in approved and x.process("hotel")["state"]=="Completed",
            "Need both approved and withdrawn cases.")
    expected=[k in approved for k in NAMES]
    require(e["keys"]==list(NAMES) and e["seen"]==e["matched"]==expected,
            "The visible payment register omitted an approved total or included a nonpayable claim.")
    for k,(text,amount) in zip(NAMES,e["values"]):
        if k in approved:
            require(text==x.case(k)["title"] and equal_money(amount,x.review(k)["total"]),"Payment register total differs from K2.")
    return "Approved amounts matched their register rows. The withdrawn claim was excluded."


def expected_day(completed):
    when=date.fromisoformat(completed)
    while True:
        when+=timedelta(days=1)
        if when.day in (10,25):
            return when.isoformat()


def verify_file(raw,ref,cost,lines,expected,due):
    rows=list(csv.reader(io.StringIO(raw.decode("utf-8"))))
    require(len(rows)==1+len(lines) and all(len(r)==54 and r[1]==str(ref) and r[2]==cost and r[4]=="AED" and
        r[7]==due for r in rows),"Wrong accounting row count, width, claim, cost centre, currency or payment day.")
    require(rows[0][0]=="31" and all(r[0]=="40" for r in rows[1:]),"Wrong posting keys.")
    debits=[]
    for line in lines:
        amount=D(str(line["amount"]))
        vat=(amount/D(6)).quantize(D("0.01"),rounding=ROUND_HALF_UP)
        debits.append((amount,amount-vat,vat,line["description"],str(line["category"])))
    actual=[(D(r[3]),D(r[5]),D(r[6]),r[8],r[9]) for r in rows[1:]]
    require(sorted(actual)==sorted(debits),"Debit amounts, VAT or submitted item details differ.")
    require(all(sum(r[i] for r in debits)==D(rows[0][c]) for i,c in enumerate((3,5,6))) and
            D(rows[0][3])==D(str(expected)),"Export does not balance to the final decision.")


@check("J5","accounting")
def reconciliation(x):
    report=x.lookup("accounting")
    completed=approved_keys(x)
    require(set(completed)==set(NAMES)-{"hotel"} and not report["failed"] and len(report["exports"])==len(completed),
            "Expected four actual approved versions and one withdrawal.")
    expected_files=set()
    for key in completed:
        row=x.review(key)
        entry=one([r for r in report["exports"] if r["claim"]==row["claim"]],"Expected one export per payable claim.")
        require(entry["process"]==row["process"] and entry["version"]==row["version"] and entry["injected"] and
            not entry["first"]["replayed"] and entry["again"]["replayed"] and entry["conflict"] and
            entry["first"]["key"]==entry["again"]["key"],"Wrong version or non-idempotent retry.")
        name=entry["first"]["key"]
        require(len(name)==64 and all(c in "0123456789abcdef" for c in name),"Invalid local posting identity.")
        path=x.ev/"exports"/(name+".csv")
        expected_files.add(path.name)
        raw=contents(path)
        x.used.append("exports/"+path.name)
        require(digest(raw)==entry["first"]["hash"]==entry["again"]["hash"],"The retry changed payment content.")
        lines=[r for r in x.rows("snapshot") if r["claim"]==row["claim"] and r["version"]==row["version"]]
        verify_file(raw,row["claim"],x.case(key)["cost"],lines,row["total"],expected_day(x.process(key)["completed"]))
    require(len(expected_files)==len(completed) and {f.name for f in (x.ev/"exports").iterdir()}==expected_files,
            "Unexpected duplicate or pending files.")
    return "Four real approved versions reconciled to 54-column local files after interruption and retry."


def application(folder,docs,code,reason="No deployment evidence."):
    if set(RULES)!={a+str(i) for a in "FGHIJ" for i in range(1,6)}:
        raise ValueError("Incomplete Runtime rubric.")
    results={}
    proof=Proof(folder,docs,code) if folder else None
    for key,(fn,dependent) in RULES.items():
        if not proof:
            results[key]=dict(status="unverified",category="missing evidence",reason=reason,evidence=[])
            continue
        proof.used=[]
        try:
            message=fn(proof)
            status="pass"
        except Missing as exc:
            status,message="unverified",str(exc)
            for stage in dependent:
                if (proof.ev/(stage+".failed.json")).is_file():
                    failure=proof.lookup(stage+".failed")
                    status,message="broken",failure.get("reason","K2 stopped at "+stage+".")
                    break
        except Broken as exc:
            status,message="broken",str(exc)
        except (KeyError,IndexError,TypeError,ValueError,ArithmeticError,AttributeError,StopIteration,csv.Error) as exc:
            status,message="broken","The observed result did not match the declared mapping or record shape."
            if isinstance(exc,KeyError):
                message+=" Check "+str(exc)[:70]+"."
        category=("verified" if status=="pass" else "missing evidence" if status=="unverified" else
                  "invalid mapping" if message.startswith("The observed result did not match") else "wrong outcome")
        if status=="unverified" and message.startswith("Review the guide"):
            category="needs review"
        results[key]=dict(status=status,category=category,reason=message,evidence=list(dict.fromkeys(proof.used)))
    return results
