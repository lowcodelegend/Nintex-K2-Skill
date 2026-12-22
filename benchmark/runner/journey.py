"""Business scenarios run solely through the candidate's Runtime controls. Independent SDK reads only."""
from datetime import date,timedelta
from decimal import Decimal
import secrets
import time

from logic import Project, Broken
from observer import Observer, Browser, Interaction, ObserverError, sample_file
from work import write


def expect(ok,description):
    if not ok:
        raise Interaction(description)


def examples(code):
    token=secrets.token_hex(3)
    when=(date.today()-timedelta(days=1)).isoformat()
    def claim(key,title,*items):
        lines=[dict(description=text,category=cat,amount=amt,date=when) for text,cat,amt in items]
        return key,dict(title=title+" "+token,cost="C0"+str(820+len(title)),lines=lines,
                        total=str(sum(Decimal(k["amount"]) for k in lines)))
    return dict(code=code,token=token,claims=dict([
        claim("overall","Training trip",("Outbound train","Travel","425.00"),("Team lunch","Meals","75.00")),
        claim("below","Site visit",("Return train","Travel","499.99")),
        claim("split","Planning day",("Breakfast","Meals","60.00"),("Lunch","Meals","60.00")),
        claim("always","New starter",("Cable","Equipment","1.00")),
        claim("hotel","Overnight support",("One night","Hotels","300.00"))]))


class Journey(Observer):
    def __init__(self,folder,skills,environment,docs,browser):
        super().__init__(folder,skills,environment)
        self.p=Project(docs,self.code)
        self.ui=docs["ui.json"]
        self.b=browser
        self.scenario=examples(self.code)
        self.claims=self.scenario["claims"]
        self.token=self.scenario["token"]
        self.extensions=""
        try:
            receipt=self.p.controls(self.p.form("entry"))[self.p.widget("entry","receipt")]
            self.extensions=receipt.get("allowedTypes","")
        except (KeyError,StopIteration,TypeError):
            pass
        write(self.ev/"scenario.json",self.scenario)

    def screenshot(self,name):
        try:
            self.b("shot",name=name)
        except Interaction:
            self.failures.append(name)

    def screen(self,key,who="owner",**kwargs):
        return self.b("open",who=who,page=key,**kwargs)

    def start_trip(self,phone=False):
        self.screen("home",phone=phone)
        if "new" in self.ui["home"]:
            self.b("click",key="new")
            self.b("switch",page="entry")
        else:
            self.screen("entry",phone=phone)
        self.b("ready",key="purpose")

    def home(self):
        with self.stage("identities"):
            a=self.screen("home")
            self.screenshot("home")
            b=self.screen("inbox","peer")
            self.screenshot("inbox")
            self.record("session",owner=a,peer=b)
        if self.completed["identities"]:
            for page in ["entry","policy"]:
                with self.stage("direct-"+page):
                    result=self.screen(page,"peer",deny=True)
                    self.record("denial-"+page,**result)
                    expect(result["denied"],"Reviewer could open "+page)
        with self.stage("guide"):
            self.screen("guide")
            self.record("guide",**self.b("guide",labels=self.p.guide()))
        with self.stage("phone"):
            self.screen("home",phone=True)
            home=self.b("fits",keys=["new"] if "new" in self.ui["home"] else [])
            self.screenshot("phone-home")
            if "new" in self.ui["home"]:
                self.b("click",key="new")
                self.b("switch",page="entry")
            else:
                self.screen("entry",phone=True)
            self.b("fill",values=dict(purpose="Training trip",costCentre="C0870"))
            entry=self.b("fits",keys=["purpose","costCentre","create"])
            self.record("phone",home=home,entry=entry)
            self.screenshot("phone-entry")
            self.b("close")

    def create(self,key):
        item=self.claims[key]
        self.start_trip()
        if key=="overall":
            feedback=self.b("click",key="create")
            self.sample("invalid-header",tasks=True)
            self.record("invalid-header",**feedback)
            if not self.b("visible",key="create"):
                self.start_trip()
        self.b("fill",values={"purpose":item["title"],"costCentre":item["cost"]})
        self.b("click",key="create")
        self.sample(key+"-draft",lambda s:any(r["purpose"]==item["title"] for r in self.rows(self.p.draft,s)),timeout=5)
        matches=[r for r in self.rows(self.p.draft) if r["purpose"]==item["title"]]
        expect(len(matches)==1,"Expected one draft from the entry Form.")
        self.b("ready",key="add")
        if key=="overall":
            self.b("close")
            self.screen("home")
            self.b("select",key="drafts",value=item["title"])
            self.b("switch",page="entry")
            result=self.b("compare",values={"purpose":item["title"],"costCentre":item["cost"]})
            self.record("reopen",values=result,id=matches[0]["id"])
            self.screenshot("reopened")
        return matches[0]["id"]

    def add(self,key,fields,suffix,blank=False):
        if "newLine" in self.ui["entry"] and self.b("visible",key="newLine"):
            self.b("click",key="newLine")
        self.b("fill",values=fields)
        if blank:
            feedback=self.b("click",key="add")
            self.sample("invalid-receipt",tasks=True)
            self.record("invalid-receipt",**feedback)
            if self.rows("line"):
                raise Interaction("A line without a receipt was saved.")
        doc=sample_file(self.token+"-"+key+"-"+suffix,self.extensions)
        receipt=self.b("file",file=doc)
        self.record("file-"+key+"-"+suffix,**receipt)
        self.b("click",key="add")
        self.sample(key+"-add-"+suffix,lambda s:any(
            row.get("description")==fields["description"] for row in self.rows("line",s)),timeout=5)
        expect(any(r["description"]==fields["description"] for r in self.rows("line")),"Expected the new line in SmartBox.")

    def edit(self,old,new_amount,*,task=False):
        opts={"section":"entry"} if task else {}
        self.b("select",key="lines",value=old["description"],**opts)
        self.b("compare",values={"description":old["description"]},**opts)
        self.b("fill",values={"amount":new_amount},**opts)
        self.b("click",key="edit",**opts)

    def exercise_lines(self,key):
        item=self.claims[key]
        if key=="overall":
            first=item["lines"][0]
            self.add(key,dict(first,amount="402.00"),"0",blank=True)
            self.edit(first,first["amount"])
            self.sample(key+"-edit")
            spare=dict(first,description="Remove this item",amount="7.26")
            self.add(key,spare,"spare")
            self.b("select",key="lines",value=spare["description"])
            self.b("click",key="remove")
            self.sample(key+"-remove")
        for idx,row in enumerate(item["lines"]):
            if key!="overall" or idx:
                self.add(key,row,str(idx))
        if key=="overall":
            visible=self.b("texts",key="summary",values=[],money=[item["total"]])
            self.record("total",value=item["total"],visible=visible["money"][0])
            self.screenshot("review-before-submit")

    def work(self,key,phase,expected=None):
        item=self.claims[key]
        def ready(s):
            try:
                ref=self.p.published_key(self.ref[key],self.rows("claim",s))
            except Broken as exc:
                raise Interaction(str(exc)) from exc
            if ref is None:
                return False
            current=[x for x in self.rows("review",s) if str(x.get("claim"))==str(ref)]
            if not current:
                return False
            pending=[w for w in s["work"]["tasks"] if str(w["instance"])==str(current[0].get("process"))]
            if expected is None:
                return not pending and int(current[0]["process"]) not in s["work"]["activeInstances"]
            return any(w["task"] in self.tasks[expected] for w in pending)
        sample=self.sample(key+"-"+phase,lambda s:"Error" in s["work"]["states"] or ready(s),tasks=True,timeout=18)
        if "Error" in sample["work"]["states"]:
            self.engine_error=True
            raise Interaction("K2 reported a workflow error at "+phase+". Further launches stopped.")
        expect(ready(sample),"Expected "+(expected+" work" if expected else "a completed workflow")+" for "+item["title"].split()[0])

    def submit(self,key):
        self.b("click",key="submit")
        self.work(key,"submitted","manager")
        self.b("close")

    def change(self,amount,reason,label):
        self.screen("policy")
        self.b("select",key="matrix",value="Meals")
        self.b("fill",values=dict(limit=amount,reason=reason))
        self.b("click",key="save")
        self.sample("policy-"+label,lambda s:any(
            r["category"]=="Meals" and Decimal(str(r["limit"]))==Decimal(amount) for r in self.rows("policy",s)),timeout=5)
        self.screenshot("policy-"+label)
        self.b("close")
        expect(any(r["category"]=="Meals" and Decimal(str(r["limit"]))==Decimal(amount) for r in self.rows("policy")),
               "Changing the approval matrix did not persist.")

    def decide(self,key,page,action,phase,next_page=None,question=None,answer=None):
        item=self.claims[key]
        actor="owner" if page=="correction" else "peer"
        opened=self.b("task",who=actor,page=page,title=item["title"],inbox=self.p.worklist_page(actor))
        self.record(key+"-"+phase+"-opened",**opened)
        expect(opened["claim"],"The task did not show the expected claim.")
        if page=="correction":
            message=self.b("texts",values=[question])
            self.record(key+"-question",visible=message["seen"][0],question=question)
            if answer:
                self.edit(item["lines"][0],"2.25",task=True)
                self.b("fill",values={"reply":answer})
                self.record(key+"-answer",body=answer)
        elif question:
            self.b("select",key="lines",value=item["lines"][0]["description"])
            self.b("fill",values={"question":question})
        self.screenshot(key+"-"+phase)
        self.b("click",key=action)
        self.work(key,phase,next_page)
        self.b("close")

    def history(self):
        self.screen("history")
        names=[row["title"] for row in self.claims.values()]
        def listed():
            return self.b("texts",key="list",values=names)["seen"]
        self.b("click",key="reset")
        initial=listed()
        self.screenshot("history")
        approved=self.p.docs["accounting.json"]["approvedState"]
        self.b("chart",value=approved)
        filtered=listed()
        self.b("click",key="reset")
        after=listed()
        self.b("keyboard",value=approved)
        keyboard=listed()
        self.b("keyButton",key="reset")
        self.record("chart",before=initial,filtered=filtered,after=after,state=approved,names=names,
                    keyboard=keyboard,keyboardReset=listed())

    def register(self):
        self.screen("register","peer")
        items=list(self.claims.items())
        rows=[[v["title"],v["total"] if k!="always" else "2.25"] for k,v in items]
        seen=self.b("texts",key="list",values=[v[0] for v in rows])["seen"]
        matched=self.b("row",key="list",values=rows)
        self.record("register",keys=[k for k,v in items],values=rows,seen=seen,matched=matched)
        self.screenshot("finance-register")

    def test_case(self,key):
        with self.stage(key+"-entry"):
            self.ref[key]=self.create(key)
            self.exercise_lines(key)
        if not self.completed[key+"-entry"]:
            return
        with self.stage(key+"-send"):
            self.submit(key)
        if not self.completed[key+"-send"]:
            return
        if key=="split":
            with self.stage("restore"):
                self.change("150.00","Restore standard meal limit "+self.token,"restored")
        if key=="always":
            with self.stage(key+"-amend"):
                question="Which accessory was purchased "+self.token+"?"
                self.decide(key,"manager","query","queried","correction",question=question)
                self.decide(key,"correction","respond","replied","manager",question=question,answer="One cable "+self.token)
            if not self.completed[key+"-amend"]:
                return
        with self.stage(key+"-manager"):
            self.decide(key,"manager","approve","manager-decision",None if key=="below" else "finance")
        if not self.completed[key+"-manager"] or key=="below":
            return
        with self.stage(key+"-finance"):
            if key=="hotel":
                question="Which room was booked "+self.token+"?"
                self.decide(key,"finance","query","queried","correction",question=question)
                self.decide(key,"correction","withdraw","withdrawn",question=question)
            else:
                self.decide(key,"finance","approve","finance-decision")

    def execute(self):
        self.ref={}
        self.engine_error=False
        self.tasks={k:[] for k in ("manager","finance","correction")}
        for step in self.p.steps.values():
            if step.get("task"):
                role=self.p.task_role(step)
                key={"Managers":"manager","Finance":"finance","Originator":"correction"}.get(role)
                if key:
                    self.tasks[key].append(step["task"]["name"])
        self.home()
        for key in self.claims:
            if key=="split":
                with self.stage("lower"):
                    self.change("120.00","Trial meal policy "+self.token,"lowered")
            self.test_case(key)
            if key=="split" and "restore" not in self.completed and self.completed.get("lower"):
                with self.stage("restore"):
                    self.change("150.00","Restore standard meal limit "+self.token,"restored")
            # A broken primary editor would repeat an identical failure for every scenario.
            if self.engine_error or key=="overall" and (key not in self.ref or not self.completed.get("overall-send")):
                if "lower" not in self.completed:
                    with self.stage("matrix"):
                        self.change("120.00","Trial meal policy "+self.token,"lowered")
                        self.change("150.00","Restore standard meal limit "+self.token,"restored")
                break
        if any(k.endswith(("-manager","-finance")) for k in self.completed):
            with self.stage("history"):
                self.history()
        with self.stage("register"):
            self.register()
        self.record("completed",steps=self.completed,missingScreens=self.failures)


def run(folder,skills,environment,accounts,docs,saved):
    with Browser(folder,skills,accounts,saved) as browser:
        Journey(folder,skills,environment,docs,browser).execute()
