"""Read-only local inspection of a Style Profile and its unplaced control in a KSPX.

No extraction, registration, K2 login, import or network access. An inventory
or a matching filename alone cannot establish that the ZIP survived packaging.
"""
import argparse
import hashlib
import io
import json
from pathlib import Path
import re
from urllib.parse import unquote
from zipfile import ZipFile, BadZipFile


def require(condition, why):
    if not condition:
        raise ValueError(why)


def unique(rows):
    result = {}
    for key, value in rows:
        require(key not in result, "Duplicate JSON key")
        result[key] = value
    return result


def decode(data):
    return json.loads(data.decode("utf-8-sig"), object_pairs_hook=unique)


def safe_entries(archive):
    rows = archive.infolist()
    require(len(rows) <= 10000, "Review unusually large archive")
    require(len({item.filename.casefold() for item in rows}) == len(rows), "Duplicate entry")
    return rows


def inspect_archive(kspx, profile, control):
    require(control.stat().st_size <= 32 * 1024 * 1024, "Review a control ZIP over 32 MiB separately")
    require(profile.stat().st_size <= 1024 * 1024, "Unexpected manifest size")
    raw = control.read_bytes()
    plan = decode(profile.read_bytes())
    style = plan["styleProfile"]
    name = style["systemName"]
    require(not plan["hosting"].get("enabled") and not plan["hosting"].get("configureIis"),
            "Expected a packaged profile")
    with ZipFile(io.BytesIO(raw)) as z:
        items = safe_entries(z)
        require(sum(i.file_size for i in items) <= 64 * 1024 * 1024, "Review oversized control")
        m = decode(z.read("manifest.json"))
        tag = m["tagName"]
        require(re.fullmatch(r"[a-z][a-z0-9]*(?:-[a-z0-9]+)+", tag), "Invalid carrier tag")
        digest = hashlib.sha256(raw).hexdigest().upper()
        if "packaged" in plan:
            require(plan["packaged"]["tag"] == tag and plan["packaged"]["sha256"] == digest, "Wrong carrier ZIP")
        links = []
        for role, kind, method in (("runtimeStyleFileNames", "css", "STYLE"), ("runtimeScriptFileNames", "js", "SCRIPT")):
            for file in m[role]:
                require(file.startswith(tag+"-") and re.fullmatch(r"[\w.-]+\."+kind, file) and len(z.read(file)) > 0,
                        "Expected a named Runtime resource")
                url = ("/Runtime/Runtime/AnonymousResources.ashx?method=GETCUSTOMCONTROL" + method +
                       "FILE&controlName=" + tag + "&fileName=" + file)
                links.append((kind, url))
        require(links and len(set(links)) == len(links) and links == [(f["type"], f["url"]) for f in style["files"]],
                "Declared resources and ordered profile links differ")
    with ZipFile(kspx) as z:
        rows = safe_entries(z)
        candidates = [r for r in rows if r.filename.startswith(tag+"_")]
        require(len(candidates) == 1 and candidates[0].file_size <= 128*1024*1024, "Missing or ambiguous control member")
        require(z.read(candidates[0]).count(raw) == 1, "Embedded control ZIP differs from reviewed bytes")
        # K2 prefixes the encoded profile name with a generated key. Identify the
        # definition by its actual JSON name, not by the container's display name.
        selected = []
        budget = 64 * 1024 * 1024
        for r in rows:
            if r.file_size > 2 * 1024 * 1024 or r in candidates:
                continue
            budget -= r.file_size
            require(budget >= 0, "Review large inventories separately")
            data = z.read(r)
            if b'"Files"' not in data or not data.lstrip(b'\xef\xbb\xbf \t\r\n').startswith(b"{"):
                continue
            item = decode(data)
            if item.get("Name") == name:
                selected.append(item)
        require(len(selected) == 1, "Missing or ambiguous Style Profile")
        files = selected[0]["Files"]
        require(not any(f.get("IsDisabled") for f in files), "Disabled profile file")
        require([(f["Type"].lower(), unquote(f["Url"])) for f in files] == links,
                "Stored profile type, order or filename URL differs")
    return dict(profile=name, control=tag, zipSha256=digest, checkedLinks=len(links), imported=False)


if __name__ == "__main__":
    args = argparse.ArgumentParser(description=__doc__)
    for key in ("kspx", "profile", "control"):
        args.add_argument(key, type=Path)
    options = args.parse_args()
    try:
        print(json.dumps(inspect_archive(options.kspx, options.profile, options.control)))
    except (OSError, BadZipFile, RuntimeError, KeyError, ValueError, TypeError, AttributeError) as exc:
        raise SystemExit(f"Check package members before release. {exc}")
