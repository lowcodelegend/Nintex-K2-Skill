"""Offline provider checks. No requests or saved browser profiles."""
import json
import unittest

from opencode_client import extract, usage
from setup_opencode import AGENT, MODELS, PROVIDER, configuration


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
