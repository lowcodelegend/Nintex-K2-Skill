"""Offline regression tests. Uses temporary files and makes no K2 connections."""
from __future__ import annotations
import argparse
import io
import json
from pathlib import Path
import subprocess
import sys
import tempfile
import unittest
import zipfile

HERE = Path(__file__).resolve().parent
sys.path.insert(0, str(HERE))
from control_css import validate_css
from package_control import package
from validate_web_component import _zip_files, _source_files, validate_files

GANTT = HERE.parent / "assets/case-gantt"
TAG = "service-case-gantt"
STYLE = TAG + "-designtime.css"
SCRIPT = TAG + "-runtime.js"
EXE = None
ORIGINAL = ":host {display:block}div{border:1px solid #ccdbe5;padding:16px}p{padding:4px}"
FILES = _source_files(GANTT)


def zip_bytes(files):
    out = io.BytesIO()
    with zipfile.ZipFile(out, "w") as z:
        for name, data in files.items():
            z.writestr(name, data)
    return out.getvalue()


class CssContract(unittest.TestCase):
    def test_safe_styles(self):
        for css in (
            "demo-chart { display:block }",
            'demo-chart [title="x,y"]:is(div,p), demo-chart > .task { color:var(--icon-accent-color,#123) }',
            "@media (width < 600px) { @container (max-width: 300px) { :host(demo-chart) p { padding:0 } } }",
            "@supports (display:grid) { demo-chart { display:grid } }",
            "@keyframes demo-chart-enter {0%, 20% {opacity:0} to {opacity:1}}",
            'demo-chart .logo { background:url("{{logo.png}}") }',
            "#pgWizard .form-control[customtag='demo-chart'] { display:block; width:100%; max-width:none }",
            '.controlwrapper[customtag="demo-chart"] {width:100%;max-width:none}',
        ):
            with self.subTest(css=css):
                self.assertEqual(validate_css(css, "demo-chart", STYLE, True), [])

    def test_designer_regression_and_escapes(self):
        for css in (
            ORIGINAL, "div,p{}", ":root{}", "*{}", ":host{}", ":host(other-chart) p{}",
            "other-chart .task{}", "demo-chart, p{}", "p,demo-chart{}", "demo-chart,,demo-chart{}",
            "demo-chart/**/,/**/p{}", "demo-chart :is(a,b), :is(demo-chart, body){}",
            'demo-chart [title="x,y"], body{}', "demo-chart + .panel{}", "demo-chart ~ *{}",
            ":host(demo-chart) + a{}", ":host(demo-chart, body){}", ":host-context(body){}",
            "demo-chart || p{}", "demo-chart|*{}", "demo-chart { & + div {display:none} }",
            "demo-chart { @media screen { div {color:red} } }", "demo-chart { --x:{color:red} }",
            "@media print {demo-chart p{},p{}}", "@container (width<500px){.board{border:0}}",
            "@supports (display:flex){@media screen{body{margin:0}}}",
            '@import "file.css";', "@font-face {font-family:x}", "@property --danger{}",
            "@keyframes pulse { to { opacity:1 } }", "@layer theme {p{}}",
            "demo-chart{background:url(https://example.invalid/x)}",
            r"demo-chart {background:u\72l('https://example.invalid/img')}",
            "demo-chart{--icon-accent-color:red}", "demo-chart{background:image-set('remote.png' 1x)}",
            ".controlwrapper[customtag='demo-chart'] {color:red}",
            ".controlwrapper[customtag='demo-chart'] {display:none}",
            ".controlwrapper[customtag='demo-chart'] {width:100% !important}",
            ".controlwrapper[customtag='demo-chart'] p {width:100%}",
            ".controlwrapper[customtag*='demo-chart'] {width:100%}",
            ".controlwrapper[customtag='other'] {width:100%}",
        ):
            with self.subTest(css=css):
                self.assertTrue(validate_css(css, "demo-chart", STYLE, True))
        self.assertTrue(validate_css('.controlwrapper[customtag="demo-chart"]{width:100%}', "demo-chart", STYLE, False))


class PackageContract(unittest.TestCase):
    def test_valid(self):
        self.assertEqual(validate_files(FILES, TAG), [])
        self.assertEqual(_zip_files(zip_bytes(FILES)), FILES)

    def test_manifest_and_content(self):
        def rejected(fragment, patch=None, **changes):
            manifest = json.loads(FILES["manifest.json"])
            manifest.update(changes)
            files = {**FILES, "manifest.json": json.dumps(manifest).encode(), **(patch or {})}
            self.assertIn(fragment, "\n".join(validate_files(files)))

        rejected("unscoped selector", {STYLE: ORIGINAL.encode()})
        rejected("unscoped selector", {"third.css": b"p{}"}, designtimeStyleFileNames=[STYLE, "third.css"])
        rejected("unscoped selector", {TAG + "-runtime.css": b".task{}"})
        rejected("inject global", {SCRIPT: FILES[SCRIPT] + b"\ndocument.head.append('x');"})
        rejected("local sample", {TAG + "-designtime.js": b"fetch('/data')"})
        rejected("syntax check", {SCRIPT: FILES[SCRIPT] + b"\nconst = ;"})
        rejected("NewItems", {SCRIPT: FILES[SCRIPT].replace(b"NewItems", b"Items")})
        rejected("dispatch declared", events=[{"id": "Missing"}])
        rejected("execute(objInfo)", methods=[{"id": "Refresh"}])
        rejected("Validate()", supports=["Validate", "Value"])
        rejected("Declared resource not found", icon="missing.svg")
        rejected("unscoped selector", {"foreign.css": b"body{color:black}"})
        rejected("Undeclared resource", {"extra.txt": b"x"})
        rejected("K2 derives", displayName="Different Title")
        rejected("requires exactly one listdata", properties=[])
        rejected("reserved", properties=[{"id": "TabIndex", "type": "string"}])
        rejected("Duplicate property", properties=[{"id": "Value", "type": "string"}, {"id": "value", "type": "string"}])
        rejected("reserves", tagName="font-face", displayName="Font Face")
        rejected("static SVG", {TAG + "-icon.svg": b"<svg><style>div{}</style></svg>"})
        rejected("external SVG", {TAG + "-icon.svg": b'<svg onload="x"/>'})
        rejected("external declarations", {TAG + "-icon.svg": b'<!DOCTYPE svg [<!ENTITY a "aa"><!ENTITY b "&a;&a;">]><svg>&b;</svg>'})
        rejected("prefix shadow", {"plain.css": FILES[TAG + "-runtime.css"]}, runtimeStyleFileNames=["plain.css"])
        rejected("must be an array", supports=None)
        self.assertIn("Expected tag", "\n".join(validate_files(FILES, "other-name")))

    def test_placement_checks(self):
        from validate_web_component import check_placement
        m = json.loads(FILES["manifest.json"])
        props = {"TagName": TAG, "Icon": m["icon"]}
        for key in ("RuntimeScriptFileNames", "DesigntimeScriptFileNames", "RuntimeStyleFileNames", "DesigntimeStyleFileNames"):
            props[key] = ",".join(m[key[0].lower() + key[1:]])
        node = {"controlType": TAG, "properties": props}
        self.assertEqual(check_placement(m, node), [])
        plan = {"application": {"views": [{"webComponents": [node]}]}}
        self.assertEqual(check_placement(m, plan), [])
        props["RuntimeStyleFileNames"] = "stale.css"
        self.assertIn("RuntimeStyleFileNames", str(check_placement(m, plan)))
        self.assertTrue(check_placement(m, {"application": {}}))

    def test_ambiguous_archives(self):
        for extra in ("../x", "/x", r"..\x", "NUL.css", "assets/.hidden", "ad:x", "x/Manifest.JSON",
                      "x/" + STYLE.upper(), "bad./f.css", "bad /file.js"):
            with self.subTest(extra=extra), self.assertRaises(ValueError):
                _zip_files(zip_bytes({**FILES, extra: b"x"}))
        member = zipfile.ZipInfo("linked.js")
        member.external_attr = 0o120777 << 16
        with self.assertRaises(ValueError):
            _zip_files(zip_bytes({member: b"file.js"}))
        with self.assertRaises(ValueError):
            validate_files({"manifest.json": b'{"tagName":"one-tag","TagName":"two-tag"}'})
        with self.assertRaises(zipfile.BadZipFile):
            _zip_files(b"invalid")

    def test_determinism_and_preservation(self):
        with tempfile.TemporaryDirectory() as tmp:
            directory = Path(tmp) / "source"
            directory.mkdir()
            for name, data in FILES.items():
                (directory / name).write_bytes(data)
            target = Path(tmp) / "valid control.zip"
            side = target.with_suffix(".zip.sha256")
            def snapshot():
                return target.read_bytes(), side.read_bytes()
            package(directory, target)
            first = snapshot()
            package(directory, target, True)
            self.assertEqual(first, snapshot())
            (directory / STYLE).write_text(ORIGINAL)
            with self.assertRaisesRegex(ValueError, "unscoped selector"):
                package(directory, target, True)
            with self.assertRaisesRegex(ValueError, "outside"):
                package(directory, directory / "out.zip", True)
            self.assertEqual(first, snapshot())
            self.assertFalse(list(Path(tmp).glob(".k2control-*")))

    def test_executable(self):
        if not EXE:
            self.skipTest("supply --exe to include CLI checks")
        with tempfile.TemporaryDirectory() as tmp:
            target = Path(tmp) / "controls with spaces.zip"
            def check(files, expected, fragment):
                target.write_bytes(zip_bytes(files))
                cmd = [str(EXE), "check-package", "--package", str(target), "--tag", TAG]
                result = subprocess.run(cmd, capture_output=True, text=True, timeout=50)
                self.assertEqual(result.returncode, expected, result.stderr)
                self.assertIn(fragment, result.stdout + result.stderr)
            check(FILES, 0, "validated offline")
            check({**FILES, STYLE: ORIGINAL.encode()}, 2, "unscoped selector")
            # No connection can be opened. Authentication options are deliberately incomplete.
            cmd = [str(EXE), "deploy", "--host", "offline.invalid", "--user", "offline",
                   "--tag", TAG, "--package", str(target), "--confirm"]
            result = subprocess.run(cmd, text=True, capture_output=True, timeout=50)
            self.assertEqual(result.returncode, 2, result.stderr)
            self.assertIn("unscoped selector", result.stderr)
            check({**FILES, "other/manifest.json": b"{}"}, 2, "Duplicate filename")
            cmd = [str(EXE), "cleanup", "--host", "offline.invalid", "--user", "offline",
                   "--tag", TAG, "--confirm"]
            result = subprocess.run(cmd, text=True, capture_output=True, timeout=15)
            self.assertEqual(result.returncode, 2)
            self.assertIn("--expected-id", result.stderr)


if __name__ == "__main__":
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--exe", type=Path)
    EXE = parser.parse_args().exe
    unittest.main(argv=[sys.argv[0]], verbosity=2)
