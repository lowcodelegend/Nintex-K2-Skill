"""Offline checks for the generic app shell. Synthetic names only."""
import copy
import pathlib
import re
import sys

ROOT = pathlib.Path(__file__).resolve().parents[1] / "skills/k2-style-profiles"
sys.path.insert(0, str(ROOT / "scripts"))
import shell_options as shell  # noqa: E402

FORMS = {"application": {"solutionCode": "LAB", "forms": [
    {"name": "LAB.Home", "commandFlow": {"rules": [{"source": "btnJobs", "navigate": "LAB.Jobs"}]}}, {"name": "LAB.Jobs"}],
    "views": [
        {"name": "LAB.Header", "kind": "capture", "type": "capture", "properties": [], "commandPanel": {"rows": [
            {"cells": [{"name": "dlbApplicationTitle", "kind": "Label", "label": "Lab jobs"}, {"name": "btnJobs", "kind": "Button", "label": "Jobs"}]}]}},
        {"name": "LAB.Work", "kind": "list", "type": "list", "properties": ["JobId", "Folio", "Title", "Status"], "listSettings": {"pageSize": 8}}]}}


def refused(change, words):
    value = {"views": {}}
    change(value)
    try:
        shell.build(copy.deepcopy(FORMS), value)
    except SystemExit as error:
        assert words in str(error), error
        return
    raise AssertionError("accepted: " + words)


options, css = shell.build(copy.deepcopy(FORMS), {"task": {"view": "Work", "title": "Folio"}, "pages": {"Jobs": {"title": "Jobs"}}})
assert options["views"]["LAB.Work"]["kind"] == "list" and options["views"]["LAB.Work"]["size"] == 8, options["views"]
assert options["links"] == {"btnJobs": "lab.jobs"} and options["task"] == {"view": "LAB.Work", "title": "Folio"}
refused(lambda s: s.update(colour="red"), "unknown colour")
# An editable list has no column map. The script must not read one, and the list belongs in a card.
editable = copy.deepcopy(FORMS)
editable["application"]["views"].append({"name": "LAB.Lines", "type": "capture-list", "properties": ["Item"]})
assert shell.build(editable, {})[0]["views"]["LAB.Lines"] == {"kind": "panel", "area": "main"}
script = (ROOT / "assets/shell/shell.js").read_text(encoding="utf-8")
assert script.index('el.matches(".grid") && !spec.columns') < script.index("list(el, spec, view);"), "editable lists reach list()"
assert 'name.replace(/\\d+$/, "")' in script, "a View renamed by K2 loses its layout"
clash = copy.deepcopy(FORMS)
clash["application"]["forms"].append({"name": "LAB.Work"})
try:
    shell.build(clash, {})
except SystemExit as error:
    assert "different names" in str(error), error
else:
    raise AssertionError("accepted a Form named like a View")
refused(lambda s: s["views"].update(Missing={"kind": "list"}), "does not declare")
refused(lambda s: s["views"].update(Work={"kind": "poster"}), "needs kind")
refused(lambda s: s["views"].update(Work={"kind": "record"}), "cannot be shown")
refused(lambda s: s.update(task={"view": "Work", "title": "Nope"}), "K2 task title")
options2, _ = shell.build(copy.deepcopy(FORMS), {"task": {"view": "Work", "title": "Folio", "button": "btnJobs", "source": "dlbApplicationTitle"}})
assert options2["task"]["button"] == "btnJobs"
refused(lambda s: s.update(task={"view": "Work", "title": "Folio", "button": "btnJobs"}), "must both name controls")
refused(lambda s: s.update(header="light"), "design.css")
template = (ROOT / "assets/shell/design.css").read_text("utf-8")
for text, words in ((template, "empty rules: Page"), ("a { color: red; }", "with __APP__"), ("__APP__ a, b { color: red; }", "start b with"),
                    ("/* none */", "no rules"), ("@import 'x'; __APP__ { color: red; }", "import")):
    try:
        shell.look(text, "LAB")
    except SystemExit as error:
        assert words in str(error), error
    else:
        raise AssertionError("accepted a design without " + words)
own = shell.look("@media (max-width: 9px) { __APP__ :is(a,b), __APP__ i { color: red; } }", "LAB")
assert own.count('html:not(.designer) [data-k2-workspace="LAB"]') == 2, own
# The shell leaves the look to the application.
bare = (ROOT / "assets/shell/shell.css").read_text("utf-8")
assert "gradient" not in bare and "font-family: \"" not in bare
refused(lambda s: s.update(nav="bottom"), "nav needs")
refused(lambda s: s.update(density="tiny"), "density needs")
laid = shell.build(copy.deepcopy(FORMS), {"nav": "side", "width": "wide", "views": {"Work": {"area": "queue", "match": "lblHeading", "matrix": {"rows": "Title", "cols": "Status"}}}})[0]
assert laid["nav"] == "side" and laid["density"] == "normal" and laid["views"]["LAB.Work"]["matrix"]["title"] == "By Title"
refused(lambda s: s["views"].update(Work={"matrix": {"rows": "Title", "cols": "Nope"}}), "must be properties")
import pathlib, tempfile
with tempfile.TemporaryDirectory() as folder:
    good, bad = pathlib.Path(folder, "a.svg"), pathlib.Path(folder, "b.svg")
    good.write_text('<svg xmlns="http://www.w3.org/2000/svg"/>')
    bad.write_text('<svg onload="x()"/>')
    assert shell.logo(good).startswith("data:image/svg+xml;base64,")
    try:
        shell.logo(bad)
        raise AssertionError("unsafe logo accepted")
    except SystemExit as error:
        assert "plain SVG" in str(error)
refused(lambda s: s.update(pills=['x"] {}']), "not a property name")
refused(lambda s: s.update(mark="<b>"), "one to three letters")
for file in ("shell.js", "shell.css"):
    text = (ROOT / "assets/shell" / file).read_text("utf-8")
    assert not re.search(r"NHRC|Orrin|grievance|Investigat", text, re.I), file + " names an application"
# Every selector stays outside Designer, including inside media queries.
sheet = re.sub(r"/\*.*?\*/", "", (ROOT / "assets/shell/shell.css").read_text("utf-8"), flags=re.S)
for line in sheet.splitlines():
    if "{" in line and not line.strip().startswith("@") and line.strip() != "}":
        assert "html:not(.designer)" in line, line[:120]
print("PASS shell defaults, refused choices, generic assets and Designer scope")
