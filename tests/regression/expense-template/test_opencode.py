"""Optional OpenCode 2 smoke test. A loopback endpoint checks actual request settings, with no model."""
import json
import os
from http.server import BaseHTTPRequestHandler, ThreadingHTTPServer
from pathlib import Path
import subprocess
import tempfile
import threading
import unittest

from opencode_client import client, command, extract
from setup_opencode import CONTEXT, MODELS, OUTPUT, PREFERENCES, PROVIDER, configuration


@unittest.skipUnless(os.environ.get("K2_TEST_OPENCODE") == "1", "Opt in to OpenCode loopback test")
class RequestShape(unittest.TestCase):
    def test_chat_settings(self):
        seen = []

        class Chat(BaseHTTPRequestHandler):
            def log_message(self, *args):
                pass

            def do_POST(self):
                body = json.loads(self.rfile.read(int(self.headers["Content-Length"])))
                seen.append((self.path, {k: v for k, v in body.items()
                                        if k not in ("messages", "tools", "prompt", "input")}))
                chunks = [
                    {"index": 0, "delta": {"role": "assistant", "content": "{}"}, "finish_reason": None},
                    {"index": 0, "delta": {}, "finish_reason": "stop"},
                ]
                self.send_response(200)
                self.send_header("Content-Type", "text/event-stream")
                self.end_headers()
                for choice in chunks:
                    event = dict(id="chatcmpl-k2", object="chat.completion.chunk", created=1781100000,
                                 model=body["model"], choices=[choice])
                    self.wfile.write(b"data: " + json.dumps(event).encode() + b"\n\n")
                self.wfile.write(b"data: [DONE]\n\n")

        host = ThreadingHTTPServer(("127.0.0.1", 0), Chat)
        self.addCleanup(host.server_close)
        threading.Thread(target=host.serve_forever, daemon=True).start()
        self.addCleanup(host.shutdown)
        config = configuration("https://example.invalid")
        provider = config["providers"].pop(PROVIDER)
        provider["settings"]["baseURL"] = f"http://127.0.0.1:{host.server_port}/v1"
        test_provider = "k2-loopback-test"
        config["providers"][test_provider] = provider
        with tempfile.TemporaryDirectory(prefix="k2-requests-") as work:
            Path(work, "opencode.json").write_text(json.dumps(config), encoding="utf-8")
            for key in MODELS:
                with self.subTest(model=key):
                    seen.clear()
                    result = subprocess.run(command(client(), test_provider, key, "Return {}."),
                                            cwd=work, stdin=subprocess.DEVNULL, capture_output=True, timeout=35)
                    self.assertEqual(result.returncode, 0, "Check OpenCode 2 and project config loading.")
                    self.assertEqual(len(seen), 1)
                    endpoint, sent = seen[0]
                    self.assertEqual(endpoint, "/v1/chat/completions")
                    self.assertEqual(sent["model"], key)
                    self.assertTrue(sent["stream"])
                    self.assertNotIn("max_completion_tokens", sent)
                    self.assertLess(OUTPUT, CONTEXT)
                    for field, value in dict(max_tokens=OUTPUT, **PREFERENCES[key]).items():
                        self.assertEqual(sent.get(field), value, f"{key} {field}")
                    self.assertEqual(extract(result.stdout)[0], "{}")


if __name__ == "__main__":
    unittest.main()
