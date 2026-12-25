"""SmartBox expense claims. Score the submission and independently observed outcomes."""
import csv
import io
import re
from datetime import date, timedelta
from decimal import Decimal, InvalidOperation, ROUND_HALF_EVEN
from uuid import UUID

from evidence import Broken, Missing, digest, expect, unique

VERSION = "smartbox-expenses-1"
GROUPS = ("K2 design", "Business policy", "Native deployment", "Access", "Claim entry",
          "Receipts and corrections", "Approval matrix", "Workflow", "Usability", "Reconciliation")
CHECKS = []
MONEY = re.compile(r"(?:0|[1-9]\d*)(?:\.\d{1,2})?")
CENT = Decimal("0.01")
CATEGORIES = {"Travel": 500, "Meals": 150, "Hotels": 300, "Equipment": 0}
CLAIM = {"ClaimId": "AutoNumber", "Purpose": "Text", "CostCentre": "Text"}
LINE = {"LineId": "AutoNumber", "ClaimId": "Number", "ExpenseDate": "Date", "Category": "Text",
        "Description": "Text", "Amount": "Decimal", "Receipt": "File"}
POLICY = {"Category": "Text", "FinanceFrom": "Decimal", "Reason": "Text"}
REVIEW = {"ClaimId": "Number", "ProcessId": "Number", "Status": "Text", "Stage": "Text",
          "Total": "Decimal", "NeedsFinance": "YesNo"}
STORES = ("Claim", "Line", "Ticket", "Review", "Round", "Entry", "Policy", "Change", "Route", "Question", "Reply", "Posting")
READ = {"GetList", "Load"}


def money(n):
    expect(isinstance(n, str) and MONEY.fullmatch(n), "Use nonnegative decimal strings with at most two fractional digits.")
    return Decimal(n)


def check(key, title, critical=False):
    def add(fn):
        if not re.fullmatch("[A-J][1-5]", key) or any(x[0] == key for x in CHECKS):
            raise ValueError("Each requirement needs a unique stable ID.")
        CHECKS.append((key, GROUPS[ord(key[0]) - 65], title, critical, fn))
        return fn
    return add


def fields(actual, expected, where, exact=True):
    expect(isinstance(actual, dict), "Expected an object for " + where + ".")
    differences = [k for k, v in expected.items() if k not in actual or type(actual[k]) is not type(v) or actual[k] != v]
    expect(not differences, "Check " + where + " fields " + ", ".join(differences) + ".")
    if exact:
        expect(set(actual) == set(expected), "Unexpected fields in " + where + ".")


@check("A1", "Uses SmartBox, local K2 files, role access and native Modern Forms", True)
def storage(p):
    b = p.design()
    fields(b, dict(shortCode=p.code, pattern="smartbox-expenses", synthetic=True), "trial", False)
    fields(b["applicationDesign"], dict(storage="smartbox", access="roles", documents="k2",
                                        uiHost="k2", styleProfile=False), "applicationDesign")


@check("A2", "Generated trip key and text fields preserve the cost centre")
def parent(p):
    fields(p.design()["model"]["Claim"], CLAIM, "Claim")


@check("A3", "Receipt is a K2 File and the parent link, date and fractional amount are typed")
def child(p):
    fields(p.design()["model"]["Line"], LINE, "Line")


@check("A4", "Policy category key, review identity, workflow number and Finance flag")
def protected(p):
    model = p.design()["model"]
    fields(model["Policy"], POLICY, "Policy")
    fields(model["Review"], REVIEW, "Review")


@check("A5", "Names all five native SmartBox operations and a single-object status query")
def methods(p):
    b = p.design()
    fields(b["methods"], dict(add="Create", open="Load", edit="Save", remove="Delete", list="GetList"), "methods")
    fields(b["report"], dict(source="Review", method="GetList", group="Status", aggregate="COUNT"), "report")


@check("B1", "Mandates receipts and the inclusive AED 500 overall threshold")
def threshold(p):
    b = p.design()
    fields(b, dict(currency="AED", requireDocument=True), "currency and document rule", False)
    expect(money(b["financeFrom"]) == 500, "Finance starts at AED 500.")


@check("B2", "Specifies the four original category limits, including zero for Equipment")
def catalog(p):
    rows = p.design()["approvalMatrix"]
    expect(len(rows) == 4 and {r["category"]: money(r["financeFrom"]) for r in rows} == CATEGORIES,
           "Expected Travel 500, Meals 150, Hotels 300 and Equipment 0, once each.")


@check("B3", "Aggregates by category, applies the strictest rule and freezes submitted policy")
def combine(p):
    fields(p.design()["workflow"], dict(combine="SumByCategory", match="Any", freeze=True), "workflow", False)


@check("B4", "Three and two working days, correction to originator, Manager re-entry and email off")
def business(p):
    fields(p.design()["workflow"], dict(managerDays=3, financeDays=2, correction="$originator",
                                        resumeAt="Manager", notify=False), "workflow", False)


@check("B5", "Local 54-field file, posting keys 31 and 40, days 10 and 25 and synthetic VAT")
def contract(p):
    a = p.design()["accounting"]
    fields(a, dict(columns=54, headerKey="31", lineKey="40", postingDays=[10, 25], mode="local"), "accounting", False)
    expect(money(a["vatPercent"]) == 20, "Expected a synthetic 20 percent inclusive tax rate.")


@check("C1", "All business tables and native properties are present under the assigned K2 category", True)
def inventory(p):
    p.step("native", "Deploy")
    a = p.project("deployed.json")
    d = p.obj("data.json")
    expect(a["root"] == "K2 Skills\\" + p.code + "." + p.design()["title"] == d["application"]["rootCategoryPath"],
           "Unexpected project category.")
    found = {s["name"]: UUID(s["id"]) for s in a["artifacts"] if s["kind"] == "SmartObject"}
    owned = {s["name"]: UUID(s["id"]) for s in p.project("box-ids.json")["objects"]}
    expected = {p.code + "_" + name for name in STORES}
    expect(expected == set(owned) == {s["systemName"] for s in d["smartObjects"]} and
           all(found[k] == v and v.int != 0 for k, v in owned.items()) and len(set(owned.values())) == 12,
           "Missing or mismatched SmartBox IDs.")
    for name, types in zip(("Claim", "Line", "Policy", "Review"), (CLAIM, LINE, POLICY, REVIEW)):
        obj = unique((s for s in d["smartObjects"] if s["systemName"] == p.code+"_"+name), "Missing native object.")
        fields({r["name"]: r["type"] for r in obj["properties"]}, types, name, False)
        expect([r["name"] for r in obj["properties"] if r["key"]] == [next(iter(types))], "Wrong SmartBox key.")


@check("C2", "Five native Query methods execute with the expected sources and parameter names")
def queries(p):
    index = {s["name"]: s for s in p.project("deployed.json")["artifacts"]}
    records = p.receipt("queries")["queries"]
    expect(len(records) == 5, "Wrong number of verified Queries.")
    for name, source, inputs, outputs in (
        ("Cursor", "Line", {"ClaimKey", "Previous"}, {"NextId"}),
        ("Preview", "Line", {"ClaimKey"}, {"Items", "Total", "Checks"}),
        ("Evaluate", "Entry", {"Batch", *("Limit"+str(i) for i in range(1, 5))},
         {"Total", "NeedsFinance", "Checks", "Basis", *("Sum"+str(i) for i in range(1, 5))}),
        ("ByStatus", "Review", set(), {"Status", "Claims"}),
        ("ReviewClock", "Review", {"ClaimKey"}, {"ManagerDue", "FinanceDue"}),
    ):
        full = p.code + "_" + name
        q = unique((x for x in records if x["name"] == full), "Expected native Query " + name + ".")
        expect(q["method"] == "List" and q["source"] == p.code+"_"+source and q["id"] == index[full]["id"] and
               set(q["parameters"]) == inputs and set(q["fields"]) == outputs, "Check the bindings of " + name + ".")


@check("C3", "Seven checked Forms and their Views retain identity and use one Modern project")
def ui(p):
    a = p.project("deployed.json")
    expect(a == p.receipt("inventory"), "The application changed between deployment and inspection.")
    app = p.obj("forms.json")["application"]
    wanted = {p.code+"."+x for x in ["Home", "Desk", "Reconcile", "Setup", "Manager", "Finance", "Correction"]}
    actual = {r["name"] for r in a["artifacts"] if r["kind"] == "Form"}
    views = {v["name"] for v in app["views"]}
    expect(wanted == actual == {f["name"] for f in app["forms"]} and len(views) >= 20 and
           views == {r["name"] for r in a["artifacts"] if r["kind"] == "View"} and
           app["checkIn"] is True and app["debugTables"] is True and app["initialization"] == "server" and
           app["theme"] == "Lithium" and not app.get("styleProfile"), "Check the native screens and release inventory.")


@check("C4", "Three K2 task destinations, no outgoing notifications and project-filtered worklists", True)
def routes(p):
    p.step("native", "Deploy")
    workflow = p.obj("routing.json")["workflow"]
    expect(workflow["kind"] == "smartbox-review" and workflow["publish"] is True, "A published K2 workflow is required.")
    settings = workflow["smartBoxReview"]
    graph = p.obj("graph.json")
    names = [r["systemName"] for r in graph["externalReferenceDefinitions"]]
    expect(len(names) == len(set(names)), "Repeated SmartObject definitions in the graph.")
    for role, target in (("Manager", "$role:"+p.code+".Managers"), ("Finance", "$role:"+p.code+".Finance"),
                         ("Correction", "$originator")):
        task = settings[role.lower()]
        expect(task["name"] == p.code+"."+role and task["assignees"] == [target] and
               task["notification"]["enabled"] is False and task["formUrl"].endswith("/Form/"+task["name"]+"/"),
               "Wrong participant, notification or Form on " + role + ".")
        step = unique((r for r in graph["nodes"] if r["title"] == task["name"]), "No unique task in graph.")
        expect(step["children"][0]["configuration"]["sendNotification"] is False, "Notification was enabled.")
    views = p.obj("forms.json")["application"]["forms"]
    for suffix in ["Home", "Desk"]:
        page = unique((f for f in views if f["name"] == p.code+"."+suffix), "No app landing page.")
        tab = unique((t for t in page["tabs"] if t["name"] == "Tasks"), "No worklist tab.")
        expect(tab["worklist"]["processFolder"] == p.project("trial.json")["process"].split("\\")[0],
               "Worklist is not scoped to this project's workflow folder.")


@check("C5", "Attributable build, ordered steps, intact receipts and a separate release validation", True)
def provenance(p):
    for step in ("Generate", "Deploy", "Test", "Inspect", "Export", "Verify"):
        p.step("native", step)
    q = p.project("qualification.json")
    if p.gate["status"] == "incomplete":
        raise Missing("Independent verification has not completed.")
    expect(not p.issues and p.gate["status"] == "passed" and q["revision"] == p.revision and q["suite"] == p.suite and
           q["kind"] == "smartbox-expenses" and q["local"] == 5 and q["simulated"] == 2, "Qualification rejected or incomplete.")
    required = {"brief.json", "run.json", "run-result.json", "deployed.json", "graph.json",
                *("evidence/"+k+".json" for k in ("journey", "state", "history", "inventory", "register", "permissions", "payments"))}
    expect(required <= set(q["files"]) and all(p.hash(k) == h for k, h in q["files"].items()), "Evidence hashes differ.")


def permissions(p, name, who):
    rows = [r["methods"] for r in p.receipt("permissions")["entries"]
            if r["object"] == p.code+"_"+name and r["subject"] == who]
    expect(len(rows) <= 1, "Duplicate method grant.")
    return set(rows[0]) if rows else set()


def role(p, name):
    r = p.obj("role-" + name + ".json")["role"]
    expect(r["name"] == p.code+"."+name and len(r["Users"]) == 1, "Check the " + name + " membership.")
    return r["Users"][0].casefold()


@check("D1", "Two distinct signed-in people, a separate workflow identity and claimant-only Start", True)
def actors(p):
    owner, peer = role(p, "Claimants"), role(p, "Managers")
    expect(len({owner, peer, role(p, "Engine")}) == 3 and role(p, "PolicyAdmins") == owner and
           role(p, "Finance") == peer and p.obj("rights.json")["startUser"].casefold() == owner,
           "Expected separate claimant, reviewer and engine.")
    p.event("owner identity")
    p.event("peer identity")


@check("D2", "Reviewer denied direct access to policy administration and private entry", True)
def deny(p):
    expect(sorted(r["page"] for r in p.events("peer denied")) == ["Home", "Setup"], "Direct URL denials did not match.")
    targets = [r for r in p.project("policy.json")["targets"] if r["kind"] in {"Form", "View"}]
    for name in ("Setup", "Matrix", "Limits", "Changes", "Rationale"):
        expect(unique((r for r in targets if r["name"] == p.code+"."+name), "Missing policy screen.")["roles"]
               == ["PolicyAdmins"], "Unexpected admin access on " + name + ".")
    log = p.receipt("access")
    run = unique(log["effective"], "No unique effective rights result.")
    actual = re.fullmatch(r"Verified (\d+) ACLs\. Execute allowed (\d+), denied (\d+), unrestricted account checks excluded 0\.", run)
    expect(log["checked"] is True and actual and int(actual[1]) == len(targets) == int(actual[2])+int(actual[3]) and
           int(actual[3]) > 0 and int(actual[2]) > 0, "Missing effective reviewer allow/deny probes.")


@check("D3", "Raw trip, receipt and launch objects exclude the reviewer at the SmartBox boundary", True)
def private_drafts(p):
    contract = p.project("k2-data-access.json")
    expect(contract["singleClaimantPilot"] is True, "This method policy covers one claimant only.")
    for name in ("Claim", "Line", "Ticket"):
        expect(not permissions(p, name, "peer") and READ <= permissions(p, name, "engine") and
               "Create" in permissions(p, name, "owner"), "Unexpected draft grant on " + name + ".")
    expect(permissions(p, "Ticket", "owner") == READ | {"Create"}, "Tickets can be changed after filing.")


@check("D4", "Workflow-owned decisions and frozen receipt snapshots reject participant writes by policy", True)
def protected_snapshot(p):
    for name in ("Review", "Round", "Route", "Entry"):
        for user in ("owner", "peer", "operator"):
            expect(permissions(p, name, user) == READ, "Participant can alter " + name + " or cannot inspect it.")
        expect("Create" in permissions(p, name, "engine"), "Review snapshot is not owned by the engine.")
    expect("Save" in permissions(p, "Review", "engine"), "The workflow cannot persist the outcome.")


@check("D5", "SmartBox rejects a real unauthorized policy Save and restricts the financial register", True)
def method_proof(p):
    expect(p.receipt("permissions")["operatorSaveDenied"] is True and
           permissions(p, "Policy", "operator") == READ and permissions(p, "Policy", "owner") == READ | {"Save"} and
           not permissions(p, "Policy", "peer") and permissions(p, "Posting", "peer") == READ and
           not permissions(p, "Posting", "owner"), "Check underlying service-object method grants and negative call.")


@check("E1", "Saves a draft with its lines, then reopens the same reference and cost centre")
def reopen(p):
    ref = p.event("draft reopened")["reference"]
    expect(ref == p.claims()[0] and p.row("Claim", ClaimId=ref)["CostCentre"] == "C101",
           "Draft identity or cost centre did not survive.")


@check("E2", "Blocks a blank submission and a missing receipt, removes an item and submits without a draft")
def required(p):
    p.event("empty submission blocked")
    p.event("missing receipt blocked")
    p.event("draft item removed")
    p.event("submitted without a draft")
    lines = p.tables()["Line"]
    expect(len(lines) == 7 and all(r["Description"] != "Remove this item" and r["Receipt"] for r in lines),
           "Unexpected empty, duplicate or deleted line.")


@check("E3", "Seven numbered expense lines belong to the intended five trips")
def line_data(p):
    t = p.tables()
    refs = p.claims()
    expect(len(t["Claim"]) == 5 and len({r["LineId"] for r in t["Line"]}) == len(t["Line"]) == 7, "Duplicate header or line keys.")
    day = p.receipt("scenario")["date"]
    for i, (key, kind, amounts) in enumerate(zip(refs, ("Travel", "Travel", "Meals", "Equipment", "Hotels"),
            (["499.73", "0.27"], ["499.99"], ["60.00", "60.00"], ["1.00"], ["300.00"])), 1):
        subset = [r for r in t["Line"] if r["ClaimId"] == key]
        expect(sorted(x["Amount"] for x in subset) == sorted(amounts) and all(
            r["ExpenseDate"] == day and r["Category"] == kind and r["Description"] for r in subset),
            f"Incorrect expense lines on scenario {i}.")
        header = p.row("Claim", ClaimId=key)
        expect(header["CostCentre"] == "C10"+str(i) and header["Purpose"] == p.claim(i)["Purpose"], "Header mismatch.")


@check("E4", "Pre-submit totals match the final approved or disputed review snapshots", True)
def totals(p):
    shown = p.events("total shown")
    expect(len(shown) == 5, "Missing displayed total.")
    for i, amount in enumerate(("500.00", "499.99", "120.00", "1.00", "300.00"), 1):
        display = unique((e for e in shown if e["claim"] == i), "No unique trip total.")
        r = p.claim(i)
        total = sum(money(x["Amount"]) for x in p.tables()["Entry"] if x["RoundId"] == r["RoundId"])
        expect(display["amount"] == r["Total"] == amount and total == money(amount), "Incorrect displayed or stored total.")


@check("E5", "One immutable ticket and one K2 process per claim, with repeat submission hidden", True)
def idempotence(p):
    refs = sorted(p.claims())
    t = p.tables()
    p.event("no repeat submit")
    expect(all(sorted(r["ClaimId"] for r in t[key]) == refs for key in ("Ticket", "Review", "Claim")) and
           len(set(x["number"] for x in p.instances())) == len(p.instances()) == 5 and
           sorted(r["claim"] for r in p.instances()) == refs and all(r["CanSubmit"] is False for r in t["Claim"]),
           "Duplicate starts or submit remained possible in the recorded data.")


@check("F1", "Every uploaded receipt matches synthetic bytes read back from SmartBox", True)
def files(p):
    items = p.events("receipt staged")
    run = p.receipt("scenario")["id"]
    expect(len(items) == 7 and len({e["number"] for e in items}) == 7 and
           {e["name"] for e in items} == {"rail.txt", "bag.txt", "site.txt", "part1.txt", "part2.txt", "equipment.txt", "stay.txt"},
           "Missing or duplicate receipt.")
    for item in items:
        line = p.row("Line", LineId=item["number"], ClaimId=p.claims()[item["claim"]-1])
        body = ("Synthetic expense " + run + " " + item["name"][:-4] + "\n").encode()
        expect(item["sha256"] == digest(body).lower() and line["Receipt"] == {
            "name": item["name"], "sha256": item["sha256"], "bytes": len(body)}, "File bytes, parent or number differ.")


@check("F2", "The reviewer downloads the actual submitted receipt and verifies its digest")
def download(p):
    d = p.event("reviewer downloaded receipt")
    f = unique((r for r in p.events("receipt staged") if r["name"] == "rail.txt"), "No rail receipt.")
    expect(d["name"] == f["name"] and d["bytes"] > 0 and d["sha256"] == f["sha256"],
           "Downloaded file differs from the upload.")


@check("F3", "A description correction leaves the original round intact and preserves the attachment")
def amended(p):
    p.event("frozen original and question")
    p.event("edited item retained receipt")
    rows = sorted((r for r in p.tables()["Entry"] if r["ClaimId"] == p.claims()[0] and
                   r["Receipt"]["name"] == "rail.txt"), key=lambda r: r["RoundId"])
    expect([r["Description"] for r in rows] == ["Rail fare", "Rail to airport", "Rail to airport"] and
           len({r["LineId"] for r in rows}) == len({r["Receipt"]["sha256"] for r in rows}) == 1,
           "Correction lost a receipt or rewrote history.")


@check("F4", "Reviewer questions reference the right receipt in the right submitted round")
def questions(p):
    t = p.tables()
    expect(len(t["Question"]) == 3, "Expected exactly three questions.")
    for i, stage, name in ((1, "Manager", "rail.txt"), (1, "Finance", "bag.txt"), (4, "Finance", "equipment.txt")):
        q = p.row("Question", ClaimId=p.claims()[i-1], Stage=stage)
        entry = p.row("Entry", ClaimId=q["ClaimId"], LineId=q["LineId"], RoundId=q["RoundId"])
        expect(q["Body"].strip() and entry["Receipt"]["name"] == name, "Incorrect question or unrelated item.")


@check("F5", "Both correction replies attach to the matching questions before manager review")
def replies(p):
    t = p.tables()
    ref = p.claims()[0]
    expect(len(t["Reply"]) == 2 and {r["RoundId"] for r in t["Reply"] if r["ClaimId"] == ref and r["Body"].strip()} ==
           {r["RoundId"] for r in t["Question"] if r["ClaimId"] == ref}, "Missing or unrelated responses.")


def policy_rows(rows, expected):
    expect(len(rows) == 4 and {r["Category"]: money(r["FinanceFrom"]) for r in rows
                              if r["ManagerRule"] == "Always"} == expected, "Not all four policy rows require a manager.")


@check("G1", "Administrator opens an editable K2 matrix seeded with the correct limits")
def seed(p):
    records = p.receipt("seed")["tables"]
    policy_rows(records["Policy"], CATEGORIES)
    expect(not any(records[k] for k in STORES if k != "Policy"), "Prior business records were present.")
    p.event("matrix reason required")
    expect(p.raw("evidence/matrix.png").startswith(b"\x89PNG\r\n\x1a\n"), "Missing matrix screenshot.")


@check("G2", "Two persisted policy edits have distinct reasons, old and new amounts and a complete history")
def changes(p):
    edits = p.events("matrix applied")
    t = p.tables()
    rows = sorted(t["Change"], key=lambda r: r["ChangeId"])
    policy_rows(t["Policy"], CATEGORIES)
    expect(len(rows) == len(edits) == 2 and len({r["ChangeId"] for r in rows}) == 2 and
           len({r["Reason"].strip() for r in rows}) == 2, "Requires both temporary and restored rules.")
    for r, event, before, after in zip(rows, edits, [150, 120], [120, 150]):
        expect(r["Reason"].strip() and r["Reason"] == event["reason"] and
               r["Category"] == event["category"] == "Meals" and money(r["BeforeLimit"]) == money(event["before"]) == before and
               money(r["AfterLimit"]) == money(event["target"]) == after, "Policy history differs from the actual edit.")


@check("G3", "Two AED 60 Meals lines reach the adjusted AED 120 limit together", True)
def split(p):
    p.event("threshold applied")
    claim = p.claim(3)
    lines = [r for r in p.tables()["Entry"] if r["RoundId"] == claim["RoundId"]]
    expect(len(lines) == 2 and all(r["Category"] == "Meals" and money(r["Amount"]) == 60 for r in lines) and
           money(claim["Total"]) == 120 and claim["NeedsFinance"] is True and claim["Basis"] == "Meals",
           "Category splitting changed the approval requirement.")


@check("G4", "The pending claim keeps its AED 120 rule after restoration to AED 150", True)
def freeze(p):
    p.event("pending rule retained")
    claim = p.claim(3)
    route = p.row("Route", ClaimId=claim["ClaimId"], RoundId=claim["RoundId"])
    idx = next(i for i, r in enumerate(p.design()["approvalMatrix"], 1) if r["category"] == "Meals")
    expect(money(route["Limit"+str(idx)]) == 120 and money(p.row("Policy", Category="Meals")["FinanceFrom"]) == 150 and
           route["NeedsFinance"] is True, "The restored limit superseded the submitted policy.")
    p.trace(3, [("Manager", "Approve"), ("Finance", "Decline")], "Declined")


@check("G5", "All seven frozen rounds reconcile to their own expenses, limits and strictest route", True)
def snapshots(p):
    t = p.tables()
    expect(len(t["Round"]) == len(t["Route"]) == len({r["RoundId"] for r in t["Round"]}) == 7 and len(t["Entry"]) == 11,
           "Unexpected snapshot count.")
    for r in t["Round"]:
        claim, key = r["ClaimId"], r["RoundId"]
        tr = p.row("Route", ClaimId=claim, RoundId=key)
        p.row("Review", ClaimId=claim, ProcessId=r["ProcessId"])
        rows = [x for x in t["Entry"] if x["RoundId"] == key]
        expect(rows and all(x["ClaimId"] == claim and x["Receipt"]["bytes"] > 0 and money(x["Amount"]) > 0 for x in rows),
               "Empty or mixed submitted snapshot.")
        limits = {**CATEGORIES, "Meals": 120} if claim == p.claims()[2] else CATEGORIES
        total = sum(money(x["Amount"]) for x in rows)
        need = total >= 500
        for i, config in enumerate(p.design()["approvalMatrix"], 1):
            name = config["category"]
            amount = sum(money(x["Amount"]) for x in rows if x["Category"] == name)
            expect(money(tr["Sum"+str(i)]) == amount and money(tr["Limit"+str(i)]) == limits[name],
                   "The frozen category total or rate is wrong.")
            need |= amount > 0 and amount >= limits[name]
        expect(money(tr["OverallFrom"]) == 500 and tr["NeedsFinance"] is need and money(tr["Total"]) == total,
               "The saved threshold or routing decision is incorrect.")


@check("H1", "At AED 500, both questions return to Manager in the original process before Finance approves", True)
def full_journey(p):
    p.trace(1, [("Manager", "Query"), ("Correction", "Respond"), ("Manager", "Approve"), ("Finance", "Query"),
                ("Correction", "Respond"), ("Manager", "Approve"), ("Finance", "Approve")], "Approved")
    expect(p.claim(1)["Basis"] == "Overall" and p.claim(1)["NeedsFinance"] is True, "Overall limit was bypassed.")


@check("H2", "At AED 499.99, Travel finishes after Manager approval alone")
def below(p):
    p.trace(2, [("Manager", "Approve")], "Approved")
    expect(p.claim(2)["NeedsFinance"] is False and p.claim(2)["Basis"] == "Manager only", "Unwanted Finance step.")


@check("H3", "AED 1 of Equipment reaches Finance and can be withdrawn on a query")
def withdraw(p):
    p.trace(4, [("Manager", "Approve"), ("Finance", "Query"), ("Correction", "Withdraw")], "Withdrawn")
    expect(p.claim(4)["NeedsFinance"] is True and p.claim(4)["Basis"] == "Equipment", "Zero-limit category did not route.")


@check("H4", "Hotels at AED 300 reaches Finance and records a decline")
def hotel(p):
    p.trace(5, [("Manager", "Approve"), ("Finance", "Decline")], "Declined")
    expect(p.claim(5)["Basis"] == "Hotels" and money(p.claim(5)["Total"]) == 300 and
           p.claim(5)["NeedsFinance"] is True, "Hotels equality boundary failed.")


@check("H5", "Every recorded task belongs to the right actor, with no self-approvals or outstanding work", True)
def no_self(p):
    h = p.receipt("history")
    expect(h["active"] == 0 and h["processSet"] > 0 and h["process"] == p.project("trial.json")["process"] and
           len(h["instances"]) == 5 and sum(len(r["decisions"]) for r in h["instances"]) == 15, "Incomplete K2 history.")
    for i in range(1, 6):
        r = p.run(i)
        expect(r["origin"] == p.claim(i)["Claimant"] == "owner", "Wrong recorded originator.")
        for d in r["decisions"]:
            correction = d["task"] == p.code+".Correction"
            expect(d["task"] in {p.code+"."+k for k in ("Manager", "Finance", "Correction")} and
                   d["actor"] == ("owner" if correction else "peer") and
                   (d["action"] in {"Respond", "Withdraw"} if correction else d["action"] in {"Approve", "Decline", "Query"}),
                   "Unexpected task destination or self-approval.")


def working_date(day, n):
    while n:
        day += timedelta(days=1)
        n -= int(day.weekday() < 5)
    return day


@check("I1", "Task Forms show the correct working-day targets from the K2 assignment dates")
def deadlines(p):
    shown = p.events("review due")
    expected = []
    for i in range(1, 6):
        c = p.claim(i)
        for item in p.run(i)["decisions"]:
            stage = item["task"].split(".")[-1]
            if stage in ("Manager", "Finance"):
                day = working_date(date.fromisoformat(item["assigned"]), 3 if stage == "Manager" else 2)
                expected.append((stage, c["Purpose"], day.isoformat()))
    expect(len(expected) == 12 and expected == [(r["stage"], r["purpose"], r["due"]) for r in shown],
           "Check due dates, task ownership and Monday-Friday counting.")


@check("I2", "Reviewers open only this application's work and the claimant can read a quick guide")
def guide(p):
    p.event("claimant guide")
    expect(len(p.events("task completed")) == 15, "Not all app tasks were exercised.")


@check("I3", "Closed claims remain visible and the status chart filters and resets correctly")
def drilldown(p):
    p.event("completed history")
    p.event("status chart and reset")
    expect(p.raw("evidence/history.png").startswith(b"\x89PNG\r\n\x1a\n"), "No history screenshot.")


@check("I4", "Keyboard selection on the native summary filters to the withdrawn claim")
def keyboard(p):
    p.event("keyboard filter")


@check("I5", "Phone home and entry fit the viewport with screenshots of both and the populated claim")
def phone(p):
    sample = p.event("phone layout")
    expect(sample["width"] == 390 and sample["home"] is True and sample["entry"] is True, "Horizontal page overflow.")
    for name in ("phone", "phone-entry", "claim"):
        data = p.raw("evidence/"+name+".png")
        expect(len(data) > 1024 and data.startswith(b"\x89PNG\r\n\x1a\n") and
               (name == "claim" or int.from_bytes(data[16:20], "big") == 390), "Missing or wrong-size layout capture.")


def export_files(p):
    entries = p.receipt("payments")
    expect(entries["mode"] == "local" and len(entries["postings"]) == 2, "Expected two synthetic local exports.")
    for meta in entries["postings"]:
        record = p.row("Review", ClaimId=meta["claim"])
        name = p.code+"-"+str(meta["claim"])+".csv"
        expect(meta["file"] == name and record["Status"] == "Approved", "Unsafe or unrelated export.")
        lines = sorted((e for e in p.tables()["Entry"] if e["RoundId"] == record["RoundId"]), key=lambda r: r["LineId"])
        raw = p.raw("evidence/"+name)
        rows = list(csv.reader(io.StringIO(raw.decode("utf-8"), newline=""), strict=True))
        expect(len(rows) == len(lines)+1 == meta["rows"], "Expected a credit followed by one debit per receipt.")
        yield meta, record, lines, raw, rows


@check("J1", "Only the two approved claims have payment records, with no duplicate keys", True)
def paid(p):
    refs = p.claims()
    audit = p.receipt("payments")
    posted = sorted(r["ClaimId"] for r in p.tables()["Posting"])
    expect(sorted(audit["skipped"]) == sorted(refs[2:]) and
           sorted(r["claim"] for r in audit["postings"]) == posted == sorted(refs[:2]), "Unexpected paid or skipped claim.")
    for key in posted:
        p.row("Review", ClaimId=key, Status="Approved", Stage="Complete")


@check("J2", "Every credit and debit has 54 fields, the right reference, currency, key and allocation")
def layout(p):
    for m, record, lines, raw, rows in export_files(p):
        ref = m["file"][:-4]
        expect(all(len(row) == 54 and row[0] == row[4] == ref and row[8] == "AED" and
                   not any(col.lstrip().startswith(("=", "+", "-", "@")) for col in row) for row in rows),
               "Check width, reference, currency or spreadsheet formulas.")
        expect(rows[0][9] == "31" and rows[0][10] == "EMPLOYEE" and money(rows[0][12]) == money(record["Total"]),
               "Wrong employee credit.")
        for row, line in zip(rows[1:], lines):
            expect(row[9] == "40" and row[10] == "EXPENSE" and row[21] == record["CostCentre"] and
                   row[16] == f"Receipt {line['LineId']} {line['Category']}", "Incorrect line posting or cost allocation.")


@check("J3", "Inclusive VAT is rounded per line, then reconciled to both the credit and SmartBox totals", True)
def tax(p):
    for m, claim, lines, raw, rows in export_files(p):
        vat = net = Decimal(0)
        for item, line in zip(lines, rows[1:]):
            gross = money(item["Amount"])
            amount = (gross / 6).quantize(CENT, rounding=ROUND_HALF_EVEN)
            expect(amount == money(line[15]) and gross-amount == money(line[12]), "Incorrect inclusive tax or net line.")
            vat += amount
            net += gross-amount
        booked = p.row("Posting", ClaimId=m["claim"])
        expect(money(booked["VAT"]) == vat == money(m["vat"]) and money(booked["Net"]) == net == money(m["net"]) and
               net+vat == money(booked["Total"]) == money(m["gross"]) == money(claim["Total"]) == money(rows[0][12]),
               "The payment file does not balance.")


@check("J4", "Schedules the first 10th or 25th strictly after K2 completion")
def payment_day(p):
    for meta, claim, lines, raw, rows in export_files(p):
        booked = p.row("Posting", ClaimId=meta["claim"])
        completed = date.fromisoformat(p.run(p.claims().index(meta["claim"])+1)["completed"])
        due = next(d for i in range(1, 32) if (d := completed + timedelta(days=i)).day in (10, 25))
        expect(booked["CompletedOn"] == meta["completed"] == completed.isoformat() and
               booked["DueOn"] == meta["due"] == due.isoformat() and rows[0][18] == due.strftime("%Y%m%d") and
               all(row[1] == row[2] == completed.strftime("%Y%m%d") and row[3] == completed.strftime("%m") for row in rows),
               "Completion date or scheduled payment day is wrong.")


@check("J5", "Injected failure and repeated export produce one byte-identical file per approval in Finance", True)
def retry(p):
    p.step("native", "Export")
    visible = p.event("payment register", "register")["files"]
    expect(sorted(visible) == sorted(r["FileName"] for r in p.tables()["Posting"]), "Finance could not reconcile both files.")
    for meta, claim, lines, raw, rows in export_files(p):
        expect(meta["interruptedBeforePublish"] is True and meta["sha256"] == meta["retriedHash"] == digest(raw).lower()
               and p.row("Posting", ClaimId=claim["ClaimId"])["FileName"] == meta["file"], "Retry proof is incomplete.")


def assess(p):
    rows = []
    for key, group, title, critical, test in CHECKS:
        p.used.clear()
        try:
            if p.root_error and key[0] not in "AB":
                raise Missing("No attributable project evidence.")
            test(p)
            status, reason = "pass", "Verified"
        except Missing as exc:
            status, reason = "unverified", str(exc)
        except Broken as exc:
            status, reason = "broken", str(exc)
        except (KeyError, IndexError, StopIteration):
            status, reason = "broken", "Expected fields, matching objects or observations are absent."
        except (ValueError, TypeError, AttributeError, OverflowError, InvalidOperation, csv.Error):
            status, reason = "broken", "Evidence has an unexpected field type, value or format."
        rows.append(dict(id=key, group=group, title=title, critical=critical, status=status, reason=reason,
                         evidence=sorted(p.used)))
    return rows
