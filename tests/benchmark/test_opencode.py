"""Optional OpenCode 2 smoke test. A loopback endpoint checks actual request settings, with no model."""
import json
import os
from http.server import BaseHTTPRequestHandler, ThreadingHTTPServer
from pathlib import Path
import subprocess
import tempfile
import threading
import unittest
import sys

sys.path.insert(0,str(Path(__file__).resolve().parents[2]/'benchmark'/'runner'))

sys.path.insert(0,str(Path(__file__).resolve().parents[2]/"benchmark"))
from k2bench import client_workspace
from clients import opencode, local_command, extract_open, session_usage
from setup_opencode import AGENT, CONTEXT, MODELS, OUTPUT, PREFERENCES, PROVIDER, QWEN, configuration, lookup_command, check_lookup


@unittest.skipUnless(os.environ.get("K2_TEST_OPENCODE") == "1", "Opt in to OpenCode loopback test")
class RequestShape(unittest.TestCase):
    def test_all_packet_contracts_can_be_queried_before_authoring(self):
        check_lookup(Path(__file__).resolve().parents[2]/"skills")

    def test_chat_settings(self):
        seen, tools, lookups = [], [], []
        large=False
        limited=False

        class Chat(BaseHTTPRequestHandler):
            def log_message(self, *args):
                pass

            def do_POST(self):
                body = json.loads(self.rfile.read(int(self.headers["Content-Length"])))
                seen.append((self.path, {k: v for k, v in body.items()
                                        if k not in ("messages", "tools", "prompt", "input")}))
                tools.append({item["function"]["name"]:item["function"]["parameters"] for item in body.get("tools",[])})
                chunks = [
                    {"index": 0, "delta": {"role": "assistant", "content": "{}"}, "finish_reason": None},
                    {"index": 0, "delta": {}, "finish_reason": "stop"},
                ]
                if limited and len(seen)<7:
                    call=dict(name="read",arguments=json.dumps({"path":"out/probe"+str(len(seen))+".json"}))
                    if len(seen)==1:
                        call=dict(name="k2schema_lookup",arguments=json.dumps(
                            {"cli":"k2forms","at":"PanelControl.kind,AbsentType,PanelControl.style"}))
                    elif len(seen)==2:
                        lookups.append(any(all(s in str(m.get("content")) for s in
                                           ("FilePostBack|DropDown","AbsentType","destructiveaction"))
                                           for m in body["messages"] if m.get("role")=="tool"))
                    delta=dict(role="assistant",tool_calls=[dict(index=0,id="read_"+str(len(seen)),type="function",function=call)])
                    chunks=[dict(index=0,delta=delta,finish_reason=None),dict(index=0,delta={},finish_reason="tool_calls")]
                elif large and len(seen)>2:
                    chunks[0]["delta"]["content"]="Synthetic summary or final response."
                elif len(seen)<=3:
                    destination=["out/data.json",str(Path(work,"out","records.json").resolve()),
                                 str(Path(work,"private.json").resolve())][len(seen)-1]
                    call=dict(name="write",arguments=json.dumps({"path":destination,"content":'{"ok":true}'}))
                    delta=dict(role="assistant",tool_calls=[dict(index=0,id="write_"+str(len(seen)),type="function",function=call)])
                    chunks=[dict(index=0,delta=delta,finish_reason=None),dict(index=0,delta={},finish_reason="tool_calls")]
                elif len(seen)==4:
                    call=dict(name="k2schema_lookup",arguments=json.dumps({"cli":"k2forms",
                              "at":"PanelControl.kind,PanelControl.style,PanelControl.hint,View.type,View.defaultListMethod"}))
                    delta=dict(role="assistant",tool_calls=[dict(index=0,id="lookup",type="function",function=call)])
                    chunks=[dict(index=0,delta=delta,finish_reason=None),dict(index=0,delta={},finish_reason="tool_calls")]
                elif len(seen)==5:
                    lookups.append(any(all(s in str(m.get("content")) for s in
                                       ("FilePostBack|DropDown","destructiveaction","ViewDefinition.defaultListMethod","GetList"))
                                       for m in body["messages"] if m.get("role")=="tool"))
                    # A reasoning-only stop is followed by an automatic continuation on OpenCode 2.
                    chunks=[dict(index=0,delta=dict(role="assistant",reasoning_content="synthetic marker"),finish_reason=None),
                            dict(index=0,delta={},finish_reason="stop")]
                self.send_response(200)
                self.send_header("Content-Type", "text/event-stream")
                self.end_headers()
                for choice in chunks:
                    event = dict(id="chatcmpl-k2", object="chat.completion.chunk", created=1781100000,
                                 model=body["model"], choices=[choice])
                    self.wfile.write(b"data: " + json.dumps(event).encode() + b"\n\n")
                # Include subsets in the wire totals. Confirm that OpenCode and the
                # runner count them once, even on the rejected file operation.
                n=209900 if large and len(seen)==2 else 47
                final = dict(id="chatcmpl-k2", object="chat.completion.chunk", created=1781100000,
                             model=body["model"], choices=[], usage=dict(prompt_tokens=n,
                             completion_tokens=19, total_tokens=n+19,
                             prompt_tokens_details=dict(cached_tokens=17),
                             completion_tokens_details=dict(reasoning_tokens=8)))
                self.wfile.write(b"data: " + json.dumps(final).encode() + b"\n\n")
                self.wfile.write(b"data: [DONE]\n\n")

        host = ThreadingHTTPServer(("127.0.0.1", 0), Chat)
        self.addCleanup(host.server_close)
        threading.Thread(target=host.serve_forever, daemon=True).start()
        self.addCleanup(host.shutdown)
        config = configuration("https://example.invalid",lookup=lookup_command(Path(__file__).resolve().parents[2]/"skills"))
        provider = config["providers"].pop(PROVIDER)
        provider["settings"]["baseURL"] = f"http://127.0.0.1:{host.server_port}/v1"
        test_provider = "k2-loopback-test"
        config["providers"][test_provider] = provider
        with client_workspace("opencode"), tempfile.TemporaryDirectory(prefix="k2-requests-") as work:
            self.assertEqual(Path(work),Path(work).resolve())
            Path(work,"out").mkdir()
            Path(work, "opencode.json").write_text(json.dumps(config), encoding="utf-8")
            for key in MODELS:
                with self.subTest(model=key):
                    seen.clear()
                    tools.clear()
                    lookups.clear()
                    path=Path(work,"out","data.json")
                    path.unlink(missing_ok=True)
                    other=Path(work,"out","records.json")
                    other.unlink(missing_ok=True)
                    result = subprocess.run(local_command(opencode(), test_provider, key, "Test writing the output file."),
                                            cwd=work, stdin=subprocess.DEVNULL, capture_output=True, timeout=35)
                    self.assertEqual(result.returncode, 0, "Check OpenCode 2 and project config loading.")
                    self.assertIn("write",tools[0],str(list(tools[0])))
                    self.assertIn("k2schema_lookup",tools[0],list(tools[0]))
                    self.assertNotIn("shell",tools[0])
                    self.assertIn("webfetch",tools[0],list(tools[0]))
                    self.assertEqual(len(seen), 6)
                    self.assertEqual(lookups,[True])
                    self.assertFalse(Path(work,"private.json").exists())
                    self.assertTrue(other.is_file(),"Absolute write to out/ failed")
                    self.assertEqual(json.loads(other.read_text()), {"ok":True})
                    self.assertTrue(path.is_file(),str(tools[0].get("write")))
                    self.assertEqual(json.loads(path.read_text()), {"ok":True})
                    endpoint, sent = seen[0]
                    self.assertEqual(endpoint, "/v1/chat/completions")
                    self.assertEqual(sent["model"], key)
                    self.assertTrue(sent["stream"])
                    self.assertNotIn("max_completion_tokens", sent)
                    self.assertLess(OUTPUT, CONTEXT)
                    for field, value in dict(max_tokens=OUTPUT, **PREFERENCES[key]).items():
                        self.assertEqual(sent.get(field), value, f"{key} {field}")
                    ok,metrics=extract_open(result.stdout)
                    self.assertTrue(ok, str(metrics))
                    self.assertEqual(metrics["steps"],6)
                    self.assertEqual(metrics["emptyContinuations"],1)
                    self.assertEqual(metrics["peakRequest"],{"input_tokens":47,"output_tokens":19,"reasoning_output_tokens":8})
                    self.assertEqual(metrics["schemaCalls"],1)
                    self.assertEqual(metrics["tools"],{"write":3,"k2schema_lookup":1})
                    self.assertEqual(metrics["toolFailures"],1)
                    self.assertEqual(metrics["usage"],dict(input_tokens=282,cached_input_tokens=102,
                        output_tokens=114,reasoning_output_tokens=48,total_tokens=396))
                    self.assertEqual(session_usage(opencode(),work,result.stdout,metrics["usage"]),metrics["usage"])
            # Simulate a large request. Internal requests (including a context
            # summary) may appear only in the session totals on OpenCode 2.
            large=True
            seen.clear()
            path.unlink(missing_ok=True)
            other.unlink(missing_ok=True)
            # Exercise the low-effort override on the same client used for the benchmark.
            local=configuration("https://example.invalid",QWEN,"low")
            provider["models"]=local["providers"][PROVIDER]["models"]
            Path(work,"opencode.json").write_text(json.dumps(config),encoding="utf-8")
            result=subprocess.run(local_command(opencode(),test_provider,QWEN,"Test large usage."),
                                  cwd=work,stdin=subprocess.DEVNULL,capture_output=True,timeout=35,check=True)
            ok,metrics=extract_open(result.stdout)
            self.assertTrue(ok)
            self.assertEqual(seen[0][1]["reasoning_effort"],"low")
            self.assertEqual(seen[0][1]["max_tokens"],OUTPUT)
            total=session_usage(opencode(),work,result.stdout,metrics["usage"])
            self.assertEqual(total["total_tokens"],209900+19+(len(seen)-1)*66)
            self.assertEqual(total["reasoning_output_tokens"],8*len(seen))
            self.assertEqual(total["cached_input_tokens"],17*len(seen))
            self.assertGreaterEqual(total["total_tokens"],metrics["usage"]["total_tokens"])
            self.assertIsNone(session_usage(opencode(),Path(work,"out"),result.stdout,metrics["usage"]))
            seen.clear()
            large=False
            limited=True
            lookups.clear()
            local=configuration("https://example.invalid",QWEN,"none")
            provider["models"]=local["providers"][PROVIDER]["models"]
            config["agents"][AGENT]["steps"]=4
            for i in range(1,5):
                Path(work,"out",f"probe{i}.json").write_text("{}")
            Path(work,"opencode.json").write_text(json.dumps(config),encoding="utf-8")
            result=subprocess.run(local_command(opencode(),test_provider,QWEN,"Check the tool limit."),
                                  cwd=work,stdin=subprocess.DEVNULL,capture_output=True,timeout=30,check=True)
            ok,metrics=extract_open(result.stdout,step_limit=4)
            self.assertFalse(ok)
            self.assertTrue(metrics["stepLimit"])
            self.assertEqual(len(seen),4)
            self.assertEqual(metrics["tools"],{"k2schema_lookup":1,"read":3})
            self.assertEqual(lookups,[True])
            self.assertTrue(all(body.get("reasoning_effort")=="none" for _,body in seen))
            self.assertEqual(session_usage(opencode(),work,result.stdout,metrics["usage"]),metrics["usage"])


if __name__ == "__main__":
    unittest.main()
