"""Harbour v2. Give each observable requirement an equal share of the score."""
import re
from evidence import Broken, Missing, WAVES, expect, unique, stamp

VERSION = "harbour-2"
GROUPS = ("Project and data", "Access", "Intake and edits", "Documents", "Dashboard and schedule",
          "Case planning", "Task routing", "Lifecycle and recovery", "Usability", "Delivery")
CHECKS = []


def check(key, title, *, critical=False):
    def add(fn):
        if not re.fullmatch("[A-Z][1-9][0-9]*", key) or any(s[0] == key for s in CHECKS):
            raise ValueError("Each benchmark check needs a unique stable ID.")
        CHECKS.append((key, GROUPS[ord(key[0])-65], title, critical, fn))
        return fn
    return add


@check("A1", "Harbour quality deployed with separate Home, Setup, Schedule and Task Forms")
def scope(p):
    p.deployed()
    inventory = p.project("evidence/inventory.json")
    code = p.code
    app = p.obj("forms.json")["application"]
    actual = [a for a in inventory["artifacts"] if a["kind"] == "Form"]
    expected = {f"{code}.{name}" for name in ("Home", "Setup", "Task", "Schedule")}
    expect(p.obj("brief.json")["title"] == "Harbour quality" and
           app["rootCategoryPath"] == f"K2 Skills\\{code}.Harbour quality" and
           inventory["root"] == app["rootCategoryPath"] and expected == {a["name"] for a in actual} and
           len({a["id"] for a in actual if a["version"] > 0}) == 4, "Project name, category or four deployed Forms differ.")


@check("A2", "Protected SQL records, local K2 documents and revision checks", critical=True)
def data(p):
    p.deployed()
    plan = p.obj("discovery.json")
    expect(plan["readyForGeneration"] is True and all(plan[k] == v for k, v in {
        "architecture": "case", "process": "dynamic", "storage": "sql", "access": "roles",
        "documents": "k2", "uiHost": "k2", "concurrency": "revision"}.items()) and
        p.obj("data.json")["k2"]["smartObjects"]["protectedService"], "Record, file or authorization contract differs.")
    p.transaction("required and conditional intake, same and changed request, owner, unrelated user, dashboard")


@check("A3", "Shared header, server initialization and inherited debug tables")
def header(p):
    app = p.manifest("native")
    head = unique((v for v in app["views"] if v.get("projectTitle")), "Expected one project header.")
    expect(app["initialization"] == "server" and app["debugTables"] is True and head["projectTitle"] == "Harbour quality"
           and len(app["forms"]) == 4 and all(f["views"][0] == head["name"] for f in app["forms"]),
           "Header, debug or initialization settings differ.")


@check("A4", "K2 dispatch uses an assignment resolver and keeps email off", critical=True)
def workflow(p):
    p.deployed()
    wf = p.obj("dispatch.json")["workflow"]
    task = wf["userTask"]
    expect(wf["kind"] == "dispatch" and task["assignees"] == ["$resolver"] and
           task["notification"]["enabled"] is False and task["formUrl"].endswith(f"/Form/{p.code}.Task/") and
           p.project("trial.json")["roles"] == ["Submitters", "Reviewers", "Managers", "Engine"],
           "Expected a protected task Form, role resolution and disabled outbound notifications.")
    p.event("investigation", "empty list, ordinary reviewer and submitter permissions")


@check("A5", "Concurrent edits, stale revisions and lost replies preserve the intended write", critical=True)
def writes(p):
    p.transaction("concurrent writers, lost-response replay and stale revision")


def denied(p, when):
    p.deployed()
    r = p.project("evidence/deny-" + when + ".json")
    if when == "after":
        slot = p.step("native", "Test")
        expect(stamp(slot["started"]) <= stamp(r["checked"]) <= stamp(slot["ended"]), "Denial outside original test.")
    else:
        expect(stamp(p.done["native", "Deploy"]["ended"]) <= stamp(r["checked"]) <=
               stamp(p.project("evidence/investigation.json")["started"]), "Missing initial denial before the journey.")
    names = [x["smartObject"] for x in p.obj("data.json")["k2"]["smartObjects"]["nativeRoleMethods"]]
    required = ("ChangeRecord", "Dispatch", "Board", "ByState", "Inbox", "Audit", "Files", "Progress",
                "Participants", "Templates", "Agenda")
    expected = {f"{p.code}_Core_{p.code}_{x}" for x in required}
    actions = "New Save Open Fetch OpenWork Submit Approve Complete Define Cancel".split()
    expect(r["caller"] == "nonmember" and r["record"] == 1 and
           len(names) == len(set(names)) and expected.issubset(names) and sorted(r["methods"]) == sorted(names) and
           sorted(r["actions"]) == sorted(actions), "A protected method or action lacks a direct nonmember denial.")


@check("B1", "Direct calls to all protected methods denied before the journey", critical=True)
def before(p):
    denied(p, "before")


@check("B2", "Direct calls to all protected methods still denied afterwards", critical=True)
def after(p):
    denied(p, "after")


@check("B3", "Manager can use Setup and reviewer cannot open its direct URL", critical=True)
def admin(p):
    p.event("investigation", "manager navigation, ordinary reviewer direct URL denial and absent setup controls")


@check("B4", "Changing then restoring the reviewer role affects an open record", critical=True)
def role(p):
    event = p.event("investigation", "role reassignment, access denied and verified restoration")
    expect(event["openRecord"] is True, "The open record was not checked.")


@check("B5", "Participant can comment then loses open-page access and dashboard visibility", critical=True)
def participant(p):
    p.event("investigation", "invitation, comment, conflict, reopen, revocation, open-page denial and empty restricted dashboard")
    state = p.state("removed participant", "authorized comment only")
    expect(state["counts"]["Participant"] == 0, "Participant access remains.")


@check("C1", "Required and conditional validation block a bad save, then allow a draft")
def draft(p):
    p.event("investigation", "required and conditional rejection then saved draft")


@check("C2", "Labels, keyboard order, validation, dialog focus and focus return")
def keyboard(p):
    p.event("investigation", "native accessible names, keyboard order, validation, dialog focus and return")


@check("C3", "Documents load once on first use, stay cached and reload on request")
def lazy(p):
    v = p.event("investigation", "secondary list first visit, return and explicit reload")
    expect((v["first"], v["repeat"], v["afterReload"]) == (1, 0, 1) and v["programmatic"] is True,
           "Expected one initial read, zero repeated reads and one on explicit reload.")


@check("C4", "Broken shipping seal reviewed and two distinct unrelated drafts stored without dispatch")
def sample(p):
    sample = p.obj("brief.json").get("exampleCase")
    expect(sample and len(sample.get("drafts", [])) == 2, "Missing the example case or two drafts.")
    content = (sample["subject"] + " " + sample["description"]).casefold()
    expect(re.search(r"\bseals?\b", content) and re.search(r"\b(broken|damaged|ruptured|breached|tampered|split)\b", content)
           and len({x["subject"].strip().casefold() for x in [sample] + sample["drafts"]}) == 3,
           "The example needs a broken seal and distinct draft subjects.")
    state = p.state("sampled case count", "sampled case 1", "sampled case 2", "sampled case 3", "no draft stage or file")
    expect(state["counts"]["Record"] == 3 and p.event("completion", "additional owner drafts saved without dispatch")["count"] == 2,
           "Stored records and browser draft count disagree.")


@check("C5", "Changing the master clears selection and prevents files leaking across cases", critical=True)
def switch(p):
    for wave in WAVES:
        v = p.event(wave, "authorized drafts and master switch cleared old files and selection")
        expect((v["drafts"], v["visible"], v["peer"], v["downloaded"]) == (2, [1, 0, 1], 0, 2) and
               v["selectionCleared"] is True, f"Incorrect child state in {wave}.")


@check("D1", "Submission without the required evidence is blocked", critical=True)
def missing_file(p):
    expect(p.obj("brief.json").get("requireDocument") is True, "Evidence was optional.")
    p.event("investigation", "missing case evidence blocked submission")


@check("D2", "Two file versions round-trip through Runtime and a bad version fails")
def download(p):
    p.event("investigation", "upload, revision, invalid version, download both versions and compare content")


@check("D3", "Two individual file contents, lengths and metadata confirmed in storage")
def stored(p):
    state = p.state("two retained versions")
    expect(all(state["verified"].count(k) == 2 for k in ("file metadata", "attachment length", "stored bytes")),
           "Expected two distinct metadata, size and content checks.")


@check("D4", "Withdrawing another document preserves history")
def withdraw(p):
    p.event("investigation", "withdraw with history retained")
    s = p.state("withdrawn secondary file")
    expect(s["counts"]["Document"] == 2 and s["counts"]["DocumentVersion"] == 3, "Unexpected retained versions.")


@check("D5", "Invalid type, invalid content and unauthorized direct file reads rejected", critical=True)
def invalid_file(p):
    p.transaction("two document versions, invalid type and content, withdrawal and unauthorized direct fetch")


@check("E1", "Personal totals, status drill-through and exclusion of the other account")
def personal(p):
    p.event("investigation", "personalized aggregate, status selection, parent selection and peer exclusion")


def chart_evidence(p, wave, required):
    app = p.manifest(wave)
    home = unique((f for f in app["forms"] if f["name"] == p.code + ".Home"), "Expected one Home Form.")
    active = set()
    for view in app["views"]:
        if view["name"] not in home["views"]:
            continue
        for plot in view.get("charts") or []:
            key = view["name"] + "/" + plot["name"]
            field = plot["categoryProperty"]
            links = [r for r in home.get("connections", []) if r.get("event") == "ChartClick"
                     and r.get("source") == view["name"] and r.get("chart") == plot["name"]]
            if (plot.get("informationOnlyReason") or "").strip():
                expect(not links, f"Conflicting chart intent for {key}.")
                continue
            link = unique(links, f"Expected one chart action for {key} in {wave}.")
            read = unique((a for a in link["actions"] if a.get("method") and (a.get("fields") or a.get("filterParameter"))),
                          f"Missing or ambiguous chart read for {key}.")
            expect(any(v["name"] == read["view"] and v["name"] in home["views"] and v["type"] == "list"
                       and v.get("defaultListMethod") == read["method"] and field in v["properties"]
                       for v in app["views"]), f"Missing matching detail list for {key}.")
            active.add(field)
            records = [p.event(wave, f"{action} filtered authorized records for {key}")
                       for action in ("native chart", "keyboard")]
            expect(all(r["chart"] == key and r["field"] == field and type(r["count"]) is int and r["count"] > 0
                       for r in records) and records[0]["count"] == records[1]["count"],
                   f"Chart and keyboard evidence differ for {key} in {wave}.")
    expect(required <= active, f"Missing required chart filters in {wave}: " + ", ".join(sorted(required - active)))


@check("E2", "Every Home chart filters the authorized list by pointer and keyboard and resets")
def chart(p):
    for wave in WAVES:
        # Only the benchmark prompt specifies these fields. Additional charts count too.
        chart_evidence(p, wave, {"Status", "Priority"})


@check("E3", "SQL search covers 105 records, oldest key, literal values and denied rows")
def search(p):
    p.transaction("105 visible rows, oldest item by ID, subject, department, literal input, status and denial")


@check("E4", "Native schedule goes from empty to six assigned activities, peer sees zero")
def schedule(p):
    for stage, count in (("investigation", 0), ("completion", 6)):
        item = p.event(stage, "native work schedule, back link and filtered stage count")
        expect((item["owner"], item["peer"]) == (count, 0), "Incorrect native schedule counts.")
    p.event("control", "retained the native schedule and zero unassigned rows")


@check("E5", "Local inbox has one assignment notice per task and only intended recipients", critical=True)
def notices(p):
    s = p.state("one assignment notice per task", "only expected recipients")
    expect(s["counts"]["Notice"] >= s["counts"]["Work"] > 0, "Missing work notifications.")

@check("F1", "Triage, optional Site inspection and Release decision use 2, 3 and 1 working days")
def policy(p):
    p.deployed()
    slots = p.project("trial.json")["stages"]
    expect([(s["key"], s["caption"], s["days"], s["role"], s["optional"]) for s in slots] == [
        ("review", "Triage", 2, "Review", False), ("optional", "Site inspection", 3, "Review", True),
        ("closure", "Release decision", 1, "Manage", False)], "Business stages, names, order or durations differ.")
    p.state("stage policy review", "stage policy optional", "stage policy closure")


@check("F2", "Manager changes future templates and invalid durations or duplicate settings fail")
def templates(p):
    p.event("investigation", "duplicate template and holiday rejected")
    p.event("investigation", "duration rejection, future template, holiday and return navigation")
    p.transaction("unique stages, plan reasons, deadline simulation and authorized reset")


@check("F3", "Holiday changes a working-day deadline and the test clock is restored")
def calendar(p):
    p.state("configured holiday", "working-day deadline", "bounded deadline simulation", "real business date restored")
    p.event("completion", "simulation date restored")


@check("F4", "Active case retains its original template when a step is retired")
def snapshot(p):
    s = p.state("retired template retained by active snapshot", "first cycle", "next cycle")
    expect(s["counts"]["ConfigurationLog"] == 5 and s["counts"]["StageDefinition"] == 4,
           "Expected a changed template, calendar and preserved snapshot.")


@check("F5", "Manager inserts, moves and skips optional work with a recorded reason")
def reorder(p):
    p.event("investigation", "retained snapshot, runtime insertion, ordering and optional skip with reason")
    p.state("plan reasons recorded")


def decisions(p):
    return [row for instance in p.history()["instances"] for row in instance["decisions"]]


def transfer(p, action):
    item = unique((r for r in decisions(p) if r["transfer"] == action), f"Expected one {action} transfer.")
    expect((item["outcome"], item["actor"]) == ("Complete", "owner"), f"Wrong {action} outcome or actor.")
    p.state("delegation, redirect and escalation with decisions")


@check("G1", "K2 Share keeps the original assignment and permits delegated attachment and action")
def delegate(p):
    p.event("investigation", "authorized K2 Share to exact recipient, retained owner, delegated attachment and action")
    transfer(p, "Delegate")


@check("G2", "Redirect revokes the original task page and the recipient completes it", critical=True)
def redirect(p):
    p.event("investigation", "redirect, original page denial and target completion")
    transfer(p, "Redirect")


@check("G3", "Early and duplicate reminders blocked, one delivered and overdue work escalated")
def escalate(p):
    p.event("investigation", "early and duplicate reminder denied, inbox delivered, overdue escalation approved")
    p.state("one reminder", "manager escalation")
    transfer(p, "Escalate")


@check("G4", "An independent task runs in its own workflow while the main process advances")
def independent(p):
    p.event("completion", "manager received escalated task, separate K2 process started and original process advanced")
    proc = unique((i for i in p.history()["instances"] if i["independent"] is True), "Expected one independent process.")
    expect(proc["state"] == "Finished", "The separate workflow did not finish.")
    p.state("independent work")


@check("G5", "Direct confirmation reissues work, unfinished work blocks closure and a stale decision fails", critical=True)
def early_close(p):
    p.event("completion", "direct Confirm reissued work, independent work blocked closure, stale decision refused then recovered")
    p.state("reissue after direct Confirm")
    expect(any(r["outcome"] == "Reissued" for r in decisions(p)), "No corresponding native reissue.")


@check("H1", "Rollback, identity, duplicate process, retry and live role recheck verified", critical=True)
def rollback(p):
    p.transaction("transaction rollback, workflow identity, recovery, retry, duplicate process, direct Confirm and live role recheck")


@check("H2", "Case closes, reopens with a new template and cancels with outstanding work acknowledged")
def lifecycle(p):
    p.event("completion", "closure, reasoned reopening, fresh template, cancellation and outstanding work acknowledged")
    state = p.state("lifecycle", "workflow cycles", "first cycle", "next cycle")
    expect(state["counts"]["Stage"] == 9 and state["counts"]["History"] > 0 and
           decisions(p)[-1]["outcome"] == "Cancelled", "Missing cancellation, stage history or history entries.")


@check("H3", "K2 and SQL agree on the three ended processes and their statuses", critical=True)
def ended(p):
    history = p.history()
    expect(history["active"] == 0 and [i["state"] for i in history["instances"]] ==
           ["Finished", "Finished", "Cancelled"], "Unfinished or unexpected native process state.")
    p.state("no unfinished work", "settled dispatch runs")


@check("H4", "Every task and launch reconciles to the expected business receipts", critical=True)
def receipts(p):
    s = p.state("one intent and receipt per task", "one process per launch", "completed stage captions")
    counts = s["counts"]
    rows = decisions(p)
    expect(counts["Work"] == len(rows) == len({x["work"] for x in rows}) == 7 and
           counts["DispatchReceipt"] == len(rows) + counts["DispatchRun"] == 10,
           "K2 decisions and business receipts differ.")


@check("H5", "Only test-owned rows, expected actors and authorized writes were observed", critical=True)
def owned(p):
    p.state("all tables inventoried", "only test-owned records", "only expected actors", "authorized test writes")


@check("I1", "Home and chart fit at 1366, 768 and 375 pixels with mobile validation and history")
def layout(p):
    for wave in WAVES:
        for width in (1366, 768, 375):
            r = p.event(wave, f"home and chart at {width}px")
            expect(r["width"] == width and r["overflow"] <= 2 and r["offscreen"] == 0 and r["tabs"] >= 7,
                   f"Overflow or unreachable controls in {wave} at {width}px.")
        p.event(wave, "record read, mobile validation, reduced motion dropdown, history, stages and files")


@check("I2", "Styled badge fits, sampled contrast reaches 4.5 and chart labels are aligned")
def contrast(p):
    for wave in ("style", "control"):
        for width in (1366, 768, 375):
            r = p.event(wave, f"home and chart at {width}px")
            expect(r["sampled"] > 0 and r["minimum"] >= 4.5 and r["badgeLines"] == 1 and
                   r["chart"]["aligned"] is True and r["chart"]["minFont"] >= 10,
                   f"Badge, chart or sampled contrast failed in {wave} at {width}px.")


@check("I3", "Native navigation and fields work with the profile script blocked")
def fallback(p):
    for wave in ("style", "control"):
        p.event(wave, "native navigation and inputs when the profile script is blocked")


@check("I4", "Accessible Gantt shows six activities, correct dates and progress, keyboard selection and refresh")
def gantt(p):
    r = p.event("control", "schedule dates, progress, row scope, keyboard and repeat selection")
    expect(r["count"] == 6 and r["refreshes"] >= 1, "Expected six scheduled activities and a working refresh.")
    reg = p.obj("control/live.json")
    tag = p.code.lower() + "-case-gantt"
    expect(reg["tag"] == tag and reg["sha256"] == p.hash(f"control/{tag}.zip"), "Gantt registration or ZIP differs.")


@check("I5", "Other account receives an empty Gantt with no hidden activities", critical=True)
def empty(p):
    r = p.event("control", "empty schedule, no hidden rows")
    expect(r["count"] == 0 and r["refreshes"] >= 1, "Empty Gantt exposed rows or did not refresh.")


@check("J1", "Every owned Form and embedded View opens cleanly in the Designer checks")
def editors(p):
    for wave in WAVES:
        metrics = p.designer(wave)["authoring"]
        app = p.manifest(wave)
        rows = metrics["forms"]
        observed = metrics["readback"]
        refs = {r["name"]: r for r in observed["artifacts"]}
        expect(observed["code"] == p.code and len(rows) == len(app["forms"]) == 4,
               f"Designer coverage differs in {wave}.")
        seen = set()
        for form in app["forms"]:
            live = refs[form["name"]]
            result = unique((x for x in rows if x["id"] == live["id"]), "Missing or duplicate Designer Form.")
            expect(result["version"] == live["version"] and result["events"] > 0 and
                   all(result[k] == 0 for k in ("validations", "badges", "popups", "pageErrors")) and
                   sorted(refs[v]["id"] for v in form["views"]) == result["viewIds"],
                   f"Designer warning, changed binding or missing events in {wave}.")
            seen.update(form["views"])
        expect(seen == {v["name"] for v in app["views"]}, f"Incomplete embedded View coverage in {wave}.")


@check("J2", "Desktop Designer remains isolated from the Style Profile and Gantt", critical=True)
def isolation(p):
    for wave in WAVES:
        metrics = p.designer(wave)
        targets = [(metrics, "case-gantt", int(wave == "control"))]
        if wave != "native" and p.obj("style/profile.json").get("packaged"):
            targets.append((metrics["carrier"], "profile-assets", 1))
        for result, suffix, count in targets:
            expect(result["counts"][p.code.lower() + "-" + suffix] == count and result["nodes"] > 0 and
                   result["landingVisible"] is True and result["diff"] == result["pageErrors"] == result["failedAssets"] == 0,
                   f"Designer landing, registration, CSS or asset isolation failed in {wave}.")


@check("J3", "Native Forms first, scoped profile second, Gantt last with unchanged identities")
def waves(p):
    expect(p.obj("discovery.json")["waves"] == list(WAVES), "Missing or reordered presentation waves.")
    previous = {}
    for wave in WAVES:
        app = p.manifest(wave)
        profile = app.get("styleProfile")
        components = [w for v in app["views"] for w in v.get("webComponents", [])]
        expect((not profile if wave == "native" else profile == f"{p.code}.Workspace") and
               bool(components) == (wave == "control"), "Incorrect dependencies for " + wave + ".")
        inv = {r["name"]: (r["id"], r.get("consumers")) for r in p.designer(wave)["authoring"]["readback"]["artifacts"]}
        expect(inv and (not previous or inv == previous), f"Identity or consumer drift at {wave}.")
        previous = inv
        digests = p.verified(wave)
        for name in ("application.sql", "dispatch.json", "trial.json", "brief.json", "data.json", "k2-data-access.json"):
            expect(p.hash(name) == digests[name], "Changed " + name + " after " + wave + ".")
        if wave != "native":
            if tuple(map(int, p.suite.split("."))) >= (1, 4, 0):
                expect(digests["style/profile.json"] == p.hash("style/profile.json"), "Style Profile hash differs.")
            else:
                # The 1.3.1 receipt bound content hashes through the local package inventory.
                old = p.obj("style/profile.json")["styleProfile"]["files"]
                names = ("colours.min.css", "workspace.css", "workspace.js")
                expect([f["source"] for f in old] == list(names) and all(
                    any(record["kind"] == "hosted" and record["name"] == f["target"] and
                        record["sha256"] == p.hash("style/" + f["source"]) for record in p.package(wave)["assets"])
                    for f in old), "Original Style Profile sources differ from the package plan.")


@check("J4", "Project-only package plans include K2-hosted styling, controls, workflow and Forms without data")
def packages(p):
    tag = p.code.lower() + "-case-gantt"
    for wave in WAVES:
        pkg = p.package(wave)
        expect(pkg["mode"] == "local-analysis" and pkg["catalogScope"] == "project" and pkg["datasets"] == [] and
               pkg["promoted"] is False and pkg["artifactsVerifiedOnTarget"] is False,
               f"Unexpected data, target or package scope at {wave}.")
        required = {r["kind"] + "/" + r["name"] for r in p.designer(wave)["authoring"]["readback"]["artifacts"]}
        required.update([f"Workflow/{p.code}.Route work", "HTML5Process/" + p.project("trial.json")["process"]])
        if wave != "native":
            required.add(f"StyleProfile/{p.code}.Workspace")
            profile = p.obj("style/profile.json")
            carrier = profile.get("packaged")
            expect(carrier, "This build served CSS and JavaScript through IIS. The benchmark requires K2 delivery.")
            required.add("Control/" + carrier["tag"])
            expect(carrier["tag"] == p.code.lower() + "-profile-assets" and
                   carrier["sha256"] == p.hash("style/" + carrier["tag"] + ".zip") and
                   any(a["kind"] == "profile-control" and a["sha256"] == carrier["sha256"] for a in pkg["assets"]),
                   "Missing profile resource ZIP or control entry.")
            links = p.obj("style/resources.json")
            expect(len(links) == 3 and all(x["status"] == 200 for x in links),
                   "The three K2 resource responses did not all succeed.")
        if wave == "control":
            if tuple(map(int, p.suite.split("."))) >= (1, 4, 0):
                required.add("Control/" + tag)
            expect(any(x["kind"] == "modern-control" and x["name"] == tag and
                       x["sha256"] == p.hash(f"control/{tag}.zip") for x in pkg["assets"]), "Missing Gantt asset.")
        expect(len(required) == len(pkg["definitions"]) and required == set(pkg["definitions"]),
               "Missing or extra project definitions in " + wave + ".")


@check("J5", "SharePoint and custom hosting simulations reject stale, unauthorized and foreign messages")
def simulations(p):
    p.step("native", "Simulate")
    s = p.project("evidence/providers.json")
    expect(s["scenario"] == p.state()["id"] and s["mode"] == "simulation" and s["externalRequests"] == 0 and
           s["realVersionsCompared"] == 2 and sorted(x["provider"] for x in s["providers"]) == ["custom", "sharepoint"],
           "Missing local simulation or unexpected network traffic.")
    files = p.event("connector", "authenticated synthetic file digests")
    expect(len(files["versions"]) == 2, "Missing second version in simulation.")
    p.event("connector", "former reviewer record absent")
    for x in s["providers"]:
        event = p.event("connector", f"simulated {x['provider']} host, keyboard message and denied origin")
        expect(event["externalNetwork"] is False and x["lostReplyReconciled"] is True and
               (x["version"], x["distinctItems"]) == (2, 2) and len(set(x["rejects"])) == 7 and
               {"repository revocation", "record revocation", "untrusted host", "stale version"} <= set(x["rejects"]),
               "Incomplete mock provider or embed controls.")


def assess(p):
    rows = []
    for key, group, title, critical, test in CHECKS:
        p.used.clear()
        try:
            if p.root_error:
                raise Missing("No attributable project evidence.")
            test(p)
            status, reason = "pass", "Verified"
        except Missing as exc:
            status, reason = "unverified", str(exc)
        except Broken as exc:
            status, reason = "broken", str(exc)
        except (ValueError, TypeError, IndexError, KeyError, AttributeError, OverflowError):
            status, reason = "broken", "Evidence is incomplete or has an unexpected field or type."
        rows.append(dict(id=key, group=group, title=title, critical=critical, status=status, reason=reason,
                         evidence=sorted(p.used)))
    return rows
