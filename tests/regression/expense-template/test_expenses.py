"""Ephemeral test data. Never register this fixture as a benchmark result."""
from datetime import date
import copy
import csv
import io
import json
from pathlib import Path
import subprocess
import tempfile
import unittest
from uuid import uuid4

from bridge import card, inventory
from evidence import Evidence, digest, read
from rubric import working_date

CODE = "TST"
BUILD = dict(mode="release", suite="1.12.0", revision="a"*40)
GOOD = dict(status="passed", local=5, simulated=2)
ROOT = Path(__file__).resolve().parents[3]
SCRIPTS = ROOT / "skills/k2-builder/scripts"


def sample(code=CODE):
    return dict(shortCode=code, title="Staff expenses", synthetic=True, pattern="smartbox-expenses",
                applicationDesign=dict(storage="smartbox", access="roles", documents="k2", uiHost="k2", styleProfile=False),
                model=dict(Claim=dict(ClaimId="AutoNumber", Purpose="Text", CostCentre="Text"),
                           Line=dict(LineId="AutoNumber", ClaimId="Number", ExpenseDate="Date", Category="Text",
                                     Description="Text", Amount="Decimal", Receipt="File"),
                           Policy=dict(Category="Text", FinanceFrom="Decimal", Reason="Text"),
                           Review=dict(ClaimId="Number", ProcessId="Number", Status="Text", Stage="Text",
                                       Total="Decimal", NeedsFinance="YesNo")),
                methods=dict(add="Create", open="Load", edit="Save", remove="Delete", list="GetList"),
                currency="AED", financeFrom="500", requireDocument=True,
                approvalMatrix=[dict(category=k, financeFrom=v) for k, v in
                                [("Meals", "150"), ("Travel", "500"), ("Hotels", "300"), ("Equipment", "0")]],
                workflow=dict(managerDays=3, financeDays=2, correction="$originator", resumeAt="Manager",
                              combine="SumByCategory", match="Any", freeze=True, notify=False),
                report=dict(source="Review", method="GetList", group="Status", aggregate="COUNT"),
                accounting=dict(columns=54, headerKey="31", lineKey="40", postingDays=[10, 25], vatPercent="20", mode="local"))


def write(path, data):
    path.write_text(json.dumps(data, indent=2)+"\n", encoding="utf-8")
    return data


def populate(root):
    root.mkdir()
    ev = root/"evidence"
    ev.mkdir()

    def receipt(key, **data):
        return write(ev/(key+".json"), dict(code=CODE, **data))

    def save(key, data):
        return write(root/(key+".json"), data)

    def stamp(i):
        return f"2026-12-21T14:01:{i:02d}.0000000Z"

    b = save("brief", sample())
    original = digest((root/"brief.json").read_bytes())
    begin = dict(code=CODE, kind=b["pattern"], build=BUILD, started=stamp(0), inputSha256=original, generatedBriefSha256=original)
    save("run", begin)
    save("discovery", dict(waves=["native"]))
    steps = []
    for i, name in enumerate(["Generate", "Deploy", "Test", "Inspect", "Export", "Verify"], 1):
        steps.append(save("native-"+name+".done", dict(code=CODE, phase="native", step=name, started=stamp(i), ended=stamp(i+1))))
    save("run-result", dict(operations=steps, code=CODE, build=BUILD, finished=stamp(8)))
    for role, account in zip(["Claimants", "PolicyAdmins", "Managers", "Finance", "Engine"], ["a", "a", "b", "b", "c"]):
        save("role-"+role, dict(role=dict(name="TST."+role, Users=["TEST:"+account])))
    save("rights", dict(startUser="TEST:a"))
    save("k2-data-access", dict(code=CODE, singleClaimantPilot=True))
    folder = "TST.Staff expenses WFs"
    process = folder+"\\TST.Review expenses"
    save("trial", dict(code=CODE, process=process))
    screens = [dict(name="TST."+name, tabs=[dict(name="Tasks", worklist=dict(processFolder=folder))])
               for name in ("Desk", "Home", "Manager", "Finance", "Correction", "Reconcile", "Setup")]
    views = [dict(name="TST."+n) for n in ["Matrix", "Limits", "Changes", "Rationale"] + ["Panel"+str(i) for i in range(22)]]
    save("forms", dict(application=dict(forms=screens, views=views, theme="Lithium", initialization="server", debugTables=True, checkIn=True)))
    targets = [dict(name=s["name"], kind=kind, roles=["PolicyAdmins"]) for kind, listing in
               (("Form", screens), ("View", views)) for s in listing]
    save("policy", dict(code=CODE, targets=targets))
    receipt("access", checked=True, effective=["Verified 33 ACLs. Execute allowed 18, denied 15, unrestricted account checks excluded 0."])
    stores = "Claim Line Review Round Policy Change Route Ticket Entry Reply Question Posting".split()
    obj = [dict(systemName="TST_"+s, properties=[dict(name=k, type=v, key=i == 0) for i,(k,v) in
                                                 enumerate(b["model"].get(s, {}).items())]) for s in stores]
    root_name = "K2 Skills\\TST.Staff expenses"
    save("data", dict(application=dict(rootCategoryPath=root_name), smartObjects=obj))
    boxes = [dict(name=v["systemName"], kind="SmartObject", id=str(uuid4())) for v in obj]
    save("box-ids", dict(code=CODE, objects=boxes))
    queries = []
    for name, src, params, fields in [
        ("ReviewClock","Review","ClaimKey","ManagerDue FinanceDue"),
        ("Cursor","Line","ClaimKey Previous","NextId"),
        ("ByStatus","Review","","Status Claims"),
        ("Preview","Line","ClaimKey","Items Total Checks"),
        ("Evaluate","Entry","Batch Limit1 Limit2 Limit3 Limit4","Total NeedsFinance Checks Basis Sum1 Sum2 Sum3 Sum4")
    ]:
        queries.append(dict(name="TST_"+name, id=str(uuid4()), method="List", source="TST_"+src, fields=fields.split(), parameters=params.split()))
    receipt("queries", queries=queries)
    artifacts = boxes+[dict(kind="SmartObject", **q) for q in queries]+[dict(id=str(uuid4()), **s) for s in targets]
    save("deployed", receipt("inventory", artifacts=artifacts, root=root_name))
    tasks, nodes = {}, []
    for stage, who in (("Manager","$role:TST.Managers"),("Finance","$role:TST.Finance"),("Correction","$originator")):
        tasks[stage.lower()] = dict(name="TST."+stage, assignees=[who], formUrl="/Form/TST."+stage+"/", notification=dict(enabled=False))
        nodes.append(dict(title="TST."+stage, children=[dict(configuration=dict(sendNotification=False))]))
    save("graph", dict(nodes=nodes, externalReferenceDefinitions=[dict(systemName="TST_Review")]))
    save("routing", dict(workflow=dict(kind="smartbox-review", publish=True, smartBoxReview=tasks)))
    grants = []
    for s in stores:
        for user in ["engine","owner","peer","operator"]:
            if user == "peer" and s in ["Claim","Line","Ticket","Policy"] or user == "owner" and s == "Posting":
                continue
            methods = ["GetList","Load"]
            if user == "engine" or user == "owner" and s in ("Claim","Line","Ticket"):
                methods.append("Create")
            if user == "owner" and s == "Policy" or user == "engine" and s == "Review":
                methods.append("Save")
            grants.append(dict(subject=user, object="TST_"+s, methods=methods))
    receipt("permissions", entries=grants, operatorSaveDenied=True)
    tables = {s:[] for s in stores}
    events = []
    def mark(event, **data):
        events.append(dict(event=event, **data))
    for r in b["approvalMatrix"]:
        tables["Policy"].append(dict(Category=r["category"], FinanceFrom=r["financeFrom"], ManagerRule="Always"))
    receipt("seed", tables=tables)
    for old,new in [(150,120),(120,150)]:
        reason="Test "+str(new)
        tables["Change"].append(dict(ChangeId=new if old==150 else 155, Category="Meals", BeforeLimit=str(old), AfterLimit=str(new), Reason=reason))
        mark("matrix applied", category="Meals", before=str(old), target=str(new), reason=reason)
    for key in ("owner identity","peer identity","empty submission blocked","missing receipt blocked","draft item removed","submitted without a draft",
                "no repeat submit","frozen original and question","edited item retained receipt","matrix reason required",
                "threshold applied","pending rule retained","claimant guide","completed history","status chart and reset","keyboard filter"):
        mark(key)
    mark("draft reopened", reference=11)
    mark("phone layout", width=390, home=True, entry=True)
    for name in ("Home","Setup"):
        mark("peer denied",page=name)
    tag = "abcd1234"
    receipt("scenario", id=tag, date="2026-12-20")
    histories = []
    for i,(kind,amounts,keys,total,status,basis,actions) in enumerate([
        ("Travel",["499.73","0.27"],["rail","bag"],"500.00","Approved","Overall","MQ CR MA FQ CR MA FA"),
        ("Travel",["499.99"],["site"],"499.99","Approved","Manager only","MA"),
        ("Meals",["60.00","60.00"],["part1","part2"],"120.00","Declined","Meals","MA FD"),
        ("Equipment",["1.00"],["equipment"],"1.00","Withdrawn","Equipment","MA FQ CW"),
        ("Hotels",["300.00"],["stay"],"300.00","Declined","Hotels","MA FD")
    ],1):
        ref, pi = i+10,i+50
        title = "Claim "+str(i)
        header = dict(ClaimId=ref, Purpose=title, CostCentre="C10"+str(i))
        tables["Claim"].append(dict(CanSubmit=False, **header))
        tables["Ticket"].append(dict(ClaimId=ref))
        mark("total shown",claim=i,amount=total)
        mark("submitted",claim=i,reference=ref)
        lines = []
        decisions=[]
        for pair in actions.split():
            stage = dict(M="Manager",F="Finance",C="Correction")[pair[0]]
            action = dict(A="Approve",D="Decline",W="Withdraw",Q="Query",R="Respond")[pair[1]]
            if pair[0] != "C":
                mark("review due",stage=stage,purpose=title,due="2026-12-24" if pair[0]=="M" else "2026-12-23")
            decisions.append(dict(actor="owner" if pair[0]=="C" else "peer", assigned="2026-12-21", task="TST."+stage,action=action))
            mark("task completed",stage=stage,action=action,claim=i)
        histories.append(dict(claim=ref,number=pi,state=status,origin="owner",completed="2026-12-21",decisions=decisions))
        for n,(amount,name) in enumerate(zip(amounts,keys)):
            number = 100*ref+n
            buffer = ("Synthetic expense "+tag+" "+name+"\n").encode()
            file = dict(bytes=len(buffer),name=name+".txt",sha256=digest(buffer).lower())
            mark("receipt staged",claim=i,name=file["name"],sha256=file["sha256"],number=number)
            if name=="rail":
                mark("reviewer downloaded receipt",**file)
            lines.append(dict(ClaimId=ref,LineId=number,ExpenseDate="2026-12-20",Category=kind,Amount=amount,Receipt=file,
                              Description="Rail to airport" if name=="rail" else name))
        tables["Line"].extend(lines)
        for k in range(3 if i==1 else 1):
            key = i*10+k
            tables["Round"].append(dict(RoundId=key,ClaimId=ref,ProcessId=pi))
            route = dict(RoundId=key,ClaimId=ref,Total=total,OverallFrom="500",NeedsFinance=i!=2)
            for j,category in enumerate(b["approvalMatrix"],1):
                route["Sum"+str(j)] = total if category["category"]==kind else "0"
                route["Limit"+str(j)] = "120" if i==3 and j==1 else category["financeFrom"]
            tables["Route"].append(route)
            for line in lines:
                row=dict(RoundId=key,**line)
                if i==1 and k==0 and row["Description"]=="Rail to airport":
                    row["Description"]="Rail fare"
                tables["Entry"].append(row)
            if i==1 and k<2 or i==4:
                tables["Question"].append(dict(ClaimId=ref,RoundId=key,LineId=lines[k]["LineId"],
                                               Stage="Manager" if i==1 and k==0 else "Finance",Body="Confirm"))
                if i==1:
                    tables["Reply"].append(dict(ClaimId=ref,RoundId=key,Body="Confirmed"))
        tables["Review"].append(dict(ProcessId=pi,RoundId=key,Status=status,Stage="Complete",Claimant="owner",
                                     Total=total,NeedsFinance=i!=2,Basis=basis,**header))
    receipt("history",active=0,processSet=10,process=process,instances=histories)
    receipt("journey",journey=b["pattern"],complete=True,passed=events)
    postings=[]
    for i, parts, gross, net in [(1,[("416.44","83.29"),("0.23","0.04")],"500.00","416.67"),
                                  (2,[("416.66","83.33")],"499.99","416.66")]:
        ref = i+10
        slug = CODE+"-"+str(ref)
        name = slug+".csv"
        buf = io.StringIO()
        writer = csv.writer(buf)
        base = [""]*54
        base[0:5]=[slug,"20261221","20261221","12",slug]
        base[8] = "AED"
        hdr=list(base)
        hdr[9:11]=["31","EMPLOYEE"]
        hdr[12]=gross
        hdr[18]="20261225"
        writer.writerow(hdr)
        for j,(value,tax) in enumerate(parts):
            row=list(base)
            row[9:11]=["40","EXPENSE"]
            row[12]=value
            row[15]=tax
            row[16]=f"Receipt {100*ref+j} Travel"
            row[21]="C10"+str(i)
            writer.writerow(row)
        data = buf.getvalue().encode()
        (ev/name).write_bytes(data)
        h=digest(data).lower()
        postings.append(dict(claim=ref,file=name,completed="2026-12-21",due="2026-12-25",rows=len(parts)+1,
                             gross=gross,net=net,vat="83.33",sha256=h,retriedHash=h,interruptedBeforePublish=True))
        tables["Posting"].append(dict(ClaimId=ref,Total=gross,Net=net,VAT="83.33",FileName=name,CompletedOn="2026-12-21",DueOn="2026-12-25"))
    receipt("payments",mode="local",postings=postings,skipped=[13,14,15])
    receipt("register",journey=b["pattern"],complete=True,passed=[dict(event="owner identity"),dict(event="peer identity"),
            dict(event="payment register",files=[r["file"] for r in postings])])
    receipt("state",tables=tables)
    for name in ("history","phone","claim","matrix","phone-entry"):
        (ev/(name+".png")).write_bytes(b"\x89PNG\r\n\x1a\n"+bytes(8)+(390).to_bytes(4,"big")+bytes(1024))
    save("qualification",dict(code=CODE,kind=b["pattern"],revision=BUILD["revision"],suite=BUILD["suite"],
                              files=inventory(root),local=5,simulated=2))


class ExpenseChecks(unittest.TestCase):
    def setUp(self):
        tmp = tempfile.TemporaryDirectory(prefix="native-expenses-")
        self.addCleanup(tmp.cleanup)
        self.root = Path(tmp.name)/CODE
        populate(self.root)

    def grade(self, changes=None, gate=GOOD):
        p=Evidence(self.root,code=CODE,release=BUILD,captured=inventory(self.root))
        if changes:
            changes(p)
        return card(dict(code=CODE),p,gate)

    def test_all_observations(self):
        result=self.grade()
        self.assertEqual(result["percent"],100,[(r["id"],r["reason"]) for r in result["checks"] if r["status"]!="pass"])
        self.assertEqual(result["verdict"],"All checks verified")

    def test_cash_and_authority_mutations(self):
        cases=[
            ("C1",lambda p:p.project("box-ids.json")["objects"][2].update(id=str(uuid4()))),
            ("C2",lambda p:p.receipt("queries")["queries"][0].update(parameters=["Ref"])),
            ("C3",lambda p:p.receipt("inventory")["artifacts"][0].update(id=str(uuid4()))),
            ("C4",lambda p:p.obj("graph.json")["nodes"][0]["children"][0]["configuration"].update(sendNotification=True)),
            ("D1",lambda p:p.obj("role-Managers.json")["role"].update(Users=["TEST:a"])),
            ("D2",lambda p:p.receipt("access").update(checked=False)),
            ("D3",lambda p:p.receipt("permissions")["entries"].append(dict(subject="peer",object="TST_Line",methods=["Load"]))),
            ("D4",lambda p:next(r for r in p.receipt("permissions")["entries"] if r["subject"]=="owner" and r["object"]=="TST_Entry")["methods"].append("Save")),
            ("D5",lambda p:p.receipt("permissions").update(operatorSaveDenied=False)),
            ("E1",lambda p:p.event("draft reopened").update(reference=1)),
            ("E2",lambda p:p.tables()["Line"].append({})),
            ("E3",lambda p:p.tables()["Line"][1].update(ClaimId=12)),
            ("E4",lambda p:p.events("total shown")[0].update(amount="499.99")),
            ("E5",lambda p:p.tables()["Ticket"].append(dict(ClaimId=11))),
            ("F1",lambda p:p.tables()["Line"][1]["Receipt"].update(sha256="0"*64)),
            ("F2",lambda p:p.event("reviewer downloaded receipt").update(bytes=0)),
            ("F3",lambda p:p.tables()["Entry"][0].update(Description="Rail to airport")),
            ("F4",lambda p:p.tables()["Question"][0].update(LineId=1101)),
            ("F5",lambda p:p.tables()["Reply"][0].update(Body=" ")),
            ("G1",lambda p:p.receipt("seed")["tables"]["Policy"][1].update(ManagerRule="Optional")),
            ("G2",lambda p:p.tables()["Change"][1].update(Reason="")),
            ("G3",lambda p:p.claim(3).update(Basis="Overall")),
            ("G4",lambda p:p.row("Route",ClaimId=13).update(Limit1="150")),
            ("G5",lambda p:p.tables()["Route"][0].update(Sum2="499.99")),
            ("H1",lambda p:p.run(1)["decisions"].pop()),
            ("H2",lambda p:p.claim(2).update(NeedsFinance=True)),
            ("H3",lambda p:p.run(4)["decisions"][-1].update(action="Approve")),
            ("H4",lambda p:p.run(5)["decisions"][-1].update(action="Approve")),
            ("H5",lambda p:p.run(1)["decisions"][-1].update(actor="owner")),
            ("I1",lambda p:p.events("review due")[0].update(due="2026-12-25")),
            ("I2",lambda p:p.event("claimant guide").update(event="other")),
            ("I3",lambda p:p.event("status chart and reset").update(event="other")),
            ("I4",lambda p:p.event("keyboard filter").update(event="other")),
            ("I5",lambda p:p.event("phone layout").update(home=False)),
            ("J1",lambda p:p.tables()["Posting"].append(dict(ClaimId=13))),
            ("J2",lambda p:p.cache.update({"evidence/TST-11.csv":p.raw("evidence/TST-11.csv").replace(b",31,",b",32,")})),
            ("J3",lambda p:p.tables()["Posting"][0].update(VAT="83.34")),
            ("J4",lambda p:p.tables()["Posting"][0].update(DueOn="2026-12-26")),
            ("J5",lambda p:p.receipt("payments")["postings"][0].update(interruptedBeforePublish=False)),
        ]
        for key,mutate in cases:
            with self.subTest(key=key):
                result=self.grade(mutate)
                self.assertIn(key,[c["id"] for c in result["checks"] if c["status"]=="broken"])
        self.assertLess(self.grade(gate={"status":"rejected"})["percent"],100)

    def test_invalid_but_readable_design(self):
        d=self.root.parent/"attempt"
        d.mkdir()
        path=d/"brief.json"
        write(path,sample())
        b=read(path)
        for key, fn in [
                ("A1",lambda b:b["applicationDesign"].update(storage="sql")),
                ("A2",lambda b:b["model"]["Claim"].update(ClaimId="Number")),
                ("A3",lambda b:b["model"]["Line"].update(Receipt="Text")),
                ("A4",lambda b:b["model"]["Review"].update(NeedsFinance="Text")),
                ("A5",lambda b:b["methods"].update(edit="Update")),
                ("B1",lambda b:b.update(financeFrom="501")),
                ("B2",lambda b:b["approvalMatrix"][2].update(financeFrom="90")),
                ("B3",lambda b:b["workflow"].update(freeze=False)),
                ("B4",lambda b:b["workflow"].update(managerDays=True)),
                ("B5",lambda b:b["accounting"].update(headerKey="30"))]:
            with self.subTest(key=key):
                answer=copy.deepcopy(b)
                fn(answer)
                write(path,answer)
                p=Evidence(d,code=CODE,original=digest(path.read_bytes()))
                result=card(dict(code=CODE),p,{"status":"incomplete"},blocked=True)
                self.assertEqual(result["percent"],18)
                self.assertEqual([c["id"] for c in result["checks"] if c["status"]=="broken"],[key])

    def test_original_submission_when_generation_stops(self):
        answer = self.root / "brief.json"
        original = digest(answer.read_bytes())
        empty = self.root / "stopped"
        empty.mkdir()
        p = Evidence(empty, code=CODE, original=original, captured={}, submission=answer)
        result = card({"code": CODE}, p, {"status": "incomplete"})
        self.assertEqual(result["percent"], 20)
        self.assertEqual(result["counts"]["unverified"], 40)
        with self.assertRaises(ValueError):
            Evidence(empty, original="0"*64, submission=answer)
        submitted = self.root / "original.json"
        altered = read(answer)
        altered["model"]["Claim"]["CostCentre"] = "Number"
        write(submitted, altered)
        prior = digest(submitted.read_bytes())
        begin = read(self.root / "run.json")
        begin["inputSha256"] = prior
        write(self.root / "run.json", begin)
        p = Evidence(self.root, code=CODE, original=prior, submission=submitted)
        self.assertIn("differs", str(p.root_error))
        self.assertEqual(card({"code": CODE}, p, GOOD)["percent"], 18)

    def test_captured_timeline_and_evidence_changes(self):
        records=inventory(self.root)
        log=self.root/"evidence/payments.json"
        log.write_text("{}",encoding="utf-8")
        proof=Evidence(self.root,captured=records)
        self.assertIn("J1",card({},proof,GOOD)["criticalFailures"])
        end=self.root/"run-result.json"
        run=read(end)
        run["operations"].reverse()
        write(end,run)
        self.assertTrue(Evidence(self.root).issues)
        self.assertLess(self.grade()["percent"],100)

    def test_business_days(self):
        for i in range(7):
            self.assertEqual(working_date(date(2026,12,21+i),3).day,(24,25,28,29,30,30,30)[i])

    def test_local_export_and_data_contract(self):
        result=subprocess.run(["pwsh","-NoProfile","-NonInteractive","-File",str(Path(__file__).with_name("test_expenses.ps1")),
                               str(self.root)],capture_output=True,text=True,timeout=45)
        self.assertEqual(result.returncode,0,result.stderr[-600:])


if __name__=="__main__":
    unittest.main()
