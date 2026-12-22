"""Offline provider checks. No requests or saved browser profiles."""
import io
import json
import unittest

from opencode_client import extract, usage
from warm_model import completed, warm, window
from setup_opencode import AGENT, GLIMMER, MISTRAL, MODELS, PROVIDER, QWEN, configuration, legacy_config


def stream(*items):
    return b"\n".join(json.dumps({"type": kind, "part": body}).encode() for kind, body in items)


class ProviderContract(unittest.TestCase):
    def test_provider_boundary(self):
        url = "https://example.invalid"
        config = configuration(url + "/")
        provider = config["providers"][PROVIDER]
        self.assertEqual(provider["settings"]["baseURL"], url + "/v1")
        self.assertEqual(set(provider["models"]), set(MODELS))
        rules = config["agents"][AGENT]["permissions"]
        self.assertEqual(rules[0], {"action": "*", "resource": "*", "effect": "deny"})
        self.assertEqual({item["action"] for item in rules if item["effect"] == "allow"}, {"read", "glob", "grep"})
        self.assertEqual(rules[-1], {"action": "external_directory", "resource": "*", "effect": "deny"})
        for invalid in ("http://example.invalid", "https://u:p@example.invalid", url + "/v1", url + "?x=1", url + "#frag"):
            with self.subTest(invalid=invalid), self.assertRaises(ValueError):
                configuration(invalid)

    def test_equal_windows_and_explicit_effort(self):
        config = configuration("https://example.invalid")
        old = legacy_config(config)
        for key, effort in [(QWEN, "xhigh"), (MISTRAL, "xhigh"), (GLIMMER, "xhigh")]:
            model = config["providers"][PROVIDER]["models"][key]
            self.assertEqual(model["limit"], dict(context=256000, output=65536))
            self.assertEqual(model["body"]["max_tokens"], model["limit"]["output"])
            self.assertEqual(model["body"]["reasoning_effort"], effort)
            self.assertEqual(old["providers"][PROVIDER]["models"][key]["limit"], dict(context=65536, output=8192))

    def test_truncated_step_requires_one_complete_final_without_stitching(self):
        counts = dict(input=5, output=7, cache={"read": 0, "write": 0}, reasoning=2)
        first = [("step_start", {}), ("text", {"text": '{"first":'}),
                 ("step_finish", {"reason": "length", "tokens": counts})]
        self.assertIsNone(extract(stream(*first))[0])
        last = [("step_start", {}), ("text", {"text": '{"final":true}'}),
                ("step_finish", {"reason": "stop", "tokens": counts})]
        answer, meta = extract(stream(*(first + last)))
        self.assertEqual(answer, '{"final":true}')
        self.assertEqual((meta["steps"], meta["lengthStops"], meta["usage"]["total_tokens"]), (2, 1, 28))
        self.assertIsNone(extract(stream(*(first + last + last)))[0])

    def test_two_steps_one_final(self):
        counts = dict(input=5, output=7, cache={"read": 4, "write": 1}, reasoning=2)
        answer, result = extract(stream(
            ("step_start", {}), ("text", {"text": "working"}),
            ("tool_use", {"tool": "read", "state": {"status": "completed"}}),
            ("step_finish", {"reason": "tool-calls", "tokens": counts}),
            ("retry", {}), ("step_start", {}), ("text", {"text": "{}"}),
            ("step_finish", {"reason": "stop", "tokens": counts})))
        self.assertEqual(answer, "{}")
        self.assertEqual(result["tools"], {"read": 1})
        self.assertEqual(result["reconnects"], 1)
        self.assertEqual(result["usage"], dict(input_tokens=20, cached_input_tokens=8, output_tokens=18,
                                                reasoning_output_tokens=4, total_tokens=38))

    def test_streaming_startup_without_session_or_stored_text(self):
        idle = {"models": [{"key": QWEN, "max_context_length": 1048576, "loaded_instances": []}]}
        loaded = json.loads(json.dumps(idle))
        loaded["models"][0]["loaded_instances"].append(
            {"id": QWEN, "config": {"context_length": 256000, "extra": "private"}})
        events = (b'event: model_load.progress\ndata: {"type":"model_load.progress","progress":0.4}\n\n'
                  b'data: {"type":"model_load.progress","progress":0.9731}\n'
                  b'data: {"type":"model_load.progress","progress":0.9736}\n'
                  b'data: {"type":"model_load.progress","progress":0.9742}\n'
                  b'data: {"type":"chat.end","result":{"output":"never log","stats":{"input_tokens":10}}}\n')
        progress = []
        for previous in (idle, loaded):
            calls = []
            replies = iter([json.dumps(previous).encode(), events, json.dumps(loaded).encode()])

            class MockServer:
                def open(self, req, timeout):
                    calls.append(req)
                    return io.BytesIO(next(replies))
            result = warm("https://example.invalid", QWEN, progress.append, client=MockServer())
            self.assertEqual(result["settings"], {"context_length": 256000})
            self.assertEqual(result["statistics"], {"input_tokens": 10})
            settings = json.loads(calls[1].data)
            self.assertEqual(settings["max_output_tokens"], 2)
            self.assertTrue(settings["stream"])
            self.assertFalse(settings["store"])
            self.assertEqual("context_length" in settings, previous is idle)
            self.assertNotIn("never log", json.dumps(result))
        self.assertEqual(progress, [40, 97.3, 97.4] * 2)
        config = loaded["models"][0]["loaded_instances"][0]
        config["config"]["context_length"] = 4096
        with self.assertRaises(ValueError):
            window(loaded, QWEN)
        for stream in (b"data: [DONE]\n", b'data: {"type":"error"}\n'):
            with self.assertRaises(ValueError):
                completed(io.BytesIO(stream), progress.append)

    def test_missing_and_malformed(self):
        self.assertEqual(usage(dict(input=3, output=2)), {})
        self.assertNotIn("input_tokens", usage(dict(input=False, cache={"read": 0, "write": 0})))
        start = ("step_start", {})
        text = ("text", {"text": "{}"})
        end = ("step_finish", {"reason": "stop"})
        for invalid in (stream(start, text), stream(start, text, end, start, text, end),
                        stream(start, ("tool_use", {"tool": "bash"}), text, end), b"bad\n" + stream(start, text, end)):
            self.assertIsNone(extract(invalid)[0])
        self.assertEqual(extract(stream(start, text, end))[1]["usage"], {})


if __name__ == "__main__":
    unittest.main()
