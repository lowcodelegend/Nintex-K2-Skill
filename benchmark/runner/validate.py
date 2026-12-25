"""Mechanical manifest assembly, scope controls and non-mutating specialist CLI validation.

No synthesis of screens, operations, properties, calculations, permissions, or routing.
The evaluator lives separately. Only structural and CLI diagnostics may go to an agent.
"""
import json
import re
from pathlib import Path
import subprocess
import tempfile

from work import HERE, TASKS, ARTIFACTS, strict, write, code_for, source_name

ROLES={"Claimants","Managers","Finance","PolicyAdmins","Engine"}
ROUTE=re.compile(r"^https://localhost/Runtime/Form/([A-Z]{3,4}\.[a-zA-Z][a-zA-Z0-9 ._()-]{0,60})/$")
LOCAL={"host":"localhost","integrated":True}
GUI={"home","entry","policy","history","guide","inbox","manager","finance","correction","register","tasks"}
DENY_KEYS={"password","passwordenvironmentvariable","securitylabel","connectionstring","integratedauthentication",
           "servicename","definitionfile","customscript","javascript","sourcefile","script","css","html","environment",
           "styleprofilepath","sqlscript","connection","externalurl","scriptfile","clientsecret","token","authorization"}
MAX_MESSAGES=18


def walk(value,location='',depth=0):
    if depth>32:
        raise ValueError("Excessive nesting in "+location[:90])
    if isinstance(value,dict):
        for k,v in value.items():
            if len(k)>170 or any(ord(c)<32 for c in k) or k.startswith(("$","__")) or k.lower() in DENY_KEYS:
                raise ValueError("Remove unsupported or sensitive field in "+location[:90])
            yield k,v,location
            yield from walk(v,(location+"."+k).strip("."),depth+1)
    elif isinstance(value,list):
        if len(value)>500:
            raise ValueError("Oversized list in "+location[:90])
        for item in value:
            yield from walk(item,location,depth+1)
    elif isinstance(value,str):
        if len(value)>4096 or re.search(r"[\x00-\x08\x0b\x0c\x0e-\x1f\ud800-\udfff]",value):
            raise ValueError("Invalid text in "+location[:90])
    elif value is not None and type(value) not in (int,float,bool):
        raise ValueError("Use JSON values.")


def task_form_name(value):
    """Match the local route only. Permit encoded spaces without decoding path delimiters."""
    if not isinstance(value,str):
        return None
    match=ROUTE.fullmatch(value.replace("%20"," "))
    if match and name_ok(match[1].split(".",1)[0],match[1]):
        return match[1]


def ui_locators(doc):
    """Decode either layout of the locator index. Never infer a missing control or View."""
    result={}
    for page,body in doc.items():
        if not isinstance(body,dict):
            raise ValueError(page+" needs an object with its Form and locators.")
        flat={key:value for key,value in body.items() if key not in ("controls","views")}
        reserved={"form","tab","controls","views"}|{key.casefold() for key in flat}
        for group in ("controls","views"):
            entries=body.get(group,{})
            if not isinstance(entries,dict):
                raise ValueError(page+"."+group+" must map locator keys to names.")
            for key,value in entries.items():
                if key.casefold() in reserved:
                    raise ValueError(page+"."+group+"."+key+" is a duplicate or reserved locator.")
                reserved.add(key.casefold())
                flat[key]=value
        result[page]=flat
    return result


def screen_grants(doc,app):
    """Read explicit screen rights after fragment assembly. Never derive a grant from a name."""
    if "schemaVersion" in doc:
        if type(doc["schemaVersion"]) is not int or doc["schemaVersion"]!=1:
            raise ValueError("If supplied, schemaVersion must be the integer 1.")
        doc={key:value for key,value in doc.items() if key!="schemaVersion"}
    if set(doc)=={"code","grants"} and isinstance(doc["grants"],dict):
        return doc
    if set(doc)!={"code","forms","views"}:
        raise ValueError("Supply code and grants keyed by full screen name, or code and separate forms and views. Do not mix layouts.")
    rights={}
    seen=set()
    for kind in ("forms","views"):
        declared={x.get("name") for x in app.get(kind,[]) if isinstance(x,dict) and isinstance(x.get("name"),str)}
        rows=doc[kind]
        if isinstance(rows,dict):
            rows=[dict(name=name,roles=roles) for name,roles in rows.items()]
        if not isinstance(rows,list):
            raise ValueError(kind+" needs an array of name and roles pairs or a map of names to role lists.")
        for i,row in enumerate(rows):
            at=f"{kind}[{i}]"
            if not isinstance(row,dict) or set(row)!={"name","roles"} or not isinstance(row["name"],str):
                raise ValueError(at+" needs exactly name and roles.")
            name=row["name"]
            if name.casefold() in seen:
                raise ValueError(at+" duplicates a screen grant. Give each screen once.")
            if name not in declared:
                raise ValueError(at+" must match a declared name in application."+kind+".")
            seen.add(name.casefold())
            rights[name]=row["roles"]
    return {"code":doc["code"],"grants":rights}


def screen_issues(doc,code,declared):
    if doc.get("code")!=code:
        yield "Set screens.json code to "+code+"."
    rights=doc.get("grants",{})
    if not isinstance(rights,dict):
        yield "Use a grants map in screens.json with each screen name and its role list."
        return
    missing=declared-rights.keys()
    if missing:
        yield "Missing screens.json grants for "+", ".join(sorted(missing)[:10])+"."
    if rights.keys()-declared:
        yield "Remove undeclared screen grants from screens.json. Check full Form and View names and casing."
    for name,roles in rights.items():
        if not isinstance(roles,list) or not roles or any(not isinstance(r,str) or r not in ROLES-{"Engine"} for r in roles):
            yield "screens.json grants for "+name+" need a nonempty list of human role aliases. Omit Engine."


def assemble(raw,*,locations=None):
    docs,errors={},[]
    for filename,body in sorted(raw.items()):
        if not source_name(filename):
            errors.append("Unrecognized delivery file "+filename+". Use the required filenames and allowed Form fragments.")
            continue
        try:
            doc=strict(body.decode("utf-8-sig"))
            if not isinstance(doc,dict if filename in ARTIFACTS else list):
                raise ValueError("Expected an object." if filename in ARTIFACTS else "Expected a bare array.")
            for key,v,where in walk(doc):
                if key.casefold() in ("dataaccessmanifest","manifest","manifestpath") and not (
                        key=="dataAccessManifest" and where=="" and v=="k2-data-access.json" or
                        filename=="solution.json" and key=="manifest" and where in
                        ("components.smartObjects","components.forms","components.workflows") and
                        v in ("data.json","forms.json","workflow.json")):
                    raise ValueError("Only declared local manifest references are allowed.")
                if key.casefold() in ("url","formurl","runtimebaseurl","baseurl","website"):
                    if key=="formUrl" and task_form_name(v):
                        continue
                    if key=="runtimeBaseUrl" and v=="https://localhost/Runtime":
                        continue
                    raise ValueError(f"{where}.{key}: use https://localhost/Runtime for runtimeBaseUrl or https://localhost/Runtime/Form/CODE.Task%20Name/ for formUrl with your project code.")
                if key.casefold() in ("k2","applicationdesign") and (key!="k2" or where or v!=LOCAL):
                    raise ValueError("Omit k2 or use the documented local placeholders only. Remove applicationDesign.")
                if (key.casefold() in ("reuseexisting","replaceexisting","updateexisting","deleteexisting","dropdatabase","literal")
                        and v is not False):
                    raise ValueError("Replacement, update, destructive settings and literal HTML must be disabled.")
                if key.casefold() in ("webcomponents","commonheader","styleprofile","javascriptfiles","customcontrols",
                                      "sql","sqlserver","database","email","extensions","scripts","services") and v:
                    raise ValueError("Use native SmartBox, SmartForms and a local workflow only. Remove "+key)
                if isinstance(v,str) and ("<" in v or ">" in v) and filename!="queries.json":
                    raise ValueError("No markup or executable content is accepted.")
            docs[filename]=ui_locators(doc) if filename=="ui.json" else doc
        except (ValueError,TypeError,OverflowError) as e:
            errors.append(filename+": "+str(e)[:240])
    try:
        for name in sorted(docs):
            if name not in ARTIFACTS:
                target=name.split(".")[0]
                items=docs["forms.json"]["application"].setdefault(target,[])
                if locations is not None:
                    for index in range(len(docs[name])):
                        locations[target,len(items)+index]=(name,index)
                items.extend(docs[name])
    except (AttributeError,KeyError,TypeError):
        errors.append("Form fragments require a forms.json with application and View and Form arrays.")
    if "screens.json" in docs:
        rights=docs.pop("screens.json")
        try:
            docs["screens.json"]=screen_grants(rights,docs.get("forms.json",{}).get("application",{}))
        except (AttributeError,TypeError,ValueError) as exc:
            errors.append("screens.json: "+str(exc)[:240])
    return {k:v for k,v in docs.items() if k in ARTIFACTS},errors


def name_ok(code,name,kind="asset"):
    if not isinstance(name,str):
        return False
    if kind=="object":
        return re.fullmatch(code+"_[a-zA-Z][a-zA-Z0-9_]{0,55}",name) is not None
    return (not name.endswith((" ",".")) and ".." not in name and
            re.fullmatch(code+r"\.[A-Za-z][A-Za-z0-9 _()-]{0,60}",name) is not None)


def required_inputs(fields,method,inputs):
    generated={"AutoNumber","AutoGuid"}
    for name,spec in fields.items():
        if spec.get("systemValue"):
            continue
        required=(spec.get("key") and (method in ("Load","Save","Delete") or
                    method=="Create" and spec["type"] not in generated) or
                  method in ("Save","Create") and spec.get("required") and spec["type"] not in generated)
        if required and inputs.get(name) in (None,"","#"):
            yield name


def pilot_access_issues(access,objects):
    """Explain the native-only integration boundary before an SDK or operator action."""
    missing=[]
    unsupported=[]
    for index,target in enumerate(access.get("objects",[])):
        if target.get("name") not in objects:
            missing.append(str(index))
        if target.get("boundary")!="SmartBoxMethods" or target.get("store")!="SmartBox":
            unsupported.append(str(index))
    if missing:
        yield "k2-data-access.json objects at indices "+", ".join(missing[:30])+": use exact SmartObject systemName values declared in data.json."
    if unsupported:
        yield ("k2-data-access.json objects at indices "+", ".join(unsupported[:30])+
               ": this pilot supports store=SmartBox, boundary=SmartBoxMethods and scope=all only. "
               "Keep relationship keys on the data objects. Omit parent and foreignKey in the access file. "
               "Give each child its own method grants. No additional service is installed.")


def pilot_task_issues(task,code,index):
    """Keep pilot isolation errors actionable even when it is unsafe to invoke a CLI."""
    at=f"workflow.json workflow.smartBoxFlow.steps[{index}].task"
    if not isinstance(task,dict):
        return [at+" must be an object."]
    errors=[]
    if not name_ok(code,task.get("name")):
        errors.append(at+".name must begin with "+code+".")
    if not name_ok(code,task_form_name(task.get("formUrl"))):
        errors.append(at+".formUrl must name a scoped local Runtime Form, e.g. https://localhost/Runtime/Form/"+code+".Review/.")
    notification=task.get("notification")
    if not isinstance(notification,dict) or notification.get("enabled") is not False:
        errors.append(at+".notification.enabled must be false.")
    choices=["$originator",*("$role:"+code+"."+r for r in sorted(ROLES-{"Engine"}))]
    who=task.get("assignees")
    if not isinstance(who,list) or len(who)!=1 or who[0] not in choices:
        errors.append(at+".assignees needs a one-element array. Use one of "+", ".join(choices)+".")
    return errors


def guard(docs,code,stage,*,binding_errors=None):
    """These checks protect the operator's machine. Do not send private targets or grading answers."""
    code_for(code)
    errors=[]
    # Missing inputs on a known local method block acceptance. They can safely
    # be reported alongside offline validation of the other project files.
    missing_inputs=errors if binding_errors is None else binding_errors
    data=docs.get("data.json",{})
    # Ownership comes from one scoped category, never from a component's display title.
    root=data.get("application",{}).get("rootCategoryPath","")
    solution=root.removeprefix("K2 Skills\\") if isinstance(root,str) else ""
    if root!="K2 Skills\\"+solution or not name_ok(code,solution):
        errors.append(f"data.json application.rootCategoryPath must be one project directly under K2 Skills, e.g. K2 Skills\\{code}.Travel.")
    elif len(docs)>1 and "solution.json" in docs and docs["solution.json"].get("name")!=solution:
        errors.append("solution.json name must match the project category leaf "+solution+". Component titles may differ.")
    for key in ["data.json","workflow.json","forms.json","solution.json"]:
        if key not in docs:
            continue
        doc=docs[key]
        if type(doc.get("schemaVersion")) is not int or doc["schemaVersion"]!=1:
            errors.append(key+": schemaVersion must be the integer 1.")
        if not name_ok(code,doc.get("name")):
            errors.append(key+": use a short plain name prefixed by "+code+".")
        if key!="data.json" and doc.get("application",{}).get("rootCategoryPath")!=root:
            errors.append(key+": set application.rootCategoryPath to "+str(root)+".")
        if key!="solution.json" and doc.get("dataAccessManifest")!="k2-data-access.json":
            errors.append(key+": set dataAccessManifest to k2-data-access.json.")
    objects={}
    for obj in data.get("smartObjects",[]):
        name=obj.get("systemName")
        if not name_ok(code,name,"object") or not name_ok(code,obj.get("displayName")) or name in objects:
            errors.append("Check SmartObject systemName and displayName for the assigned code. Use distinct local names.")
        props={p.get("name"):p for p in obj.get("properties",[])}
        if any(not isinstance(p,str) or not re.fullmatch("[A-Za-z][A-Za-z0-9_]{0,47}",p) for p in props):
            errors.append("Use simple SmartBox property names.")
        objects[name]=props
    if not 1<=len(objects)<=30:
        errors.append("Supply between 1 and 30 scoped SmartBox objects.")
    access=docs.get("k2-data-access.json",{})
    if (access.get("singleClaimantPilot") is not True or access.get("code")!=code
            or set(access.get("roles",[]))!=ROLES or len(access.get("roles",[]))!=5):
        errors.append("Use the five pilot role aliases, project code and singleClaimantPilot in k2-data-access.json.")
    errors.extend(pilot_access_issues(access,objects))
    queries={q["name"]:q for q in docs.get("queries.json",{}).get("queries",[])}
    if docs.get("queries.json",{}).get("code")!=code or any(not name_ok(code,q,"object") for q in queries):
        errors.append("Check project codes in queries.json and all Query names.")
    if {r["name"]:(r["source"],r["method"],r["sourceMethod"]) for r in access.get("reports",[])}!={
            n:(q["source"],"List","GetList") for n,q in queries.items()}:
        errors.append("Match access reports one-to-one to Query names, sources, List method and GetList sourceMethod.")
    def label(key):
        return key if isinstance(key,str) and re.fullmatch("[A-Za-z][A-Za-z0-9_]{0,79}",key) else "?"
    for entity,fields in docs.get("records.json",{}).items():
        name=fields.get("object") if isinstance(fields,dict) else None
        path="records.json/"+label(entity)
        if not isinstance(name,str) or name not in objects:
            errors.append(path+"/object must identify a declared SmartObject in data.json.")
            continue
        for key,prop in fields.items():
            if key!="object" and (not isinstance(prop,str) or prop not in objects[name]):
                errors.append(path+"/"+label(key)+" refers to undeclared "+label(name)+"."+label(prop)+
                              ". Match the property name in data.json or declare the missing field.")
    records=docs.get("records.json",{})
    if "claim" in records and "draft" in records:
        draft,claim=records["draft"],records["claim"]
        if draft["object"]==claim["object"]:
            if any(draft.get(k)!=claim.get(k) for k in ("id","purpose","costCentre")):
                errors.append("For one editable header omit the draft alias or match claim.id, purpose and costCentre.")
        elif not claim.get("draft") or claim["draft"]==claim.get("id"):
            errors.append("A separate published header needs claim.draft mapped to the draft reference, distinct from claim.id.")
    for name,rows in docs.get("seed.json",{}).items():
        if name not in objects or not isinstance(rows,list) or len(rows)>50:
            errors.append("seed.json/"+label(name)+" needs a project object and an array of up to 50 reference rows.")
        else:
            for index,row in enumerate(rows):
                path="seed.json/"+label(name)+"/"+str(index)
                if not isinstance(row,dict):
                    errors.append(path+" must be a property map.")
                    continue
                for key,value in row.items():
                    field=objects[name].get(key)
                    at=path+"/"+label(key)
                    if field is None:
                        errors.append(at+" has no matching property in data.json.")
                    elif field.get("systemValue") or field["type"] in ("File","Image","AutoNumber","AutoGuid"):
                        errors.append(at+" cannot be seeded. Omit files, images and generated values.")
                    elif not isinstance(value,(int,str,bool,float)) or len(str(value))>300:
                        errors.append(at+" needs a number, boolean or text of up to 300 characters. Omit unset optional fields.")
    workflow=docs.get("workflow.json",{})
    wf=workflow.get("workflow",{})
    if workflow:
        if not name_ok(code,wf.get("name")) or not name_ok(code,workflow.get("name")):
            errors.append("workflow.json requires a code-prefixed name and workflow.name. They may differ.")
        if workflow.get("application",{}).get("workflowCategoryName")!=solution+" WFs":
            errors.append("Set workflow.json application.workflowCategoryName to "+solution+" WFs.")
        if wf.get("kind")!="smartbox-flow" or wf.get("publish") is not True:
            errors.append("Use workflow.kind smartbox-flow and workflow.publish true.")
        extra=set(wf)-{"kind","name","publish","replaceExisting","comment","smartBoxFlow"}
        if extra:
            errors.append("Unknown workflow settings "+", ".join(sorted(extra))+". Use smartBoxFlow with this casing.")
        flow=wf.get("smartBoxFlow",{})
        if flow.get("code")!=code:
            errors.append("Set the workflow graph's code.")
        for index,p in enumerate(flow.get("steps",[])):
            if "task" in p:
                errors.extend(pilot_task_issues(p["task"],code,index))
            if "call" in p and "." in p["call"]:
                name,method=p["call"].split(".",1)
                if name not in objects and name not in queries:
                    errors.append("Undeclared workflow target "+name)
                    continue
                q=queries.get(name)
                inputs=set(p.get("inputs",{}))
                outputs=set(p.get("outputs",{}))
                if q is not None:
                    if method!="List" or inputs!=set(q["parameters"]) or outputs-set(q["columns"]):
                        errors.append("Check Query method and input/output names at step "+p["id"])
                elif method not in {"Save","Load","Create"} or (inputs|outputs)-objects[name].keys():
                    errors.append("Check object method and property mappings at step "+p["id"])
                else:
                    for field in inputs:
                        if objects[name][field].get("systemValue"):
                            errors.append(f"Workflow step {p['id']} must omit {name}.{field} from inputs. K2 supplies the executing identity.")
                    missing=list(required_inputs(objects[name],method,p.get("inputs",{})))
                    if missing:
                        missing_inputs.append("workflow.json missing required inputs "+", ".join(missing)+
                                              " for "+p["call"]+" on step "+p["id"]+".")
    if "forms.json" in docs:
        app=docs["forms.json"]["application"]
        views={v["name"]:v for v in app["views"]}
        forms={f["name"]:f for f in app["forms"]}
        if app.get("solutionCode")!=code or app.get("checkIn") is not True or app.get("theme")!="Lithium":
            errors.append("Set application.solutionCode, checkIn true and the native Lithium theme.")
        if not 1<=len(views)<=80 or not 1<=len(forms)<=16 or set(views)&set(forms):
            errors.append("Supply 1 to 80 Views and 1 to 16 Forms, with distinct names.")
        if any(not name_ok(code,n) for n in [*views,*forms]):
            errors.append("Use scoped Form and View names with simple letters, numbers, spaces, underscores or hyphens.")
        for name,v in views.items():
            source=v.get("smartObject")
            if source not in objects and source not in queries:
                errors.append("Declare the project SmartObject for "+name)
                continue
            props=objects[source] if source in objects else queries[source]["columns"]
            unknown=set(v["properties"])-props.keys()
            if unknown:
                errors.append("Unknown properties on "+name+": "+", ".join(sorted(unknown)))
            if source in queries and v.get("type")=="list" and v.get("defaultListMethod","List")=="List":
                missing=query_list_inputs(v,queries[source])
                if missing:
                    errors.append(f"View {name} ({source}.List) is missing Query inputs: {', '.join(missing)}. "
                                  "formListParameter binds one input only. Use a single scoped key for a Form-driven read "
                                  "or map all required inputs with listSearch and verify the native signature.")
            # k2forms validates View types and compatible controls. The pilot
            # needs an explicit list method to verify an editable list's grants.
            if str(v.get("type","")).strip().lower()=="capture-list" and not str(v.get("defaultListMethod") or "").strip():
                errors.append(f"Set defaultListMethod on {name} for the capture-list read permission check.")
            for lookup in v.get("lookups",[]):
                if lookup.get("smartObject") not in objects:
                    errors.append("Bind lookups only to declared project SmartObjects.")
        for name,f in forms.items():
            flow=f.get("commandFlow")
            if flow and (flow.get("smartBox") is not True or
                (flow.get("process") and flow["process"]!=solution+" WFs\\"+str(wf.get("name","")))):
                errors.append("Check commandFlow smartBox and process path on "+name)
            for tab in f.get("tabs",[]):
                if tab.get("worklist") and tab["worklist"].get("processFolder")!=solution+" WFs":
                    errors.append("Scope worklists to the project's WFs folder.")
            for rule in (flow or {}).get("rules",[]):
                for pos,step in enumerate(rule.get("steps",[])):
                    v=views.get(step["view"],{})
                    so=v.get("smartObject")
                    if so in objects and step["method"] in ("SaveLines","LoadLines"):
                        # k2forms checks the list itself. Report the one mapping it needs here.
                        if v.get("type")!="capture-list" or len(step.get("inputs",{}))!=1 or set(step["inputs"])-objects[so].keys():
                            errors.append(f"{name} rule {rule['source']} steps[{pos}] needs an editable capture-list and one input, its parent key property.")
                    elif so not in objects or step["method"] not in ("Save","Create","Load","Delete"):
                        errors.append(f"{name} rule {rule['source']} steps[{pos}] needs a SmartBox panel Load, Create, Save or Delete, or SaveLines or LoadLines on an editable list. Use rule.refresh to reload other lists.")
                    else:
                        for field in step.get("inputs",{}):
                            if objects[so].get(field,{}).get("systemValue"):
                                errors.append(f"{name} rule {rule['source']} must omit {so}.{field} from inputs. K2 supplies the executing identity.")
                        missing=list(required_inputs(objects[so],step["method"],step.get("inputs",{})))
                        if missing:
                            missing_inputs.append("forms.json missing required inputs "+", ".join(missing)+" for "+
                                                  so+"."+step["method"]+" on "+name+" rule "+rule["source"]+
                                                  f" steps[{pos}].")
        errors.extend(screen_issues(docs.get("screens.json",{}),code,set(views)|set(forms)))
        for page,names in docs.get("ui.json",{}).items():
            if page not in GUI or names.get("form") not in forms:
                errors.append("Use documented page keys with actual form names. Check "+page)
                continue
            for k,n in names.items():
                if isinstance(n,dict):
                    if k=="tab" or set(n)-{"tab","name"} or ("tab" in n and
                            (not isinstance(n["tab"],str) or not n["tab"].strip() or len(n["tab"])>91)):
                        errors.append("ui.json "+page+"."+k+" needs a name and optional plain tab caption.")
                        continue
                    n=n.get("name")
                if not isinstance(n,str) or not re.fullmatch("[A-Za-z0-9][A-Za-z0-9 ._()-]{0,90}",n):
                    errors.append("Use a plain name or tab in ui.json for "+page+"."+k)
        for step in wf.get("smartBoxFlow",{}).get("steps",[]):
            if "task" in step:
                target=task_form_name(step["task"].get("formUrl"))
                if target and target not in forms:
                    errors.append("Missing task Form "+target)
    if "solution.json" in docs:
        doc=docs["solution.json"]
        c=doc["components"]
        if (doc.get("shortCode")!=code or set(c)!={"smartObjects","forms","workflows"}
                or c["smartObjects"]["backend"]!="smartbox" or c["smartObjects"]["manifest"]!="data.json"
                or c["forms"]["manifest"]!="forms.json" or len(c["workflows"])!=1
                or c["workflows"][0]["manifest"]!="workflow.json" or c["workflows"][0]["name"]!=wf.get("name")):
            errors.append("Wire the three project files to the matching SmartBox solution.")
    return errors


def query_list_inputs(view,query):
    """Return Query inputs that have no complete mapping in this List manifest."""
    form_key=str(view.get("formListParameter") or "").casefold() if view.get("formDrivenList") else ""
    search=view.get("listSearch") or {}
    bindings={(str(item.get("target") or "").casefold(),str(item.get("targetType") or "property").strip().lower())
              for item in (search.get("inputs") or []) if isinstance(item,dict)}
    return sorted(name for name in query.get("parameters",{})
                  if name.casefold()!=form_key and any((name.casefold(),kind) not in bindings
                                                      for kind in ("parameter","property")))


def diagnostics(raw,code,stage,*,locations=None,adapter_errors=None):
    code_for(code)
    docs,problems=assemble(raw,locations=locations)
    required={f for i,s in enumerate(TASKS) if i<=list(TASKS).index(stage) for f in TASKS[s]}
    problems.extend("Missing "+f+". Write it in out/." for f in sorted(required-raw.keys()))
    # An unreadable or rejected file is present. Cross-file checks would invent missing dependencies.
    if problems:
        return docs,list(dict.fromkeys(problems))[:MAX_MESSAGES]
    try:
        problems.extend(guard(docs,code,stage,binding_errors=adapter_errors))
        if "data.json" in docs and "queries.json" in docs:
            from safety import scope
            problems.extend(scope(docs,code))
        if "accounting.json" in docs:
            from accounts import validate_layout,validate_key
            output=problems if adapter_errors is None else adapter_errors
            for check in (validate_layout,validate_key):
                try:
                    check(docs["accounting.json"])
                except ValueError as exc:
                    output.append(str(exc))
    except (TypeError,AttributeError,KeyError,IndexError,ValueError,OverflowError) as exc:
        detail=str(exc) if isinstance(exc,KeyError) else type(exc).__name__
        problems.append("Check the documented shape of the project files. Missing or invalid field "+detail[:84])
    return docs,list(dict.fromkeys(problems))[:MAX_MESSAGES]


def materialize(folder,docs):
    folder.mkdir(exist_ok=False)
    for name,doc in docs.items():
        if name not in ARTIFACTS:
            raise ValueError("Unexpected artifact.")
        if name in ("data.json","workflow.json","forms.json"):
            doc=dict(doc,k2=LOCAL)
        write(folder/name,doc)


def sanitized(text):
    text=re.sub(r"(?i)(?:[a-z]:[\\/]|\\\\)[^\r\n]*", " [local path]", str(text))
    text=re.sub(r"[\x00-\x1f]"," ",text)
    if re.search(r"(?i)(password|credential|authorization:|bearer |token[=:]|K2SQL:)",text):
        return "Invalid protected configuration. Use the documented local placeholders."
    return text.strip()[:1100]


def cli_errors(result):
    """A shared access file is validated independently by several native CLIs."""
    seen_access=set()
    for item in result:
        if item.get("hint"):
            continue
        error=sanitized(item["error"])
        key=error.removeprefix("ERROR: Access preflight failed. ")
        if key.startswith("k2-data-access.json "):
            if key in seen_access:
                continue
            seen_access.add(key)
        yield item["tool"]+": "+error


def native(docs,skills,stage,schema_only=False):
    with tempfile.TemporaryDirectory(prefix="k2-validate-") as tmp:
        folder=Path(tmp)/"project"
        materialize(folder,docs)
        command=["pwsh","-NoProfile","-NonInteractive","-File",str(HERE/"validate.ps1"),
                 "-Skills",str(skills),"-Folder",str(folder),"-Stage",stage]
        if schema_only:
            command.append("-SchemaOnly")
        r=subprocess.run(command,timeout=150,capture_output=True,stdin=subprocess.DEVNULL)
        if r.returncode:
            raise RuntimeError("The offline CLI bridge failed before returning diagnostics. Inspect the local toolchain.")
        try:
            result=strict(r.stdout.decode("utf-8-sig").strip().splitlines()[-1])
            if not isinstance(result,list):
                raise ValueError("Unexpected validator response.")
            errors=list(cli_errors(result))
            hints=["Schema hint "+i["tool"]+" - "+sanitized(i["error"]) for i in result if i.get("hint")]
            # Only the real CLI and the scope/handoff checks can cause a rejection.
            # Keep useful pointers even if one CLI reports many similar errors.
            return errors[:8]+hints[:10]+errors[8:] if errors or schema_only else []
        except (IndexError,ValueError,TypeError,KeyError) as exc:
            raise RuntimeError("Invalid CLI bridge response. No model judgment is available.") from exc


def source_locations(message,locations):
    """Translate combined CLI indices into the author's unmodified fragment file and local index."""
    def replace(match):
        kind=match[1] or match[3]
        index=int(match[2] or match[4])
        target=locations.get((kind,index))
        return f"{target[0]}/{target[1]}" if target else match[0]
    return re.sub(r"forms\.json/application/(views|forms)/(\d{1,5})(?!\d)|application\.(views|forms)\[(\d{1,5})\]",
                  replace,message)


def validate(raw,code,stage,skills):
    locations={}
    # Keep unrelated notes and temporary filenames out of every CLI. Preserve
    # them in the attempt for diagnosis and require removal before acceptance.
    adapter_errors=[]
    extras=sorted(name for name in raw if not source_name(name))
    if extras:
        adapter_errors.append("Unrecognized delivery files in out/. Move any required content to the named JSON files, "
                              "then remove these extras: "+", ".join(extras[:10]))
        raw={name:body for name,body in raw.items() if source_name(name)}
    docs,problems=diagnostics(raw,code,stage,locations=locations,adapter_errors=adapter_errors)
    if problems:
        if docs:
            hints=native(docs,skills,stage,schema_only=True)
            problems=problems[:8]+hints[:10]+problems[8:]
    else:
        problems=native(docs,skills,stage)
    messages=adapter_errors[:5]+problems+adapter_errors[5:]
    return list(dict.fromkeys(sanitized(source_locations(x,locations)) for x in messages))[:MAX_MESSAGES]
