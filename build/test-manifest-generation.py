"""Offline exporter checks. Temporary fixtures never execute a CLI or mutate packaged schemas."""
import contextlib
import importlib.util
import io
import json
import os
from pathlib import Path
import shutil
import subprocess
import sys
import tempfile
import unittest
from unittest.mock import patch

spec=importlib.util.spec_from_file_location("contracts",Path(__file__).with_name("generate-cli-schemas.py"))
contracts=importlib.util.module_from_spec(spec)
spec.loader.exec_module(contracts)
CSC=Path(os.environ.get("SystemRoot",""))/"Microsoft.NET/Framework64/v4.0.30319/csc.exe"


class Export(unittest.TestCase):
    @unittest.skipUnless(CSC.is_file() and shutil.which("powershell.exe"),"Windows .NET Framework reflection test")
    def test_compiled_manifest_drift_and_regeneration(self):
        source=Path(__file__).resolve().parent
        with tempfile.TemporaryDirectory() as temp,patch.object(contracts,"ROOT",Path(temp)), \
             contextlib.redirect_stderr(io.StringIO()),contextlib.redirect_stdout(io.StringIO()):
            root=Path(temp)
            for folder in ("build","release","skills/k2-smartforms/tool/K2SmartFormsCli/bin/Release"):
                (root/folder).mkdir(parents=True)
            shutil.copyfile(source/"read-cli-models.ps1",root/"build/read-cli-models.ps1")
            path="skills/k2-smartforms/tool/K2SmartFormsCli/bin/Release/k2forms.exe"
            entry={"name":"k2-smartforms","versionCommand":{"path":path}}
            (root/"release/skills.json").write_text(json.dumps({"skills":[entry]}))
            target=root/"skills/k2-smartforms/assets/schemas/k2forms.schema.json"
            def build(extra=""):
                (root/"Fixture.cs").write_text("""
using System.Collections.Generic;
namespace K2SmartFormsCli {
    public class SmartFormsManifest {
        [ManifestField(Required=true)] public List<Row> Rows { get; set; }
        public string Generated { get { throw new System.Exception(); } }
        [System.Web.Script.Serialization.ScriptIgnore] public int IgnoreMe { get; set; }
        public static void Main() { throw new System.Exception("Never execute this CLI"); }
    }
    public class Row {
        [ManifestField(ValuePatternBody="[A-Z]+")] public Dictionary<string,string> Params { get; set; }
        EXTRA
    }
}""".replace("EXTRA",extra),encoding="utf-8")
                subprocess.run([str(CSC),"/nologo","/reference:System.Web.Extensions.dll",
                    "/out:"+path,"Fixture.cs",str(source/"ManifestField.cs")],cwd=root,check=True,timeout=30)
            def run(mode):
                with patch.object(sys,"argv",["generator",mode]):
                    return contracts.main()
            build()
            self.assertEqual(0,run("--write"))
            models=contracts.read(target)["$defs"]
            self.assertEqual(list(models["SmartFormsManifest"]["properties"]),["rows"])
            self.assertEqual(models["SmartFormsManifest"]["required"],["rows"])
            self.assertEqual(models["Row"]["properties"]["params"]["additionalProperties"]["pattern"],"^(?:[A-Z]+)$")
            build("public int? PageSize { get; set; }")
            self.assertEqual(1,run("--check"))
            self.assertEqual(0,run("--write"))
            self.assertEqual(0,run("--check"))
            page=contracts.read(target)["$defs"]["Row"]["properties"]["pageSize"]
            self.assertEqual([v["type"] for v in page["anyOf"]],["integer","null"])

    @unittest.skipUnless(shutil.which("pwsh"),"PowerShell AST reader needs pwsh")
    def test_bound_script_inputs_detect_new_reads_without_execution(self):
        with tempfile.TemporaryDirectory() as folder:
            path=Path(folder)/"reader.ps1"
            body=("throw 'never execute the reader'\n"
                  "# $config.CommentedOut\n"
                  "'$config.NotCode'\n"
                  "$config.entries.Count\n"
                  "Get-OptionalValue $item 'name'\n")
            path.write_text(body,encoding="utf-8")
            schema={"properties":{"entries":{"type":"array","items":{"$ref":"#/$defs/Entry"}}},
                    "$defs":{"Entry":{"properties":{"name":{"type":"string"}}}}}
            binding={"members":{"config":""},"get":{"item":"entries"}}
            contracts.check_reader(path,schema,binding)
            for change,expected in [
                ("$config.newFlag","newFlag"),
                ("Get-PropertyValue $item 'newField'","entries.newField")]:
                path.write_text(body+change+"\n",encoding="utf-8")
                with self.subTest(change=change),self.assertRaisesRegex(ValueError,expected):
                    contracts.check_reader(path,schema,binding)
            with self.assertRaisesRegex(ValueError,"no matching input reads"):
                contracts.check_reader(path,schema,{"members":{"renamed":""}})

    def test_bind_reader_limits(self):
        value={"items":{"enum":{"$ps":"choices"}},"maxItems":{"$ps":"maxItems"}}
        source=['$choices = @("Number", "Text")',"$maxItems=4"]
        self.assertEqual(contracts.bind_constants(value,source),
                         {"items":{"enum":["Number","Text"]},"maxItems":4})
        for bad in (source+[source[1]], [source[0],"$maxItems=Get-Date"],
                    [source[0],'$maxItems=@("$name")'], source[:1]):
            with self.subTest(bad=bad),self.assertRaises(ValueError):
                contracts.bind_constants(value,bad)

    def test_broken_reference_or_unknown_requirement(self):
        for schema in ({"$ref":"#/$defs/None"},{"$ref":"https://example.invalid"},
                       {"properties":{"kind":{}},"required":["wrong"]}):
            with self.subTest(schema=schema),self.assertRaises(ValueError):
                contracts.check_shape(schema,{})

    def test_stale_missing_and_orphaned_schema(self):
        with tempfile.TemporaryDirectory(prefix="k2-contract-test-") as temp:
            root=Path(temp)
            entry={"name":"k2-builder","versionCommand":{"path":"sample.ps1"}}
            (root/"release").mkdir()
            (root/"release/skills.json").write_text(json.dumps({"skills":[entry]}))
            folder=root/"skills/k2-builder"
            (folder/"scripts").mkdir(parents=True)
            (folder/"assets").mkdir()
            (folder/"assets/template.json").write_text('{"tags":["item"]}')
            script=folder/"scripts/sample.ps1"
            body='# @schema sample template.json\n# @schema {"properties":{"tags":{"maxItems":{"$ps":"limit"}}}}\n$limit=3\n'
            script.write_text(body)
            with patch.object(contracts,"ROOT",root),contextlib.redirect_stderr(io.StringIO()),contextlib.redirect_stdout(io.StringIO()):
                def run(mode):
                    with patch.object(sys,"argv",["generator",mode]):
                        return contracts.main()
                self.assertEqual(1,run("--check"))
                self.assertEqual(0,run("--write"))
                self.assertEqual(0,run("--check"))
                catalog=folder/"assets/schemas/catalog.json"
                self.assertEqual({"sample":"k2-builder"},contracts.read(catalog))
                catalog.write_text('{"sample":"k2-unknown"}')
                self.assertEqual(1,run("--check"))
                self.assertEqual(0,run("--write"))
                target=folder/"assets/schemas/sample.schema.json"
                self.assertEqual(3,contracts.read(target)["properties"]["tags"]["maxItems"])
                script.write_text(body.replace("$limit=3","$limit=4"))
                self.assertEqual(1,run("--check"))
                self.assertEqual(0,run("--write"))
                self.assertEqual(4,contracts.read(target)["properties"]["tags"]["maxItems"])
                target.with_name("orphan.schema.json").write_text("{}")
                self.assertEqual(1,run("--check"))

    def test_registry_detects_commands_across_skills_without_starting_them(self):
        with tempfile.TemporaryDirectory() as temp,patch.object(contracts,"ROOT",Path(temp)):
            entries={"k2-builder":{"versionCommand":{"path":"k2build.ps1"}},
                     "k2-forms":{"versionCommand":{"path":"bin/k2forms.exe"}}}
            folder=Path(temp)/"skills/k2-builder/scripts"
            folder.mkdir(parents=True)
            path=folder/"reader.ps1"
            path.write_text("throw 'do not execute'\n# @schema example")
            self.assertEqual(contracts.catalog(entries),{"example":"k2-builder","k2forms":"k2-forms"})
            for invalid in ["k2forms","../other","Example","x.js"]:
                path.write_text("# @schema "+invalid)
                with self.subTest(invalid=invalid),self.assertRaisesRegex(ValueError,"Invalid or duplicate"):
                    contracts.catalog(entries)


if __name__=="__main__":
    unittest.main()
