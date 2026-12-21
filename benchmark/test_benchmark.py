"""Offline. The optional K2_BENCH_REVIEW variable points to an existing private review.json."""
import copy
import csv
import json
import os
from pathlib import Path
import subprocess
import sys
import tempfile
import unittest
from unittest.mock import patch

from agent import create_packet, validate_packet, extract, command, parse_answer, save
from evidence import Broken, Evidence, bytes_of, digest, read, safe_name, strict_json
from rubric import assess, chart_evidence, CHECKS, GROUPS, VERSION, packages, simulations
from bridge import card, inventory
from scoring import Baselines, compare, review, read_card, summarize, source_id, validate
from report import write_report
from k2bench import site
from measure import aggregate, task, tokens


def fake(model="fixture"):
    rows = [dict(id=key, group=group, title=title, critical=critical, status="pass",
                 reason="Verified", evidence=[]) for key, group, title, critical, test in CHECKS]
    return summarize(dict(schema=1, rubric=VERSION, gradingId=source_id(),
                          metadata=dict(model=model, code="TST", provider="no-provider", mode="fixture"),
                          validation=dict(status="passed"), issues=[], checks=rows))


class Public(unittest.TestCase):
    def setUp(self):
        tmp = tempfile.TemporaryDirectory(prefix="k2bench-test-")
        self.addCleanup(tmp.cleanup)
        self.home = Path(tmp.name)

    def test_chart_routes_by_view_and_control(self):
        class Proof:
            code = "TST"

            def manifest(self, wave):
                return app

            def event(self, wave, label):
                if label not in events:
                    raise Broken(label)
                return events[label]

        home = dict(name="TST.Home", views=["Records"], connections=[])
        app = dict(forms=[home], views=[dict(name="Records", type="list", defaultListMethod="Read",
                                              properties=["Region", "Channel"])])
        events = {}
        for field in ("Region", "Channel"):
            chart = dict(name="chart", categoryProperty=field)
            app["views"].append(dict(name=field, charts=[chart]))
            home["views"].append(field)
            home["connections"].append(dict(event="ChartClick", source=field, chart="chart",
                                             actions=[dict(view="Records", method="Read", filterParameter=field + "In")]))
            key = field + "/chart"
            for method in ("native chart", "keyboard"):
                label = method + " filtered authorized records for " + key
                events[label] = dict(chart=key, field=field, count=2)
        proof = Proof()
        chart_evidence(proof, "native", {"Region", "Channel"})
        events[label]["count"] = 1
        with self.assertRaisesRegex(Broken, "Channel"):
            chart_evidence(proof, "native", {"Region"})
        del events[label]
        with self.assertRaisesRegex(Broken, "Channel"):
            chart_evidence(proof, "native", {"Region"})
        home["connections"].pop()
        with self.assertRaisesRegex(Broken, "Channel"):
            chart_evidence(proof, "native", {"Region"})
        chart["informationOnlyReason"] = "Historical trend only"
        chart_evidence(proof, "native", {"Region"})
        with self.assertRaisesRegex(Broken, "Channel"):
            chart_evidence(proof, "native", {"Region", "Channel"})

    def test_unique_and_equal(self):
        c = fake()
        self.assertEqual((c["percent"], len(CHECKS), len(GROUPS)), (100, 50, 10))
        self.assertTrue(all(n == 5 for n in c["groupSizes"].values()))
        for position in range(len(CHECKS)):
            z = copy.deepcopy(c)
            z["checks"][position]["status"] = "unverified"
            self.assertEqual(summarize(z)["percent"], 98)
            self.assertEqual(z["verdict"], "Incomplete evidence")
            z["checks"][position]["status"] = "broken"
            self.assertEqual(summarize(z)["percent"], 98)
            if z["checks"][position]["critical"]:
                self.assertEqual(z["verdict"], "Critical failure")

    def test_baselines(self):
        store = Baselines(self.home)
        a = fake()
        b = review(a, {"I2": "The caption wraps over the axis."}, "reviewer-A")
        self.assertEqual(a["percent"], 100)
        self.assertEqual(b["percent"], 98)
        self.assertEqual(compare(a,b)["changes"], {"I2": "Fixed"})
        self.assertEqual(compare(b,a)["changes"], {"I2": "Regression"})
        self.assertIsNone(store.active())
        store.set("A", b, "Initial reference")
        store.set("B", a, "Reviewed update")
        self.assertEqual(store.active()["card"]["percent"], 100)
        self.assertEqual(store.select("A")["card"]["percent"], 98)
        self.assertEqual(store.list(), ["A", "B"])
        with self.assertRaises(FileExistsError):
            store.set("A", a, "Do not replace old baselines")
        with self.assertRaises(ValueError):
            store.set("../other", a, "outside")
        with self.assertRaises(ValueError):
            review(b, {"I2": "Pass"}, "other")
        with self.assertRaises(ValueError):
            review(a, {"X0": "wrong identifier"}, "other")
        edited = copy.deepcopy(b)
        edited["checks"][0]["status"] = "unverified"
        summarize(edited)
        self.assertEqual(compare(edited,b)["changes"], {"A1": "Evidence lost"})
        self.assertEqual(compare(b,edited)["changes"], {"A1": "Now verified"})
        edited["gradingId"] = "new rubric"
        summarize(edited)
        self.assertFalse(compare(a, edited)["comparable"])
        with self.assertRaises(ValueError):
            store.set("new", edited, "unverified")
        a["percent"] = 44
        with self.assertRaises(ValueError):
            validate(a)

    def test_file_exports_and_sanitization(self):
        a = fake("=SUM(1,2)</script><script>alert(1)</script>")
        b = review(a, {"G2": "Operator retained an open task."}, "reviewer-A")
        base = Baselines(self.home).set("current", a, "Test only")
        dest = self.home/"report"
        write_report(dest, [a, b], base)
        html = (dest/"Scorecard.html").read_text(encoding="utf-8")
        self.assertNotIn("<script>alert", html)
        self.assertIn("Regression", html)
        with (dest/"Checks.csv").open(encoding="utf-8-sig", newline="") as f:
            data = list(csv.reader(f))
            self.assertEqual(len(data), 101)
            self.assertTrue(data[1][1].startswith("'="))
        self.assertEqual(read_card(dest/"02-TST.json")["percent"], 98)
        self.assertEqual(read(dest/"comparison.json")["results"][1]["delta"], -2)
        with self.assertRaises(FileExistsError):
            write_report(dest, [b])
        with self.assertRaises(ValueError):
            write_report(self.home/"empty", [])

    def test_packet(self):
        source = Path(__file__).resolve().parents[1]/"skills"
        p = self.home/"packet"
        a = create_packet(p,source,"TST")
        b = create_packet(self.home/"next",source,"TSA")
        self.assertEqual((a["protocol"],a["context"],a["prompt"]),(b["protocol"],b["context"],b["prompt"]))
        self.assertNotEqual(a["request"],b["request"])
        validate_packet(p,a)
        self.assertFalse(list(p.rglob("*.ps1")))
        self.assertFalse(list(p.rglob("*.py")))
        self.assertEqual(len(inventory(p)),3)
        (p/"request.md").write_text("other")
        with self.assertRaises(ValueError):
            validate_packet(p,a)

    def test_only_one_data_answer(self):
        good = dict(pattern="investigation",shortCode="TST",synthetic=True,exampleCase={"description":"Test data."})
        raw = json.dumps(good).encode()
        self.assertEqual(parse_answer(raw,"TST"),good)
        self.assertEqual(parse_answer(b"\x60\x60\x60json\n"+raw+b"\n\x60\x60\x60","TST"),good)
        for bad in (raw+raw, b"notes"+raw, b'{"a":1,"A":2}', b"[1]", b'{"k":NaN}',b'{"k":Infinity}',
                    raw.replace(b"TST",b"XYZ"), raw.replace(b"true",b"false"),raw.replace(b"description",b"password"),
                    raw.replace(b"description",b"script"),raw.replace(b"Test data.",b"https://example.invalid"),
                    raw*500, raw.replace(b"Test data.", b"<hello>")):
            with self.assertRaises(ValueError):
                parse_answer(bad, "TST")
        with self.assertRaises(ValueError):
            strict_json('{"Word":1,"word":2}')
        for bad in ("HQSL","CARE","../x","abc","TST/","CON","HBQI","TST$"):
            with self.assertRaises(ValueError):
                site(bad)
        for bad in ("../output","//server/share","./dir","a/../b","a:b","c:\\file"):
            with self.assertRaises(ValueError):
                safe_name(bad)

    def test_cli_boundary(self):
        items = [
            {"type":"thread.started", "thread_id":"private"},
            {"type":"item.completed", "item":{"type":"command_execution","command":"private"}},
            {"type":"item.completed", "item":{"type":"agent_message","text":"answer"}},
            {"type":"turn.completed", "usage":{"input_tokens":33,"cached_input_tokens":23,"output_tokens":4}}]
        raw = "\n".join(map(json.dumps,items)).encode()
        answer,metrics=extract(raw)
        self.assertEqual(answer, "answer")
        self.assertEqual(metrics["tools"], {"command_execution":1})
        self.assertEqual(metrics["usage"]["input_tokens"], 33)
        self.assertNotIn("private", json.dumps(metrics))
        for stream in (raw+b'\n{"type":"turn.failed"}',raw+b"\n"+raw,b"garbled",b'{"type":"error"}'):
            self.assertIsNone(extract(stream)[0])
        with patch("agent.client", return_value=["codex"]):
            for provider in ("openai","lmstudio","ollama"):
                cmd=command(self.home,provider,"local/model:8b","medium")
                self.assertIn("read-only",cmd)
                self.assertNotIn("danger-full-access",cmd)
                self.assertIn("--no-subagents",cmd)
                self.assertEqual("--oss" in cmd,provider!="openai")
            with patch.dict(os.environ,CODEX_HOME=str(self.home)):
                (self.home/"config.toml").write_text('[model_providers.local]\nname="Local"\n')
                self.assertIn('model_provider="local"',command(self.home,"local","model",None))
                with self.assertRaises(ValueError):
                    command(self.home,"absent","model",None)
            with self.assertRaises(ValueError):
                command(self.home,"openai","--switch",None)

    def test_cli_baseline_and_comparison(self):
        import shutil
        root = Path(__file__).resolve().parent
        seeds = self.home/"trial"
        seeds.mkdir()
        good = fake()
        good["metadata"]["metrics"] = aggregate([
            task("model", "design", 1.2, "invalid", usage=tokens({"input_tokens": 300, "cached_input_tokens": 20, "output_tokens": 40})),
            task("model", "design", 2, usage=tokens({"input_tokens": 800, "cached_input_tokens": 400, "output_tokens": 100})),
            task("k2", "native.Test", 68.03)], origin="codex", wall=120.2)
        summarize(good)
        save(seeds/"score.json",good)
        args = [sys.executable, "-B", str(root/"k2bench.py"), "--home", str(self.home)]
        def bench(*params, expected=0):
            result = subprocess.run(args + [str(p) for p in params], capture_output=True, timeout=30)
            self.assertEqual(expected, result.returncode, result.stderr.decode(errors="replace"))
            return result.stdout
        before = bench("baseline","list")
        self.assertIn(b"No baseline selected",before)
        bench("baseline","set","one",seeds,"--note","Synthetic reference")
        bench("baseline","set","one",seeds,"--note","No overwrite",expected=1)
        save(self.home/"issue.json", {"G2":"The old task was still actionable."})
        report = self.home/"reviewed"
        bench("review",seeds,"--reviewer","qa","--defects",self.home/"issue.json","--out",report)
        self.assertEqual(read_card(report)["percent"],98)
        bench("baseline","set","two",report,"--note","Known issue")
        self.assertIn(b"* two",bench("baseline","list"))
        bench("baseline","use","one")
        self.assertIn(b"* one",bench("baseline","list"))
        output=self.home/"side-by-side"
        bench("compare",report,seeds,"--out",output)
        diff=read(output/"comparison.json")
        self.assertEqual(diff["results"][0]["changes"],{"G2":"Regression"})
        self.assertEqual(diff["results"][1]["delta"],0)
        if os.getenv("K2_BENCH_EDGE") == "1":
            subprocess.run([shutil.which("node") or "node",str(root/"test_scorecard.cjs"),str(output/"Scorecard.html")],
                           timeout=40,check=True)

    def test_capture_boundary(self):
        # Later files cannot add coverage. Altered files cannot substitute for original observations.
        save(self.home/"e.json",{"sample":"before"})
        snapshot=inventory(self.home)
        save(self.home/"late.json",{"sample":"late"})
        p=Evidence(self.home,captured=snapshot)
        self.assertEqual(p.obj("e.json")["sample"],"before")
        from evidence import Missing
        with self.assertRaises(Missing):
            p.obj("late.json")
        (self.home/"e.json").write_text('{"sample":"after"}',encoding="utf-8")
        with self.assertRaises(Broken):
            Evidence(self.home,captured=snapshot).obj("e.json")

    def test_mocked_cli_inference(self):
        from agent import ask
        cli = subprocess.CompletedProcess(["codex"],0,stdout=b"codex-cli 0.179.0\n",stderr=b"")
        valid = subprocess.CompletedProcess(["codex"],0,stdout=(
            b'{"type":"item.completed","item":{"type":"agent_message","text":"test"}}\n'
            b'{"type":"turn.completed","usage":{"input_tokens":123}}'),stderr=b"")
        (self.home/"request.md").write_text("fixture",encoding="utf-8")
        with patch("agent.client",return_value=["codex"]),patch("agent.subprocess.run",side_effect=[cli,valid]) as run:
            answer,record=ask(self.home,"openai","model-A")
            self.assertEqual(answer,"test")
            self.assertEqual(record["usage"]["input_tokens"],123)
            self.assertEqual(run.call_args.kwargs["input"],b"fixture")
            self.assertIs(run.call_args.kwargs["shell"],False)
        with patch("agent.client",return_value=["codex"]),patch("agent.subprocess.run",side_effect=[
                cli,subprocess.TimeoutExpired(["codex"],timeout=45)]):
            answer,record=ask(self.home,"openai","model-B",timeout=45)
            self.assertIsNone(answer)
            self.assertIn("time limit",record["issue"])

    def test_token_accounting(self):
        full = tokens(dict(input_tokens=470, cached_input_tokens=350, output_tokens=150, reasoning_output_tokens=60))
        self.assertEqual(full["total_tokens"], 620)
        self.assertEqual(full["uncached_input_tokens"], 120)
        self.assertNotIn("cached_input_tokens", tokens(dict(input_tokens=10, cached_input_tokens=11)))
        self.assertNotIn("total_tokens", tokens(dict(input_tokens=5)))
        self.assertEqual(tokens({"total_tokens": 49}),{"total_tokens": 49})
        self.assertEqual(tokens({"total_tokens": 49, "input_tokens": 0, "output_tokens": 0}),{"total_tokens": 49})
        self.assertEqual(tokens({"total_tokens": 500, "input_tokens": 25, "output_tokens": 26})["total_tokens"],51)
        with self.assertRaises(ValueError):
            tokens({"total_tokens": 500, "input_tokens": 25, "output_tokens": 26},strict=True)
        _, totals = extract(b'{"type":"turn.completed","usage":{"total_tokens":55}}')
        self.assertEqual(totals["usage"], {"total_tokens":55})
        self.assertEqual(tokens(dict(input_tokens=0, output_tokens=0, cached_input_tokens=0)), {})
        rows = [task("model", "brief", 2, "invalid", usage=full),
                task("model", "brief", 1.1, usage=tokens(dict(input_tokens=30, output_tokens=10))),
                task("k2", "native.Generate", 0.25)]
        m = aggregate(rows, origin="codex", wall=44)
        self.assertEqual((m["wallSeconds"], m["activeSeconds"], m["modelSeconds"], m["k2Seconds"]), (44, 3.35, 3.1, .25))
        self.assertEqual((m["modelAttempts"], m["failedAttempts"], m["retries"]), (2, 1, 1))
        self.assertEqual((m["usage"]["total_tokens"], m["usage"]["input_tokens"], m["usage"]["output_tokens"]), (660, 500, 160))
        self.assertIsNone(m["usage"]["cached_input_tokens"])
        self.assertEqual(m["observed"]["cached_input_tokens"], 350)
        rows.append(task("model", "next", 2, "timeout", usage={}))
        partial = aggregate(rows, origin="codex")
        self.assertIsNone(partial["usage"]["total_tokens"])
        self.assertEqual(partial["observed"]["total_tokens"], 660)
        self.assertEqual(partial["reported"]["total_tokens"], 2)
        self.assertEqual(partial["failedAttempts"], 2)
        unobserved = aggregate([], origin="unavailable")
        self.assertIsNone(unobserved["usage"]["total_tokens"])
        self.assertIsNone(unobserved["modelSeconds"])

    def test_provider_diagnostics(self):
        events = [
            dict(type="error",message="Reconnecting... 1/3 private"),
            dict(type="item.completed",item=dict(type="command_execution",exit_code=1,status="failed",command="private")),
            dict(type="item.completed",item=dict(type="mcp_tool_call",status="completed")),
            dict(type="item.completed",item=dict(type="agent_message",text="brief")),
            dict(type="turn.completed",usage=dict(input_tokens=20,cached_input_tokens=0,output_tokens=3))]
        message, stats = extract("\n".join(map(json.dumps,events)).encode())
        self.assertEqual((message,stats["toolFailures"],stats["reconnects"]),("brief",1,1))
        self.assertNotIn("private",json.dumps(stats))
        message, stats = extract(b'{"type":"error"}\n{"type":"turn.failed","usage":{"input_tokens":37,"output_tokens":2}}')
        self.assertIsNone(message)
        self.assertEqual(stats["failedEvents"], 2)
        self.assertEqual(stats["usage"]["input_tokens"], 37)

    def test_external_usage_and_exports(self):
        from measure import load_tasks
        def external(items):
            path = self.home/"metrics.json"
            path.write_text(json.dumps(dict(tasks=items)))
            return load_tasks(path)
        a = dict(task="design", status="failed", seconds=.75, usage={"input_tokens":48, "output_tokens":6})
        b = dict(task="design", status="passed", seconds=1.75, usage={"input_tokens":96,"cached_input_tokens":23,"output_tokens":55})
        for invalid in ([], [b,b], [dict(a, task="bad/../id")], [dict(b, secret="no")], [dict(b, seconds=-1)],
                        [dict(a, seconds=True)], [dict(a, usage={"input_tokens": False})],
                        [dict(a, usage={"total_tokens":-10})], [dict(a, usage={"input_tokens":1,"cached_input_tokens":2})]):
            with self.assertRaises(ValueError):
                external(invalid)
        rows = external([a,b]) + [task("k2","native.Deploy",5)]
        m = aggregate(rows, origin="operator")
        self.assertEqual((m["usage"]["total_tokens"],m["failedAttempts"],m["modelRetries"]), (205,1,1))
        z = fake()
        z["metadata"]["metrics"] = m
        out = self.home/"metered"
        write_report(out, [summarize(z)])
        for filename, expected in (("Tasks.csv",3),("Runs.csv",1)):
            with (out/filename).open(encoding="utf-8-sig",newline="") as f:
                data=list(csv.DictReader(f))
            self.assertEqual(len(data),expected)
            self.assertTrue(all(None not in x and None not in x.values() for x in data))
            if filename=="Tasks.csv":
                self.assertEqual([x["Total tokens"] for x in data], ["54","151",""])
                self.assertEqual([x["Retry"] for x in data], ["False","True","False"])
            else:
                self.assertEqual(data[0]["Total tokens"],"205")
                self.assertEqual(data[0]["Cached input"],"")
                self.assertEqual(data[0]["Observed Cached input"],"23")

    def test_split_model_and_refusal_to_retry_provider(self):
        from agent import run_agent
        source = Path(__file__).resolve().parents[1]/"skills"
        work = self.home/"packet"
        packet = create_packet(work,source,"TST",split=True)
        self.assertNotEqual(packet["protocol"],create_packet(self.home/"once",source,"TST")["protocol"])
        info = dict(code="TST",provider="stub",model="stub",packet=packet)
        design = dict(title="Synthetic desk",shortCode="TST",synthetic=True,pattern="investigation",applicationDesign={})
        part2 = dict(requireDocument=True,stagePlan={})
        part3 = dict(exampleCase={})
        data = dict(seconds=1.25,usage=dict(input_tokens=100,cached_input_tokens=20,output_tokens=5),client="stub")
        with patch("agent.ask", side_effect=[("{}",data)]+[(json.dumps(x),data) for x in (design,part2,part3)]) as calls:
            raw, meta, rows, issue = run_agent(work,info,effort=None,timeout=30,retries=1)
            self.assertEqual([x.args[-1] for x in calls.call_args_list],["design.md","design.md","workflow.md","examples.md"])
        self.assertIsNone(issue)
        self.assertEqual(json.loads(raw),{**design,**part2,**part3})
        m = aggregate(rows,origin="codex")
        self.assertEqual((m["modelRetries"],m["usage"]["total_tokens"],m["modelSeconds"]), (1,420,5.0))
        with patch("agent.ask", return_value=(None,dict(data,issue="Timeout",timedOut=True))) as calls:
            raw, meta, failed, issue = run_agent(work,info,effort=None,timeout=30,retries=2)
            self.assertIsNone(raw)
            self.assertEqual((calls.call_count,failed[0]["status"]),(1,"timeout"))
        (work/"workflow.md").write_text("changed")
        with self.assertRaises(ValueError):
            validate_packet(work,packet)

    def test_runner_monitor_and_steps(self):
        from bridge import monitor
        from measure import step_tasks
        from types import SimpleNamespace
        log = self.home/"steps.private.log"
        stopped = {}
        script = "print('Running TST native Generate');print('Running TST native Deploy');raise SystemExit(3)"
        with log.open("xb") as stream:
            self.assertFalse(monitor([sys.executable, "-c", script],stream,"TST",stopped))
        self.assertIn("Running TST native Deploy",log.read_text())
        self.assertEqual(stopped["task"],"native.Deploy")
        p = SimpleNamespace(done={("native","Generate"):dict(started="2026-10-01T05:00:00Z",ended="2026-10-01T05:00:02Z")})
        finished = dict(success=False, stopped=stopped, applySeconds=4, verifySeconds=.3, validation={"status":"incomplete"})
        rows = step_tasks(p,finished)
        self.assertEqual([t["task"] for t in rows],["native.Generate","native.Deploy","Application overhead","Capture and verify"])
        self.assertTrue(rows[1]["estimate"])
        m = aggregate([task("model","brief",1.2,usage={})]+rows, origin="codex")
        self.assertEqual((m["activeSeconds"],m["failedAttempts"]),(5.5,1))
        self.assertEqual(step_tasks(p)[0]["seconds"],2)

    def test_attempt_history_and_regrade(self):
        import k2bench
        import io
        from contextlib import redirect_stdout
        release = dict(suite="1.4.0",mode="release",revision="a"*40)
        source = Path(__file__).resolve().parents[1]/"skills"
        def invoke(*args):
            argv = ["k2bench.py","--home",str(self.home),"--skills",str(source),*map(str,args)]
            with patch.object(sys,"argv",argv),patch("k2bench.release_info",return_value=release),redirect_stdout(io.StringIO()):
                return k2bench.entry()
        call = dict(seconds=1.0,usage=dict(input_tokens=20,cached_input_tokens=4,output_tokens=3),
                    tools={"command_execution":2},toolFailures=1,reconnects=0)
        opts = ["--provider","test","--model","fixture"]
        with patch("agent.ask",return_value=(None,dict(call,issue="Turn failed",failedEvents=2))):
            self.assertEqual(invoke("agent","TAA",*opts),3)
        first = read_card(self.home/"runs/TAA/result")
        self.assertIsNone(first["percent"])
        self.assertEqual(first["metadata"]["metrics"]["failedAttempts"],1)
        answer = json.dumps(dict(shortCode="TAB",pattern="investigation",synthetic=True))
        with patch("agent.ask",side_effect=[("bad",call),(answer,call)]), patch("k2bench.run_tool",return_value=True):
            self.assertEqual(invoke("agent","TAB",*opts,"--retries","1","--retry-of","TAA"),0)
        actors = self.home/"actors.json"
        save(actors,dict(owner="Test:Primary",peer="Test:Secondary",engine="Test:Engine"))
        run = ["test","TAB","--environment","unused","--accounts",actors]
        with patch("k2bench.run_tool",return_value=False):
            with self.assertRaises(ValueError):
                invoke(*run)
        with patch("k2bench.run_tool",side_effect=[True,True,False]):
            self.assertEqual(invoke(*run),0)
            self.assertEqual(invoke(*run,"--confirm"),4)
        original = read_card(self.home/"runs/TAB/result")
        m = original["metadata"]
        self.assertEqual((m["metrics"]["failedAttempts"],m["metrics"]["retries"]),(3,2))
        self.assertEqual(m["metrics"]["usage"]["total_tokens"],46)
        self.assertEqual((m["series"]["runRetries"],m["series"]["usage"]["total_tokens"]), (1,69))
        self.assertEqual(m["series"]["failedAttempts"],4)
        self.assertEqual(m["metrics"]["modelAttempts"],2)
        self.assertEqual(m["metrics"]["toolFailures"],2)
        self.assertIsNotNone(m["metrics"]["wallSeconds"])
        self.assertEqual(invoke("grade","TAB","--out",self.home/"again"),0)
        self.assertEqual(read_card(self.home/"again")["metadata"]["metrics"],m["metrics"])
        with self.assertRaises(ValueError):
            invoke(*run,"--confirm")
        with self.assertRaises(ValueError):
            invoke("agent","TAC","--provider","test","--model","different","--retry-of","TAB")
        self.assertFalse((self.home/"runs/TAC").exists())
        with self.assertRaises(ValueError):
            k2bench.private(source/".."/"benchmark"/"private")

    def test_unobserved_and_invalid_do_not_pass(self):
        p = Evidence(self.home)
        z = card(dict(code="TST"),p,{"status":"incomplete"},blocked=True)
        self.assertEqual((z["percent"],z["counts"]["unverified"],z["verdict"]), (0,50,"Invalid submission"))
        z = card(dict(code="TST"),p,{"status":"incomplete"},unscored=True)
        self.assertIsNone(z["percent"])
        self.assertFalse(compare(z,fake())["comparable"])
        with self.assertRaises(ValueError):
            Baselines(self.home).set("interrupted",z,"Incomplete run")
        self.assertIsNotNone(p.root_error)


@unittest.skipUnless(os.getenv("K2_BENCH_REVIEW"), "No private archive requested")
class OriginalEvidence(unittest.TestCase):
    @classmethod
    def setUpClass(cls):
        path = Path(os.environ["K2_BENCH_REVIEW"])
        data = read(path)
        cls.root = path.parent
        cls.project = path.parent/next(i["output"] for i in data["runs"] if i["kind"]=="investigation")
        cls.incomplete = next(path.parent/i["output"] for i in data["interrupted"]
                              if read(path.parent/i["output"]/"run.json")["kind"]=="investigation")

    def test_step_durations_match_original_receipts(self):
        from measure import step_tasks
        from evidence import stamp
        proof = Evidence(self.project)
        steps = step_tasks(proof)
        self.assertEqual(len(steps),15)
        expected = sum((stamp(x["ended"])-stamp(x["started"])).total_seconds() for x in proof.done.values())
        self.assertAlmostEqual(sum(x["seconds"] for x in steps),expected,places=3)
        self.assertTrue(all("usage" not in x and x["seconds"] >= 0 for x in steps))
        actual = step_tasks(proof, dict(applySeconds=round(expected + 8,4),success=True,verifySeconds=1.25,
                                        validation=dict(status="passed")))
        first = task("model","brief",3.5,usage={})
        summary = aggregate([first,*actual],origin="codex")
        self.assertAlmostEqual(summary["activeSeconds"],expected+8+1.25+3.5,places=3)
        self.assertIsNone(summary["usage"]["total_tokens"])
        self.assertEqual([x["task"] for x in step_tasks(Evidence(self.incomplete))], ["native.Generate","native.Deploy"])

    def test_original_attempts(self):
        full = assess(Evidence(self.project))
        self.assertEqual([(x["id"],x["status"]) for x in full if x["status"]!="pass"],[("J4","broken")])
        early = assess(Evidence(self.incomplete))
        self.assertEqual(sum(x["status"]=="pass" for x in early),17)
        self.assertTrue(all(x["status"]=="unverified" for x in early if x["id"] in ("B2","C4","H3","G2")))
        wrong = assess(Evidence(self.project,original="0"*64))
        self.assertTrue(all(x["status"]=="unverified" for x in wrong))

    def test_changed_proof_is_localized(self):
        def event(p,file,title):
            return next(v for v in p.obj("evidence/"+file+".json")["passed"] if title in v["event"])
        for check, alter in [
                ("B1", lambda p:p.obj("evidence/deny-before.json")["methods"].pop()),
                ("B2", lambda p:p.obj("evidence/deny-after.json").update(caller="owner")),
                ("B3", lambda p:event(p,"investigation","manager navigation").update(event="ignored")),
                ("B5", lambda p:p.obj("evidence/state.json")["verified"].remove("authorized comment only")),
                ("C3", lambda p:event(p,"investigation","secondary list").update(repeat=1)),
                ("C5", lambda p:event(p,"native-proof","master switch").update(visible=[1,1,1])),
                ("D3", lambda p:p.obj("evidence/state.json")["verified"].remove("stored bytes")),
                ("E4", lambda p:event(p,"completion","filtered stage count").update(peer=1)),
                ("F1", lambda p:p.obj("trial.json")["stages"][0].update(days=6)),
                ("G1", lambda p:p.obj("evidence/workflows.json")["instances"][0]["decisions"][0].update(actor="peer")),
                ("H3", lambda p:p.obj("evidence/workflows.json").update(active=1)),
                ("I1", lambda p:event(p,"style-proof","375px").update(overflow=3)),
                ("I2", lambda p:event(p,"style-proof","375px").update(minimum=2)),
                ("I4", lambda p:event(p,"control-proof","schedule dates").update(refreshes=0)),
                ("I5", lambda p:event(p,"control-proof","empty schedule").update(count=1)),
                ("J1", lambda p:p.obj("evidence/control-designer.json")["authoring"]["forms"][0].update(validations=1)),
                ("J2", lambda p:p.obj("evidence/style-designer.json").update(diff=1)),
                ("J5", lambda p:p.obj("evidence/providers.json").update(externalRequests=1))]:
            with self.subTest(target=check):
                p = Evidence(self.project)
                alter(p)
                failed = [r["id"] for r in assess(p) if r["status"]!="pass"]
                self.assertEqual(failed,sorted([check,"J4"]))

    def test_receipt_tamper(self):
        p = Evidence(self.project)
        p.cache["control/"+p.code.lower()+"-case-gantt.zip"] = b"different bytes"
        self.assertIn("I4",[r["id"] for r in assess(p) if r["status"]=="broken"])
        p = Evidence(self.project)
        p.obj("evidence/control-proof.json").update(code="XXX")
        self.assertTrue(all(r["status"]=="broken" for r in assess(p) if r["id"] in ("I1","I4","I5")))
        p = Evidence(self.project)
        p.obj("evidence/connector-proof.json").update(complete=False)
        with self.assertRaises(Broken):
            simulations(p)

    def test_packaged_delivery_predicate(self):
        # Check just this predicate in memory with actual post-migration plan entries.
        # Never issue a new benchmark card for a composite fixture.
        upgrade = self.root/"HarbourUpgrade"
        if not upgrade.is_dir():
            self.skipTest("No migration records")
        p = Evidence(self.project)
        p.suite = "1.4.0"
        plan = read(upgrade/"plan-packaged"/"inventory.json")
        carrier = next(a for a in plan["assets"] if a["kind"]=="profile-control")
        for name in ("style/profile.json", "style/resources.json", "style/"+carrier["name"]+".zip"):
            p.cache[name] = bytes_of(upgrade/name)
        for wave in ("style","control"):
            m=p.obj("plan-"+wave+"/inventory.json")
            m["assets"] = ([carrier] if wave=="style" else plan["assets"])
            m["definitions"] += [i for i in plan["definitions"] if i.startswith("Control/") and
                                 (wave=="control" or i.endswith("profile-assets"))]
        packages(p)
        p.obj("style/resources.json")[0]["status"]=404
        with self.assertRaises(Broken):
            packages(p)


if __name__ == "__main__":
    unittest.main(verbosity=2)
