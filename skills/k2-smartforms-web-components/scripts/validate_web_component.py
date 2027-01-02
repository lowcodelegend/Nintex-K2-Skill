#!/usr/bin/env python3
"""Validate a Nintex Automation K2 5.9+ Web Component control source."""

from __future__ import annotations

import argparse
import io
import stat
import os
import subprocess
import xml.etree.ElementTree as ET
import zipfile
import json
import re
import sys
from collections import Counter
from pathlib import Path

sys.path.insert(0, str(Path(__file__).resolve().parent))
from control_css import validate_css
from profile_assets import TAG as CARRIER_TAG, validate_carrier


LEGACY_PATTERNS = {
    "legacy binary": re.compile(r"\.(?:dll|exe|pdb)$", re.I),
    "legacy project": re.compile(r"\.(?:cs|csproj|sln|resx)$", re.I),
    "legacy control definition": re.compile(r"(?:definition|controltype).*\.(?:xml|config)$", re.I),
}
LEGACY_TEXT = re.compile(
    r"\b(?:controlutil(?:\.exe)?|ControlTypeDefinition|"
    r"SourceCode\.Forms\.Controls\.Web\.SDK|class\s+\w+\s*:\s*BaseControl|"
    r"strong[- ]name|gacutil)\b",
    re.I,
)
RESERVED_TAGS = {"annotation-xml", "color-profile", "font-face", "font-face-src",
                 "font-face-uri", "font-face-format", "font-face-name", "missing-glyph"}
TAG_RE = re.compile(r"^[a-z][a-z0-9]*(?:-[a-z0-9]+)+$")
WIDTH_RE = re.compile(r"^(?:|(?:0|[1-9]\d{0,4})|(?:0|[1-9]\d{0,4})px|(?:\d{1,2}(?:\.\d+)?|100(?:\.0+)?)%)$")
RESOURCE_KEYS = (
    "designtimeScriptFileNames",
    "runtimeScriptFileNames",
    "designtimeStyleFileNames",
    "runtimeStyleFileNames",
    "imageFileNames",
)
REQUIRED_KEYS = (
    "displayName",
    "tagName",
    "icon",
    "designtimeScriptFileNames",
    "runtimeScriptFileNames",
    "designtimeStyleFileNames",
    "runtimeStyleFileNames",
)
RESERVED_PROPERTIES = {"TabIndex", "ControlExpression"}
ALLOWED_PROPERTY_TYPES = {"string", "text", "bool", "drop", "int", "listdata", "list"}


def _strings(value: object) -> list[str]:
    return [item for item in value if isinstance(item, str)] if isinstance(value, list) else []


# Local validation budgets, independent of the target's IIS request limit.
MAX_ARCHIVE = 32 * 1024 * 1024
MAX_EXPANDED = 64 * 1024 * 1024
MAX_ENTRIES = 512


def _check_name(name: str):
    if not name or re.search(r'[\\:*?"<>|\x00-\x1f]', name):
        raise ValueError("Unsafe resource path in package")
    for part in name.split("/"):
        if (not part or part.startswith(".") or part[-1] in " ."
                or re.fullmatch(r"(?:CON|NUL|AUX|PRN|COM\d|LPT\d)(?:\..*)?", part, re.I)):
            raise ValueError("Unsafe resource path in package: " + name)


def _collect(records):
    files = {}
    leaves = set()
    total = 0
    for name, size, read in records:
        _check_name(name)
        leaf = name.rsplit("/", 1)[-1].casefold()
        if leaf in leaves:
            raise ValueError("Duplicate filename anywhere in the package: " + leaf)
        leaves.add(leaf)
        total += size
        if len(files) >= MAX_ENTRIES or size < 0 or total > MAX_EXPANDED:
            raise ValueError("Package exceeds the validation size or entry budget")
        if name == "manifest.json" and size > 1048576:
            raise ValueError("Manifest exceeds 1 MiB")
        data = read()
        if len(data) != size:
            raise ValueError("File changed during validation: " + name)
        files[name] = data
    return files


def _source_files(root):
    def walk(folder):
        for p in sorted(folder.iterdir()):
            if p.is_symlink() or getattr(p.lstat(), "st_file_attributes", 0) & stat.FILE_ATTRIBUTE_REPARSE_POINT:
                raise ValueError("Linked control resources are not allowed: " + p.name)
            if p.is_dir():
                _check_name(p.name)
                yield from walk(p)
            elif p.is_file():
                yield p.relative_to(root).as_posix(), p.stat().st_size, p.read_bytes
            else:
                raise ValueError("Only regular files can be packaged")
    if not root.is_dir() or root.is_symlink() or getattr(root.lstat(), "st_file_attributes", 0) & stat.FILE_ATTRIBUTE_REPARSE_POINT:
        raise ValueError("Expected a regular control source directory")
    return _collect(walk(root))


def _zip_files(raw):
    if len(raw) > MAX_ARCHIVE:
        raise ValueError("ZIP exceeds 32 MiB validation budget")
    with zipfile.ZipFile(io.BytesIO(raw)) as archive:
        def entries():
            if len(archive.infolist()) > MAX_ENTRIES:
                raise ValueError("Too many ZIP entries")
            for entry in archive.infolist():
                if entry.orig_filename != entry.filename or entry.flag_bits & 1 or stat.S_ISLNK(entry.external_attr >> 16):
                    raise ValueError("Ambiguous, linked or encrypted ZIP member")
                if entry.is_dir():
                    _check_name(entry.filename[:-1])
                    continue
                if entry.compress_type not in {zipfile.ZIP_DEFLATED, zipfile.ZIP_STORED}:
                    raise ValueError("Use a stored or deflated ZIP")
                yield entry.filename, entry.file_size, lambda: archive.read(entry)
        return _collect(entries())


def _unique(pairs):
    result = {}
    seen = set()
    for key, value in pairs:
        if key.casefold() in seen:
            raise ValueError("Ambiguous JSON key " + key)
        seen.add(key.casefold())
        result[key] = value
    return result


def _manifest(files):
    if "manifest.json" not in files:
        raise ValueError("manifest.json must exist at the control root")
    return json.loads(files["manifest.json"].decode("utf-8-sig"), object_pairs_hook=_unique)


def _check_scripts(mode, manifest, text):
    """Conservative checks of the bundled class pattern, not a JS sandbox."""
    tag = re.escape(manifest["tagName"])
    supports = _strings(manifest.get("supports"))
    issues = []
    for required in ("define", "get"):
        if not re.search(r"\bcustomElements\s*\.\s*" + required + r"""\s*\(\s*["']""" + tag + r"""["']""", text):
            issues.append(f"use customElements.{required} with the literal manifest tag")
    if not re.search(r"\bextends\s+(?:window\.)?K2BaseControl\b", text):
        issues.append("extend K2BaseControl")
    for support in ("Value", "Width", "Height", "IsVisible", "IsEnabled", "IsReadOnly", "TabIndex"):
        if support in supports and not all(re.search(rf"\b{access}\s+{support}\s*\(", text) for access in ("get", "set")):
            issues.append(f"{support} support requires both getter and setter")
    if "DataBinding" in supports and not re.search(
            r"\blistItemsChangedCallback\s*\([^)]*\)\s*\{[\s\S]*?\.NewItems\b", text):
        issues.append("listItemsChangedCallback must consume the K2 NewItems array")
    if "K2.RaiseEvent" in text:
        issues.append("use dispatchEvent with the declared event ID")
    if re.search(r"""document\s*\.\s*(?:createElement\s*\(\s*['"](?:style|link|script)['"]|head\s*\.|body\s*\.\s*(?:style|classList|append|innerHTML)|adoptedStyleSheets|write\s*\()""", text):
        issues.append("do not inject global styles, scripts or document changes")
    if mode == "designtime" and re.search(r"\b(?:fetch|XMLHttpRequest|WebSocket|EventSource)\s*\(|\$\s*\.\s*ajax\s*\(", text):
        issues.append("Designer preview must use local sample data")
    if re.search(r"<\s*(?:style|script)\b|<\s*link\b[^>]*stylesheet", text, re.I):
        issues.append("keep JS and CSS in their declared resource files")
    if re.search(r"\b(?:ensureShadow|attachShadow)\s*\(", text) and manifest.get(mode + "StyleFileNames"):
        names = _strings(manifest.get(mode + "StyleFileNames"))
        prefix = manifest["tagName"] + "-"
        if not any(name.split("/")[-1].startswith(prefix) for name in names):
            issues.append("prefix shadow stylesheet filenames with " + prefix + " to isolate the K2 style cache")
        if "ControlStyles" not in text or "loadStyleResources" not in text:
            issues.append("load packaged shadow CSS using SourceCode.Forms.ControlStyles.loadStyleResources")
        for key in ("RuntimeStyleFileNames", "DesigntimeStyleFileNames"):
            if not re.search(r"\." + key + r"\s*=", text):
                issues.append("initialize the array fallback for " + key)
    if mode == "runtime":
        if manifest.get("methods") and not re.search(r"\bexecute\s*\(", text):
            issues.append("implement execute(objInfo) for declared methods")
        if "Validate" in supports and ("Value" not in supports or not re.search(r"\bValidate\s*\(", text)):
            issues.append("Validate support needs Value and a case-sensitive Validate() returning a boolean")
        for event in manifest["events"] if isinstance(manifest.get("events"), list) else []:
            if not isinstance(event, dict) or not isinstance(event.get("id"), str):
                continue
            name = event["id"]
            if event.get("displayname", name) != name:
                issues.append("match the event displayname to its ID: " + name)
            if not re.search(r"""\bdispatchEvent\s*\(\s*new\s+(?:Custom)?Event\s*\(\s*['"]""" + re.escape(name) + r"""['"]""", text):
                issues.append("dispatch declared DOM event " + name)
    return [mode + ": " + message for message in issues]


def _check_svg(text, filename):
    try:
        if re.search(r"<!\s*(?:ENTITY|DOCTYPE)|<\?xml-stylesheet", text, re.I):
            raise ValueError("external declarations")
        # Entities and DOCTYPE were refused above, so expansion and external entity attacks cannot start.
        root = ET.fromstring(text)
        if root.tag.split("}")[-1] != "svg":
            raise ValueError("missing SVG root")
        for element in root.iter():
            if element.tag.split("}")[-1].lower() in {
                    "script", "style", "foreignobject", "iframe", "object", "embed",
                    "animate", "animatemotion", "animatetransform", "set", "link"}:
                raise ValueError("use a static SVG with presentation attributes")
            for name, value in element.attrib.items():
                key = name.split("}")[-1].lower()
                if (key.startswith("on") or key in {"style", "src", "base"}
                        or key == "href" and not re.fullmatch(r"#[\w.-]+", value)
                        or re.search(r"url\s*\(", value, re.I) and not re.fullmatch(r"url\(#[\w.-]+\)", value)):
                    raise ValueError("active or external SVG content")
    except (ET.ParseError, ValueError) as exc:
        return [filename + ": " + str(exc)]
    return []


def _syntax_check(filename, data):
    # Compile only. Never run code from a supplied package during validation.
    node = next((Path(p) / "node.exe" for p in os.get_exec_path()
                 if Path(p).is_absolute() and (Path(p) / "node.exe").is_file()), None)
    if not node:
        return ["Node.js is required on PATH for offline script syntax checks"]
    try:
        result = subprocess.run([str(node), "--check", "-"], input=data, timeout=10,
                                stdout=subprocess.DEVNULL, stderr=subprocess.PIPE,
                                env={})
        if result.returncode:
            line = re.search(rb"\[stdin\]:(\d+)", result.stderr)
            location = ":" + line.group(1).decode() if line else ""
            return [filename + location + ": JavaScript syntax check failed"]
    except (subprocess.TimeoutExpired, OSError):
        return [filename + ": could not complete JavaScript syntax check"]
    return []


def validate_files(files: dict[str, bytes], expected_tag=None) -> list[str]:
    errors = []
    manifest = _manifest(files)
    if not isinstance(manifest, dict):
        return ["manifest.json root must be an object."]
    for key in ("supports", "properties", "events"):
        if not isinstance(manifest.get(key), list):
            errors.append(f"{key} must be an array")
    if isinstance(manifest.get("supports"), list) and any(not isinstance(v, str) or not v for v in manifest["supports"]):
        errors.append("supports must list property names")
    for key in ("tagName", "displayName", "icon"):
        if not isinstance(manifest.get(key), str) or not manifest[key].strip():
            errors.append("Expected non-empty string " + key)
    if expected_tag and manifest.get("tagName") != expected_tag:
        errors.append("Expected tag differs from manifest.tagName")
    for key in REQUIRED_KEYS:
        if key not in manifest or manifest[key] in (None, "", []):
            errors.append(f"manifest.json requires {key}.")

    tag = manifest.get("tagName")
    if not isinstance(tag, str) or not TAG_RE.fullmatch(tag):
        errors.append("tagName must be a lowercase kebab-case custom-element name containing a hyphen.")

    if isinstance(tag, str) and tag in RESERVED_TAGS:
        errors.append("The browser reserves this custom element name: " + tag)
    if re.sub(" +", "-", str(manifest.get("displayName", "")).strip().lower()) != tag:
        errors.append("K2 derives registration name from displayName. Match tagName, e.g. Service Case Gantt and service-case-gantt.")

    supports = _strings(manifest.get("supports", []))
    properties = manifest.get("properties", [])
    events = manifest.get("events", [])
    methods = manifest.get("methods", [])
    if not isinstance(properties, list):
        errors.append("properties must be an array.")
        properties = []
    if not isinstance(events, list):
        errors.append("events must be an array.")
        events = []
    if not isinstance(methods, list):
        errors.append("methods must be an array.")
        methods = []

    prop_ids: list[str] = []
    if len(supports) != len(set(supports)):
        errors.append("Repeated supports entry")
    listdata = 0
    for index, prop in enumerate(properties):
        if not isinstance(prop, dict):
            errors.append(f"properties[{index}] must be an object.")
            continue
        prop_id = prop.get("id")
        prop_type = str(prop.get("type", "")).lower()
        if not isinstance(prop_id, str) or not prop_id:
            errors.append(f"properties[{index}] requires id.")
        else:
            prop_ids.append(prop_id)
            if any(re.search(r"[\x00-\x1f\\]", str(label)) for label in (prop_id,prop.get("friendlyname",""))):
                errors.append(f"Invalid property label or ID at index {index}")
            if prop_id in RESERVED_PROPERTIES:
                errors.append(f"{prop_id} is reserved and may appear only in supports.")
        if prop_type not in ALLOWED_PROPERTY_TYPES:
            errors.append(f"Property {prop_id or index} has unsupported type '{prop_type}'.")
        if prop_type == "listdata":
            listdata += 1
        if prop_type == "drop":
            items = prop.get("dropitems")
            if not isinstance(items, list) or not items:
                errors.append(f"Drop property {prop_id or index} requires non-empty dropitems.")
        if prop_id == "Width":
            initial = "" if prop.get("initialvalue") is None else str(prop.get("initialvalue"))
            if not WIDTH_RE.fullmatch(initial):
                errors.append(
                    "Width initialvalue must be empty, a whole number, <=32767px, or a percentage <=100%."
                )
            else:
                numeric = re.match(r"^(\d+)(?:px)?$", initial)
                if numeric and int(numeric.group(1)) > 32767:
                    errors.append("Width initialvalue cannot exceed 32767px.")
    if listdata > 1:
        errors.append("A K2 Web Component may declare at most one listdata property.")
    if "DataBinding" in supports and listdata != 1:
        errors.append("DataBinding support requires exactly one listdata property.")
    if listdata and "DataBinding" not in supports:
        errors.append("A listdata property requires DataBinding support.")
    if "ControlExpression" in supports and "Value" not in supports:
        errors.append("ControlExpression support requires Value support.")
    for duplicate, count in Counter(name.casefold() for name in prop_ids).items():
        if count > 1:
            errors.append(f"Duplicate property id: {duplicate}.")

    for collection_name, collection in (("event", events), ("method", methods)):
        ids = []
        for index, item in enumerate(collection):
            if not isinstance(item, dict) or not isinstance(item.get("id"), str) or not item["id"]:
                errors.append(f"{collection_name}s[{index}] requires id.")
            else:
                ids.append(item["id"])
        for duplicate, count in Counter(name.casefold() for name in ids).items():
            if count > 1:
                errors.append(f"Duplicate {collection_name} id: {duplicate}.")

    declared = {"manifest.json"}
    for key in RESOURCE_KEYS:
        entries = manifest.get(key, [])
        if not isinstance(entries, list) or any(not isinstance(v, str) or not v for v in entries):
            errors.append(f"{key} must be an array of filenames")
            continue
        if len(set(entries)) != len(entries):
            errors.append("Duplicate reference within " + key)
        for relative in entries:
            ext = Path(relative).suffix.lower()
            expected = {".js"} if "Script" in key else {".css"} if "Style" in key else {".png", ".jpeg", ".jpg", ".svg", ".gif"}
            if ext not in expected:
                errors.append(f"Unexpected extension in {key}: {relative}")
            declared.add(relative)
    icon = manifest.get("icon")
    if isinstance(icon, str):
        if Path(icon).suffix.lower() not in {".svg", ".jpg", ".jpeg", ".png"}:
            errors.append("Expected an image icon")
        declared.add(icon)
    for relative in sorted(declared):
        _check_name(relative)
        if relative not in files:
            errors.append("Declared resource not found: " + relative)
    try:
        profile_code = validate_carrier(files, manifest)
    except ValueError as exc:
        return errors + [str(exc)]
    texts = {}
    for relative, data in files.items():
        if relative not in declared:
            errors.append("Undeclared resource: " + relative)
        path = Path(relative)
        for label, pattern in LEGACY_PATTERNS.items():
            if pattern.search(path.name):
                errors.append(f"{label} is forbidden: {relative}")
        if path.suffix.lower() not in {".js", ".css", ".json", ".svg"}:
            continue
        text = data.decode("utf-8-sig")
        if path.suffix.lower() == ".svg":
            errors.extend(_check_svg(text, relative))
        elif path.suffix.lower() == ".js":
            errors.extend(_syntax_check(relative, data))
        texts[relative] = text
        match = LEGACY_TEXT.search(text)
        if match:
            errors.append(f"Legacy custom-control token '{match.group(0)}' is forbidden: {relative}")
        if path.suffix.lower() == ".css" and isinstance(tag, str) and TAG_RE.fullmatch(tag):
            design_only = relative in _strings(manifest.get("designtimeStyleFileNames")) and relative not in _strings(manifest.get("runtimeStyleFileNames"))
            scope = profile_code if relative in _strings(manifest.get("runtimeStyleFileNames")) else None
            errors.extend(validate_css(text, tag, relative, design_only, profile=scope))
            if re.search(r":host\b", text, re.I) and not path.name.startswith(tag + "-"):
                errors.append(f"{relative}: prefix shadow stylesheet filenames with {tag}- to isolate the K2 style cache")
        if path.suffix.lower() in {".css", ".js"}:
            for ref in re.findall(r"\{\{([\w .-]+)\}\}", text):
                if ref not in files:
                    errors.append(f"{relative}: missing packaged reference {ref}")
    if isinstance(tag, str) and TAG_RE.fullmatch(tag):
        for mode in ("designtime", "runtime"):
            scripts = _strings(manifest.get(mode + "ScriptFileNames"))
            errors.extend(_check_scripts(mode, manifest, "\n".join(texts.get(s, "") for s in scripts)))
    return sorted(set(errors))


def validate(source: Path) -> list[str]:
    try:
        return validate_files(_source_files(source))
    except (OSError, ValueError, RecursionError) as exc:
        return [str(exc)]


def check_placement(manifest, plan):
    if CARRIER_TAG.fullmatch(str(manifest.get("tagName", ""))):
        return ["Profile assets must remain unplaced. Apply the Style Profile to the Form."]
    """Support a generated Web Component placement or a complete SmartForms manifest."""
    tag = manifest["tagName"]
    if "application" in plan:
        app = plan["application"]
        nodes = [*app.get("views", []), *app.get("forms", [])]
        candidates = [p for node in nodes for p in node.get("webComponents", [])]
    else:
        candidates = [plan]
    targets = [p for p in candidates if p.get("controlType") == tag]
    if not targets:
        return ["No SmartForms placement for " + tag]
    expected = {"Icon": manifest["icon"], "TagName": tag}
    for key in RESOURCE_KEYS[:4]:
        expected[key[0].upper() + key[1:]] = ",".join(manifest[key])
    return [f"Placement {i} for {tag} differs from the package in {key}"
            for i, node in enumerate(targets) for key, value in expected.items()
            if node.get("properties", {}).get(key) != value]


def main() -> int:
    parser = argparse.ArgumentParser(description=__doc__)
    origin = parser.add_mutually_exclusive_group(required=True)
    origin.add_argument("--source", type=Path)
    origin.add_argument("--package", type=Path)
    origin.add_argument("--stdin-zip", action="store_true")
    parser.add_argument("--tag")
    parser.add_argument("--match-source", type=Path)
    parser.add_argument("--placement", type=Path)
    args = parser.parse_args()
    try:
        if args.source:
            files = _source_files(args.source)
        elif args.package:
            with args.package.open("rb") as f:
                files = _zip_files(f.read(MAX_ARCHIVE + 1))
        else:
            files = _zip_files(sys.stdin.buffer.read(MAX_ARCHIVE + 1))
        errors = validate_files(files, args.tag)
        if args.match_source:
            if not args.package or _source_files(args.match_source) != files:
                errors.append("ZIP contents differ from the tested source directory")
        if args.placement and not errors:
            plan = json.loads(args.placement.read_text(encoding="utf-8-sig"))
            errors.extend(check_placement(_manifest(files), plan))
        if not errors:
            print("Modern K2 Web Component: OK (" + _manifest(files)["tagName"] + ")")
            return 0
    except (OSError, ValueError, zipfile.BadZipFile, RuntimeError, RecursionError, EOFError) as exc:
        errors = [str(exc)]
    for error in errors[:40]:
        print("ERROR: " + error[:450], file=sys.stderr)
    return 2


if __name__ == "__main__":
    raise SystemExit(main())
