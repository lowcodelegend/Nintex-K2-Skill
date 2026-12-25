"""Offline contract checks for the candidate's explicit native calls, choices and Query expressions.

An ephemeral expression evaluator runs against synthetic rows only. It never connects to the target,
writes SQL files, loads extensions or supplies a business rule missing from the candidate. The live
tests separately require real K2 metadata, tasks and persisted data.
"""
from calendar import monthrange
from datetime import date, timedelta
from decimal import Decimal
import re
import sqlite3

TODAY=date(2025,1,31)  # A Friday before a month boundary.
ORIGIN="Test:Sender"


class Missing(Exception):
    pass


class Broken(Exception):
    pass


def require(condition,reason):
    if not condition:
        raise Broken(reason)


def weekday(days,today=TODAY):
    require(1<=days<=30,"WORKDAY requires an integer between 1 and 30.")
    d=today
    while days:
        d+=timedelta(days=1)
        days-=int(d.weekday()<5)
    return d.isoformat()


def label(symbol):
    if not isinstance(symbol,str) or not re.fullmatch("[A-Za-z][A-Za-z0-9_]{0,63}",symbol):
        raise Broken("Invalid identifier in a Query.")
    return '"'+symbol+'"'


def evaluate(query, table, rows, params, *, today=TODAY):
    """Evaluate a small documented expression subset without access to a DB, host paths or networks."""
    if len(rows)>200 or not 0<len(table)<=100 or len(query["columns"])>32:
        raise Missing("Synthetic expression check exceeds the bounded row or column limit.")
    def expr(text):
        if not isinstance(text,str) or len(text)>3000 or re.search(
                r";|--|/\*|\*/|\b(?:select|pragma|from|join|union|attach|load_extension|insert|update|delete|exec|with)\b",text,re.I):
            raise Broken("Expected a single-source projection expression.")
        m=re.fullmatch(r"WORKDAY\(([0-9]{1,2})\)",text)
        if m:
            return "'"+weekday(int(m[1]),today)+"'"
        text=re.sub(r"CAST\(\s*GETDATE\(\)\s+AS\s+DATE\s*\)", "GETDATE()",text,flags=re.I)
        def last_half_year(match):
            year,m=divmod(today.year*12+today.month-1-6,12)
            prior=date(year,m+1,min(today.day,monthrange(year,m+1)[1]))
            return "'"+prior.isoformat()+"'"
        text=re.sub(r"DATEADD\(\s*month\s*,\s*-6\s*,\s*GETDATE\(\)\s*\)",last_half_year,text,flags=re.I)
        text=re.sub(r"\bISNULL\(","IFNULL(",text,flags=re.I)
        text=re.sub(r"\bLEN\(","LENGTH(",text,flags=re.I)
        return text
    projection=", ".join(expr(e)+" AS "+label(k) for k,e in query["columns"].items())
    clause=" WHERE "+expr(query["where"]) if query.get("where") else ""
    if query.get("groupBy"):
        clause+=" GROUP BY "+", ".join(map(label,query["groupBy"]))
    if set(params)!=set(query["parameters"]):
        raise Broken("Wrong Query parameter set for "+query["name"])
    if any(not re.fullmatch("[A-Za-z][A-Za-z0-9_]{0,47}",k) for k in params):
        raise Broken("Invalid parameter name.")
    args={k:convert(query["parameters"][k],v) for k,v in params.items()}
    # Keep the workflow's True/False values separate from the native numeric
    # predicates used by SmartBox Queries. Model only the known storage types.
    affinity={"Number":"INTEGER","AutoNumber":"INTEGER","YesNo":"INTEGER",
              "Money":"REAL","Decimal":"REAL","Text":"TEXT","Memo":"TEXT"}
    def value(k,v):
        if v is not None and table[k].get("type")=="YesNo":
            return int(convert("YesNo",v)=="true")
        return v
    conn=sqlite3.connect(":memory:")
    try:
        conn.execute("PRAGMA temp_store=MEMORY")
        conn.execute("PRAGMA trusted_schema=OFF")
        conn.execute("CREATE TABLE sample ("+
                     ",".join(label(k)+" "+affinity.get(t.get("type"),"") for k,t in table.items())+")")
        conn.executemany("INSERT INTO sample VALUES ("+",".join("?" for _ in table)+")",
                         [[value(k,r.get(k)) for k in table] for r in rows])
        conn.execute("PRAGMA query_only=ON")
        conn.create_function("GETDATE",0,today.isoformat)
        conn.row_factory=sqlite3.Row
        conn.setlimit(sqlite3.SQLITE_LIMIT_LENGTH, 1024*1024)
        def access(op,a,b,db,trigger):
            if op==sqlite3.SQLITE_SELECT or op==sqlite3.SQLITE_READ and a=="sample":
                return sqlite3.SQLITE_OK
            if op==sqlite3.SQLITE_FUNCTION and b.lower() in {
                    "abs","coalesce","min","max","sum","count","avg","nullif","ifnull","trim","round","getdate","length"}:
                return sqlite3.SQLITE_OK
            return sqlite3.SQLITE_DENY
        conn.set_authorizer(access)
        conn.set_progress_handler(lambda:1,250000)
        output=[dict(row) for row in conn.execute("SELECT "+projection+" FROM sample"+clause,args)]
        for alias,expression in query["columns"].items():
            direct=re.fullmatch(r"\[([A-Za-z0-9_]+)\]",expression.strip())
            if direct and table.get(direct[1],{}).get("type")=="YesNo":
                for row in output:
                    row[alias]=convert("YesNo",row[alias])
        return output
    except sqlite3.Error as exc:
        raise Missing("Needs native execution for "+str(query.get("name","Query"))+". "+str(exc)[:140]) from exc
    finally:
        conn.close()


def convert(kind,value):
    if value is None:
        return None
    if kind in ("Number","AutoNumber"):
        return int(value)
    if kind in ("Decimal","Money"):
        return float(Decimal(str(value)))
    if kind=="YesNo":
        if str(value).lower() not in ("true","false","1","0","yes","no"):
            raise Broken("Invalid YesNo output.")
        return "true" if str(value).lower() in ("true","1","yes") else "false"
    return str(value)


class Project:
    def __init__(self,docs,code):
        self.docs=docs
        self.code=code

    @property
    def schema(self):
        return {o["systemName"]:{p["name"]:p for p in o["properties"]} for o in self.docs["data.json"]["smartObjects"]}

    @property
    def queries(self):
        return {q["name"]:q for q in self.docs["queries.json"]["queries"]}

    @property
    def records(self):
        return self.docs["records.json"]

    def obj(self,k):
        return self.records[k]["object"]

    @property
    def draft(self):
        """The editable header may have its own store and key before publication."""
        if "draft" in self.records and self.obj("draft")!=self.obj("claim"):
            return "draft"
        return "claim"

    @property
    def frozen(self):
        return ("snapshot","review","claim") if self.draft!="claim" else ("snapshot","review")

    def published_key(self,draft_key,rows):
        if self.draft=="claim":
            return draft_key
        require("draft" in self.records["claim"],"Map claim.draft to the editable header's foreign key.")
        matching=[r["id"] for r in rows if str(r["draft"])==str(draft_key)]
        require(len(matching)<=1,"More than one published claim for this draft.")
        return matching[0] if matching else None

    def field(self,kind,field):
        return self.schema[self.obj(kind)][self.records[kind][field]]

    def category_key(self,kind):
        """A category can be the label itself or a compatible key into the policy table."""
        field=self.field(kind,"category")
        if field["type"]=="Text":
            return None
        policy=self.obj("policy")
        keys=[prop for prop in self.schema[policy].values() if prop.get("key")]
        require(len(keys)==1 and self.field("policy","category")["type"]=="Text",
                "A category reference needs a unique policy key and a text label.")
        key=keys[0]
        require((field["type"],key["type"]) in {
            ("Number","Number"),("Number","AutoNumber"),("Guid","Guid"),("Guid","AutoGuid")},
            "Incompatible category and policy key types for "+kind+".")
        require(self.records[kind]["category"] not in
                [self.records[kind].get(k) for k in ("id","claim","line","version","process")],
                "The category must have its own binding in "+kind+".")
        return key["name"]

    def category_input(self,kind,caption,policies):
        key=self.category_key(kind)
        if key is None:
            return dict(category=caption)
        label=self.records["policy"]["category"]
        hits=[r[key] for r in policies if r.get(label)==caption and r.get(key) is not None]
        require(len(hits)==1,"Missing or ambiguous policy reference for "+caption+".")
        result=dict(category=hits[0])
        if "categoryName" in self.records[kind]:
            require(self.field(kind,"categoryName")["type"]=="Text","Expected a text category caption.")
            result["categoryName"]=caption
        return result

    def category_caption(self,kind,record,policies):
        key=self.category_key(kind)
        if key is None:
            return record["category"]
        label=self.records["policy"]["category"]
        hits=[r[label] for r in policies if r.get(key) is not None and r[key]==record["category"]]
        require(len(hits)==1 and hits[0],"Missing or ambiguous stored policy reference in "+kind+".")
        require(record.get("categoryName") in (None,"",hits[0]),"Stored category caption disagrees with its policy key.")
        return hits[0]

    def row(self,kind,values):
        index=self.records[kind]
        return {index[k]:v for k,v in values.items() if k in index}

    def unpack(self,kind,row):
        return {k:row.get(v) for k,v in self.records[kind].items() if k!="object"}

    @property
    def flow(self):
        return self.docs["workflow.json"]["workflow"]["smartBoxFlow"]

    @property
    def steps(self):
        return {p["id"]:p for p in self.flow["steps"]}

    @property
    def app(self):
        return self.docs["forms.json"]["application"]

    @property
    def views(self):
        return {v["name"]:v for v in self.app["views"]}

    @property
    def forms(self):
        return {f["name"]:f for f in self.app["forms"]}

    def form(self,page):
        return self.forms[self.docs["ui.json"][page]["form"]]

    def worklist_page(self,actor):
        """Use the same declared route for scoring and the two-account journey."""
        if actor=="peer":
            return "inbox"
        if actor!="owner":
            raise ValueError("Unknown worklist actor.")
        if "tasks" in self.docs["ui.json"]:
            return "tasks"
        if any(t.get("worklist") for t in self.form("home").get("tabs",[])):
            return "home"
        return "inbox"

    def widget(self,page,key):
        value=self.docs["ui.json"][page][key]
        return value["name"] if isinstance(value,dict) else value

    def members(self,form):
        return set(form.get("views",[])).union(*(t.get("views",[]) for t in form.get("tabs",[])))

    def controls(self,form):
        return {c["name"]:c for n in self.members(form) for r in self.views[n].get("commandPanel",{}).get("rows",[])
                for c in r["cells"]}

    def draft_control(self):
        # A SmartBox Create returns a property. RecordKey belongs to the
        # separate SQL Execute / Open path and is unnecessary here.
        name=self.obj(self.draft)
        create=next(s for s in self.rule("entry","create")["steps"]
                    if s["method"]=="Create" and self.views[s["view"]]["smartObject"]==name)
        return create["outputs"][self.records[self.draft]["id"]]

    def staged_view(self):
        """The editable line list, or None when lines use a panel with its own buttons."""
        try:
            view=self.views[self.widget("entry","lines")]
        except KeyError:
            return None
        return view if view.get("type")=="capture-list" and view.get("smartObject")==self.obj("line") else None

    def captions(self,kind,view):
        """Map semantic keys to visible column headings. K2 defaults to the property caption."""
        obj=next(o for o in self.docs["data.json"]["smartObjects"] if o["systemName"]==self.obj(kind))
        names={x["name"]:x.get("displayName") or x["name"] for x in obj["properties"]}
        names.update(view.get("propertyLabels") or {})
        return {k:names[v] for k,v in self.records[kind].items() if k!="object" and v in names}

    def panel_targets(self,form):
        hidden={h["name"] for n in self.members(form) if self.views[n].get("commandPanel")
                for h in self.views[n].get("hiddenVariables",[])}
        return set(self.controls(form))|hidden

    def guide(self):
        area=self.form("guide")
        tab=self.docs["ui.json"]["guide"].get("tab")
        if tab:
            area=next(t for t in area.get("tabs",[]) if t["name"]==tab)
        return {k:v["label"] for k,v in self.controls(area).items() if v.get("kind")=="Label" and v.get("label")}

    def keyboard_route(self):
        page=self.docs["ui.json"]["history"]
        for key,kind in (("choice","DropDown"),("preset","Button"),("summary","list")):
            if key in page:
                return key,kind,self.widget("history",key)
        raise Missing("Index the keyboard filter under history.choice, preset or summary.")

    def rules(self,page):
        return self.form(page)["commandFlow"]["rules"]

    def rule(self,page,key):
        return next(r for r in self.rules(page) if r["source"]==self.widget(page,key))

    def allowed(self,kind,method):
        obj=next(o for o in self.docs["k2-data-access.json"]["objects"] if o["name"]==self.obj(kind))
        return {role for op in obj["operations"] if op["method"]==method for role in op["allow"]}

    def task_role(self,step):
        actor=step["task"]["assignees"][0]
        return "Originator" if actor=="$originator" else actor.split(".")[-1]


def review_guide(labels):
    """Screen for distinct user instructions. Unfamiliar wording goes to review."""
    parts={re.sub(r"^[\W\d_]+","",s.casefold()).strip() for text in labels
           for s in re.split(r"[.!?\n]+",text) if s.strip()}
    require(bool(parts),"The indicated guide contains no readable instructions.")
    text=" ".join(sorted(parts))
    if len(parts)<2 or not all(re.search(pattern,text) for pattern in (
            r"\b(draft|create|enter|start|new|save|begin)\b",
            r"\b(receipts?|attachments?|upload|attach|proof of purchase)\b",
            r"\b(submit|submission|send|forward|lodge|route|request approval)\b",
            r"\b(quer\w*|question\w*|repl\w*|respond\w*|withdraw\w*|correct\w*|return\w*|resubmit\w*)\b")):
        raise Missing("Review the guide for entry, receipts, routing and responding to questions. Automatic coverage is inconclusive.")


class Exercise:
    """Interpret the submitted graph. No default routing, decisions or calculation fallbacks."""
    def __init__(self,project,items,*,lower=None):
        self.p=project
        self.schema=project.schema
        self.tables={name:[] for name in self.schema}
        self.values={"LaunchRef":731,"Origin":ORIGIN,"ProcessId":291}
        self.nodes=project.steps
        self.today=TODAY
        self.current=project.flow["start"]
        self.trace=[]
        self.pending=None
        self.ticks=0
        for name,rows in project.docs["seed.json"].items():
            for row in rows:
                self.store(name,row)
        # Before a Form exists, exercise the workflow against an indexed draft.
        # Once a Create is supplied, only that rule can initialize its stored state.
        self.draft_key=731
        self.controls={}
        self.seed_form_record(project.draft,"create",dict(id=self.draft_key,purpose="Training",costCentre="00021",
                              state="Draft",reference="731",version=1,origin=ORIGIN))
        policies=self.tables[project.obj("policy")] if project.category_key("line") is not None else []
        for i,(category,price) in enumerate(items):
            self.seed_form_record("line","add",dict(
                id=501+i,claim=731,date="2025-01-26",description="Meal "+str(i),
                amount=price,receipt="demo-"+str(i),receiptNumber=501+i,
                **project.category_input("line",category,policies)))
        if lower is not None:
            m=project.records["policy"]
            row=next(r for r in self.tables[m["object"]] if r[m["category"]]=="Meals")
            row[m["limit"]]=lower
        self.seed_launch()

    def inputs(self,mapping):
        return {k:(v[1:] if v.startswith("#") else self.controls.get(v)) for k,v in mapping.items()}

    def seed_form_record(self,kind,action,values):
        """Preserve literal Create inputs, even for optional fields outside the locator index."""
        name=self.p.obj(kind)
        row=self.p.row(kind,values)
        try:
            rule=self.p.rule("entry",action)
            steps=[s for s in rule.get("steps",[]) if s["method"]=="Create" and
                   self.p.views[s["view"]]["smartObject"]==name]
        except (KeyError,StopIteration):
            steps=[]
        header=kind==self.p.draft and len(steps)==1
        if header:
            form=self.p.form("entry")
            for n in self.p.members(form):
                for h in self.p.views[n].get("hiddenVariables",[]):
                    if "defaultValue" in h:
                        self.controls[h["name"]]=h["defaultValue"]
            for r in self.p.rules("entry"):
                if r["source"]=="Init":
                    self.controls.update(self.inputs(r.get("transfers",{})))
            for key in ("purpose","costCentre"):
                if key in self.p.docs["ui.json"]["entry"]:
                    self.controls[self.p.widget("entry",key)]=values[key]
            row=self.inputs(steps[0].get("inputs",{}))
            row[self.p.records[kind]["id"]]=values["id"]
        elif len(steps)==1:
            for prop,source in steps[0].get("inputs",{}).items():
                if isinstance(source,str) and source.startswith("#") and prop in self.schema[name]:
                    row[prop]=source[1:]
        for prop,field in self.schema[name].items():
            if field.get("systemValue")=="ConnectedUserFQN":
                row[prop]=ORIGIN
        saved=self.store(name,row)
        if header:
            self.controls.update({v:saved.get(k) for k,v in steps[0].get("outputs",{}).items()})
            self.controls.update(self.inputs(steps[0].get("transfers",{})))
            self.controls.update(self.inputs(rule.get("transfers",{})))

    def seed_launch(self):
        # Submit can persist new gate values on the draft, create a separate
        # launch ticket, or both. Transfers after Start cannot supply that input.
        p=self.p
        try:
            flow=p.form("entry")["commandFlow"]
            rule=p.rule("entry","submit") if "submit" in p.docs["ui.json"]["entry"] else next(
                r for r in flow["rules"] if r.get("start"))
            if not rule.get("start"):
                return
            draft=p.obj(p.draft)
            key=p.records[p.draft]["id"]
            control=self.controls
            for step in rule.get("steps",[]):
                name=p.views[step["view"]]["smartObject"]
                update=name==draft and step["method"]=="Save"
                if not update and (step["method"]!="Create" or name==draft):
                    continue
                data=self.inputs(step["inputs"])
                if update:
                    if data.get(key) is None:
                        raise Missing("Cannot trace the submit Save key from the draft Create output.")
                    require(not step["inputs"][key].startswith("#") and data[key]==self.draft_key,
                            "The submit Save does not use the saved draft key.")
                data.update({k:ORIGIN for k,s in self.schema[name].items() if s.get("systemValue")=="ConnectedUserFQN"})
                row=self.store(name,data,update)
                for k,v in step.get("outputs",{}).items():
                    control[v]=row[k]
                control.update(self.inputs(step.get("transfers",{})))
            launch=flow["outputs"]["LaunchTicket"]
            if control.get(launch) is None:
                raise Missing("The offline exercise cannot trace LaunchTicket through the submitted Form rule.")
            self.values["LaunchRef"]=control[launch]
        except (KeyError,StopIteration):
            return

    def store(self,name,values,update=False):
        fields=self.schema[name]
        key=next(k for k,v in fields.items() if v.get("key"))
        target=self.tables[name]
        data={k:convert(fields[k]["type"],v) for k,v in values.items()}
        if key not in data and fields[key]["type"]=="AutoNumber" and not update:
            data[key]=max([0]+[r[key] for r in target])+1
        if data.get(key) is None:
            raise Broken("Missing key for "+name)
        prior=next((r for r in target if r[key]==data[key]),None)
        if update:
            require(prior is not None,"An update did not identify a saved "+name)
            prior.update(data)
            return prior
        require(prior is None,"Duplicate Create on "+name)
        target.append(data)
        return data

    def call(self,p):
        name,method=p["call"].split(".")
        args={k:(v[1:] if v.startswith("#") else self.values[v]) for k,v in p["inputs"].items()}
        if method=="List":
            q=self.p.queries[name]
            result=evaluate(q,self.schema[q["source"]],self.tables[q["source"]],args,today=self.today)
            require(len(result)==1,"Workflow Query "+name+" at "+p["id"]+" returned "+str(len(result))+
                    " rows. Each workflow lookup must return one.")
            row=result[0]
        elif method=="Load":
            match={k:convert(self.schema[name][k]["type"],v) for k,v in args.items()}
            result=[r for r in self.tables[name] if all(r.get(k)==v for k,v in match.items())]
            require(len(result)==1,"No unique row loaded at "+p["id"])
            row=result[0]
        elif method in ("Save","Create"):
            for prop,spec in self.schema[name].items():
                if spec.get("systemValue"):
                    require(prop not in args,"Never supply caller-bound property "+prop+" at "+p["id"]+".")
                    args[prop]="engine"
                elif spec.get("required") and spec["type"] not in ("AutoNumber","AutoGuid"):
                    require(args.get(prop) not in (None,""),"Missing required "+name+"."+prop+" at "+p["id"]+".")
            row=self.store(name,args,method=="Save")
        else:
            raise Broken("Unexpected workflow method.")
        for k,v in p.get("outputs",{}).items():
            self.values[v]=row.get(k)

    def until_task(self,choice=None):
        if self.pending is not None:
            require(choice in self.pending["task"]["actions"],"Task action unavailable.")
            self.current=self.pending["routes"][choice]
            self.pending=None
        while self.current!="end":
            self.ticks+=1
            if self.ticks>360:
                raise Broken("Workflow exceeded 360 steps in the synthetic test.")
            p=self.nodes[self.current]
            self.trace.append(self.current)
            if "call" in p:
                self.call(p)
                self.current=p["next"]
            elif "when" in p:
                ok=str(self.values[p["when"]]).casefold()==str(p["equals"]).casefold()
                self.current=p["yes"] if ok else p["no"]
            else:
                self.pending=p
                return self.p.task_role(p)
        return "end"

    def read(self,kind):
        return [self.p.unpack(kind,r) for r in self.tables[self.p.obj(kind)]]

    def stop_reason(self):
        """Report the failing path and producer, never the submitted values."""
        if not self.trace:
            return "No steps executed."
        step=self.nodes[self.trace[-1]]
        note="Stopped at "+self.trace[-1]+"."
        variable=step.get("when")
        if variable and self.values.get(variable) in (None,""):
            for node in reversed(self.trace[:-1]):
                call=self.nodes[node]
                for prop,target in call.get("outputs",{}).items():
                    if target==variable:
                        return (note+" "+call["call"]+" returned no "+prop+" for "+variable+
                                ". Check the persisted value before this decision.")
        return note
