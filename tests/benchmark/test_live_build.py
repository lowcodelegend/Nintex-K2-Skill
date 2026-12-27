"""Offline tests for the live-build benchmark. No model, browser or K2."""
from concurrent.futures import ThreadPoolExecutor
import re
import json
from pathlib import Path
import shutil
import subprocess
import sys
import unittest
from unittest.mock import patch

ROOT = Path(__file__).resolve().parents[2]
sys.path.insert(0, str(ROOT/"benchmark"))
import live_build as live

FAKE = r"""
const {scenario}=require(process.argv[1]);
const flaw=process.argv[2];
const ui={process:'XABC.WFs\\XABC.Approve',entry:{form:'XABC.Home',tab:'Claims',header:{txtTitle:'{title}'},order:['btnNew','header','lines','btnSubmit']},
 lines:{view:'XABC.Lines',values:{Item:'{item}',Amount:'{amount}'},receipt:'Receipt'},reopen:{form:'XABC.Home',tab:'History',view:'XABC.All'},
 inbox:{form:'XABC.Home',tab:'Tasks'},manager:{form:'XABC.Manager',approve:'btnApprove',decline:'btnDecline',lines:'XABC.Review'},
 finance:{form:'XABC.Finance',approve:'btnApprove',decline:'btnDecline'},data:{claim:'XABC_Claim',approved:'Approved',declined:'Declined'}};
let next=1;const rows=[{title:'Demo',status:'Approved'}],tasks=[],claims=[];
const folio=t=>flaw==='unclear'?'same':'F'+t.instance;
const launch=c=>{c.status='Pending';tasks.push({instance:next++,task:'Manager',c})};
const old={title:'Left open',lines:[]};
if(['leftover','unclear'].includes(flaw)){rows.push(old);launch(old)}
const page=()=>{
 const f={},lines=[];let c=null,shown=null;
 return {t:{isClosed:()=>false},tab:async()=>{},close:async()=>{},shot:async()=>{},attach:async()=>{},
  fill:async(k,v)=>{f[k]=v},visible:async n=>n!=='btnSubmit'||!shown||flaw==='restart',enabled:async()=>true,
  read:async()=>shown?shown.title:'',
  list:()=>{let row={};return {add:async()=>{row={}},set:async(k,v)=>{row[k]=v},attach:async(k,x)=>{row.file=x.name},accept:async()=>{lines.push(row);return true}}},
  select:async(v,t)=>{shown=claims.find(x=>x.title===t)},
  click:async n=>{
   if(n!=='btnSubmit')return '';
   if(shown){launch(shown);return ''}
   if(!lines.length&&flaw!=='empty')return 'Add a line.';
   c={title:f.txtTitle,lines};rows.push(c);claims.push(c);launch(c);return ''}};
};
const peer={open:async()=>page(),task:async(p,{form,text})=>{
 const role=form.split('.')[1],found=tasks.filter(t=>t.task===role&&(!text||folio(t)===text)),i=tasks.indexOf(found[0]);if(i<0)return null;
 if(found.length>1)throw Error('Expected one matching task');if(found[0].c===old)throw Error('Touched a task the build left open');
 const t=tasks[i],c=t.c;
 return {...page(),read:async()=>flaw==='blind'?c.title:c.lines.map(l=>l.Item+' '+l.Amount+' '+l.file).join('\n'),
  click:async n=>{
   tasks.splice(i,1);
   if(n==='btnDecline'&&flaw!=='decline'){c.status='Declined';return ''}
   const sum=c.lines.reduce((s,l)=>s+Number(l.Amount),0);
   if(role==='Manager'&&(flaw==='above'?sum>500:sum>=500))tasks.push({instance:t.instance,task:'Finance',c});
   else c.status='Approved';
   return ''}};
}};
const state=async()=>JSON.parse(JSON.stringify({rows:rows.map(r=>({title:r.title,status:r.status})),tasks:tasks.map(t=>({instance:t.instance,task:t.task,folio:folio(t)}))}));
scenario({owner:{open:async()=>page()},peer,state,ui,stamp:'101112',shot:async()=>{},quiet:20,patience:20}).then(r=>
 console.log(JSON.stringify(Object.fromEntries(Object.entries(r).map(([k,v])=>[k,v.result])))));
"""


class LiveBuild(unittest.TestCase):
    def test_a_dropped_load_request_still_succeeds(self):
        import io
        from warm_model import CONTEXT, MODELS, warm
        mine, other = list(MODELS)[:2]
        loaded = {other: [{"id": other}], mine: []}
        paths = []

        class Client:
            def open(self, request, timeout):
                url = request if isinstance(request, str) else request.full_url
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
        state = {"models": [{"key": mine, "loaded_instances": []}, {"key": other, "loaded_instances": [{"id": other}]}]}
        calls = []

        class Client:
            def open(self, request, timeout):
                calls.append(request)
                return io.BytesIO(json.dumps(state).encode())
        with self.assertRaisesRegex(ValueError, "Unload these models first.*"+re.escape(other)):
            warm("https://models.example.test", mine, lambda n: None, Client())
        self.assertEqual(len(calls), 1)

    def test_request_changes_only_the_code(self):
        text = live.prompt("XQRS")
        self.assertNotIn("AEXP", text)
        self.assertEqual(text.replace("XQRS", "AEXP"), (live.LIVE/"Prompt.md").read_text(encoding="utf-8").strip())
        for hint in ("browser", "KC:", "receipt", "resubmit"):
            self.assertNotIn(hint, text)

    def test_notes_are_complete_and_stay_out_of_the_request(self):
        text = live.notes("lab", dict(owner="KC:one", peer="KC:two"))
        self.assertNotIn("{", text)
        for value in ("`lab`", "KC:one", "KC:two", "locators.json"):
            self.assertIn(value, text)

    def test_permissions_refuse_other_folders_and_questions(self):
        config = live.settings("https://models.example", next(iter(live.MODELS)), Path.home())
        rules = config["agents"][live.AGENT]["permissions"]
        refused = [(r["action"], r["resource"]) for r in rules if r["effect"] == "deny"]
        self.assertEqual(refused, [("question", "*"), ("external_directory", "*")])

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
        for model, code in (("qwen/qwen4-35b-a3b", "QWEA"), ("muse-glimmer-1.5-30b@q8_0", "GLIA"),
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
            live.wrong_code(run, "LAB", dict(process="LAB.WFs"))
            with self.assertRaises(ValueError):
                live.wrong_code(run, "LAB", dict(process="OLD.WFs"))
        with patch.object(live, "k2env", return_value=shown("2025-12-01T10:05:00.6523141Z")), self.assertRaises(ValueError):
            live.wrong_code(run, "LAB", dict(process="LAB.WFs"))

    def test_look_names_parts_left_at_the_default(self):
        page = dict(form="LAB.Home", parts=dict(page=True, buttons=False), errors=1, firstError="x is undefined")
        self.assertEqual(live.look_line(page), "LAB.Home: 1 of 2 parts styled, K2 default: buttons. 1 page script error(s): x is undefined")
        self.assertIn("Could not", live.look_line(dict(form="LAB.Home", problem="Could not be read.")))

    @unittest.skipUnless(shutil.which("node"), "Node.js is not installed")
    def test_each_flaw_fails_its_own_check(self):
        def outcome(flaw):
            result = subprocess.run(["node", "-e", FAKE, str(live.LIVE/"checks.cjs"), flaw], capture_output=True, text=True, timeout=60)
            self.assertEqual(result.returncode, 0, result.stderr)
            return {k for k, v in json.loads(result.stdout).items() if v != "pass"}
        expected = dict(none=set(), leftover=set(), above={"exact", "finance"}, blind={"lines", "receipt"}, empty={"empty"},
                        restart={"locked"}, decline={"decline"})
        with ThreadPoolExecutor(len(expected)) as pool:
            found = dict(zip(expected, pool.map(outcome, expected)))
        self.assertIn("onlyManager", outcome("unclear"))
        for flaw in ("none", "leftover", "above", "blind", "empty"):
            self.assertEqual(found[flaw], expected[flaw], flaw)
        # These two leave a task open, so later paths can also stop.
        for flaw in ("restart", "decline"):
            self.assertLessEqual(expected[flaw], found[flaw], flaw)


if __name__ == "__main__":
    unittest.main()
