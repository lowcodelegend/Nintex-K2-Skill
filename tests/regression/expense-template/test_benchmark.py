"""Offline benchmark contracts, evidence integrity, metering and reports."""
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
from rubric import assess, CHECKS, GROUPS, VERSION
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

    @unittest.skipUnless(os.getenv("K2_TEST_EDGEREPORT") == "1", "Opt in to headless Edge")
    def test_offline_scorecard(self):
        good = fake("fixture")
        tasks = [task("model", "design", 1.4, "invalid", usage=tokens(dict(input_tokens=200,cached_input_tokens=20,output_tokens=40))),
                 task("model", "design", 2.5, usage=tokens(dict(input_tokens=900,cached_input_tokens=400,output_tokens=100))),
                 task("k2", "native.Test", 5.8)]
        good["metadata"]["metrics"] = aggregate(tasks,origin="codex")
        good = summarize(good)
        regression = review(good, {"G4":"Approval limit changed while pending."}, "tester")
        target = self.home/"report"
        write_report(target, [regression, good], {"name":"reference","note":"Test","card":good})
        subprocess.run(["node", str(Path(__file__).with_name("test_scorecard.cjs")), str(target/"Scorecard.html")],
                       timeout=45, check=True)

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
        b = review(a, {"G4": "Operator retained an open task."}, "reviewer-A")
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
        source = Path(__file__).resolve().parents[3]/"skills"
        p = self.home/"packet"
        a = create_packet(p,source,"TST")
        b = create_packet(self.home/"next",source,"TSA")
        self.assertEqual((a["protocol"],a["context"],a["prompt"]),(b["protocol"],b["context"],b["prompt"]))
        self.assertNotEqual(a["request"],b["request"])
        validate_packet(p,a)
        self.assertFalse(list(p.rglob("*.ps1")))
        self.assertFalse(list(p.rglob("*.py")))
        self.assertEqual(list(inventory(p)), ["skills/k2-smartbox-smartobjects/assets/smartbox-manifest.template.json"])
        (p/"request.md").write_text("other")
        with self.assertRaises(ValueError):
            validate_packet(p,a)

    def test_only_one_data_answer(self):
        good = dict(pattern="smartbox-expenses",shortCode="TST",synthetic=True,exampleCase={"description":"Test data."})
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
        for bad in ("QBM","CARE","../x","abc","TST/","CON","CPR","TST$"):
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
        save(self.home/"issue.json", {"G4":"The old task was still actionable."})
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
        self.assertEqual(diff["results"][0]["changes"],{"G4":"Regression"})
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

    def test_local_limits_match_csv_columns(self):
        card = fake()
        row = task("model", "brief", 2.75, steps=6, lengthStops=1, usage=tokens(
            dict(input_tokens=100, cached_input_tokens=40, output_tokens=60, reasoning_output_tokens=35)))
        card["metadata"].update(mode="opencode", provider="k2-lmstudio", effort="xhigh",
                                requestProfile=dict(context=256000, output=65536), timeout=3600,
                                retryLimit=0, metrics=aggregate([row], origin="opencode"))
        target = self.home/"local"
        write_report(target, [summarize(card)])
        common = {"Requested effort": "xhigh", "Client context": "256000", "Output limit": "65536",
                  "Timeout s": "3600", "Answer retry limit": "0", "Total tokens": "160",
                  "Cached input": "40", "Reasoning output": "35"}
        for filename, detail in [("Runs.csv", {"Model s": "2.75", "Model attempts": "1"}),
                                 ("Tasks.csv", {"Kind": "model", "Task": "brief", "OpenCode steps": "6",
                                                "Output limit stops": "1"})]:
            with self.subTest(filename=filename):
                with (target/filename).open(encoding="utf-8-sig", newline="") as stream:
                    data, = list(csv.DictReader(stream))
                self.assertNotIn(None, data)
                self.assertNotIn(None, data.values())
                for name, expected in (common | detail).items():
                    self.assertEqual(data[name], expected, name)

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
        source = Path(__file__).resolve().parents[3]/"skills"
        work = self.home/"packet"
        packet = create_packet(work,source,"TST",split=True)
        self.assertNotEqual(packet["protocol"],create_packet(self.home/"once",source,"TST")["protocol"])
        info = dict(code="TST",provider="stub",model="stub",packet=packet)
        design = dict(title="Synthetic desk",shortCode="TST",synthetic=True,pattern="smartbox-expenses",applicationDesign={}, model={}, methods={})
        part2 = dict(workflow={}, report={})
        part3 = dict(currency="AED", financeFrom="500", requireDocument=True, approvalMatrix=[], accounting={})
        data = dict(seconds=1.25,usage=dict(input_tokens=100,cached_input_tokens=20,output_tokens=5),client="stub")
        with patch("agent.ask", side_effect=[("{}",data)]+[(json.dumps(x),data) for x in (design,part2,part3)]) as calls:
            raw, meta, rows, issue = run_agent(work,info,effort=None,timeout=30,retries=1)
            self.assertEqual([x.args[-1] for x in calls.call_args_list],["design.md","design.md","workflow.md","policy.md"])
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
        source = Path(__file__).resolve().parents[3]/"skills"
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
        answer = json.dumps(dict(shortCode="TAB",pattern="smartbox-expenses",synthetic=True))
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



if __name__ == "__main__":
    unittest.main()
