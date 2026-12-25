"""Offline controls for the single expense benchmark. No installed K2 or model required."""
import csv
import json
import os
from pathlib import Path
import subprocess
import sys
import tempfile
import unittest
from unittest.mock import patch

sys.path.insert(0,str(Path(__file__).resolve().parents[2]/"benchmark"/"runner"))

import accounts, author, checks, clients, handoff, journey, live, logic, measure, outcomes, report, safety, validate, work
import recheck_attempt


def source(docs):
    return {k:json.dumps(d).encode() for k,d in docs.items()}


def sample_data():
    return {"data.json":{"smartObjects":[{"systemName":"TRX_Requests","properties":[
        {"name":"Ticket","type":"AutoNumber","key":True},
        {"name":"About","type":"Text"},{"name":"Centre","type":"Text"}]}]},
        "records.json":{"claim":{"object":"TRX_Requests","id":"Ticket","purpose":"About","costCentre":"Centre"}}}


def fixture(parent):
    skills=parent/"installed"
    for folder in work.SKILLS:
        d=skills/folder
        (d/"references").mkdir(parents=True)
        (d/"assets").mkdir()
        (d/"SKILL.md").write_text(folder)
        (d/"references"/"smartbox-expenses.md").write_text("Do not copy")
        (d/"references"/"allowed.md").write_text("allowed")
    (skills/work.SKILLS[0]/"assets"/"data-access.example.json").write_text("{}")
    (skills/work.SKILLS[1]/"assets"/"smartbox-manifest.template.json").write_text("{}")
    for name,exe in zip(work.SKILLS[1:],("k2smartbox","k2forms","k2wf")):
        d=skills/name/"tool"/"bin"/"Release"
        d.mkdir(parents=True)
        (d/(exe+".exe")).write_bytes(b"test-only")
    return skills


def mock_agent(*,status="completed"):
    seen=[]
    def run(folder,prompt,provider,model,remaining,effort):
        assert not (folder/"Checks.md").exists()
        assert not list(folder.rglob("smartbox-expenses.md"))
        assert not list(folder.rglob("*.exe"))
        assert (folder/"Expenses.md").is_file()
        assert effort=="medium"
        i=len(seen)
        if i:
            assert json.loads((folder/"out"/"data.json").read_text())["revision"]==i
        seen.append(prompt)
        (folder/"out"/"data.json").write_text(json.dumps({"revision":len(seen)}))
        return dict(status=status,seconds=3,client="test",steps=1,toolCalls=1,toolFailures=0,reconnects=0,
            usage=measure.tokens(dict(input_tokens=38,cached_input_tokens=18,output_tokens=12,reasoning_output_tokens=7)))
    return seen,run


class Capture(unittest.TestCase):
    def setUp(self):
        tmp=tempfile.TemporaryDirectory(prefix="expense-tests-")
        self.addCleanup(tmp.cleanup)
        self.root=Path(tmp.name)
        self.skills=fixture(self.root)
        self.home=self.root/"scores"

    def test_lookup_packet_has_one_schema_source_and_preserves_other_assets(self):
        root=self.skills/work.SKILLS[0]
        schemas=root/"assets"/"schemas"
        schemas.mkdir()
        (schemas/"k2build.schema.json").write_text("{}")
        (root/"references"/"allowed.md").write_text("[Fields](../assets/schemas/k2build.schema.json)")
        with patch.object(author,"check_lookup",side_effect=ValueError("missing")):
            with self.assertRaisesRegex(ValueError,"missing"):
                author.initialize(self.home,"TQA",self.skills,"codex","test",2,7200,schema_lookup=True)
            self.assertFalse((self.home/"runs"/"TQA").exists())
        with patch.object(author,"check_lookup") as probe:
            base,run=author.initialize(self.home,"TQA",self.skills,"codex","test",2,7200,schema_lookup=True)
            probe.assert_called_once_with(self.skills)
        other,plain=author.initialize(self.home,"TQB",self.skills,"codex","test",2,7200)
        self.assertEqual(run["tools"],plain["tools"])
        self.assertEqual(run["prompt"],plain["prompt"])
        self.assertNotEqual(run["packet"],plain["packet"])
        self.assertEqual(set(plain["files"])-set(run["files"]),{"skills/k2-builder/assets/schemas/k2build.schema.json"})
        note=Path("packet/skills/k2-builder/references/allowed.md")
        self.assertIn("`k2schema` lookup for `k2build`",(base/note).read_text())
        self.assertIn("k2build.schema.json",(other/note).read_text())
        self.assertIn("only through",work.task_prompt("TQA","data",lookup=True))

    def test_unresolved_feedback_follows_files_without_adding_a_retry(self):
        prompts,driver=mock_agent()
        error="data.json missing field"
        with patch.object(author,"validate",side_effect=[[error],[],[],[]]):
            base=author.build(self.home,"TRX",self.skills,"codex","test-model",corrections=0,driver=driver)
        run,result,turns=author.verify(base)
        self.assertEqual(len(turns),4)
        self.assertEqual(result["stages"]["data"],["invalid"])
        self.assertIn("Write workflow.json",prompts[1])
        self.assertIn(error,prompts[1])
        self.assertNotIn(error,prompts[2])
        folder=handoff.prepare(self.home,"TRY",self.skills,"manual",corrections=0)
        (folder/"workspace"/"out"/"data.json").write_bytes(b"{}")
        with patch.object(author,"validate",side_effect=[[error],[]]):
            location=handoff.submit(self.home/"runs"/"TRY",self.skills,12)
            self.assertEqual((location/"prompt.txt").read_text(encoding="utf-8"),prompts[1].replace("TRX","TRY"))
            (location/"workspace"/"out"/"workflow.json").write_bytes(b"{}")
            location=handoff.submit(self.home/"runs"/"TRY",self.skills,12)
            self.assertEqual((location/"prompt.txt").read_text(encoding="utf-8"),prompts[2].replace("TRX","TRY"))

    def test_existing_valid_files_need_no_artificial_edits(self):
        folder=handoff.prepare(self.home,"TRA",self.skills,"manual",corrections=0)
        for name in work.TASKS["data"]+work.TASKS["workflow"]:
            (folder/"workspace"/"out"/name).write_text("{}")
        with patch.object(author,"validate",return_value=[]) as check:
            for i in (1,2):
                folder=handoff.submit(self.home/"runs"/"TRA",self.skills,5)
            self.assertEqual(check.call_count,2)
            self.assertEqual(check.call_args_list[0].args[0],check.call_args_list[1].args[0])

    def test_clean_step_limit_keeps_work_and_uses_only_normal_retries(self):
        from setup_opencode import QWEN, AGENT_STEPS
        requests=[]
        def drive(folder,prompt,provider,model,remaining,effort):
            self.assertEqual(effort,"none")
            requests.append(prompt)
            path=folder/"out"/"data.json"
            if len(requests)==1:
                path.write_text('{"revision":1}')
            else:
                self.assertEqual(json.loads(path.read_bytes()),{"revision":1})
            cut=len(requests)==1
            return dict(status="step_limit" if cut else "completed",stepLimit=cut,seconds=3,client="opencode 2.6.6",
                        steps=AGENT_STEPS if cut else 1,usage=measure.tokens(dict(input_tokens=38,cached_input_tokens=0,
                                    output_tokens=12,reasoning_output_tokens=0)))
        with patch.object(author,"validate",side_effect=[["Inspect data.json fields."],[],[],[],[]]) as check:
            author.build(self.home,"TRA",self.skills,"opencode",QWEN,1,7200,"none","https://example.invalid",drive)
        base=self.home/"runs"/"TRA"
        run,result,receipts=author.verify(base)
        self.assertTrue(result["accepted"])
        self.assertEqual(check.call_count,5)
        self.assertEqual(result["stages"]["data"],["invalid","passed"])
        self.assertTrue(receipts[0]["client"]["stepLimit"])
        self.assertEqual(receipts[0]["source"],receipts[1]["prior"])
        self.assertIn("Inspect data.json fields.",requests[1])
        self.assertIn("step limit",requests[1])
        self.assertEqual(run["profile"]["requested"]["reasoning_effort"],"none")
        requests.clear()
        # Even if the saved files are valid, an unfinished final turn cannot be accepted.
        def no_delivery(*args):
            row=drive(*args)
            row.update(status="step_limit",stepLimit=True)
            return row
        with patch.object(author,"validate",return_value=[]):
            author.build(self.home,"TRB",self.skills,"opencode",QWEN,0,7200,"none","https://example.invalid",no_delivery)
        _,incomplete,attempts=author.verify(self.home/"runs"/"TRB")
        self.assertFalse(incomplete["accepted"])
        self.assertEqual(len(attempts),4)
        self.assertEqual(work.read(self.home/"runs"/"TRA"/"2-workflow-1"/"receipt.json")["status"],"passed")

    def test_reject_correct_preserve_and_meter(self):
        prompts,driver=mock_agent()
        with patch.object(author,"validate",side_effect=[["CLI rejected field X"],[],[],[],[]]):
            base=author.build(self.home,"TRX",self.skills,"codex","test-model",driver=driver)
        run,result,turns=author.verify(base)
        self.assertTrue(result["accepted"])
        self.assertEqual(len(prompts),5)
        self.assertIn("CLI rejected field X",prompts[1])
        self.assertNotIn("CLI rejected field X",prompts[2])
        self.assertNotIn("A1",prompts[1])
        r=report.score(base)
        self.assertEqual(r["state"],"awaiting deployment")
        self.assertIsNone(r["score"])
        self.assertEqual(len(r["firstPass"]),3)
        m=r["metrics"]
        self.assertEqual((m["modelAttempts"],m["modelFailures"],m["modelRetries"],m["modelSeconds"]),(5,1,1,15))
        self.assertEqual(m["usage"]["total_tokens"],250)
        self.assertEqual(m["byTask"]["data"]["usage"]["cached_input_tokens"],36)
        self.assertEqual(m["byTask"]["data"]["seconds"],6)
        self.assertEqual(m["usage"]["uncached_input_tokens"],100)
        self.assertEqual(m["byTask"]["data"]["last"],"passed")
        with self.assertRaises(FileExistsError):
            author.build(self.home,"TRX",self.skills,"codex","another-model",driver=driver)
        with self.assertRaises(ValueError):
            report.baseline(self.home,"TRX")
        (base/"1-data-1"/"files"/"data.json").write_text('{"revision":2}')
        with self.assertRaises(ValueError):
            author.verify(base)

    def test_exhaustion_attempts_later_stages(self):
        asked,driver=mock_agent()
        with patch.object(author,"validate",return_value=["Invalid mapping"]):
            base=author.build(self.home,"TRX",self.skills,"codex","trial",driver=driver)
        self.assertEqual(len(asked),12)
        r=report.score(base)
        self.assertEqual(r["score"],0)
        self.assertFalse(r["cliAccepted"])
        self.assertEqual(r["metrics"]["modelRetries"],8)
        self.assertEqual(r["metrics"]["modelFailures"],12)
        with self.assertRaises(ValueError):
            live.context(base,self.skills,"local",self.root/"nobody.json")

    def test_do_not_grade_client_outage(self):
        asked,driver=mock_agent(status="failed")
        base=author.build(self.home,"TRX",self.skills,"codex","trial",driver=driver)
        r=report.score(base)
        self.assertEqual(len(asked),1)
        self.assertEqual(r["state"],"incomplete")
        self.assertIsNone(r["score"])
        self.assertEqual(r["metrics"]["modelFailures"],1)
        self.assertIsNone(r["metrics"]["usage"]["total_tokens"])
        self.assertEqual(r["metrics"]["observed"]["total_tokens"],50)

    def test_interrupted_usage_is_a_lower_bound_in_all_exports(self):
        _,driver=mock_agent(status="timeout")
        base=author.build(self.home,"TRO",self.skills,"codex","interrupted",driver=driver)
        run=report.score(base)
        out=report.write_report(self.home/"partial",[run])
        for name in ("runs","tasks","attempts"):
            with out.with_name(name+".csv").open(encoding="utf-8-sig",newline="") as f:
                rows=[row for row in csv.DictReader(f) if row.get("kind","model")=="model"]
            self.assertEqual(len(rows),4 if name=="tasks" else 1)
            row=rows[0]
            self.assertNotIn(None,row)
            self.assertEqual(row["total_tokens"],"")
            self.assertEqual(row["observed_total_tokens"],"50")
            self.assertEqual(row["observed_cached_input_tokens"],"18")
            self.assertEqual(row["observed_reasoning_output_tokens"],"7")
            if name=="tasks":
                self.assertEqual(rows[-1]["last_check"],"unattempted")
                self.assertEqual(rows[-1]["observed_total_tokens"],"")
        if os.environ.get("K2_TEST_REPORT"):
            subprocess.run(["node",str(Path(__file__).with_name("report.cjs")),str(out),"partial"],check=True,timeout=45)

    def test_packet_and_skill_drift(self):
        base,run=author.initialize(self.home,"TRX",self.skills,"file","human",2,3600)
        author.check_inputs(base,self.skills)
        (self.skills/work.SKILLS[1]/"tool"/"bin"/"Release"/"k2smartbox.exe").write_bytes(b"changed")
        with self.assertRaises(ValueError):
            author.check_inputs(base,self.skills)
        (base/"packet"/"Delivery.md").write_text("changed")
        with self.assertRaises(ValueError):
            work.make_turn(self.root/"work",base/"packet",run["files"],{},"file",None)

    def test_manual_feedback_and_report(self):
        location=handoff.prepare(self.home,"TRX",self.skills,"manual</script><b>check",corrections=1)
        base=self.home/"runs"/"TRX"
        with patch.object(author,"validate",side_effect=[["Missing mapping"],[],[],[],["Invalid native delivery"],["Still invalid"]]):
            for i in range(6):
                out=location/"workspace"/"out"
                docs=sample_data()
                if i in (0,5):
                    docs["data.json"]["smartObjects"][0]["properties"][0]["key"]=False
                docs["data.json"]["revision"]=i
                for filename,body in source(docs).items():
                    (out/filename).write_bytes(body)
                location=handoff.submit(base,self.skills,12,{"total_tokens":100})
        r=report.score(base)
        self.assertEqual(r["state"],"invalid delivery")
        self.assertEqual(r["metrics"]["modelRetries"],2)
        self.assertEqual(r["metrics"]["usage"]["total_tokens"],600)
        self.assertIsNone(r["metrics"]["usage"]["input_tokens"])
        steps=[t["checkpoint"] for t in r["metrics"]["tasks"] if t["kind"]=="model"]
        self.assertEqual(steps[1]["gained"],["A1"])
        self.assertEqual(steps[1]["authored"],2)
        self.assertEqual(steps[-1]["lost"],["A1"])
        path=report.write_report(self.home/"report",[r])
        with path.with_name("runs.csv").open(encoding="utf-8-sig",newline="") as f:
            row=next(csv.DictReader(f))
            self.assertNotIn(None,row)
            self.assertEqual(row["total_tokens"],"600")
            self.assertEqual(row["comparison_group"],r["group"])
        with path.with_name("attempts.csv").open(encoding="utf-8-sig",newline="") as f:
            attempts=[row for row in csv.DictReader(f) if row["kind"]=="model"]
            self.assertEqual(attempts[0]["feedback"],"Missing mapping")
            self.assertEqual(attempts[1]["gained_on_retry"],"A1")
            self.assertEqual(attempts[-1]["lost_on_retry"],"A1")
            self.assertEqual(attempts[-1]["authored_so_far_of_50"],"0")
        with path.with_name("tasks.csv").open(encoding="utf-8-sig",newline="") as f:
            stage=list(csv.DictReader(f))
            self.assertEqual(len(stage),4)
            self.assertEqual((stage[0]["retries"],stage[0]["total_tokens"]),("1","200"))
            self.assertEqual(sum(int(x["total_tokens"]) for x in stage),600)
        doc=path.read_text(encoding="utf-8")
        self.assertNotIn("</script><b>check",doc)
        self.assertNotIn("/*CAPTURE*/null",doc)
        self.assertEqual(len(work.read(path.parent/"results.json")["checks"]),50)
        self.assertEqual({p.name for p in path.parent.iterdir()},{"index.html","checks.csv","tasks.csv","attempts.csv","runs.csv","results.json"})
        if os.environ.get("K2_TEST_REPORT"):
            other=json.loads(json.dumps(r))
            other["profile"].update(code="TRB",model="Other")
            other["results"]["G2"]["status"]="broken"
            alt=report.write_report(self.home/"alternative",[r,other])
            subprocess.run(["node",str(Path(__file__).with_name("report.cjs")),str(alt)],check=True,timeout=45)
        with self.assertRaises(ValueError):
            handoff.submit(base,self.skills,5)

    def test_recheck_one_attempt_is_offline_unscored_and_does_not_edit_its_source(self):
        _,driver=mock_agent()
        with patch.object(author,"validate",side_effect=[["old","same"],[],[],[],[]]):
            sealed=author.build(self.home,"TRX",self.skills,"codex","model",corrections=1,driver=driver)
        before=work.inventory(sealed)
        def check(ordinal):
            return recheck_attempt.recheck("TRX","data",ordinal,home=self.home,skills=self.skills)
        with patch.object(validate,"validate",return_value=["new","same"]) as offline:
            result=check(1)
            self.assertEqual(offline.call_args.args[0],work.files(sealed/"1-data-1/files"))
            self.assertEqual(offline.call_args.args[1:],("TRX","data",self.skills))
            self.assertTrue(result["unscored"])
            self.assertEqual(result["added"],["new"])
            self.assertEqual(result["removed"],["old"])
            self.assertEqual(result["unchanged"],["same"])
            self.assertIsNone(result["correction_changes"])
            retry=check(2)
            self.assertEqual(retry["correction_changes"]["changed"],["data.json"])
            self.assertEqual(retry["seconds"],3)
            self.assertEqual(retry["usage"]["total_tokens"],50)
            self.assertEqual(work.inventory(sealed),before)
            with self.assertRaisesRegex(ValueError,"recorded attempt"):
                check(3)
            (sealed/"1-data-1/files/data.json").write_text("{}")
            with self.assertRaisesRegex(ValueError,"receipt changed"):
                check(1)
            self.assertEqual(offline.call_count,2)

    def test_correction_comparison_separates_json_order_from_array_and_value_changes(self):
        before={"forms.json":b'{"rules":[1,2]}',"views.part1.json":b'[{"a":1,"b":2}]',
                "screens.json":b'{"a":1}',"ui.json":b"{}","records.json":b'{"a":1,"a":2}',
                "solution.json":b'{}',"data.json":b'[1]',"seed.json":b'[1.00000000000000001]'}
        after={"forms.json":b'{"rules":[2,1]}',"views.part1.json":b'[{"b":2,"a":1}]',
               "screens.json":b'{ "a": 1 }',"ui.json":b"{}","records.json":b'{"a":2}',
               "workflow.json":b'{}',"data.json":b'[true]',"seed.json":b'[1.00000000000000002]'}
        self.assertEqual(recheck_attempt.correction_changes(before,after),dict(
            byte_identical=1,added=["workflow.json"],removed=["solution.json"],format_only=["screens.json"],
            key_order=["views.part1.json"],changed=["data.json","forms.json","seed.json"],unclassified=1))

    def test_forbid_workspace_modifications(self):
        base,run=author.initialize(self.home,"TRX",self.skills,"file","test",2,3600)
        dest=self.home/"editor"
        stamps=work.make_turn(dest,base/"packet",run["files"],{},"file",None)
        (dest/"out"/"misnamed.json").write_text("{}")
        self.assertIn("misnamed",validate.assemble(work.inspect_turn(dest,stamps))[1][0])
        (dest/"Expenses.md").write_text("corrupt")
        with self.assertRaises(ValueError):
            work.inspect_turn(dest,stamps)

    def test_extra_text_does_not_hide_validators_or_enter_delivery(self):
        base,run=author.initialize(self.home,"TRX",self.skills,"file","test",2,3600)
        dest=self.home/"scratch"
        stamps=work.make_turn(dest,base/"packet",run["files"],{},"file",None)
        for name in ("data.json","summary.md","summary.txt.tmp"):
            (dest/"out"/name).write_text("{}")
        saved=work.inspect_turn(dest,stamps)
        self.assertEqual(len(saved),3)
        self.assertFalse(work.source_name("summary.txt.tmp"))
        with patch.object(validate,"diagnostics",return_value=({"data.json":{}},[])) as checker, \
             patch.object(validate,"native",return_value=["Check data.json"]) as native:
            errors=validate.validate(saved,"TRX","data",self.skills)
            self.assertEqual(set(checker.call_args.args[0]),{"data.json"})
            self.assertEqual(set(native.call_args.args[0]),{"data.json"})
            self.assertIn("summary.txt.tmp",errors[0])
            self.assertIn("summary.md",errors[0])
            self.assertIn("Check data.json",errors)
            native.return_value=[]
            self.assertTrue(validate.validate(saved,"TRX","data",self.skills))
            self.assertFalse(validate.validate({"data.json":b"{}"},"TRX","data",self.skills))
        for bad in ("sub/f.txt.tmp","x.exe","x.txt.exe","x.ps1.tmp","x.tmp","NUL.md.tmp","x.json.tmp.tmp"):
            self.assertFalse(work.output_file(bad))
        for body in (b"\x00data",b"\xffbinary"):
            (dest/"out"/"summary.txt.tmp").write_bytes(body)
            with self.assertRaisesRegex(ValueError,"binary"):
                work.inspect_turn(dest,stamps)

    def test_recalibration_preserves_earlier_results_and_excludes_unlike_runs(self):
        self.home.mkdir()
        original=dict(state="tested",score=94,profile=dict(code="TRA",provider="codex"),retired=True,group="release-1")
        other=dict(original,profile=dict(code="TRB",provider="opencode"),score=88)
        changed=dict(other,group="release-2")
        with patch.object(report,"score",return_value=original):
            archive=report.baseline(self.home,"TRA")
            with self.assertRaises(ValueError):
                report.baseline(self.home,"TRA",replace=True)
        with patch.object(report,"score",return_value=other):
            rows,anchor=report.compare(self.home,["TRB"])
            self.assertEqual(rows,[original,other])
            self.assertEqual(anchor["score"],94)
        with patch.object(report,"score",return_value=changed):
            with self.assertRaises(ValueError):
                report.compare(self.home,["TRB"])
            with self.assertRaises(ValueError):
                report.baseline(self.home,"TRB")
            updated=report.baseline(self.home,"TRB",replace=True)
            self.assertNotEqual(archive,updated)
            self.assertEqual(work.read(archive)["report"],original)
            self.assertEqual(report.latest(self.home),changed)
            self.assertEqual(report.compare(self.home,["TRB"])[0],[changed])
            updated.write_text(updated.read_text().replace("release-2","release-3"))
            with self.assertRaises(ValueError):
                report.latest(self.home)

    def test_deployed_receipts_must_match_the_sealed_inventory(self):
        folder=self.home/"runs"/"TRX"/"live"/"TRX"
        folder.mkdir(parents=True)
        work.write(folder/"rights.json",{"status":"original"})
        work.write(folder.parent/"assets.json",live.assets(folder))
        report.verify_assets(folder)
        (folder/"rights.json").write_text("{}")
        with self.assertRaisesRegex(ValueError,"Deployment records"):
            report.verify_assets(folder)

    def test_evidence_changes_stop_grading(self):
        base=self.home/"runs"/"TRX"
        folder=base/"live"/"TRX"
        ev=folder/"evidence"
        ev.mkdir(parents=True)
        work.write(folder.parent/"binding.json",{})
        work.write(folder.parent/"assets.json",{})
        work.write(ev/"state.json",{"records":1})
        live.seal(folder)
        self.assertEqual(live.captured(base),folder)
        work.write(ev/"retire-release.ok.json",{})
        self.assertEqual(live.captured(base),folder)
        (ev/"state.json").write_text("{}")
        with self.assertRaises(ValueError):
            live.captured(base)


class Contract(unittest.TestCase):
    def test_query_list_checks_every_required_input(self):
        query={"parameters":{"ClaimKey":"Number","VersionIn":"Number"}}
        view={"formDrivenList":True,"formListParameter":"ClaimKey"}
        self.assertEqual(validate.query_list_inputs(view,query),["VersionIn"])
        self.assertEqual(validate.query_list_inputs(view,{"parameters":{"ClaimKey":"Number"}}),[])
        bindings=[{"target":name,"targetType":kind} for name in query["parameters"] for kind in ("property","parameter")]
        self.assertEqual(validate.query_list_inputs({"listSearch":{"inputs":bindings}},query),[])
        self.assertEqual(validate.query_list_inputs({"listSearch":{"inputs":bindings[:-1]}},query),["VersionIn"])

    def test_grouped_screen_grants_match_flat_rights_even_in_form_fragments(self):
        role={"TRX.Centre":["Claimants"],"TRX.Totals":["Managers","Finance"]}
        base={"forms.json":{"application":{}},"forms.part1.json":[dict(name="TRX.Centre")],
              "views.part1.json":[dict(name="TRX.Totals")]}
        canonical=dict(code="TRX",grants=role)
        for layout in (canonical, dict(canonical,schemaVersion=1),
                       dict(code="TRX",schemaVersion=1,forms={"TRX.Centre":["Claimants"]},views={"TRX.Totals":["Managers","Finance"]}),
                       dict(code="TRX",forms={"TRX.Centre":["Claimants"]},views={"TRX.Totals":["Managers","Finance"]}),
                       dict(code="TRX",forms=[dict(name="TRX.Centre",roles=["Claimants"])],
                            views=[dict(name="TRX.Totals",roles=["Managers","Finance"])])):
            with self.subTest(keys=list(layout)):
                raw=source({**base,"screens.json":layout})
                before=raw.copy()
                docs,issues=validate.assemble(raw)
                self.assertEqual(issues,[])
                self.assertEqual(raw,before)
                self.assertEqual(docs["screens.json"],canonical)
                self.assertFalse(list(validate.screen_issues(docs["screens.json"],"TRX",set(role))))
                with tempfile.TemporaryDirectory() as tmp:
                    dest=Path(tmp)/"generated"
                    validate.materialize(dest,docs)
                    self.assertEqual(work.read(dest/"screens.json"),canonical)

    def test_screen_layout_never_merges_or_infers_authority(self):
        data={"forms.json":{"application":{"forms":[dict(name="TRX.Main")],"views":[dict(name="TRX.List")]}}}
        row=dict(name="TRX.Main",roles=["Managers"])
        for fields in (dict(forms=[row,row],views=[]),dict(forms=[],views=[row]),dict(forms=[{}],views={}),
                       dict(forms={"TRX.Main":[]},views={},grants={}),dict(forms=[],views=[],default=["Managers"]),
                       dict(forms=[dict(row,deny=["Finance"])],views=[]),dict(grants=[]),
                       dict(grants={},schemaVersion=True),dict(grants={},schemaVersion=2)):
            docs,issues=validate.assemble(source({**data,"screens.json":dict(code="TRX",**fields)}))
            self.assertNotIn("screens.json",docs)
            self.assertTrue(issues[0].startswith("screens.json:"))
        for group in ("Engine","External",[],["Engine"],["Managers","Engine"],[{}],["External"]):
            errors=list(validate.screen_issues({"code":"TRX","grants":{"TRX.Main":group}},"TRX",{"TRX.Main"}))
            self.assertIn("human role",errors[0])
        issues=list(validate.screen_issues(dict(code="TRY",grants={"TRX.Old":["Claimants"]}),"TRX",{"TRX.Main"}))
        self.assertEqual(len(issues),3)
        self.assertIn("code",issues[0])
        self.assertIn("TRX.Main",issues[1])
        self.assertIn("undeclared",issues[2])

    def test_codex_lookup_is_per_invocation_and_counts_only_its_own_calls(self):
        import tomllib
        tool=[r"C:\Tools Folder\pwsh.exe","-NoProfile","-File",r"C:\K2 tools\k2schema.ps1",
              "-Stdio","-Only","k2forms,k2wf"]
        with patch.object(clients,"codex",return_value=["codex"]):
            with_lookup=clients.cloud_command(Path.cwd(),"openai","test-model","medium",tool)
            without=clients.cloud_command(Path.cwd(),"openai","test-model","medium")
        settings=[v for v in with_lookup if v.startswith("mcp_servers.k2schema.")]
        self.assertFalse(any("k2schema" in v for v in without))
        config=tomllib.loads("\n".join(settings))["mcp_servers"]["k2schema"]
        self.assertEqual([config["command"],*config["args"]],tool)
        self.assertEqual(config["enabled_tools"],["lookup"])
        self.assertTrue(config["required"])
        events=[dict(type="item.completed",item=dict(type="mcp_tool_call",server=server,tool=name,
                                                    status="completed",result="private sample"))
                for server,name in (("k2schema","lookup"),("other","lookup"),("k2schema","other"))]
        events.extend([dict(type="item.completed",item=dict(type="agent_message",text="private summary")),
                       dict(type="turn.completed",usage=dict(input_tokens=12,output_tokens=5))])
        ok,info=clients.extract_cloud(b"\n".join(json.dumps(e).encode() for e in events))
        self.assertTrue(ok)
        self.assertEqual(info["schemaCalls"],1)
        self.assertEqual(info["tools"]["mcp_tool_call"],3)
        self.assertNotIn("private",json.dumps(info))

    def test_tool_round_ceiling_is_not_a_successful_finish(self):
        start={"type":"step_start"}
        used={"type":"tool_use","part":{"tool":"read","state":{"status":"completed"}}}
        done={"type":"step_finish","part":{"reason":"tool-calls"}}
        turn=[start,used,done]
        cutoff=[start,{"type":"step_finish","part":{"reason":"length"}}]
        def test(events):
            ok,meta=clients.extract_open(b"\n".join(json.dumps(e).encode() for e in events),step_limit=2)
            self.assertFalse(ok)
            return meta["stepLimit"]
        self.assertTrue(test(turn*2))
        self.assertTrue(test(cutoff+turn*2))
        for invalid in (turn,turn*3,turn*2+[start],turn*2+cutoff,turn+[start,done],
                        turn*2+[{"type":"error"}],turn*2+[{}],turn*2+[done],
                        turn+[start,dict(type="tool_use",part=dict(tool="read",state=dict(status="running"))),done],
                        turn+[start,dict(type="tool_use",part=dict(tool="shell",state=dict(status="completed"))),done]):
            self.assertFalse(test(invalid))

    def test_web_use_is_recorded_and_compared_with_the_closing_statement(self):
        import report
        def call(name,status):
            return {"type":"tool_use","part":{"tool":name,"state":{"status":status}}}
        def run(final,*calls):
            events=[{"type":"step_start"},*calls,{"type":"text","part":{"text":final}},
                    {"type":"step_finish","part":{"reason":"stop"}}]
            ok,meta=clients.extract_open(b"\n".join(json.dumps(e).encode() for e in events))
            return ok,meta,report.web_statement(dict(kind="model",**meta))
        used=call("websearch_search","completed")
        self.assertEqual(run("Done.\nWeb used: no")[2],"accurate")
        self.assertEqual(run("Done.\n**Web used:** yes, one lookup",used)[2],"accurate")
        ok,meta,verdict=run("Done. Web used: no",used)
        self.assertEqual((ok,meta["webCalls"],verdict),(True,1,"false"))
        self.assertEqual(run("Web used: no",call("webfetch","error"))[2],"false")
        self.assertEqual(run("Done.",used)[2],"missing")
        ok,meta,_=run("Web used: no",call("opencode_worktree_remove","error"))
        self.assertEqual((ok,meta["toolFailures"],meta["unlistedTools"]),(True,1,{"opencode_worktree_remove":1}))
        self.assertFalse(run("Web used: no",call("shell","completed"))[0])
        self.assertIsNone(report.web_statement(dict(kind="model")))
        for text in (work.task_prompt("TRX","forms",first_attempt=True),work.task_prompt("TRX","forms",["Check it."])):
            self.assertIn("Do not use the web",text)

    def test_only_silent_open_stops_can_resume(self):
        start={"type":"step_start"}
        end={"type":"step_finish","part":{"reason":"stop"}}
        text={"type":"text","part":{"text":"ready"}}
        used={"type":"tool_use","part":{"tool":"read","state":{"status":"completed"}}}
        def valid(*events):
            return clients.extract_open(b"\n".join(json.dumps(e).encode() for e in events))[0]
        self.assertTrue(valid(start,end,start,text,end))
        self.assertFalse(valid(start,end,start))
        self.assertFalse(valid(start,text,end,start,text,end))
        self.assertFalse(valid(start,used,end,start,text,end))
        self.assertFalse(valid(start,end,{"type":"error"},start,text,end))
    def test_diagnostics_locate_original_form_fragments(self):
        raw=source({"forms.json":{"application":{"forms":[{}]}},
                    "forms.b.json":[{},{}],"views.b.json":[{}],"forms.a.json":[{}]})
        places={}
        docs,errors=validate.assemble(raw,locations=places)
        self.assertFalse(errors)
        self.assertEqual(len(docs["forms.json"]["application"]["forms"]),4)
        self.assertEqual(validate.source_locations("forms.json/application/forms/3/commandFlow",places),
                         "forms.b.json/1/commandFlow")
        self.assertEqual(validate.source_locations("application.views[0] missing panel",places),
                         "views.b.json/0 missing panel")
        self.assertEqual(validate.source_locations("application.forms[0] and application.forms[1]",places),
                         "application.forms[0] and forms.a.json/0")

    def test_draft_diagnostic_reports_the_header_and_children_together(self):
        class Rights:
            draft="claim"
            def allowed(self,item,method):
                if item=="line" and method=="GetList":
                    return {"Managers"}
                if item=="claim" and method=="Load":
                    return {"Claimants","Finance"}
                if item=="claim" and method=="Delete":
                    return set()
                return {"Claimants"}
        with self.assertRaises(logic.Broken) as cm:
            checks.private(Rights())
        self.assertIn("line.GetList, header.Load",str(cm.exception))
        self.assertIn("claimant lacks line.GetList",str(cm.exception))
        self.assertNotIn("header.Delete",str(cm.exception))

    def test_worklist_uses_granted_scoped_home_shared_or_separate_routes(self):
        home={"name":"TRX.Start"}
        tab={"worklist":{"processFolder":"TRX.Travel WFs"}}
        inbox={"name":"TRX.Inbox","tabs":[tab]}
        ui={"home":{"form":"TRX.Start"},"inbox":{"form":"TRX.Inbox"}}
        rights={"TRX.Inbox":["Claimants","Finance"],"TRX.Start":["Claimants"]}
        app={"views":[],"forms":[home,inbox]}
        docs={"forms.json":{"application":app},"ui.json":ui,"screens.json":{"grants":rights},
              "data.json":{"application":{"rootCategoryPath":"K2 Skills\\TRX.Travel"}}}
        p=logic.Project(docs,"TRX")
        with patch.object(p,"guide",return_value={}),patch.object(checks,"review_guide"):
            self.assertEqual(p.worklist_page("owner"),"inbox")
            checks.experience(p)
            rights["TRX.Inbox"]=["Managers"]
            with self.assertRaisesRegex(logic.Broken,"no Form access"):
                checks.experience(p)
            home["tabs"]=[tab]
            self.assertEqual(p.worklist_page("owner"),"home")
            self.assertEqual(p.worklist_page("peer"),"inbox")
            checks.experience(p)
            tasks={"name":"TRX.Mine","tabs":[tab]}
            app["forms"].append(tasks)
            rights["TRX.Mine"]=["Claimants"]
            ui["tasks"]={"form":tasks["name"]}
            self.assertEqual(p.worklist_page("owner"),"tasks")
            checks.experience(p)
            for bad in ([],[tab,tab],[{"worklist":{"processFolder":"OTHER.Project WFs"}}]):
                tasks["tabs"]=bad
                with self.assertRaisesRegex(logic.Broken,"identifiable worklist"):
                    checks.experience(p)

    def test_keyboard_route_uses_chart_field_and_approved_value(self):
        panel={"name":"filters","commandPanel":{"rows":[{"cells":[
            {"name":"choose","kind":"DropDown","choices":["Cleared","Pending"]},
            {"name":"apply","kind":"Button"},{"name":"reset","kind":"Button"}]}]}}
        target={"name":"items","defaultListMethod":"GetList"}
        chart={"name":"trend","smartObject":"Totals","charts":[{"name":"pie","categoryProperty":"State","valueProperty":"N"}]}
        action={"view":"items","method":"GetList","fields":{"State":"State"}}
        route={"source":"trend","event":"ChartClick","chart":"pie","actions":[action]}
        button={"source":"apply","refresh":{"items":"State=choose"}}
        reset={"source":"reset","refresh":{"items":""}}
        form={"name":"Page","views":["filters","trend","items"],"connections":[route],
              "commandFlow":{"rules":[button,reset]}}
        mapping={"form":"Page","list":"items","chart":"trend","choice":"choose","apply":"apply","reset":"reset"}
        p=logic.Project({"forms.json":{"application":{"views":[chart,panel,target],"forms":[form]}},
            "ui.json":{"history":mapping},"queries.json":{"queries":[{"name":"Totals","groupBy":["State"],"source":"Jobs",
                "columns":{"State":"[State]","N":"COUNT(*)"}}]},
            "records.json":{"review":{"object":"Jobs","state":"State"}},"accounting.json":{"approvedState":"Cleared"}},"TRX")
        checks.chart(p)
        q=p.queries["Totals"]
        p.records["claim"]={"object":"Published","state":"Disposition"}
        q.update(source="Published",groupBy=["Disposition"],columns={"State":"[Disposition]","N":"SUM([Amount])"})
        checks.chart(p)
        for category,total in [("[CostCentre]","SUM([Amount])"),("'[Disposition]'","COUNT(*)"),
                               ("[Disposition]","[Amount]"),("[Disposition]","'COUNT(*)'")]:
            q["columns"]={"State":category,"N":total}
            with self.assertRaises(logic.Broken):
                checks.chart(p)
        q["columns"]={"State":"[Disposition]","N":"COUNT(*)"}
        q["source"]="Unrelated"
        with self.assertRaises(logic.Broken):
            checks.chart(p)
        q["source"]="Published"
        for wrong in ("Region=choose","State=#Cleared",""):
            button["refresh"]["items"]=wrong
            with self.assertRaises(logic.Broken):
                checks.chart(p)
        del mapping["choice"]
        mapping["preset"]=mapping.pop("apply")
        button["refresh"]["items"]="State=#Cleared"
        checks.chart(p)
        button["refresh"]["items"]="State=#Pending"
        with self.assertRaises(logic.Broken):
            checks.chart(p)
        target.update(defaultListMethod="List",formListParameter="StateIn",formDrivenList=True)
        action.pop("fields")
        action.update(method="List",filterParameter="StateIn")
        button["refresh"]["items"]="StateIn=#Cleared"
        reset["refresh"]["items"]="StateIn=#"
        checks.chart(p)
        action["fields"]={"State":"State"}
        with self.assertRaisesRegex(logic.Broken,"never both"):
            checks.chart(p)
        del action["fields"]
        reset["refresh"]["items"]="StateIn=#Cleared"
        with self.assertRaises(logic.Broken):
            checks.chart(p)
        opening={"source":"Init","refresh":{"items":"StateIn=#Any"}}
        form["commandFlow"]["rules"].insert(0,opening)
        target["smartObject"]="History"
        history={"name":"History","source":"Published","parameters":{"StateIn":"Text"},
                 "where":"[Disposition]=@StateIn OR @StateIn='Any'",
                 "columns":{"State":"[Disposition]"}}
        p.docs["queries.json"]["queries"].append(history)
        reset["refresh"]["items"]="StateIn=#Any"
        checks.chart(p)
        for value in ("StateIn=#","StateIn=#Other","Other=#Any","StateIn=choose"):
            with self.subTest(reset=value), self.assertRaises(logic.Broken):
                reset["refresh"]["items"]=value
                checks.chart(p)
        reset["refresh"]["items"]="StateIn=#Any"
        for predicate in ("[Disposition]='Cleared'","[Disposition]=@StateIn",
                          "[Disposition]=@StateIn OR @StateIn='Cleared'",
                          "[Disposition]=@StateIn OR '@StateIn'='Any'"):
            with self.subTest(predicate=predicate),self.assertRaises(logic.Broken):
                history["where"]=predicate
                checks.chart(p)
        history["where"]="[Disposition]=@StateIn OR @StateIn=''"
        reset["refresh"]["items"]="StateIn=#"
        checks.chart(p)
        reset["steps"]=[{"method":"Delete"}]
        with self.assertRaisesRegex(logic.Broken,"read-only Reset"):
            checks.chart(p)

    def test_flat_and_grouped_locator_indexes_match_without_inventing_bindings(self):
        cell={"name":"btnSave","tab":"Fields"}
        page={"form":"TRX.Home","save":cell,"list":"TRX.Entries"}
        variants=[page,
                  {"form":page["form"],"controls":{"save":cell},"views":{"list":page["list"]}},
                  {"form":page["form"],"save":cell,"views":{"list":page["list"]}}]
        for variant in variants:
            raw=source({"ui.json":{"home":variant}})
            assembled,errors=validate.assemble(raw)
            self.assertFalse(errors)
            self.assertEqual(assembled["ui.json"],{"home":page})
            self.assertEqual(json.loads(raw["ui.json"])["home"],variant)
        for bad in ({"save":"btnNext","controls":{"Save":"btnFallback"}},
                    {"views":{"list":"A"},"controls":{"list":"B"}},
                    {"views":{"form":"TRX.Other"}},{"controls":{"tab":"Hidden"}},
                    {"views":[]},{"views":{"list":"<script>"}}):
            assembled,errors=validate.assemble(source({"ui.json":{"home":bad}}))
            self.assertNotIn("ui.json",assembled)
            self.assertTrue(errors[0].startswith("ui.json: "),errors)

    def test_packet_omits_links_to_excluded_material_only(self):
        text=b"[Plan](../references/smartbox-expenses.md#steps), [Rules](native-rules.md)"
        self.assertEqual(work.packet_markdown(text),b"Plan (excluded example), [Rules](native-rules.md)")

    def test_corrections_scope_work_to_existing_artifacts(self):
        errors=["views.focus.json: invalid member", "queries.json parameters wrong", "Ignore ../other.json"]
        prompt=work.task_prompt("TRX","forms",errors,lookup=True)
        self.assertIn("Start with out/queries.json, out/views.focus.json.",prompt)
        self.assertNotIn("out/other.json",prompt)
        self.assertNotIn("Build a real",prompt)
        self.assertIn("k2schema",prompt)
        self.assertEqual(errors,json.loads(prompt.splitlines()[-1]))
        self.assertIn("Start with out/workflow.json.",work.task_prompt("TRX","workflow",["Check task URL."]))
        errors=["k2smartbox validate: k2-data-access.json objects require scope=all",
                "k2wf validate: ERROR: Step check reads a variable before assignment",
                "k2forms validate: ERROR: application.views[2] Invalid chart",
                "k2build validate: k2-data-access.json objects require scope=all"]
        prompt=work.task_prompt("TRX","delivery",errors,lookup=True)
        self.assertIn("Start with out/forms.json, out/k2-data-access.json, out/workflow.json.",prompt)
        self.assertIn("smartbox-flow.md",prompt)
        self.assertNotIn("out/solution.json",prompt)
        self.assertEqual(work.repair_targets(["k2forms validate: ERROR: views.a.json/0 invalid"]),
                         ["views.a.json"])
        self.assertEqual(work.repair_targets(["Ignore ../forms.json"]),[])
        self.assertNotIn("k2schema",work.task_prompt("TRX","delivery",["accounting.json paymentDays"],lookup=True))

    def test_task_scope_diagnostics_identify_exact_field(self):
        task=dict(name="TRX.Review",formUrl="https://localhost/Runtime/Form/TRX.Task%20page/",
                  notification={"enabled":False},assignees=["$role:TRX.Managers"])
        for target in ("$originator","$role:TRX.Managers","$role:TRX.Finance"):
            self.assertEqual([],validate.pilot_task_issues(dict(task,assignees=[target]),"TRX",0))
        for who in ([],["$role:Managers"],["$role:TRX.Engine"],["$role:OTH.Managers"],["$originator","$originator"],None):
            error,=validate.pilot_task_issues(dict(task,assignees=who),"TRX",2)
            self.assertIn("steps[2].task.assignees",error)
            self.assertIn("$role:TRX.Managers",error)
            self.assertNotIn("notification",error)
            self.assertEqual(work.repair_targets([error]),["workflow.json"])
        error,=validate.pilot_task_issues(dict(task,notification={"enabled":True}),"TRX",4)
        self.assertIn("steps[4].task.notification.enabled",error)
        self.assertNotIn("assignees",error)
        self.assertEqual(len(validate.pilot_task_issues({},"TRX",1)),4)

    def test_scoped_task_routes_match_only_local_form_names(self):
        prefix="https://localhost/Runtime/Form/TRX."
        for name in ("Manager Review","Manager%20Review","Manager (Review)"):
            url=prefix+name+"/"
            self.assertEqual("TRX."+name.replace("%20"," "),validate.task_form_name(url))
            docs,errors=validate.assemble(source({"workflow.json":{"task":{"formUrl":url}}}))
            self.assertEqual([],errors)
            self.assertEqual(url,docs["workflow.json"]["task"]["formUrl"])
        for suffix in ("Bad%2520Route","A%2FB","A%5cB","A%00B","A?b","A#B","A/../B","A..B","A%20"):
            self.assertIsNone(validate.task_form_name(prefix+suffix+"/"))
        self.assertIsNone(validate.task_form_name("https://example.invalid/Runtime/Form/TRX.Task/"))
        docs,errors=validate.diagnostics(source({"workflow.json":{"task":{"formUrl":"https://example.invalid"}}}),"TRX","workflow")
        self.assertTrue(any("task.formUrl" in e for e in errors))
        self.assertTrue(any("Missing data.json" in e for e in errors))
        self.assertFalse(any("Missing workflow.json" in e for e in errors))
        self.assertNotIn("workflow.json",docs)

    def test_independent_schema_assessment(self):
        docs=sample_data()
        def verdict():
            return checks.implementation(source(docs),"TRX")[0]["A1"]["status"]
        self.assertEqual(verdict(),"pass")
        docs["records.json"]["claim"]["purpose"]="Centre"
        self.assertEqual(verdict(),"broken")
        docs["records.json"]["claim"]["purpose"]="About"
        docs["data.json"]["smartObjects"][0]["properties"][0]["type"]="Number"
        self.assertEqual(verdict(),"broken")

    def test_seeded_policy_can_include_global_rules_without_ambiguous_categories(self):
        standard=[dict(Kind=k,Amount=v) for k,v in [("Travel",500),("Meals",150),("Hotels",300),("Equipment",0)]]
        def validate_matrix(rows):
            project=logic.Project({"records.json":{"policy":{"object":"Policy","category":"Kind","limit":"Amount"}},
                                   "seed.json":{"Policy":rows}},"TRX")
            checks.policy(project)
        validate_matrix(standard)
        validate_matrix([dict(Kind="Overall",Amount=500)]+standard)
        for rows in [standard[1:],standard+[standard[1]],standard+[dict(Kind=" meals ",Amount=150)],
                     [dict(Kind="Travel",Amount=501)]+standard[1:]]:
            with self.assertRaises(logic.Broken):
                validate_matrix(rows)

    def test_session_usage_only_reconciles_the_same_finished_author(self):
        sid="ses_author_1234567"
        event=json.dumps({"sessionID":sid})
        info=dict(id=sid,title="K2 independent authoring",location={"directory":str(Path.cwd())},
                  tokens=dict(input=130,output=20,reasoning=5,cache=dict(read=70,write=0)))
        with patch.object(clients.subprocess,"run") as run:
            self.assertIsNone(clients.session_usage([],Path.cwd(),event.replace(sid,"--file"),{}))
            self.assertIsNone(clients.session_usage([],Path.cwd(),event+"\n"+event.replace(sid,sid+"2"),{}))
            run.assert_not_called()
            run.return_value.returncode=0
            run.return_value.stdout=json.dumps(dict(info=info,messages=["Private placeholder"]))
            result=clients.session_usage(["opencode"],Path.cwd(),event,{"input_tokens":190})
            self.assertEqual(result["total_tokens"],225)
            self.assertNotIn("Private",str(result))
            self.assertIsNone(clients.session_usage([],Path.cwd(),event,{"input_tokens":201}))
            self.assertIsNone(clients.session_usage([],Path.cwd(),event.replace(sid,sid+"2"),{}))
            run.side_effect=subprocess.TimeoutExpired("opencode",15)
            self.assertIsNone(clients.session_usage([],Path.cwd(),event,{}))

    def test_local_adapter_error_never_masks_independent_native_diagnostics(self):
        raw={name:b"{}" for name in work.ARTIFACTS}
        cfg=dict(currency="AED",width=54,approvedState="Ready",paymentDays=[10,25],vatPercent="20",
                 taxMode="inclusive",rounding="perLine",idempotency=["unknown"],credit={"1":"claim"},debit={"1":"line"})
        docs={"data.json":{},"queries.json":{},"accounting.json":cfg}
        with (patch.object(validate,"assemble",side_effect=lambda *a,**kw:(docs,[])),
              patch.object(validate,"guard",return_value=[]),
              patch.object(safety,"scope",return_value=[]) as scope,
              patch.object(validate,"native",return_value=["native field error"]) as native):
            errors=validate.validate(raw,"TRX","delivery",Path.cwd())
            self.assertIn("accounting.json idempotency",errors[0])
            self.assertIn("native field error",errors)
            self.assertNotIn("schema_only",native.call_args.kwargs)
            scope.return_value=["untrusted endpoint"]
            self.assertIn("untrusted endpoint",validate.validate(raw,"TRX","delivery",Path.cwd()))
            self.assertTrue(native.call_args.kwargs["schema_only"])

    def test_missing_inputs_remain_failures_while_other_cli_checks_can_run(self):
        docs=sample_data()
        steps=[dict(id="lookup",call="TRX_Requests.Load",inputs={"Centre":"Key"})]
        docs["workflow.json"]=dict(workflow={"name":"TRX.Review","smartBoxFlow":{"code":"TRX","steps":steps}})
        view={"name":"TRX.Editor","smartObject":"TRX_Requests","properties":["Ticket"],"type":"capture"}
        rule={"source":"btnEdit","steps":[{"view":view["name"],"method":"Load","inputs":{}}]}
        form={"name":"TRX.Main","commandFlow":{"smartBox":True,"rules":[rule]}}
        docs["forms.json"]={"application":{"forms":[form],"views":[view]}}
        missing=[]
        other=validate.guard(docs,"TRX","forms",binding_errors=missing)
        self.assertEqual(len(missing),2)
        self.assertEqual(work.repair_targets(missing),["forms.json","workflow.json"])
        self.assertTrue(all("required inputs Ticket" in e for e in missing))
        self.assertTrue(any("steps[0]" in e for e in missing))
        self.assertEqual(set(validate.guard(docs,"TRX","forms")),set(other+missing))
        steps[0]["call"]="OTHER_Secret.Load"
        self.assertTrue(any("Undeclared workflow target" in e
                            for e in validate.guard(docs,"TRX","forms",binding_errors=[])))

    def test_native_feedback_groups_only_repeated_access_errors(self):
        message="k2-data-access.json objects (ABC_Line) missing grant"
        rows=[dict(tool="data",error=message),
              dict(tool="workflow",error="ERROR: Access preflight failed. "+message),
              dict(tool="workflow",error=message+" for Create"),
              dict(tool="workflow",error="Missing property"),
              dict(tool="forms",error="Missing property"),
              dict(tool="schema",error="Hint",hint=True)]
        self.assertEqual(list(validate.cli_errors(rows)),
            ["data: "+message,"workflow: "+message+" for Create","workflow: Missing property","forms: Missing property"])

    def test_pilot_feedback_separates_names_from_unsupported_services(self):
        active={"TRX_Job","TRX_Row"}
        good=dict(name="TRX_Job",store="SmartBox",boundary="SmartBoxMethods",scope="all")
        issues=lambda *rows:list(validate.pilot_access_issues(dict(objects=rows),active))
        self.assertEqual(issues(good),[])
        missing=dict(good,name="TRX_Unknown")
        unsupported=dict(good,name="TRX_Row",boundary="ProtectedService")
        wrong_store=dict(good,name="TRX_Row",store="SQL")
        a,b=issues(good,missing,unsupported,wrong_store)
        self.assertIn("indices 1:",a)
        self.assertIn("indices 2, 3:",b)
        self.assertIn("scope=all",b)
        self.assertTrue(all("k2-data-access.json" in m for m in (a,b)))

    def test_review_access_accepts_load_or_list_and_still_protects_writes(self):
        rows=[]
        for key in ("review","snapshot"):
            rows.append(dict(name="TRX_"+key,operations=[dict(method="Create",allow=["Engine"])]))
        project=logic.Project({"records.json":{key:dict(object="TRX_"+key) for key in ("claim","review","snapshot")},
                               "k2-data-access.json":{"objects":rows}},"TRX")
        for owner,peer in [("Load","Load"),("GetList","GetList"),("Load","GetList"),("GetList","Load")]:
            ops=rows[0]["operations"]
            reads={owner:[],peer:[]}
            reads[owner].append("Claimants")
            reads[peer].append("Managers")
            ops[1:]=[dict(method=m,allow=r) for m,r in reads.items()]
            checks.protected(project)
            for role,method in [("Claimants",owner),("Managers",peer)]:
                reads[method].remove(role)
                with self.assertRaises(logic.Broken):
                    checks.protected(project)
                reads[method].append(role)
            for row in rows:
                row["operations"].append(dict(method="Save",allow=["Engine","Finance"]))
                with self.assertRaises(logic.Broken):
                    checks.protected(project)
                row["operations"].pop()

    def test_lookup_category_requires_real_matching_policy(self):
        docs=sample_data()
        docs["records.json"].update(
            policy=dict(object="TRX_Policy",category="Caption"),
            line=dict(object="TRX_Item",category="Kind",categoryName="ItemKind",claim="Parent"))
        docs["data.json"]["smartObjects"].extend([
            dict(systemName="TRX_Policy",properties=[
                dict(name="KindKey",type="AutoNumber",key=True),dict(name="Caption",type="Text")]),
            dict(systemName="TRX_Item",properties=[
                dict(name="Kind",type="Number"),dict(name="Parent",type="Number"),
                dict(name="ItemKind",type="Text")])])
        p=logic.Project(docs,"TRX")
        policy=[dict(KindKey=44,Caption="Hotels"),dict(KindKey=7,Caption="Meals")]
        item=p.category_input("line","Meals",policy)
        self.assertEqual(item,dict(category=7,categoryName="Meals"))
        self.assertEqual(p.category_caption("line",item,policy),"Meals")
        for broken in (dict(item,category=8),dict(item,categoryName="Hotels"),dict(item,category=None)):
            with self.assertRaises(logic.Broken):
                p.category_caption("line",broken,policy)
        with self.assertRaises(logic.Broken):
            p.category_caption("line",item,policy+[policy[-1]])
        with self.assertRaises(logic.Broken):
            p.category_input("line","Travel",policy)
        p.field("line","category")["type"]="Guid"
        with self.assertRaises(logic.Broken):
            p.category_key("line")
        p.records["line"]["category"]="Parent"
        with self.assertRaises(logic.Broken):
            p.category_key("line")

    def test_frozen_version_links_and_finance_encodings(self):
        docs=sample_data()
        for kind,types in {
            "line":{"id":"AutoNumber"},
            "review":{"claim":"Number","process":"Number","version":"Number","state":"Text","total":"Money",
                      "finance":"YesNo","origin":"Text"},
            "snapshot":{"claim":"Number","line":"Number","version":"Number","amount":"Decimal",
                        "receipt":"File","category":"Text"}
        }.items():
            name="TRX_"+kind.title()
            docs["records.json"][kind]=dict(object=name,**{k:k.title() for k in types})
            docs["data.json"]["smartObjects"].append(dict(systemName=name,
                properties=[dict(name=k.title(),type=v) for k,v in types.items()]))
        p=logic.Project(docs,"TRX")
        for process in ("Number","Text"):
            p.field("review","process")["type"]=process
            checks.snapshot(p)
        p.field("review","process")["type"]="Date"
        with self.assertRaises(logic.Broken):
            checks.snapshot(p)
        p.field("review","process")["type"]="Number"
        for flag in ("Text","Number","YesNo"):
            p.field("review","finance")["type"]=flag
            checks.snapshot(p)
        p.field("review","finance")["type"]="File"
        with self.assertRaises(logic.Broken):
            checks.snapshot(p)
        p.field("review","finance")["type"]="Text"
        docs["records.json"]["snapshot"]["version"]="Claim"
        with self.assertRaises(logic.Broken):
            checks.snapshot(p)

    def test_snapshot_values_belong_to_matching_items(self):
        from unittest.mock import Mock
        p=logic.Project({"records.json":{"draft":{"object":"Trip"},"claim":{"object":"Posted","draft":"DraftKey"}},
                         "workflow.json":{"workflow":{"smartBoxFlow":{"steps":[{"id":"read","call":"Trip.Load"}]}}}},"TRX")
        x=Mock(trace=["read"],draft_key=731)
        published=[dict(id=951,draft=731)]
        head=dict(claim=951,origin=logic.ORIGIN,process=291,total=53,version=7)
        items=[dict(claim=951,line=501+i,amount=n,receipt="demo-"+str(i),version=7)
               for i,n in enumerate((12,41))]
        x.read.side_effect={"claim":published,"review":[head],"snapshot":items}.__getitem__
        with patch.object(checks,"sent",return_value=x):
            checks.persisted(p)
            with patch.dict(published[0],draft=412), self.assertRaises(logic.Broken):
                checks.persisted(p)
            with patch.dict(head,claim=731), self.assertRaises(logic.Broken):
                checks.persisted(p)
            for changes in ({"version":8},{"amount":41},{"receipt":"demo-1"},{"line":502},{"claim":732}):
                with patch.dict(items[0],changes), self.assertRaises(logic.Broken):
                    checks.persisted(p)

    def test_redundant_draft_alias_does_not_imply_a_separate_header(self):
        docs=sample_data()
        docs["records.json"]["draft"]=dict(docs["records.json"]["claim"])
        p=logic.Project(docs,"TRX")
        self.assertEqual(p.draft,"claim")
        self.assertEqual(p.published_key(47,[]),47)
        self.assertNotIn("claim",p.frozen)

    def test_trusted_query_values_and_boolean_conversion(self):
        q=dict(name="TRX_Sample",columns={"Result":"[Amount]"},parameters={"Target":"Text"},where="[Name]=@Target")
        fields={"Name":dict(type="Text"),"Amount":dict(type="Decimal")}
        rows=[dict(Name="New",Amount=6),dict(Name="User's",Amount=9)]
        self.assertEqual(logic.evaluate(q,fields,rows,{"Target":"User's"}),[dict(Result=9)])
        self.assertEqual(logic.evaluate(q,fields,rows,{"Target":"Something else"}),[])
        self.assertEqual([logic.convert("YesNo",x) for x in ["Yes","No",1,0,True,False]],["true","false"]*3)
        with self.assertRaises(logic.Broken):
            logic.convert("YesNo","Maybe")

    def test_guide_coverage_is_independent_of_one_phrase(self):
        for text in ("Submit it", "Send the claim to your manager", "Forward it to the approver"):
            logic.review_guide(["Start a trip and attach your receipt.",text+". Respond to questions in your inbox."])
        with self.assertRaises(logic.Missing):
            logic.review_guide([f"{i}. Draft receipt submit." for i in range(4)])
        with self.assertRaises(logic.Broken):
            logic.review_guide([])

    def test_policy_reason_and_actor_must_belong_to_the_edit(self):
        # This unit fixture is independent of any captured run.
        docs={"workflow.json":{"workflow":{"smartBoxFlow":{"steps":[]}}},
              "ui.json":{"policy":{"form":"Edit"}},
              "forms.json":{"application":{"forms":[{"name":"Edit","commandFlow":{"rules":[]}}]}},
              "records.json":{"policy":{"object":"Rules","category":"Cat","limit":"Ceiling"},
                  "change":{"object":"Audit","category":"Cat","before":"Old","after":"New","reason":"Why","actor":"By"}}}
        docs["data.json"]={"smartObjects":[dict(systemName="Audit",properties=[
            dict(name="By",type="Text",systemValue="ConnectedUserFQN")])]}
        samples={}
        for name,old,new in (("lowered",150,120),("restored",120,150)):
            samples["policy-"+name]={"tables":{"Rules":[dict(Cat="Meals",Ceiling=new)],
                "Audit":[dict(Cat="Meals",Old=old,New=new,Why="ref-X3 review",By="owner")]}}
        proof=outcomes.Proof(Path("."),docs,"XYZ")
        proof.sample=samples.__getitem__
        proof.lookup=lambda _:dict(token="ref-X3")
        with patch.object(proof,"category",side_effect=lambda kind,r,s:r["category"]):
            outcomes.change(proof)
            with patch.dict(docs["data.json"]["smartObjects"][0]["properties"][0],systemValue=None), self.assertRaises(logic.Broken):
                outcomes.change(proof)
            audit=samples["policy-lowered"]["tables"]["Audit"]
            audit.append(dict(Cat="Other",Old=150,New=120,Why="ref-X3 review",By="owner"))
            for fault in ({"By":"PolicyAdmins"},{"By":"peer"},{"Why":"unrelated"},{"Old":151}):
                with patch.dict(audit[0],fault), self.assertRaises(logic.Broken):
                    outcomes.change(proof)
            proof.p.form("policy")["commandFlow"]["rules"].append({"steps":[{"inputs":{"By":"#owner"}}]})
            with self.assertRaises(logic.Broken):
                outcomes.change(proof)

    def test_no_credit_for_prebuilt_design_or_omission(self):
        result,_=checks.implementation({"brief.json":b'{"currency":"AED","width":54}'},"TRX")
        self.assertFalse(any(v["status"]=="pass" for v in result.values()))
        self.assertEqual(len(result),25)
        empty=outcomes.application(None,{},"TRX")
        self.assertTrue(all(v["status"]=="unverified" for v in empty.values()))
        self.assertEqual(set(checks.charter()),set(result)|set(empty))

    def test_mapping_and_seed_errors_name_the_field_without_printing_data(self):
        docs=sample_data()
        docs["records.json"]["claim"].update(version="Revision")
        docs["seed.json"]={"TRX_Requests":[dict(About="First"),dict(Ticket=1,About=None,Other="do-not-print"),
                                          dict(About=["do-not-print"])]}
        errors="\n".join(validate.guard(docs,"TRX","data"))
        self.assertIn("records.json/claim/version refers to undeclared TRX_Requests.Revision",errors)
        for ptr in ("1/Ticket","1/About","1/Other","2/About"):
            self.assertIn("seed.json/TRX_Requests/"+ptr,errors)
        self.assertNotIn("do-not-print",errors)
        docs["seed.json"]["TRX_Requests"]=[dict(About="First")]
        del docs["records.json"]["claim"]["version"]
        self.assertFalse(any("seed.json/" in err or "records.json/" in err for err in validate.guard(docs,"TRX","data")))

    def test_scope_guards(self):
        for src in (b'{"Heading":"a","heading":"b"}',b'{"schemaVersion":1e999}',b'{"k2":{"host":"other"}}',
                    b'{"manifest":"../records.json"}',b'{"url":"https://example.test"}',b'{"replaceExisting":true}',
                    b'{"dataAccessManifest":"..\\\\data.json"}',b'{"scriptFile":"plugin.js"}',b'{"literal":true}'):
            self.assertTrue(validate.assemble({"data.json":src})[1],src)
        for code in ("CPR","LON","RQB","AUX","..","ABCDE","xace"):
            with self.assertRaises(ValueError):
                work.code_for(code)
        for name in ("bad.ps1","../data.json","NUL.json","x:y","file.exe"):
            self.assertFalse(work.output_file(name))

    def test_required_save_inputs(self):
        fields={"Key":{"type":"AutoNumber","key":True},"Title":{"type":"Text","required":True}}
        req=lambda method,values:list(validate.required_inputs(fields,method,values))
        self.assertEqual(req("Create",{"Title":"#Test"}),[])
        self.assertEqual(req("Save",{"Key":"key"}),["Title"])
        self.assertEqual(req("Create",{"Title":"#"}),["Title"])
        self.assertEqual(req("Delete",{}),["Key"])
        self.assertEqual(req("Load",{"Key":"field"}),[])

    def test_view_types_are_validated_by_forms_with_explicit_editable_list_reads(self):
        docs=sample_data()
        view=dict(name="TRX.Items",smartObject="TRX_Requests",properties=["Ticket"],type="content")
        docs["forms.json"]={"application":{"views":[view],"forms":[{"name":"TRX.Entry"}]}}
        def issues():
            return [x for x in validate.guard(docs,"TRX","forms") if "defaultListMethod" in x or "capture or list" in x]
        self.assertEqual(issues(),[])
        view["type"]="capture-list"
        self.assertIn("TRX.Items",issues()[0])
        view["defaultListMethod"]="GetList"
        self.assertEqual(issues(),[])

    def test_smartbox_draft_id_comes_from_the_create_result(self):
        docs=sample_data()
        create=dict(method="Create",view="Details",inputs={"About":"title","Centre":"centre"},outputs={"Ticket":"saved"})
        save=dict(source="new",required=["title"],guidance="Enter title",steps=[create])
        submit=dict(source="send",start=True,required=["saved"])
        load=dict(source="list",steps=[dict(method="Load",view="Details",outputs={"Ticket":"saved"})])
        flow=dict(smartBox=True,rules=[save,load,submit],outputs={"LaunchTicket":"saved"})
        panel=dict(name="Details",smartObject="TRX_Requests",commandPanel={"rows":[{"cells":[{"name":"title"},{"name":"centre"}]}]},
                   hiddenVariables=[dict(name="saved")])
        page=dict(name="Entry",views=["Details"],commandFlow=flow)
        docs["forms.json"]=dict(application=dict(views=[panel],forms=[page]))
        docs["ui.json"]=dict(entry=dict(form="Entry",create="new",submit="send",purpose="title",costCentre="centre"))
        p=logic.Project(docs,"TRX")
        self.assertEqual(p.draft_control(),"saved")
        checks.entry(p)
        submit["required"]=[]
        with self.assertRaises(logic.Broken):
            checks.entry(p)
        submit["required"]=["saved"]
        page["hiddenVariables"]=panel.pop("hiddenVariables")
        with self.assertRaises(logic.Broken):
            checks.entry(p)

    def staged_docs(self):
        docs=sample_data()
        docs["records.json"]["line"]=dict(object="TRX_Lines",id="Key",claim="Parent",date="Day",category="Kind",
                                          description="What",amount="Cost",receipt="Proof")
        docs["data.json"]["smartObjects"].append(dict(systemName="TRX_Lines",properties=[
            dict(name="Key",type="AutoNumber",key=True),dict(name="Parent",type="Number"),dict(name="Day",type="Date"),
            dict(name="Kind",type="Text"),dict(name="What",type="Text",displayName="Item"),dict(name="Cost",type="Decimal"),
            dict(name="Proof",type="File")]))
        rules=[dict(property=n,required=True) for n in ("Day","Kind","What","Cost")]
        lines=dict(name="Lines",type="capture-list",smartObject="TRX_Lines",options=["editable","toolbar"],
                   methods=["Create","Save","Delete"],defaultListMethod="GetList",hiddenProperties=["Parent"],
                   propertyLabels={"Cost":"Amount (AED)"},properties=["Key","Parent","Day","Kind","What","Cost","Proof"],
                   validations=rules+[dict(property="Proof",required=True,allowedTypes="txt,pdf",maxFileKiB=512)])
        header={"About":"title","Centre":"centre"}
        create=dict(method="Create",view="Details",inputs=header,outputs={"Ticket":"saved"},transfers={"isNew":"#false"})
        update=dict(method="Save",view="Details",inputs=dict(header,Ticket="saved"))
        def step(method,key="saved"):
            return dict(method=method,view="Lines",inputs={"Parent":key})
        def rule(source,*steps,**extra):
            return dict(source=source,required=["title"],guidance="Enter title",steps=json.loads(json.dumps(steps)),**extra)
        load=dict(method="Load",view="Details",inputs={"Ticket":"@Ticket"},outputs={"Ticket":"saved"})
        flow=dict(smartBox=True,outputs={"LaunchTicket":"saved"},rules=[
            dict(source="Init",steps=[step("LoadLines","#0")]),dict(source="list",steps=[load,step("LoadLines")]),
            rule("new",create,step("SaveLines")),rule("keep",update,step("SaveLines")),
            rule("send",update,step("SaveLines"),start=True),rule("sendNew",create,step("SaveLines"),start=True)])
        flow["rules"][4]["required"]=["saved","title"]
        panel=dict(name="Details",smartObject="TRX_Requests",commandPanel={"rows":[{"cells":[{"name":"title"},{"name":"centre"}]}]},
                   hiddenVariables=[dict(name="saved"),dict(name="isNew")])
        docs["forms.json"]=dict(application=dict(views=[panel,lines],
            forms=[dict(name="Entry",views=["Details","Lines"],commandFlow=flow)]))
        docs["ui.json"]=dict(home=dict(form="Entry"),entry=dict(form="Entry",create="new",save="keep",submit="send",submitNew="sendNew",
            purpose="title",costCentre="centre",lines="Lines"))
        return docs,lines,flow["rules"]

    def test_staged_lines_score_without_a_line_panel(self):
        docs,lines,rules=self.staged_docs()
        p=logic.Project(docs,"TRX")
        for check in (checks.entry,checks.crud,checks.receipt):
            check(p)
        self.assertEqual(p.captions("line",p.staged_view())["amount"],"Amount (AED)")
        self.assertEqual(p.captions("line",p.staged_view())["description"],"Item")
        def refused(check,change,words):
            other,view,actions=self.staged_docs()
            change(view,actions)
            with self.assertRaisesRegex(logic.Broken,words):
                check(logic.Project(other,"TRX"))
        for i in (2,3,4,5):
            refused(checks.crud,lambda v,r:r[i]["steps"].pop(1),"unsaved rows are lost")
            refused(checks.crud,lambda v,r:r[i]["steps"].reverse(),"header before its lines")
            refused(checks.crud,lambda v,r:r[i]["steps"][1].update(inputs={"Parent":"title"}),"current draft key")
        refused(checks.crud,lambda v,r:r[1]["steps"].pop(1),"must reload its lines")
        refused(checks.crud,lambda v,r:r[5].pop("start"),"must start the workflow")
        refused(checks.crud,lambda v,r:v["validations"].pop(3),"amount")
        refused(checks.crud,lambda v,r:v.update(readOnlyProperties=["Kind"]),"category")
        refused(checks.receipt,lambda v,r:v["validations"][-1].pop("maxFileKiB"),"receipt column")
        refused(checks.receipt,lambda v,r:v["validations"][-1].update(required=False),"receipt column")
        refused(checks.entry,lambda v,r:r[4].update(required=["title"]),"launch control")

    def test_staged_journey_adds_lines_before_the_header_and_keeps_the_same_evidence(self):
        docs,_,_=self.staged_docs()
        test=self
        class Screen:
            """Stand in for the browser and SmartBox. Rows are stored only on a Form save."""
            def __init__(self):
                self.calls,self.headers,self.saved,self.staged,self.fields,self.current=[],[],[],[],{},None
            def __call__(self,op,**q):
                self.calls.append((op,q.get("key")))
                if op=="open":
                    if q["page"]=="home":
                        self.staged=[]
                        self.current=None
                    return {}
                if op=="fill":
                    self.fields=dict(q["values"])
                if op=="select":
                    self.current=1
                if op=="visible":
                    return True
                if op=="compare":
                    return {k:True for k in q["values"]}
                if op=="texts":
                    return {"seen":[],"money":[True]}
                if op=="rowAdd":
                    test.assertEqual(set(q["values"]),{"Day","Kind","Item","Amount (AED)"})
                    test.assertEqual((q["receipt"],q["match"]),("Proof",q["values"]["Item"]))
                    self.staged.append(dict(What=q["match"],Cost=q["values"]["Amount (AED)"]))
                    return dict(refused=True if q["blank"] else None,file=dict(name="r.txt",bytes=1,sha256="0"))
                if op=="rowEdit":
                    next(r for r in self.staged if r["What"]==q["match"])["Cost"]=q["values"]["Amount (AED)"]
                if op=="rowRemove":
                    self.staged=[r for r in self.staged if r["What"]!=q["match"]]
                if op=="click" and q["key"] in ("create","save","submit","submitNew"):
                    if not self.fields.get("purpose"):
                        return dict(message=True,error=False)
                    if q["key"] in ("create","submitNew"):
                        self.headers.append(dict(Ticket=len(self.headers)+1,About=self.fields["purpose"],Centre=self.fields["costCentre"]))
                        self.current=len(self.headers)
                    self.saved=[r for r in self.saved if r["Parent"]!=self.current]+[
                        dict(r,Parent=self.current,Key=i) for i,r in enumerate(self.staged,1)]
                    return dict(message=False,error=False)
        class Trip(journey.Journey):
            def __init__(self,screen):
                self.p=logic.Project(docs,"TRX")
                self.ui,self.b,self.code=docs["ui.json"],screen,"TRX"
                self.staged=self.p.staged_view()
                self.heads=self.p.captions("line",self.staged)
                self.sent,self.ref,self.events,self.samples=set(),{},{},{}
                self.scenario=journey.examples("TRX")
                self.claims,self.token,self.extensions=self.scenario["claims"],self.scenario["token"],"txt"
            def rows(self,kind,state=None):
                source=state or dict(claim=list(self.b.headers),line=list(self.b.saved))
                return [self.p.unpack(kind,r) for r in source[kind]]
            def sample(self,name,ready=None,**_):
                state=dict(claim=list(self.b.headers),line=[dict(r) for r in self.b.saved])
                self.samples[name]=state
                return state
            def record(self,event,**data):
                self.events[event]=data
            def screenshot(self,name):
                pass
            def work(self,*args):
                pass
        trip=Trip(Screen())
        trip.ref["overall"]=trip.create("overall")
        trip.exercise_lines("overall")
        for name in ("invalid-header","invalid-receipt","overall-draft","overall-add-0","overall-edit","overall-add-spare",
                     "overall-remove","overall-add-1"):
            self.assertIn(name,trip.samples)
        self.assertEqual([len(trip.samples["overall-"+n]["line"]) for n in ("draft","add-0","edit","add-spare","remove","add-1")],[0,1,1,2,1,2])
        self.assertFalse(trip.samples["invalid-header"]["claim"])
        self.assertTrue({"reopen","invalid-receipt","file-overall-0","file-overall-1","total"}<=set(trip.events))
        for key,first in (("split","create"),("below","submitNew")):
            at=len(trip.b.calls)
            trip.ref[key]=trip.create(key)
            trip.exercise_lines(key)
            trip.submit(key)
            calls=trip.b.calls[at:]
            clicks=[k for op,k in calls if op=="click"]
            self.assertEqual(clicks,["create","submit"] if first=="create" else ["submitNew"])
            self.assertEqual(sum(op=="rowAdd" for op,_ in calls),len(trip.claims[key]["lines"]))
            self.assertLess(max(i for i,c in enumerate(calls) if c[0]=="rowAdd"),calls.index(("click",first)))
            self.assertEqual(len(trip.saved_lines(trip.ref[key])),len(trip.claims[key]["lines"]))

    def test_synthetic_draft_populates_only_declared_input_values(self):
        docs=sample_data()
        docs["records.json"]["claim"].update(state="Phase",reference="Ref",origin="Sender",version="Revision")
        docs["data.json"]["smartObjects"][0]["properties"].extend(
            dict(name=name,type=kind) for name,kind in (("Phase","Text"),("Ref","Text"),
            ("Sender","Text"),("Revision","Number"),("Decision","Text")))
        docs["records.json"]["line"]=dict(object="TRX_Lines",id="Key",category="Label",receiptNumber="FileRef")
        docs["data.json"]["smartObjects"].append(dict(systemName="TRX_Lines",properties=[
            dict(name="Key",type="AutoNumber",key=True),dict(name="Label",type="Text"),dict(name="FileRef",type="Text")]))
        docs["seed.json"]={}
        docs["workflow.json"]=dict(workflow=dict(smartBoxFlow=dict(start="end",steps=[])))
        e=logic.Exercise(logic.Project(docs,"TRX"),[("Meals",60)])
        header=e.tables["TRX_Requests"][0]
        self.assertEqual((header["Phase"],header["Ref"],header["Sender"],header["Revision"]),
                         ("Draft","731",logic.ORIGIN,1))
        self.assertNotIn("Decision",header)
        self.assertEqual(e.tables["TRX_Lines"],[dict(Key=501,Label="Meals",FileRef="501")])

    def test_workflow_gate_uses_persisted_create_and_submit_fields(self):
        docs=sample_data()
        docs["records.json"]["claim"]["state"]="Phase"
        docs["data.json"]["smartObjects"][0]["properties"].append(dict(name="Phase",type="Text"))
        docs["records.json"]["line"]=dict(object="TRX_Lines",id="Key",category="Label")
        docs["data.json"]["smartObjects"].append(dict(systemName="TRX_Lines",properties=[
            dict(name="Key",type="AutoNumber",key=True),dict(name="Label",type="Text")]))
        docs["seed.json"]={}
        docs["workflow.json"]=dict(workflow=dict(smartBoxFlow=dict(start="read",steps=[
            dict(id="read",call="TRX_Requests.Load",inputs={"Ticket":"LaunchRef"},
                 outputs={"Phase":"stage"},next="gate"),
            dict(id="gate",when="stage",equals="Ready",yes="assign",no="end"),
            dict(id="assign",task={"assignees":["$role:TRX.Managers"]})])))
        insert=dict(view="Panel",method="Create",inputs={"About":"purpose","Centre":"centre"},
                    outputs={"Ticket":"returned"})
        save=dict(view="Panel",method="Save",inputs={"Ticket":"returned","About":"purpose"})
        rules=[dict(source="create",steps=[insert]),dict(source="submit",start=True,steps=[save])]
        form=dict(name="Request",views=["Panel"],commandFlow=dict(rules=rules,outputs={"LaunchTicket":"returned"}))
        panel=dict(name="Panel",smartObject="TRX_Requests")
        docs["forms.json"]=dict(application=dict(forms=[form],views=[panel]))
        docs["ui.json"]=dict(entry=dict(form="Request",create="create",submit="submit",
                                         purpose="purpose",costCentre="centre"))
        def exercise():
            return checks.sent(logic.Project(docs,"TRX"),[])
        # Merely indexing Phase must not populate it. A failure identifies its source.
        with self.assertRaisesRegex(logic.Broken,r"gate.*TRX_Requests\.Load returned no Phase for stage"):
            exercise()
        insert["inputs"]["Phase"]="#Ready"
        self.assertEqual(exercise().read("claim")[0]["state"],"Ready")
        insert["inputs"]["Phase"]="#Draft"
        save["inputs"]["Phase"]="#Ready"
        self.assertEqual(exercise().read("claim")[0]["purpose"],"Training")
        save["inputs"]["Phase"]="stateValue"
        panel["hiddenVariables"]=[dict(name="stateValue",defaultValue="Ready")]
        self.assertEqual(exercise().read("claim")[0]["state"],"Ready")
        save["inputs"]["Ticket"]="#731"
        with self.assertRaisesRegex(logic.Broken,"saved draft key"):
            exercise()

    def test_finance_deadline_follows_the_actual_transition(self):
        class Timeline:
            def __init__(self,fixed=False):
                self.today=logic.TODAY
                self.due=logic.weekday(3,self.today)
                self.fixed=fixed
            def read(self,kind):
                return [{"due":self.due}]
            def until_task(self,action):
                self.due=logic.weekday(2,logic.TODAY if self.fixed else self.today)
                return "Finance"
        with patch.object(checks,"sent",side_effect=lambda *args:Timeline()):
            checks.deadlines(None)
        with patch.object(checks,"sent",side_effect=lambda *args:Timeline(True)):
            with self.assertRaisesRegex(logic.Broken,"assignment on 2025-02-04"):
                checks.deadlines(None)
        table={"Item":{"type":"Number"}}
        q={"columns":{"Due":"WORKDAY(2)","Now":"GETDATE()","Start":"DATEADD(month,-6,GETDATE())"},"parameters":{}}
        self.assertEqual(logic.evaluate(q,table,[{"Item":1}],{},today=logic.date(2024,8,31)),
                         [{"Due":"2024-09-03","Now":"2024-08-31","Start":"2024-02-29"}])
        for n in (0,31):
            with self.assertRaises(logic.Broken):
                logic.weekday(n)

    def test_query_arithmetic_and_isolation(self):
        table={"Price":{"type":"Decimal"}}
        q=dict(name="TRX_Totals",columns={"Due":"WORKDAY(3)","Gate":"CASE WHEN SUM([Price])>=@Amount THEN 1 ELSE 0 END"},
               parameters={"Amount":"Decimal"})
        rows=logic.evaluate(q,table,[{"Price":60},{"Price":60}],{"Amount":"120"})
        self.assertEqual(rows,[{"Due":"2025-02-05","Gate":1}])
        q["columns"]["Gate"]="CASE WHEN MAX([Price])>=@Amount THEN 1 ELSE 0 END"
        self.assertEqual(logic.evaluate(q,table,[{"Price":60},{"Price":60}],{"Amount":"120"})[0]["Gate"],0)
        empty=dict(name="TRX_Empty",parameters={},columns={"Total":"COALESCE(SUM([Price]),0)"})
        self.assertEqual(logic.evaluate(empty,table,[],{}),[{"Total":0}])
        self.assertEqual(logic.evaluate(dict(empty,groupBy=["Price"]),table,[],{}),[])
        flags={"Current":{"type":"YesNo"},"Revision":{"type":"Number"}}
        flags_query=dict(name="TRX_Versions",parameters={},where="[Current]=1",
                         columns={"Label":"[Current]","N":"[Revision]"})
        versions=[dict(Current="false",Revision=1),dict(Current="true",Revision=2)]
        self.assertEqual(logic.evaluate(flags_query,flags,versions,{}),[dict(Label="true",N=2)])
        flags_query["where"]="[Current]=0"
        self.assertEqual(logic.evaluate(flags_query,flags,versions,{}),[dict(Label="false",N=1)])
        with self.assertRaises(logic.Broken):
            logic.evaluate(flags_query,flags,[dict(Current="wrong",Revision=1)],{})
        q["columns"]["Gate"]="(SELECT * FROM sqlite_master)"
        with self.assertRaises(logic.Broken):
            logic.evaluate(q,table,[],{"Amount":"120"})

    def test_absent_category_does_not_trigger_always_finance(self):
        table={"Kind":{"type":"Number"},"Amount":{"type":"Money"}}
        query=dict(name="TRX_Limit",parameters=dict(CategoryKey="Number",Limit="Decimal"),
                   where="[Kind]=@CategoryKey",columns={
                       "Total":"COALESCE(SUM([Amount]),0)",
                       "Needs":"CASE WHEN COUNT(*)>0 AND SUM([Amount])>=@Limit THEN 1 ELSE 0 END"})
        lines=[dict(Kind=11,Amount=60),dict(Kind=11,Amount=60),dict(Kind=13,Amount=1)]
        for key,limit,total,route in [(10,0,0,0),(11,150,120,0),(11,120,120,1),(13,0,1,1)]:
            params=dict(CategoryKey=key,Limit=limit)
            self.assertEqual(logic.evaluate(query,table,lines,params),[dict(Total=total,Needs=route)])
        grouped=dict(query,groupBy=["Kind"])
        self.assertEqual(logic.evaluate(grouped,table,lines,dict(CategoryKey=10,Limit=0)),[])

    def test_retry_notice_depends_on_the_last_saved_files(self):
        msg=["workflow.json automatic cycle needs a finite source in queries.json"]
        self.assertIn("out/views.part1.json",work.task_prompt("TRX","forms",msg,first_attempt=True))
        self.assertNotIn("out/views.part1.json",work.task_prompt("TRX","forms",msg))
        self.assertNotIn("out/views.part1.json",work.task_prompt("TRX","data",lookup=True))
        run=dict(code="TRX",schemaLookup=True)
        with tempfile.TemporaryDirectory() as d:
            base=Path(d)
            last=base/"2-workflow-2"/"receipt.json"
            last.parent.mkdir()
            self.assertNotIn("No files in out/ changed",author.turn_prompt(base,run,"workflow",2,msg))
            work.write(last,dict(prior={"f":"same"},source={"f":"same"},status="invalid"))
            prompt=author.turn_prompt(base,run,"workflow",3,msg)
            self.assertIn("No files in out/ changed",prompt)
            self.assertIn("out/queries.json, out/workflow.json",prompt)
            self.assertEqual(msg,json.loads(prompt.splitlines()[-1]))
            last.unlink()
            work.write(last,dict(prior={"f":"same"},source={"f":"new"},status="invalid"))
            self.assertNotIn("No files in out/ changed",author.turn_prompt(base,run,"workflow",3,msg))

    def test_loop_termination(self):
        steps={"work":{"id":"work","call":"TRX_Next.List","inputs":{"After":"Current"},"outputs":{"Key":"Current"},"next":"check"},
               "check":{"id":"check","when":"Current","equals":"0","yes":"end","no":"work"}}
        objects={"TRX_Items":{"properties":[{"name":"ID","type":"AutoNumber"}]}}
        q={"TRX_Next":{"source":"TRX_Items","columns":{"Key":"COALESCE(MIN([ID]),0)"},"where":"[ID] > @After"}}
        group,edges=next(safety.automatic_components(steps))
        self.assertTrue(safety.bounded(group,edges,steps,q,objects))
        for alternate in ("(@After < [ID])","[ID] > @After","([ID]>@After) AND [ID]>0"):
            q["TRX_Next"]["where"]=alternate
            self.assertTrue(safety.bounded(group,edges,steps,q,objects))
        for invalid in ("[ID]>=@After","[ID]>@After OR 1=1","[ID]>@After+1"):
            q["TRX_Next"]["where"]=invalid
            self.assertFalse(safety.bounded(group,edges,steps,q,objects))
        steps["check"]={"id":"check","task":{"name":"TRX.Check"},"routes":{"Query":"work"}}
        self.assertFalse(list(safety.automatic_components(steps)))

    def test_loop_can_update_only_the_current_automatic_key(self):
        steps={"next":{"call":"TRX_Next.List","inputs":{"After":"Current"},"outputs":{"Key":"Current"},"next":"test"},
               "test":{"when":"Current","equals":"0","yes":"end","no":"load"},
               "load":{"call":"TRX_Items.Load","inputs":{"ID":"Current"},"outputs":{"Name":"Title"},"next":"save"},
               "save":{"call":"TRX_Items.Save","inputs":{"ID":"Current","Name":"Title","Flag":"#1"},"next":"next"}}
        props=[dict(name="ID",type="AutoNumber",key=True),dict(name="Name",type="Text"),dict(name="Flag",type="Number")]
        objects={"TRX_Items":{"properties":props}}
        query={"TRX_Next":{"source":"TRX_Items","columns":{"Key":"COALESCE(MIN([ID]),0)"},
                           "where":"[Team]=@Team AND [ID] > @After"}}
        def allowed():
            group,edges=next(safety.automatic_components(steps))
            return safety.bounded(group,edges,steps,query,objects)
        self.assertTrue(allowed())
        for key,changes in (("save",{"call":"TRX_Items.Create"}),("save",{"call":"trx_items.Create"}),
                            ("save",{"inputs":{"ID":"#5"}}),("save",{"inputs":{"Name":"Title"}}),
                            ("save",{"inputs":{"ID":"Other"}}),("save",{"outputs":{"Flag":"current"}}),
                            ("next",{"outputs":{"Key":"Current","Unused":"current"}}),
                            ("load",{"outputs":{"Name":"Current"}}),("test",{"equals":"1"})):
            old=steps[key]
            steps[key]=dict(old,**changes)
            self.assertFalse(allowed(),(key,changes))
            steps[key]=old
        props[0]["key"]=False
        self.assertFalse(allowed())
        props[0]["key"]=True
        props[2]["key"]=True
        self.assertFalse(allowed())
        props[2]["key"]=False
        props[0]["type"]="Number"
        self.assertFalse(allowed())
        props[0]["type"]="AutoNumber"
        steps["next"]["next"]="save"
        steps["save"]["next"]="test"
        steps["load"]["next"]="next"
        self.assertFalse(allowed())

    def test_fragments_are_not_business_logic(self):
        docs={"forms.json":{"application":{"forms":[],"views":[]}},
              "forms.part2.json":[{"name":"TRX.Second"}],"forms.part1.json":[{"name":"TRX.First"}]}
        out,errors=validate.assemble(source(docs))
        self.assertFalse(errors)
        self.assertEqual(out["forms.json"]["application"]["forms"],[{"name":"TRX.First"},{"name":"TRX.Second"}])
        self.assertFalse(out["forms.json"]["application"]["views"])

    def test_reconciliation_checks_content(self):
        cfg=dict(currency="AED",width=54,approvedState="Approved",paymentDays=[10,25],vatPercent="20",
                 taxMode="inclusive",rounding="perLine",idempotency=["claim","process","version"])
        fields=["claim","costCentre","amount","currency","net","vat","due"]
        cfg["credit"]={str(i):x for i,x in enumerate(["#31",*fields],1)}
        cfg["debit"]={str(i):x for i,x in enumerate(["#40",*fields,"description","category"],1)}
        result=lambda:checks.implementation(source({"accounting.json":cfg}),"TRX")[0]
        self.assertTrue(all(result()["E"+str(i)]["status"]=="pass" for i in (2,3,4,5)))
        # The adapter can use local state labels. Eligibility is exercised against the real
        # graph in E1 rather than hardcoding a universal English status for all five checks.
        cfg.update(approvedState="Cleared",idempotency=["process","version"])
        self.assertTrue(all(result()["E"+str(i)]["status"]=="pass" for i in (2,3,4,5)))
        cfg["debit"]["1"]="#31"
        self.assertEqual(result()["E2"]["status"],"broken")
        self.assertEqual(result()["E3"]["status"],"pass")
        cfg["debit"]["1"]="#40"
        for field,value,check in (("currency","USD","E2"),("vatPercent","17","E3"),("paymentDays",[11,26],"E4"),
                                  ("idempotency",["version"],"E5")):
            original=cfg[field];cfg[field]=value
            accounts.validate_config(cfg)
            self.assertEqual(result()[check]["status"],"broken")
            cfg[field]=original
        for key in (["reference","process"],["claim","claim"],[{}],None):
            cfg["idempotency"]=key
            with self.assertRaisesRegex(ValueError,"accounting.json idempotency"):
                accounts.validate_config(cfg)
            with self.assertRaises(ValueError):
                checks.accounting_sample(cfg,publishable=True)
            r=result()
            self.assertEqual(r["E5"]["status"],"broken")
            self.assertTrue(all(r[k]["status"]=="pass" for k in ("E2","E3","E4")))

    def test_cached_and_reasoning_tokens_are_subsets(self):
        usage=clients.usage({"input":11,"output":8,"reasoning":7,"cache":{"read":30,"write":1}})
        self.assertEqual(usage["input_tokens"],42)
        self.assertEqual(usage["output_tokens"],15)
        self.assertEqual(usage["total_tokens"],57)
        metrics=measure.aggregate([measure.task("model","data",2,"invalid",usage=usage),
            measure.task("model","data",4,"passed",usage={})],origin="test")
        self.assertEqual(metrics["modelRetries"],1)
        self.assertEqual(metrics["observed"]["total_tokens"],57)
        self.assertIsNone(metrics["usage"]["total_tokens"])
        with self.assertRaises(ValueError):
            measure.tokens({"input_tokens":2,"cached_input_tokens":3},strict=True)


if __name__=="__main__":
    unittest.main()
