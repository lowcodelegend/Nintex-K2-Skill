"""Offline tests for the live-build benchmark. No model, browser or K2."""
from concurrent.futures import ThreadPoolExecutor
import re
import json
from pathlib import Path
import shutil
import subprocess
import sys
import tempfile
import unittest
from unittest.mock import patch

ROOT = Path(__file__).resolve().parents[2]
sys.path.insert(0, str(ROOT/"benchmark"))
import live_build as live

FAKE = r"""
const {scenario}=require(process.argv[1]);
const flaw=process.argv[2];
// A small booking application. Each flaw breaks one rule.
const ui={processes:['XABC.WFs\\XABC.Approve'],start:{form:'XABC.Home'},choices:{'Check A':{day:'1 Mar'},'Check B':{day:'2 Mar'},'Check C':{day:'3 Mar'}},
 book:{form:'XABC.New',steps:[{fill:'ddlCourse',with:'{course}'},{fill:'ddlDay',with:'{day}'},{fill:'txtNote',with:'{note}'},{fill:'txtCount',with:'{number}'},{fill:'txtBy',with:'{person}'},{fill:'txtRef',with:'{reference}'},{attendees:true},{click:'btnSend'}]},
 attendee:{list:'XABC.People',columns:{Name:'{person}'}},cancel:{form:'XABC.Mine',steps:[{select:'{reference}',in:'XABC.Mine'},{click:'btnCancel'}]},
 inbox:{form:'XABC.Tasks'},decide:{form:'XABC.Decide',approve:'btnApprove',decline:'btnDecline'},
 records:{object:'XABC_Booking',key:'Id',status:'Status',confirmed:'Confirmed',waiting:'Waiting',declined:'Declined'}};
if(flaw==='reason')ui.decide.comment='txtWhy';
const paged=flaw.startsWith('page');
if(paged){delete ui.inbox;delete ui.decide;const by=b=>({form:'XABC.Decide',steps:[{select:'{reference}',in:'XABC.Open'},{click:b}]});ui.approval={pending:'Pending',approve:by('btnApprove'),decline:by('btnDecline')}}
if(flaw==='link')delete ui.inbox;
if(flaw==='uncancelled')delete ui.cancel;
const separate=flaw==='separate';if(separate)ui.waitingList={object:'XABC_Queue',key:'Id',status:'State',waiting:'Queued'};
let next=1;const places={'Check A':10,'Check B':3,'Check C':2},rows=[{key:'0',status:'Confirmed',who:[],course:'Old'}],queue=[],tasks=[];
const used=c=>rows.filter(r=>r.course===c&&['Confirmed','Pending'].includes(r.status)).reduce((s,r)=>s+r.who.length,0);
const ask=r=>{r.status='Pending';for(let i=0;i<(flaw==='twice'?2:1);i++)tasks.push({instance:next++,task:'Manager',user:'KC:boss',process:ui.processes[0],serial:'S'+next,folio:flaw==='unclear'?'same':'F'+next,r})};
const wait1=r=>{r.status=separate?'On hold':'Waiting';if(separate)queue.push({key:'q'+r.key,status:'Queued',r})};
if(['leftover','unclear','page-left'].includes(flaw))ask(rows[0]);
const page=()=>{
 const f={},who=[];let pick=null;
 return {t:{isClosed:()=>false},tab:async()=>{},hasTabs:async()=>true,close:async()=>{},shot:async()=>{},visible:async()=>true,enabled:async()=>true,read:async()=>'4 Mar 2027 '+(pick?pick.course+' '+(flaw==='page-blind'?[]:pick.who).join(' '):''),
  fill:async(k,v)=>{if(v.includes('{'))throw Error('Unfilled word '+v);if(flaw==='places'&&k==='txtCount'&&v==='0')throw Error('Not offered');f[k]=v},
  list:()=>{let row;return {add:async()=>{row={}},set:async(k,v)=>{row[k]=v},accept:async()=>{who.push(row.Name);return true}}},
  select:async(v,t)=>{pick=rows.find(r=>(v==='XABC.Mine'?r.ref:r.key)===t)},
  click:async n=>{
   if(n==='btnSend'){
    if(!who.length&&flaw!=='empty')return 'Add an attendee.';
    const r={key:String(next++),course:f.ddlCourse,ref:f.txtRef,who};rows.push(r);
    const free=places[r.course]-used(r.course);
    if(flaw!=='overbook'&&(flaw==='edge'?who.length>=free:who.length>free))wait1(r);else ask(r);
    return '';
   }
   if(paged&&n!=='btnCancel'){if(pick===rows[0])throw Error('Touched an old booking');pick.status=n==='btnApprove'?'Confirmed':'Declined';return ''}
   if(flaw==='stuck')return '';
   pick.status='Cancelled';
   if(flaw!=='forget'){const w=rows.find(r=>['Waiting','On hold'].includes(r.status)&&r.course===pick.course);if(w){ask(w);const q=queue.findIndex(x=>x.r===w);if(q>=0)queue.splice(q,1)}}
   return ''}};
};
const peer={open:async(form,x)=>{if(!x?.SN)return page();const t=tasks.find(t=>t.serial===x.SN);if(!t||t.r.key!==x.WorkId)throw Error('Wrong task link');return peer.task(null,t)},task:async(p,{instance})=>{
 const found=tasks.filter(t=>t.instance===instance);if(!found.length)return null;if(found.length>1)throw Error('Expected one matching task');
 const t=found[0];if(t.r===rows[0])throw Error('Touched a task the build left open');
 return {...page(),read:async()=>(flaw==='swap'||flaw==='server'?'03/04/2027 ':'04/03/2027 ')+t.r.course+' '+(flaw==='blind'?t.r.who.slice(0,1):flaw==='everyone'?rows.flatMap(r=>r.who):t.r.who).join(' '),
  fill:async(k,v)=>{t.why=v},
  click:async n=>{if(flaw==='reason'&&n==='btnDecline'&&!t.why)return 'Say why.';tasks.splice(tasks.indexOf(t),1);t.r.status=n==='btnApprove'||flaw==='decline'?'Confirmed':'Declined';return ''}};
}};
const state=async()=>JSON.parse(JSON.stringify({rows:rows.map(r=>({key:r.key,status:r.status})),waiting:queue.map(q=>({key:q.key,status:q.status})),
 tasks:tasks.flatMap(({r,...t})=>flaw==='shared'?[t,{...t,user:'KC:other'}]:[t])}));
scenario({owner:{open:async()=>page()},peer,state,ui,stamp:'101112',shot:async()=>{},people:{peer:'KC:boss'},quiet:20,patience:20,date:'2027-03-04',serverSwaps:['server','right'].includes(flaw),stored:async()=>flaw==='text'?[]:['XABC_Person']}).then(r=>
 console.log(JSON.stringify(Object.fromEntries(Object.entries(r).map(([k,v])=>[k,v.result])))));
"""


class LiveBuild(unittest.TestCase):
    def test_a_dropped_load_request_still_succeeds(self):
        import io
        from warm_model import CONTEXT, MODELS, warm
        mine, other = list(MODELS)[:2]
        loaded = {other: [{"id": other}], mine: []}
        paths = []
        quant = "Q8_0"

        class Client:
            def open(self, request, timeout):
                url = request if isinstance(request, str) else request.full_url
                if "/api/v0/" in url:
                    if url.endswith("/completions"):
                        return io.BytesIO(json.dumps({"model_info": {"quant": quant}}).encode())
                    return io.BytesIO(json.dumps({"data": [{"id": k, "state": "loaded" if v else "not-loaded", "loaded_context_length": CONTEXT}
                                                           for k, v in loaded.items()]}).encode())
                paths.append(url.split("/api/v1")[1])
                if url.endswith("/unload"):
                    loaded[json.loads(request.data)["instance_id"]] = []
                elif url.endswith("/load"):
                    raise ConnectionResetError
                elif url.endswith("/chat"):
                    # The first reply is cut off while the model is still loading.
                    return io.BytesIO(b'data: {"type":"chat.end","result":{}}\n' if paths.count("/chat") > 1 else b"")
                return io.BytesIO(json.dumps({"models": [{"key": k, "max_context_length": CONTEXT, "loaded_instances": v}
                                                         for k, v in loaded.items()]}).encode())

        def later(seconds):
            loaded[mine] = [{"id": mine, "config": {"context_length": CONTEXT}}]
        result = warm("https://models.example.test", mine, lambda n: None, Client(), unload=True, wait=later)
        self.assertFalse(result["alreadyLoaded"])
        self.assertEqual(paths.count("/models/load"), 1)
        self.assertEqual(paths.count("/models/unload"), 1)
        # The default quantization answers although Q8 was asked for.
        quant = "Q6_K"
        with self.assertRaisesRegex(ValueError, "another quantization"):
            warm("https://models.example.test", mine, lambda n: None, Client(), wait=later)

    def test_claude_stream_gives_the_same_counts(self):
        def said(key, *blocks):
            return json.dumps({"type": "assistant", "message": {"id": key, "content": list(blocks)}})
        stream = [json.dumps({"type": "system", "message": "text"}), "not json",
            said("m1", {"type": "tool_use", "id": "t1", "name": "Bash", "input": {"command": "dir"}}),
            json.dumps({"type": "user", "message": {"content": [{"type": "tool_result", "tool_use_id": "t1", "is_error": True}]}}),
            said("m2", {"type": "text", "text": "Done."}), said("m2", {"type": "text", "text": "All done."}),
            json.dumps({"type": "result", "subtype": "success", "usage": {"input_tokens": 5, "output_tokens": 7,
                "cache_read_input_tokens": 20, "cache_creation_input_tokens": 3}})]
        counts, closing = live.summarize(live.claude_events(stream), Path.cwd())
        self.assertEqual((counts["steps"], counts["toolErrors"], counts["tools"]), (2, 1, {"bash": 1}))
        self.assertEqual((counts["usage"]["input_tokens"], counts["usage"]["output_tokens"]), (28, 7))
        self.assertEqual(closing, "All done.")

    def test_another_loaded_model_stops_the_run(self):
        import io
        from warm_model import MODELS, warm
        mine, other = list(MODELS)[:2]
        state = {"models": [{"key": mine, "loaded_instances": []}], "data": [{"id": mine, "state": "not-loaded"}, {"id": other, "state": "loaded"}]}
        calls = []

        class Client:
            def open(self, request, timeout):
                calls.append(request)
                return io.BytesIO(json.dumps(state).encode())
        with self.assertRaisesRegex(ValueError, "Unload these models first.*"+re.escape(other)):
            warm("https://models.example.test", mine, lambda n: None, Client())
        self.assertFalse([c for c in calls if not isinstance(c, str)])

    def test_a_version_the_load_command_does_not_know_loads_on_request(self):
        import io
        from urllib.error import HTTPError
        from warm_model import CONTEXT, MODELS, warm
        mine = next(m for m in MODELS if "@" in m)
        loaded = []

        class Client:
            def open(self, request, timeout):
                url = request if isinstance(request, str) else request.full_url
                if url.endswith("/load"):
                    raise HTTPError(url, 404, "not found", {}, None)
                if url.endswith("/completions"):
                    loaded[:] = [{"id": mine, "state": "loaded", "loaded_context_length": CONTEXT}]
                    return io.BytesIO(json.dumps({"model_info": {"quant": mine.split("@")[1]}}).encode())
                if url.endswith("/chat"):
                    return io.BytesIO(b'data: {"type":"chat.end","result":{}}\n')
                return io.BytesIO(json.dumps({"data": loaded, "models": [{"key": mine.split("@")[0], "variants": [mine], "max_context_length": CONTEXT, "loaded_instances": []}]}).encode())
        # The server lists the full name here, and the plain one in its catalogue. A second start must not unload it.
        for already in (False, True):
            self.assertIs(warm("https://models.example.test", mine, lambda n: None, Client(), unload=True, wait=lambda n: None)["alreadyLoaded"], already)

    def test_request_changes_only_the_code(self):
        text = live.prompt("XQRS")
        self.assertNotIn("AEXP", text)
        self.assertEqual(text.replace("XQRS", "AEXP"), (live.LIVE/"Prompt.md").read_text(encoding="utf-8").strip())
        for hint in ("browser", "KC:", "receipt", "resubmit"):
            self.assertNotIn(hint, text)

    def test_notes_are_complete_and_stay_out_of_the_request(self):
        text = live.notes("lab", dict(owner="KC:one", peer="KC:two"))
        self.assertNotIn("{", text)
        for value in ("`lab`", "KC:one", "KC:two"):
            self.assertIn(value, text)

    def test_permissions_refuse_other_folders_and_questions(self):
        config = live.settings("https://models.example", next(iter(live.MODELS)), Path.home())
        rules = config["agents"][live.AGENT]["permissions"]
        self.assertIs(config["compaction"]["background"], False)
        refused = [(r["action"], r["resource"]) for r in rules if r["effect"] == "deny"]
        self.assertEqual(refused, [("question", "*"), ("subagent", "*"), ("external_directory", "*")])

    def test_glimmer_gets_its_effort_as_an_instruction(self):
        glimmer, others = "muse-glimmer-1.5-30b@q8_0", [m for m in live.MODELS if "glimmer" not in m]
        self.assertEqual([live.strength(glimmer, e) for e in ("low", "medium", "high", "xhigh")],
                         [f"Reasoning strength: {n}." for n in (8, 32, 256, 512)])
        self.assertEqual(live.settings("https://models.example", glimmer, Path.home())["instructions"], ["./reasoning.md"])
        for model in others:
            self.assertIsNone(live.strength(model))
            self.assertNotIn("instructions", live.settings("https://models.example", model, Path.home()))

    def test_summary_counts_and_names_outside_folders_only(self):
        home = str(Path.home())
        work = Path.home()/"K2LiveBuild"/"XABC"/"work"
        events = [dict(type="tool_use", part=dict(tool="bash", state=dict(status="error", input=dict(command=f"type {home}\\OLDAPP\\secret-name.json")))),
                  dict(type="tool_use", part=dict(tool="bash", state=dict(status="completed", input=dict(command=f"dir {work}")))),
                  dict(type="text", part=dict(text="Done.")),
                  dict(type="step_finish", part=dict(reason="stop", tokens=dict(input=5, output=3, reasoning=4, cache=dict(read=2, write=0))))]
        counts, closing = live.summarize([json.dumps(e) for e in events]+["not json"], work)
        self.assertEqual(counts["homeFoldersNamedInShell"], ["OLDAPP"])
        self.assertNotIn("secret-name", json.dumps(counts))
        self.assertEqual(counts["otherBuildsRead"], [])
        other = str(work).replace("XABC", "XDEF")
        for tool, state in (("read", dict(input=dict(path=other+"\\forms.json"))), ("bash", dict(input=dict(command="cat "+other.replace("\\", "/")+"/forms.json")))):
            event = json.dumps(dict(type="tool_use", part=dict(tool=tool, state=state)))
            self.assertEqual(live.summarize([event], work)[0]["otherBuildsRead"], ["XDEF"])
        self.assertEqual((counts["toolErrors"], counts["usage"]["output_tokens"], closing), (1, 7, "Done."))

    def test_only_a_cut_off_run_can_be_resumed(self):
        lines = ['{"sessionID":"ses_1","timestamp":1000000}', '{"sessionID":"ses_1","timestamp":1090000}', '{"cut']
        run = dict(started="1970-01-01T00:16:30+00:00")
        self.assertEqual(live.interruption(run, lines), ("ses_1", 100))
        for bad, events in ((dict(run, status="finished"), lines), (run, lines+['{"sessionID":"ses_2","timestamp":1}']), (run, [])):
            with self.assertRaises(ValueError):
                live.interruption(bad, events)

    def test_low_memory_stops_a_run_before_it_starts(self):
        with patch.object(live, "free_gb", return_value=1.0), self.assertRaisesRegex(ValueError, "memory"):
            live.enough_memory()
        with patch.object(live, "free_gb", return_value=None):
            self.assertIsNone(live.enough_memory())

    def test_codes_name_the_model(self):
        for model, code in (("qwen/qwen4-35b-a3b@q8_0", "QWEA"), ("muse-glimmer-1.5-30b@q8_0", "GLIA"),
                            ("mistralai/mistral-5-nano-preview", "MISA"), ("claude-sonnet-5-6", "SONA")):
            self.assertEqual(live.free_code(model, set()), code)
        self.assertEqual(live.free_code("claude-sonnet-5-6", {"SONA", "SONB"}), "SONC")
        with self.assertRaisesRegex(ValueError, "--code"):
            live.free_code("unknown", set())

    def test_tool_time_counts_overlap_once_for_both_clients(self):
        def call(a, b):
            return json.dumps(dict(type="tool_use", part=dict(type="tool", state=dict(time=dict(start=a, end=b)))))
        self.assertEqual(live.tool_seconds([call(1000, 4000), call(2000, 5000), call(9000, 10000), "cut"]), 5)
        stream = [json.dumps(dict(timestamp=f"2026-01-01T00:00:{s}Z", message=dict(content=[block])))
                  for s, block in (("01", dict(type="tool_use", id="a")), ("08", dict(type="tool_result", tool_use_id="a")))]
        self.assertEqual(live.tool_seconds(stream), 7)
        self.assertEqual(live.normalised(10, 5*live.SPEED), 15)

    def test_another_code_must_be_reserved_during_the_run(self):
        run = dict(skills=".", environment="lab", started="2026-01-01T10:00:00+00:00", finished="2026-01-01T11:00:00+00:00")
        def shown(at):
            return json.dumps(dict(SolutionCodes=[dict(Code="LAB", RegisteredUtc=at)]))
        with patch.object(live, "k2env", return_value=shown("2026-01-01T10:05:00.6523141Z")):
            live.wrong_code(run, "LAB", dict(processes=["LAB.WFs"]))
            with self.assertRaises(ValueError):
                live.wrong_code(run, "LAB", dict(processes=["OLD.WFs"]))
        with patch.object(live, "k2env", return_value=shown("2025-12-01T10:05:00.6523141Z")), self.assertRaises(ValueError):
            live.wrong_code(run, "LAB", dict(processes=["LAB.WFs"]))

    def test_the_code_comes_from_the_start_page(self):
        run = dict(code="LABX")
        self.assertIsNone(live.other_code(run, dict(start=dict(form="LABX.Home"))))
        self.assertEqual(live.other_code(run, dict(start=dict(form="LAB.Home"))), "LAB")
        self.assertIsNone(live.other_code(run, dict(start=dict(form="Home"))))

    def test_only_an_unfiltered_task_list_is_left_out(self):
        for worklist, expected in ((dict(rows=20), True), (dict(processFolder="LAB.Jobs WFs"), False), (None, False)):
            with self.subTest(worklist=worklist), tempfile.TemporaryDirectory() as folder:
                forms = [dict(name="LAB.Home", tabs=[dict(name="Tasks", worklist=worklist)])]
                (Path(folder)/"forms.json").write_text(json.dumps(dict(application=dict(forms=forms))), encoding="utf-8")
                self.assertEqual(live.unfiltered_inbox(dict(inbox=dict(form="LAB.Home")), folder), expected)

    def test_look_names_parts_left_at_the_default(self):
        page = dict(form="LAB.Home", parts=dict(page=True, buttons=False), errors=1, firstError="x is undefined")
        self.assertEqual(live.look_line(page), "LAB.Home: 1 of 2 parts styled, K2 default: buttons. 1 page script error(s): x is undefined")
        self.assertIn("not found: /LAB/menu.css", live.look_line(dict(form="LAB.Home", parts=dict(page=True), errors=0, missing=["/LAB/menu.css"])))
        self.assertIn("Could not", live.look_line(dict(form="LAB.Home", problem="Could not be read.")))

    @unittest.skipUnless(shutil.which("node"), "Node.js is not installed")
    def test_each_flaw_fails_its_own_check(self):
        def outcome(flaw):
            result = subprocess.run(["node", "-e", FAKE, str(live.LIVE/"checks.cjs"), flaw], capture_output=True, text=True, timeout=60)
            self.assertEqual(result.returncode, 0, result.stderr)
            return {k for k, v in json.loads(result.stdout).items() if v != "pass"}
        expected = dict(none=set(), leftover=set(), separate=set(), blind={"attendees"}, everyone={"attendees"}, empty={"empty"}, edge={"exact"}, swap={"date"}, server={"date"}, right=set(), text={"records"}, decline={"decline"},
                        overbook={"full", "cancel", "offer"}, stuck={"cancel", "offer"}, forget={"offer"}, uncancelled={"cancel", "offer"}, places=set(), unclear=set(), shared=set(), reason=set(), link=set(),
                        **{"page": set(), "page-left": set(), "page-blind": {"attendees"}},
                        twice={"book", "attendees", "course", "approve", "decline", "empty", "exact", "full", "cancel", "offer", "date", "records"})
        with ThreadPoolExecutor(4) as pool:
            found = dict(zip(expected, pool.map(outcome, expected)))
        for flaw in expected:
            self.assertEqual(found[flaw], expected[flaw], flaw)

    def test_the_date_shows_a_swap(self):
        from datetime import datetime
        for now, expected in (((2026, 12, 30), "2027-02-04"), ((2026, 11, 5), "2027-01-04"), ((2027, 2, 1), "2027-04-06"), ((2027, 5, 9), "2027-07-04")):
            self.assertEqual(live.test_date(datetime(*now)), expected)
        cases = {"04/03/2027": True, "2027-03-04": True, "4 Mar 2027": True, "March 4, 2027": True, "Thu 4th March 2027": True,
                 "03/04/2027": False, "2027-04-03": False, "3 April 2027": False, "14/03/2027": False, "2027-03-04 and 2027-04-03": False,
                 "2027-03-04 and 2027-03-03 20:00:00Z": False, "2027-03-04 and 2027-03-03": True, "2027-03-04 05:00:00Z": True}
        script = "const {dates}=require(process.argv[1]);console.log(JSON.stringify(JSON.parse(process.argv[2]).map(t=>dates([{page:'p',text:t}],'2027-03-04').slice(0,2).map(Boolean))))"
        found = subprocess.run(["node", "-e", script, str(live.LIVE/"checks.cjs"), json.dumps(list(cases))], capture_output=True, text=True, timeout=60)
        self.assertEqual(json.loads(found.stdout), [[v, not v] for v in cases.values()], found.stderr)

    def test_the_general_task_list_is_accepted(self):
        script = "const {ownTasks}=require(process.argv[1]);console.log(JSON.stringify(['Worklist','XABC.Tasks',null].map(form=>{const ui=form?{inbox:{form}}:{};return [ownTasks(ui),!!ui.inbox]})))"
        found = subprocess.run(["node", "-e", script, str(live.LIVE/"checks.cjs")], capture_output=True, text=True, timeout=60)
        self.assertEqual(json.loads(found.stdout), [[True, False], [False, True], [False, False]], found.stderr)

    def test_a_server_fault_is_shown_but_not_counted(self):
        self.assertEqual(live.score({"a": {"result": "pass"}, "b": {"result": "server"}, "c": {"result": "not run"}}), (1, 2))

    def test_test_details_stay_out_of_the_build(self):
        build = live.prompt("XQRS")+live.notes("lab", dict(owner="KC:one", peer="KC:two"))
        for word in ("locators", "Check A", "tab", "txt", "btn"):
            self.assertNotIn(word, build.replace("tables", ""))
        for name in live.LIVE.glob("*.md"):
            self.assertIn(name.name, ("Prompt.md", "Agents.md", "Handoff.md"))

    def test_the_session_is_found_for_both_clients(self):
        self.assertEqual(live.session_of(['{"sessionID":"ses_1"}', "cut", '{"sessionID":"ses_1"}']), "ses_1")
        self.assertEqual(live.session_of(['{"session_id":"a-1"}']), "a-1")
        with self.assertRaises(ValueError):
            live.session_of([])

    def test_a_caption_becomes_the_control_name(self):
        import tempfile
        with tempfile.TemporaryDirectory() as temp:
            buttons = [dict(kind="Button", name=n, label=l) for n, l in (("btnSend", "Send"), ("btnA", "Same"), ("btnB", "Same"))]
            (Path(temp)/"forms.json").write_text(json.dumps(buttons), encoding="utf-8")
            found = live.button_names(dict(book=dict(steps=[dict(click="Send"), dict(tab="Send")]), cancel=dict(steps=[dict(click="Same")]),
                                           decide=dict(approve="btnSend", decline="Other")), temp)
            self.assertEqual(found, dict(book=dict(steps=[dict(click="btnSend"), dict(tab="Send")]), cancel=dict(steps=[dict(click="Same")]),
                                         decide=dict(approve="btnSend", decline="Other")))

    def test_overlap_names_the_most_similar_manifest(self):
        import tempfile
        with tempfile.TemporaryDirectory() as temp:
            work, skills = Path(temp)/"work", Path(temp)/"skills"
            for path, names in ((work/"data.json", ["Title", "Seats", "Status"]), (skills/"a/data.json", ["Title", "Status"]), (skills/"b/data.json", ["Title"]),
                                (work/".claude/skills/data.json", ["X"]*9)):
                path.parent.mkdir(parents=True, exist_ok=True)
                path.write_text(json.dumps(dict(smartObjects=[dict(properties=[dict(name=n, type="Text") for n in names])])), encoding="utf-8")
            self.assertEqual(live.overlap(work, skills), dict(objects=1, fields=3, shared=2, example="a/data.json"))


if __name__ == "__main__":
    unittest.main()
