"""Offline regression tests for an unplaced K2 Style Profile control and KSPX."""
import json
import sys
import tempfile
from pathlib import Path
from urllib.parse import quote
from zipfile import ZipFile

root = Path(__file__).resolve().parents[1] / "skills"
sys.path[:0] = [str(root / name / "scripts") for name in ("k2-package-deployment", "k2-smartforms-web-components")]
from profile_assets import resources, guard, contract, validate_carrier
from validate_web_component import validate_files, check_placement
from inspect_profile_archive import inspect_archive
from control_css import validate_css


def verify(ok, message):
    if not ok:
        raise AssertionError(message)


def must_refuse(op, message):
    try:
        op()
    except ValueError:
        return
    raise AssertionError(message)


def bundle(code, layout=None):
    body = root / "k2-style-profiles/assets/workspace"
    data = {"colours.min.css": b"html:not(.designer) .theme-entry {--icon-base-color:#274755;}",
            "workspace.css": layout or (body / "workspace.css").read_bytes().replace(b"__CODE__", code.encode()),
            "workspace.js": (body / "workspace.js").read_bytes().replace(b"__CODE__", code.encode())}
    return resources(code, data)


def main():
    tag = "abc-profile-assets"
    files, m = bundle("ABC")
    styles = m["runtimeStyleFileNames"]
    check = validate_files(files, tag)
    verify(not check, str(check[:3]))
    verify(bool(check_placement(m, {"controlType": tag})), "Never place the resource control")
    verify(validate_carrier(files, m) == "ABC", "Three letter tag")
    verify(validate_carrier(*bundle("TEST")) == "TEST", "Four letter tag")
    unscoped = b"html:not(.designer) [data-k2-workspace=\"ABC\"] a {display:block} "
    for unsafe in (b"body {color:red}", b"@media(max-width:320px){body{color:red}}",
                   b"@font-face{font-family:test}", b"@import 'global.css';",
                   b"html:not(.designer) .theme-entry a,aside{color:red}"):
        altered, _ = bundle("ABC", unscoped + unsafe)
        verify(validate_files(altered, tag), "Selector outside project accepted")
    verify(validate_css(files[styles[0]].decode(), tag, "ordinary.css", False), "Regular controls cannot opt in by tag")
    verify(validate_css(guard("ABC")+" .theme-entry {color:red}", tag, "design.css", True, profile="ABC"),
           "No Runtime rule in Designer")
    for name in list(files):
        copy = dict(files)
        copy[name] += b" /* changed */"
        must_refuse(lambda: validate_carrier(copy, m), "Unexpected change to "+name)
    damaged = dict(m)
    damaged["events"] = [{"id": "Click"}]
    must_refuse(lambda: validate_carrier(files, damaged), "Changed contract")
    print("PASS template integrity, isolated CSS, normal control scope, no placement and both tag lengths")

    # Deliberately tiny package-shaped fixtures. No K2 calls or vendor packages.
    meta = contract("ABC", m)
    with tempfile.TemporaryDirectory(prefix="k2-archive-check-") as temp:
        base = Path(temp).resolve()
        profile, control, pkg = base/"profile.json", base/"assets.zip", base/"local.kspx"
        with ZipFile(control, "w") as z:
            for name, data in files.items():
                z.writestr(name, data)
        name = "ABC.Workspace"
        profile.write_text(json.dumps(dict(styleProfile=dict(systemName=name, files=meta["files"]),
                                           hosting=dict(enabled=False, configureIis=False))), encoding="utf8")
        saved = [dict(Type=i["type"].capitalize(), Url=quote(i["url"], safe="")) for i in meta["files"]]
        def make(data, urls):
            with ZipFile(pkg, "w") as z:
                if data is not None:
                    z.writestr(tag+"_resource", b"data"+data)
                if urls is not None:
                    z.writestr("ABC_example.Workspace", json.dumps(dict(Name=name, Files=urls)))
        def inspect():
            return inspect_archive(pkg, profile, control)
        raw = control.read_bytes()
        make(raw, saved)
        verify(inspect()["checkedLinks"] == 3, "Expected all archive links")
        for data, links in [(None,saved), (raw[:-1],saved), (raw,None), (raw,saved[::-1]),
                            (raw,[dict(f,IsDisabled=True) for f in saved]),
                            (raw,[dict(f,Url=f["Url"].replace("fileName","fileHash")) for f in saved])]:
            make(data, links)
            must_refuse(inspect, "Incomplete local archive")
    print("PASS exact archive, missing or changed ZIP, absent profile, order, disabled file and stale URL")


if __name__ == "__main__":
    main()
