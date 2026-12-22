"""The author never gets a deployment credential. Only a scoped, checked native project may run."""
import re

from validate import walk, name_ok


def automatic_components(steps):
    """Cyclic SCCs of the engine-only subgraph. A human task interrupts an automatic loop."""
    edges={}
    for key,step in steps.items():
        if "task" in step:
            continue
        edges[key]=[step[k] for k in ("next","yes","no") if step.get(k) not in (None,"end")]
    def reach(key):
        reached=set()
        todo=[key]
        while todo:
            item=todo.pop()
            if item not in reached:
                todo.extend(edges.get(item,()))
                reached.add(item)
        return reached
    paths={k:reach(k) for k in edges}
    seen=set()
    for k in edges:
        if k in seen:
            continue
        group={j for j in paths[k] if k in paths.get(j,set())}
        seen.update(group)
        if len(group)>1 or k in edges[k]:
            yield group,edges


def acyclic(group,edges):
    left=set(group)
    while left:
        free={k for k in left if not left.intersection(edges[k])}
        if not free:
            return False
        left-=free
    return True


def bounded(group,edges,steps,queries,objects):
    # The set of keys must stay finite. A Save of the current AutoNumber can
    # change other columns without adding a new key to visit.
    # Every cycle must traverse both the advance and the zero test.
    for key in group:
        current=steps[key]
        name=current.get("call","").split(".")[0]
        if name not in queries or not acyclic(group-{key},edges):
            continue
        query=queries[name]
        source=query["source"]
        writes=[steps[j] for j in group if steps[j].get("call","").casefold().startswith(source.casefold()+".")
                and steps[j]["call"].split(".")[-1].casefold()!="load"]
        if any(step["call"]!=source+".Save" for step in writes):
            continue
        where=re.sub(r"\s+"," ",query.get("where","")).strip()
        if re.search(r"\b(OR|NOT|CASE|BETWEEN)\b|'",where,re.I):
            continue
        # Accept simple parenthesized comparisons or a conjunction of them.
        # Never delete parentheses around compound expressions or functions.
        where=re.sub(r"\(\s*((?:\[\w+\]|@\w+)\s*[<>]\s*(?:\[\w+\]|@\w+))\s*\)",r"\1",where)
        if "(" in where or ")" in where:
            continue
        for field,cursor in current.get("outputs",{}).items():
            if not isinstance(cursor,str) or not cursor or field not in query["columns"]:
                continue
            expr=re.sub(r"\s+","",query["columns"][field])
            m=re.fullmatch(r"(?:COALESCE|ISNULL)\(MIN\(\[([A-Za-z0-9_]+)\]\),0\)",expr,re.I)
            if not m:
                continue
            prop=m[1]
            if not any(p["name"]==prop and p["type"] in ("AutoNumber","Number") for p in objects[source]["properties"]):
                continue
            if writes:
                keys=[p for p in objects[source]["properties"] if p.get("key") is True]
                if len(keys)!=1 or keys[0]["name"]!=prop or keys[0]["type"]!="AutoNumber":
                    continue
                if any(write.get("inputs",{}).get(prop)!=cursor for write in writes):
                    continue
            if not any(var==cursor and re.search(
                    r"(?:^|\bAND )(?:\["+re.escape(prop)+r"\]\s*>\s*@"+re.escape(k)+
                    r"|@"+re.escape(k)+r"\s*<\s*\["+re.escape(prop)+r"\])(?: AND\b|$)",where,re.I)
                    for k,var in current["inputs"].items()):
                continue
            if any(str(value).casefold()==cursor.casefold() for j in group-{key}
                   for value in steps[j].get("outputs",{}).values()):
                continue
            if sum(str(value).casefold()==cursor.casefold() for value in current["outputs"].values())!=1:
                continue
            for j in group:
                step=steps[j]
                if writes and current.get("next")!=j:
                    continue  # Test exhaustion before executing any in-place update.
                if (step.get("when")==cursor and str(step.get("equals"))=="0" and step["yes"] not in group and
                        step["no"] in group and acyclic(group-{j},edges)):
                    return True
    return False


def scope(docs,code):
    """Additional preflight before a profile is opened. Never resolve candidate paths or run its code."""
    errors=[]
    def issue(text):
        if text not in errors:
            errors.append(text)
    for filename,d in docs.items():
        for k,v,_ in walk(d):
            if k.lower() in {"applicationdesign","envfile","importer","databasename","webcomponent","customjavascript",
                            "customcss","fetch","account","credentials","stylesheets","manifestfile","plugin",
                            "assembly","targetserver","server","rights","grantall","proxy","scripturl","connectionname",
                            "authorizationpolicy","integrationmanifest","workflowimportersmartobjectid"} and v:
                issue(filename+": unsupported integration or deployment override "+k)
            if not isinstance(v,str):
                continue
            if (re.search(r"(?:javascript:|file:|data:text|ftp://|[a-zA-Z]:[\\/]|\\\\|(?:^|[\\/])\.\.[\\/])",v,re.I)
                    and k not in ("formUrl","runtimeBaseUrl")):
                issue(filename+": remove external paths, network addresses or scripts.")
            if "://" in v and k not in ("formUrl","runtimeBaseUrl"):
                issue(filename+": only authorized Runtime settings may include an address.")
    data=docs["data.json"]
    objects={obj["systemName"]:obj for obj in data["smartObjects"]}
    queries={q["name"]:q for q in docs["queries.json"]["queries"]}
    if (len(set(n.lower() for n in [*objects,*queries]))!=len(objects)+len(queries) or
            len(objects)!=len(data["smartObjects"]) or len(queries)!=len(docs["queries.json"]["queries"])):
        issue("Use distinct project objects and Queries.")
    for obj in objects.values():
        if obj.get("records") or obj.get("seed") or obj.get("seedData") or obj.get("rows"):
            issue("Provide reference data only in seed.json.")
    wf=docs.get("workflow.json",{}).get("workflow",{}).get("smartBoxFlow")
    if wf:
        steps={s["id"]:s for s in wf["steps"]}
        if not 1<=len(steps)<=120 or len(steps)!=len(wf["steps"]):
            issue("Use 1 to 120 uniquely named workflow steps.")
        else:
            for group,edges in automatic_components(steps):
                if not bounded(group,edges,steps,queries,objects):
                    issue("workflow.json automatic cycle at "+min(group)+" needs a finite source in queries.json, a strictly advancing numeric key, "
                          "COALESCE(MIN([Key]),0) with [Key] > @Previous and exit on zero before reuse. "
                          "Never Create on the iterated source or overwrite the cursor. For an in-place Save, "
                          "test zero immediately and map the current cursor to the sole AutoNumber key.")
    app=docs.get("forms.json",{}).get("application")
    if app:
        names=[x["name"] for kind in ("views","forms") for x in app[kind]]
        if len(set(n.casefold() for n in names))!=len(names):
            issue("Use distinct names for Forms and Views.")
        for key,value,location in walk(app):
            if key.casefold() in ("smartobject","smartobjectname","targetsmartobject","datasourceobject") and (
                    value not in objects and value not in queries):
                issue("Use a declared project data source at "+location)
            if key.lower().endswith("path") and key!="rootCategoryPath" and value:
                issue("Remove deployment or category path overrides at "+location)
            if key.lower() in ("initialize","initialise","initialization","onload") and isinstance(value,(list,dict)):
                if any(k.casefold() in ("start","decision","navigate") and v or k.casefold()=="method" and
                       v in ("Create","Save","Delete") for k,v,_ in walk(value)):
                    issue("Do not write data, navigate or trigger a workflow automatically on load.")
            if key=="navigate" and isinstance(value,str) and (not name_ok(code,value) or value not in names):
                issue("Navigate only to Forms in this project.")
    return errors
