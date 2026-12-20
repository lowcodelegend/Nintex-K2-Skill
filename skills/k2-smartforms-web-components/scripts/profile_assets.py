"""An unplaced K2 control carrying a generated workspace's browser-safe profile files.

The package shape is deliberately narrow. Designer resources, registration,
route guard, filenames and marker are derived from the project, never supplied
as relaxed validation flags. Ordinary components still use the tag boundary.
"""
from __future__ import annotations

import argparse
import hashlib
import json
from pathlib import Path
import re
import sys

sys.path.insert(0, str(Path(__file__).resolve().parent))
TAG = re.compile(r"([a-z]{3,4})-profile-assets")
INPUTS = ("colours.min.css", "workspace.css", "workspace.js")
HANDLER = "/Runtime/Runtime/AnonymousResources.ashx"


def tag_for(code):
    if not re.fullmatch("[A-Z]{3,4}", code):
        raise ValueError("Use a three or four letter uppercase project code")
    return code.lower() + "-profile-assets"


def guard(code):
    return ('html:not(.designer):where(:not([data-designer="true"]):has('
            f'.runtime-form[data-k2-workspace="{code}"]))')


def digest(data):
    return hashlib.sha256(data).hexdigest()[:14]


def url(tag, name):
    kind = "STYLE" if name.endswith(".css") else "SCRIPT"
    return f"{HANDLER}?method=GETCUSTOMCONTROL{kind}FILE&controlName={tag}&fileName={name}"


def common(code, design=False):
    tag = tag_for(code)
    render = ('const note = document.createElement("span");\n'
              f'      note.textContent = "Apply {code}.Workspace to the Form. Leave this control unplaced.";\n'
              '      this.replaceChildren(note);') if design else 'this.hidden = true;'
    return f'''(function () {{
  "use strict";
  if (typeof K2BaseControl === "undefined" || customElements.get("{tag}")) return;
  customElements.define("{tag}", class extends K2BaseControl {{
    get Value() {{ return this._value || ""; }}
    set Value(value) {{
      const next = String(value ?? "");
      if (next === this.Value) return;
      this._value = next;
      if (window.K2?.RaisePropertyChanged) window.K2.RaisePropertyChanged(this,"Value");
    }}
    render() {{
      {render}
      this._hasRendered = true;
    }}
    connectedCallback() {{
      super.connectedCallback();
      this.render();
      this.dispatchEvent(new Event("Rendered"));
    }}
  }});
}}());
'''


def wrapped(code, body):
    tag = tag_for(code)
    if not body.startswith("/* k2style: designer-guard */") or 'var application = "' + code + '";' not in body:
        raise ValueError("Expected reviewed Runtime workspace code with the project guard")
    # Version the URL when either the template or the reviewed script changes.
    prefix = common(code) + rf'''(function () {{
  "use strict";
  if (document.documentElement.matches('.designer,[data-designer="true"]') || self !== top) return;
  const source = document.currentScript?.src;
  if (!source) return;
  const link = new URL(source);
  if (link.origin !== location.origin || link.pathname !== "{HANDLER}" ||
      link.searchParams.get("method") !== "GETCUSTOMCONTROLSCRIPTFILE" ||
      link.searchParams.get("controlName") !== "{tag}" ||
      link.searchParams.get("fileName") !== "%%FILE%%") return;
  if (!/^\/Runtime\/(?:Runtime\/)?Form\/{code}\.[^/]+\/?$/i.test(location.pathname)) return;
'''
    text = prefix + body + '\n}());\n'
    name = f"{tag}-enhance-{digest(text.encode())}.js"
    return name, text.replace("%%FILE%%", name).encode()


def resources(code, source):
    tag = tag_for(code)
    icon = tag + "-icon.svg"
    design = tag + "-design"
    entries = {
        icon: b'<svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 32 32"><path fill="#08645f" d="M3 3H29V29H3Z"/><path fill="#fff" d="M8 9H24V13H8ZM8 17H18V21H8Z"/></svg>',
        design + ".js": common(code, True).encode(),
        design + ".css": (tag + " {display:block;padding:8px;color:#183842;background:#eaf7f4;}\n").encode(),
    }
    styles = []
    for key, stem in zip(INPUTS[:2], ("palette", "layout")):
        text = source[key].decode("utf-8-sig")
        if "html:not(.designer) " not in text or guard(code) in text:
            raise ValueError("Expected unwrapped runtime-only profile CSS")
        scoped = text.replace("html:not(.designer) ", guard(code) + " ").encode()
        name = f"{tag}-{stem}-{digest(scoped)}.css"
        entries[name] = scoped
        styles.append(name)
    script, payload = wrapped(code, source[INPUTS[-1]].decode("utf-8-sig"))
    entries[script] = payload
    manifest = dict(tagName=tag, displayName=code+" Profile Assets",
                    description=f"Do not place on Forms or Views. Stores public CSS and JavaScript for {code}.Workspace.",
                    icon=icon, designtimeScriptFileNames=[design+".js"], designtimeStyleFileNames=[design+".css"],
                    runtimeStyleFileNames=styles, runtimeScriptFileNames=[script], datatypes=["Text"],
                    valuePropertyID="Value", supports=["Value"], events=[],
                    properties=[dict(id="Value", friendlyname="Value", type="string",
                                     initialvalue="", changesdisplay=True)])
    entries["manifest.json"] = json.dumps(manifest, indent=2).encode()
    return entries, manifest


def validate_carrier(files, manifest):
    """Reconstruct the exact template, including versioned resource names and roles."""
    match = TAG.fullmatch(str(manifest.get("tagName")))
    if not match:
        return None
    code = match[1].upper()
    try:
        styles = manifest["runtimeStyleFileNames"]
        script, = manifest["runtimeScriptFileNames"]
        if len(styles) != 2:
            raise ValueError()
        source = {name: files[file].replace(guard(code).encode(), b"html:not(.designer)")
                  for name, file in zip(INPUTS[:2], styles)}
        raw = files[script]
        start = raw.index(b"/* k2style: designer-guard */")
        source[INPUTS[-1]] = raw[start:-len(b"\n}());\n")]
        rebuilt, contract = resources(code, source)
        if manifest != contract or files != rebuilt:
            raise ValueError()
    except (IndexError, KeyError, AttributeError, TypeError, UnicodeError, ValueError) as exc:
        raise ValueError("Invalid profile carrier. Regenerate from the reviewed profile sources.") from exc
    return code


def contract(code, manifest):
    tag = tag_for(code)
    files = []
    for name in manifest["runtimeStyleFileNames"] + manifest["runtimeScriptFileNames"]:
        files.append(dict(type=name.rsplit(".", 1)[-1], url=url(tag, name),
                          source="carrier/"+name, target=name))
    return dict(tag=tag, package=tag+".zip", files=files)


def main():
    p = argparse.ArgumentParser(description=__doc__)
    p.add_argument("action", choices=("build", "verify"))
    p.add_argument("code")
    p.add_argument("style", type=Path)
    args = p.parse_args()
    from validate_web_component import _source_files, _zip_files, validate_files
    from package_control import package
    dest = args.style / "carrier"
    raw = {}
    for name in INPUTS:
        path = args.style / name
        if path.is_symlink() or path.resolve().parent != args.style.resolve() or not path.is_file():
            raise ValueError("Use regular profile sources")
        raw[name] = path.read_bytes()
    entries, manifest = resources(args.code, raw)
    meta = contract(args.code, manifest)
    archive = args.style / meta["package"]
    if args.action == "build":
        if archive.exists() or dest.exists():
            raise ValueError("Use a new carrier destination")
        dest.mkdir()
        for name, data in entries.items():
            (dest / name).write_bytes(data)
        package(dest, archive)
    else:
        if (dest.is_symlink() or dest.resolve().parent != args.style.resolve() or archive.is_symlink()
                or archive.resolve().parent != args.style.resolve() or _source_files(dest) != entries):
            raise ValueError("Carrier sources differ from the profile")
        package_files = _zip_files(archive.read_bytes())
        if package_files != entries:
            raise ValueError("Carrier ZIP differs from the profile")
        errors = validate_files(package_files, meta["tag"])
        if errors:
            raise ValueError("\n".join(errors[:3]))
    meta["sha256"] = hashlib.sha256(archive.read_bytes()).hexdigest().upper()
    print(json.dumps(meta, separators=(",", ":")))


if __name__ == "__main__":
    try:
        main()
    except (OSError, UnicodeError, ValueError) as exc:
        raise SystemExit("Profile carrier validation failed: " + str(exc))
