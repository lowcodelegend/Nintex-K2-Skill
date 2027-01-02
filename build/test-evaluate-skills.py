"""Tests for evaluate-skills.py. They need no SkillEvaluator."""
import importlib.util, json, pathlib, unittest

HERE = pathlib.Path(__file__).resolve().parent
spec = importlib.util.spec_from_file_location("evaluate_skills", HERE / "evaluate-skills.py")
ev = importlib.util.module_from_spec(spec)
spec.loader.exec_module(ev)
POLICY = json.loads((HERE / "nvidia-reviewed.json").read_text(encoding="utf-8"))
RULES = POLICY["reviewed"]
TOOLS = ev.declared_tools()["k2-sql-smartobjects"]


def report(*findings, score=90, status="failed"):
    return {"results": [{"validator": "Security Scan", "status": status, "findings": list(findings)}],
            "quality_summary": [{"overall_score": score}]}


def finding(check, file, severity="high"):
    return {"check_name": check, "file_path": file, "severity": severity, "message": "text"}


class Judge(unittest.TestCase):
    def test_reviewed_finding_is_accepted(self):
        problems, known, _ = ev.judge(report(finding("Concealed Executable Artifact (SC9)", "tool\\K2SqlCli\\bin\\Release\\k2sql.exe")), RULES, 80, "GPL-3.0", TOOLS)
        self.assertEqual((problems, known), ([], 1))

    def test_same_check_in_another_file_is_a_problem(self):
        problems, _, _ = ev.judge(report(finding("Concealed Executable Artifact (SC9)", "scripts/helper.exe")), RULES, 80, "GPL-3.0", TOOLS)
        self.assertEqual(len(problems), 1)

    def test_undeclared_tool_in_a_build_folder_is_a_problem(self):
        problems, _, _ = ev.judge(report(finding("Concealed Executable Artifact (SC9)", "tool/K2SqlCli/bin/Release/other.exe")), RULES, 80, "GPL-3.0", TOOLS)
        self.assertEqual(len(problems), 1)

    def test_only_our_own_licence_is_allowed(self):
        for name, count in (("GPL-3.0", 0), ("AGPL-3.0", 1), ("Proprietary", 1)):
            f = finding("blocked_license", "LICENSE", "info")
            f["message"] = "License '{}' is not allowed (restrictive/copyleft)".format(name)
            self.assertEqual(len(ev.judge(report(f, status="passed"), RULES, 80, "GPL-3.0", TOOLS)[0]), count, name)

    def test_secrets_scan_must_finish(self):
        r = report(status="passed")
        r["incomplete_scans"] = ["skillspector", "gitleaks"]
        self.assertEqual(len(ev.judge(r, RULES, 80, "GPL-3.0", TOOLS)[0]), 1)

    def test_personal_path_is_a_problem(self):
        self.assertTrue(ev.judge(report(finding("personal_paths", "references/a.md")), RULES, 80, "GPL-3.0", TOOLS)[0])

    def test_low_score_and_missing_score_are_problems(self):
        self.assertTrue(ev.judge(report(score=79.9, status="passed"), RULES, 80, "GPL-3.0", TOOLS)[0])
        self.assertTrue(ev.judge({"results": []}, RULES, 80, "GPL-3.0", TOOLS)[0])

    def test_failure_without_a_finding_is_a_problem(self):
        self.assertTrue(ev.judge(report(), RULES, 80, "GPL-3.0", TOOLS)[0])

    def test_medium_finding_is_not_a_problem(self):
        self.assertEqual(ev.judge(report(finding("x", "y", "medium"), status="passed"), RULES, 80, "GPL-3.0", TOOLS)[0], [])

    def test_medium_finding_that_fails_the_code_scan_is_named(self):
        r = report(finding("B602", "scripts/a.py", "medium"))
        r["results"][0]["validator"] = "Code Risk Analysis"
        self.assertIn("B602", ev.judge(r, RULES, 80, "GPL-3.0", TOOLS)[0][0])

    def test_every_rule_has_a_reason(self):
        self.assertTrue(all(r["check"] and r["file"] and r["reason"] for r in RULES))


if __name__ == "__main__":
    unittest.main()
