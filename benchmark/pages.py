"""Can people find every page of a finished build, and add the records it relies on? Information, not a score.

Reads the application's own manifests and style scripts. It does not open a browser or K2."""
import json
import re
import sys
from pathlib import Path
from urllib.parse import quote

SKIP = {".opencode", ".claude", "node_modules", "evidence", "dist"}
WRITES = {"Create", "SaveLines"}


def manifests(work):
    for path in sorted(Path(work).rglob("*.json")):
        if SKIP & set(path.relative_to(work).parts[:-1]):
            continue
        try:
            value = json.loads(path.read_text(encoding="utf-8-sig"))
        except (ValueError, OSError):
            continue
        if isinstance(value, dict):
            yield value


def links(form, views, names):
    """Pages that this page can open."""
    found = [form.get("navigateToForm"), (form.get("subformEditor") or {}).get("target")]
    found += [rule.get("navigate") for rule in (form.get("commandFlow") or {}).get("rules") or []]
    for name in form.get("views") or []:
        for key in ("projectLinks", "roleMenu"):
            found += (views.get(name, {}).get(key) or {}).values()
    return {name for name in found if name in names}


def reach(first, graph):
    seen, todo = {first}, [first]
    while todo:
        for name in graph[todo.pop()]-seen:
            seen.add(name)
            todo.append(name)
    return seen


def pages(work):
    """The best first page, the pages nobody can reach from it, and stored objects without a reachable page that adds rows."""
    values = list(manifests(work))
    apps = [v["application"] for v in values if isinstance(v.get("application"), dict) and v["application"].get("forms")]
    if not apps:
        return None
    app = max(apps, key=lambda a: len(a["forms"]))
    forms = {f["name"]: f for f in app["forms"]}
    views = {v["name"]: v for v in app.get("views") or []}
    # A menu in the application's own script appears on every page.
    script = "\n".join(p.read_text(encoding="utf-8", errors="replace") for p in Path(work).rglob("*.js")
                       if not SKIP & set(p.relative_to(work).parts[:-1]))
    menu = {name for name in forms if name in script or quote(name) in script}
    graph = {name: links(form, views, forms) | menu for name, form in forms.items()}
    tasks = {name for name, form in forms.items() if (form.get("commandFlow") or {}).get("task")}
    own = [name for name in forms if name not in tasks] or list(forms)
    first = max(own, key=lambda name: len(reach(name, graph)-tasks))
    seen = reach(first, graph)
    added = {}
    for name, form in forms.items():
        hits = {views[s["view"]].get("smartObject") for rule in (form.get("commandFlow") or {}).get("rules") or []
                for s in rule.get("steps") or [] if s.get("method") in WRITES and s.get("view") in views}
        hits |= {views[v].get("smartObject") for v in form.get("views") or [] if v in views and "Create" in (views[v].get("methods") or [])}
        for item in hits:
            added.setdefault(item, set()).add(name)
    stored = max((v["smartObjects"] for v in values if isinstance(v.get("smartObjects"), list)), key=len, default=[])
    names = [o["systemName"] for o in stored if isinstance(o, dict) and o.get("systemName")]
    return dict(first=first, lost=[name for name in own if name not in seen],
                fixed=[name for name in names if not added.get(name)],
                hidden=[name for name in names if added.get(name) and not added[name] & (seen | tasks)])


def lines(work):
    found = pages(work)
    if not found:
        return ["Pages, not scored: no Forms manifest found"]
    return [f"Pages, not scored: from {found['first']} people cannot reach: {', '.join(found['lost']) or 'none, all pages can be reached'}",
            f"  No page adds: {', '.join(found['fixed']) or 'none, every stored object has one'}"
            + (f". Only on a page nobody can reach: {', '.join(found['hidden'])}" if found["hidden"] else "")]


if __name__ == "__main__":
    for folder in sys.argv[1:]:
        print(folder, *lines(folder), sep="\n")
