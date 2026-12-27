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
const launch=c=>{c.status='Pending';tasks.push({instance:next++,task:'Manager',c})};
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
const peer={open:async()=>page(),task:async(p,{form})=>{
 const role=form.split('.')[1],i=tasks.findIndex(t=>t.task===role);if(i<0)return null;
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
const state=async()=>JSON.parse(JSON.stringify({rows:rows.map(r=>({title:r.title,status:r.status})),tasks:tasks.map(t=>({instance:t.instance,task:t.task}))}));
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
        expected = dict(none=set(), above={"exact", "finance"}, blind={"lines", "receipt"}, empty={"empty"},
                        restart={"locked"}, decline={"decline"})
        with ThreadPoolExecutor(len(expected)) as pool:
            found = dict(zip(expected, pool.map(outcome, expected)))
        for flaw in ("none", "above", "blind", "empty"):
            self.assertEqual(found[flaw], expected[flaw], flaw)
        # These two leave a task open, so later paths can also stop.
        for flaw in ("restart", "decline"):
            self.assertLessEqual(expected[flaw], found[flaw], flaw)


if __name__ == "__main__":
    unittest.main()
