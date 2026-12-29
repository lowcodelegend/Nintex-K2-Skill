"""Derive the generic application shell from forms.json. Optional choices come from shell.json.

Nothing here names an application, form, view or field. Defaults follow what the
manifest already declares, so a new application needs a palette and page titles only.
"""
import base64
import json
import re
import sys

KINDS = {"list", "panel", "record", "figures", "hero", "cards", "chart", "steps", "tracker", "activity", "plain", "tiles", "stack"}
AREAS = {"queue", "top", "main", "aside"}
CHOICES = {"nav": ("top", "side"), "density": ("normal", "compact", "roomy"), "width": ("normal", "narrow", "wide")}
PILLS = ["Status", "TimeLeft", "Target", "AlertState", "Priority", "Risk"]
TOP = {"mark", "logo", "pages", "views", "tones", "pills", "key", "wide", "narrow", "weights", "task", "activity", "nav", "density", "width", "text", "languages", "verbatim"}


def fail(text):
    raise SystemExit("shell.json: " + text)


def known(value, allowed, where):
    extra = set(value) - set(allowed)
    if extra:
        fail(f"{where} has unknown {', '.join(sorted(extra))}. Use {', '.join(sorted(allowed))}.")


def words(name):
    return re.sub(r"(?<=[a-z0-9])(?=[A-Z])", " ", name)


def logo(path):
    """A small self-contained SVG, carried inside the script so it needs no extra hosted file."""
    text = path.read_text("utf-8-sig").strip() if path.is_file() else ""
    if not text.startswith("<svg") or len(text) > 6000 or re.search(r"<script|<foreignObject|\son\w+=|href=|url\(|@import", text, re.I):
        fail("logo needs a plain SVG file up to 6000 characters, beside shell.json, with no scripts, events or links.")
    return "data:image/svg+xml;base64," + base64.b64encode(text.encode("utf-8")).decode("ascii")


def build(forms, shell):
    app = forms["application"]
    if "header" in shell:
        fail("header is no longer a choice. Style the header in design.css.")
    known(shell, TOP, "The file")
    views = {v["name"]: v for v in app["views"]}
    names = [f["name"] for f in app["forms"]]
    prefix = app["solutionCode"] + "."
    both = sorted(set(views) & set(names))
    if both:
        fail(f"Give the Form and the View different names: {', '.join(both)}. The shell finds panels by name and would style the whole page as that panel.")

    def resolve(name, pool, where):
        full = name if name in pool else prefix + name
        if full not in pool:
            fail(f"{where} names {name}, which forms.json does not declare.")
        return full

    chosen = {}
    for name, spec in shell.get("views", {}).items():
        known(spec, {"kind", "area", "empty", "hideEmpty", "status", "match", "matrix"}, f"views.{name}")
        if spec.get("kind", "list") not in KINDS or spec.get("area", "main") not in AREAS:
            fail(f"views.{name} needs kind {'|'.join(sorted(KINDS))} and area {'|'.join(sorted(AREAS))}.")
        chosen[resolve(name, views, "views")] = spec

    result, header = {}, set()
    for name, view in views.items():
        cells = [c for r in view.get("commandPanel", {}).get("rows", []) for c in r["cells"]]
        if any(c["name"] == "dlbApplicationTitle" for c in cells):
            header |= {c["name"] for c in cells}
            continue
        spec = chosen.get(name, {})
        listing = view.get("type") == "list"
        kind = spec.get("kind") or ("list" if listing else "cards" if view.get("metricCards") else
                                    "chart" if view.get("charts") else "panel" if cells or view.get("type") == "capture-list" else "plain")
        if listing != (kind in {"list", "steps", "tracker", "activity", "tiles", "stack"}):
            fail(f"views.{name} cannot be shown as {kind}.")
        item = {"kind": kind, "area": spec.get("area", "main")}
        if listing:
            labels = view.get("propertyLabels") or {}
            columns = {}
            for key in view["properties"]:
                for caption in ((labels[key],) if key in labels else (key, words(key))):
                    columns[caption] = key
            settings = view.get("listSettings") or {}
            item.update(columns=columns, order=view["properties"], status=spec.get("status", "Status"), hideEmpty=bool(spec.get("hideEmpty")),
                        size=settings.get("pageSize") or 1000, empty=spec.get("empty", "Nothing to show yet."))
            if spec.get("match"):
                item["match"] = spec["match"]
            matrix = spec.get("matrix")
            if matrix:
                known(matrix, {"rows", "cols", "order", "title"}, f"views.{name}.matrix")
                if not {matrix.get("rows"), matrix.get("cols")} <= set(view["properties"]):
                    fail(f"views.{name}.matrix rows and cols must be properties the list shows.")
                item["matrix"] = {"order": [], "title": "By " + words(matrix["rows"]), **matrix}
        elif spec.get("match") or spec.get("matrix"):
            fail(f"views.{name}: match and matrix need a list.")
        if kind == "chart":
            item["height"] = view["charts"][0].get("height") or 0
        result[name] = item
    if not header:
        fail("No view declares the Label dlbApplicationTitle. The shell needs one shared header view.")

    links = {}
    for form in app["forms"]:
        for rule in (form.get("commandFlow") or {}).get("rules", []):
            if rule.get("navigate") and rule["source"] in header and not rule.get("verb"):
                links[rule["source"]] = rule["navigate"].lower()

    pages = {}
    for name, page in shell.get("pages", {}).items():
        known(page, {"title", "intro", "tabs"}, f"pages.{name}")
        if not page.get("title"):
            fail(f"pages.{name} needs a title.")
        pages[resolve(name, names, "pages").lower()] = page

    task = shell.get("task")
    if task:
        known(task, {"view", "title", "button", "source"}, "task")
        view = resolve(task["view"], views, "task")
        if task["title"] not in views[view]["properties"]:
            fail("task.title must be a property of the task list, holding the K2 task title.")
        chosen = {"view": view, "title": task["title"]}
        if "button" in task or "source" in task:
            cells = {c["name"] for v in views.values() for r in (v.get("commandPanel") or {}).get("rows", []) for c in r["cells"]}
            if not {task.get("button"), task.get("source")} <= cells:
                fail("task.button and task.source must both name controls: the record page button and the label holding the K2 task title.")
            chosen.update(button=task["button"], source=task["source"])
        task = chosen
    mark = shell.get("mark") or "".join(w[0] for w in prefix.split())[:2]
    if not re.fullmatch(r"\w{1,3}", mark):
        fail("mark needs one to three letters.")
    layout = {}
    for choice, allowed in CHOICES.items():
        layout[choice] = shell.get(choice, allowed[0])
        if layout[choice] not in allowed:
            fail(f"{choice} needs {' or '.join(allowed)}.")
    fields = {p for v in views.values() for p in v.get("properties", [])}
    activity = {"what": "Action", "note": "Note", **shell.get("activity", {})}
    known(activity, {"what", "note"}, "activity")
    key = shell.get("key", "Reference")
    wide = shell.get("wide", ["Subject", "Title", "Message", "FileName"])
    # These names become stylesheet selectors.
    for value in [key, *wide, *activity.values(), *shell.get("pills", []), *shell.get("narrow", [])]:
        if not re.fullmatch(r"[A-Za-z][A-Za-z0-9_]*", value):
            fail(f"{value} is not a property name.")
    text = shell.get("text", {})
    if not all(re.fullmatch(r"[a-z]{2}", k) and isinstance(v, dict) and all(isinstance(w, str) for w in v.values()) for k, v in text.items()):
        fail("text needs two-letter language codes, each with English words and their translation.")
    languages = shell.get("languages", [])
    if not all(isinstance(l, dict) and set(l) == {"code", "name"} and re.fullmatch(r"[a-z]{2}-[A-Z]{2}", str(l["code"])) and str(l["name"]).strip() for l in languages):
        fail("languages needs a list of {code, name}, such as {\"code\": \"fr-FR\", \"name\": \"Fran\u00e7ais\"}.")
    options = dict(**layout, text=text, languages=languages, verbatim=shell.get("verbatim", ["Subject", "Title"]), key=key, forms=names, mark=mark, links=links, pages=pages, views=result, task=task,
                   tones=shell.get("tones", {}), pills=shell.get("pills", PILLS), wide=wide,
                   narrow=shell.get("narrow", ["TimeLeft"]), weights=shell.get("weights", {}))
    css = {"__KEY__": key, "__WHAT__": activity["what"], "__NOTE__": activity["note"],
           "__WIDE__": ",".join(f'[data-col="{w}"]' for w in wide)}
    unused = [w for w in shell.get("wide", []) if w not in fields]
    if unused:
        fail(f"wide names {', '.join(unused)}, which no view shows.")
    return options, css


def look(text, code):
    """The application's own rules. The shell has no look, so an empty rule is an open decision."""
    plain = text.replace("\r", "")
    empty = [(m["part"] or m["selector"]).split(":")[0].strip() for m in
             re.finditer(r"(?:/\*[ ]*(?P<part>[^*\n]+?)[ ]*\*/\s*)?(?P<selector>[^{}/*]+)\{\s*\}", plain)]
    if empty:
        raise SystemExit("design.css still has empty rules: " + "; ".join(empty) + ". Decide how this application looks, then fill or remove them.")
    bare = re.sub(r"/\*.*?\*/", "", plain, flags=re.S)
    if re.search(r"@import|<", bare):
        raise SystemExit("design.css cannot import files or hold markup.")
    selectors = [m.strip() for m in re.findall(r"([^{};]+)\{", bare) if not m.strip().startswith("@")]
    if not selectors:
        raise SystemExit("design.css has no rules. Decide how this application looks.")
    for selector in selectors:
        # Commas inside :is(...) do not start a new selector.
        depth, part, parts = 0, "", []
        for char in selector:
            depth += (char == "(") - (char == ")")
            if char == "," and not depth:
                parts.append(part)
                part = ""
            else:
                part += char
        for one in parts + [part]:
            if not re.fullmatch(r"\d+%|from|to", one.strip()) and not one.strip().startswith("__APP__"):
                raise SystemExit(f"design.css: start {one.strip()} with __APP__, so it cannot change other applications or Designer.")
    return plain.replace("__APP__", f'html:not(.designer) [data-k2-workspace="{code}"]')


def render(forms_path, shell_path, templates, output, design_path):
    from pathlib import Path
    forms = json.loads(Path(forms_path).read_text("utf-8-sig"))
    shell = json.loads(Path(shell_path).read_text("utf-8-sig")) if shell_path else {}
    options, css = build(forms, shell)
    if shell.get("logo"):
        options["logo"] = logo(Path(shell_path).parent / shell["logo"])
    code = forms["application"]["solutionCode"]
    # Escaped so no value can close a script element or start a new statement.
    text = json.dumps(options, ensure_ascii=True, separators=(",", ":")).replace("<", "\\u003c").replace(">", "\\u003e").replace("&", "\\u0026")
    script = (Path(templates) / "shell.js").read_text("utf-8").replace("__CODE__", code).replace("__OPTIONS__", text)
    sheet = (Path(templates) / "shell.css").read_text("utf-8").replace("__CODE__", code)
    for token, value in css.items():
        sheet = sheet.replace(token, value)
    sheet += "\n" + look(Path(design_path).read_text("utf-8-sig"), code)
    out = Path(output)
    out.mkdir(parents=True, exist_ok=True)
    (out / "workspace.js").write_text(script, "utf-8", newline="\n")
    (out / "workspace.css").write_text(sheet, "utf-8", newline="\n")


if __name__ == "__main__":
    if len(sys.argv) != 6:
        raise SystemExit("shell_options.py FORMS SHELL|- TEMPLATES OUTPUT DESIGN")
    render(sys.argv[1], None if sys.argv[2] == "-" else sys.argv[2], sys.argv[3], sys.argv[4], sys.argv[5])
