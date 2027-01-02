"""Validate the CSS K2 may also load on a document with no control instances.

Use the same syntax parser for directory, ZIP and registration preflight. Only
explicitly supported syntax is admitted. No regex selector splitting.
"""
from __future__ import annotations

import hashlib
import re
import sys
from pathlib import Path

_VENDOR = Path(__file__).resolve().parent / "vendor"
_SHA256 = "850f6742860c6f7875e727690f74ba30ee8bbf235a7a34bb00da72520b8e7270"


def _vendor_digest():
    """One hash over the names and contents of every bundled source file, whatever the line endings."""
    total = hashlib.sha256()
    for name in sorted(p.relative_to(_VENDOR).as_posix() for p in _VENDOR.rglob("*.py")):
        total.update(name.encode() + b"\0" + (_VENDOR / name).read_bytes().replace(b"\r\n", b"\n") + b"\0")
    return total.hexdigest()


if _vendor_digest() != _SHA256:
    raise RuntimeError("Missing or modified CSS validator dependency in scripts/vendor.")
sys.path.insert(0, str(_VENDOR))

import tinycss2 as css  # noqa: E402

_GROUPS = {"media", "supports", "container", "starting-style"}
_THEME = {"--icon-base-color", "--icon-accent-color", "--icon-base-secondary-color", "--icon-attention-color"}


def _parts(tokens):
    return [t for t in tokens if t.type not in ("whitespace", "comment")]


def _branches(tokens):
    # Parser groups function, [] and () contents into individual tokens.
    branch = []
    for token in tokens:
        if token == ",":
            yield branch
            branch = []
        else:
            branch.append(token)
    yield branch


def _anchor(branch, tag, designer):
    """Return 'control', 'wrapper', or None for an escaping selector."""
    head = _parts(branch)
    if not head:
        return None
    if any(t in ("+", "~", "||", "|", "&") for t in head):
        # Do not allow sibling or column selectors to leave the host.
        return None
    if head[0].type == "ident" and head[0].value == tag:
        return "control"
    if (len(head) >= 2 and head[0] == ":" and head[1].type == "function"
            and head[1].lower_name == "host"):
        args = _parts(head[1].arguments)
        if len(args) == 1 and args[0].type == "ident" and args[0].value == tag:
            return "control"
    if designer:
        # Only the two exact Control Dojo width wrappers. No combinator,
        # descendant, attribute wildcard or tag-independent wrapper.
        selector = css.serialize(branch).strip()
        target = r"""\[customtag\s*=\s*(["'])""" + re.escape(tag) + r"""\1\]"""
        if re.fullmatch(r"(?:#pgWizard\s+\.form-control|\.controlwrapper)" + target, selector):
            return "wrapper"
    return None


def _resources(tokens, report):
    for t in tokens:
        if t.type == "error":
            report(t, "invalid CSS value")
        if t.type == "url" or t.type == "function" and t.lower_name == "url":
            args = _parts(t.arguments) if t.type == "function" else []
            url = t.value if t.type == "url" else (
                args[0].value if len(args) == 1 and args[0].type == "string" else "")
            if not re.fullmatch(r"(?:#[\w.-]+|\{\{[\w .-]+\}\}|data:image/(?:png|gif|jpeg|webp);base64,[a-zA-Z0-9+/=]+)", url):
                report(t, "use a packaged {{filename}} or local image reference")
        elif t.type == "function":
            if t.lower_name in ("image-set", "-webkit-image-set", "paint", "element", "src"):
                report(t, "use a packaged image via url() instead of " + t.name + "()")
            _resources(t.arguments, report)
        elif t.type == "{} block":
            report(t, "nested declaration blocks are not supported")
        elif t.type in ("() block", "[] block"):
            _resources(t.content, report)


def validate_css(text: str, tag: str, filename: str, designer: bool, *, profile=None) -> list[str]:
    # The separate carrier contract must already have matched. Never enable this for
    # Designer CSS, ordinary controls, placement checks or the Designer CSSOM audit.
    if profile:
        from profile_assets import guard, tag_for
        if designer or tag != tag_for(profile):
            return [f"{filename}: invalid profile scope"]
        prefix = guard(profile) + " "
        marker = f'[data-k2-workspace="{profile}"]'
    errors = []

    def report(token, message):
        if len(errors) < 30:
            errors.append(f"{filename}:{token.source_line}:{token.source_column}: {message}")

    def declarations(rule, wrapper=False):
        for d in css.parse_blocks_contents(rule.content, skip_comments=True, skip_whitespace=True):
            if d.type != "declaration":
                report(d, "flatten nested CSS and scope each complete selector")
                continue
            if wrapper:
                allowed = {"width": "100%", "max-width": "none", "display": "block"}
                if d.important or allowed.get(d.lower_name) != css.serialize(d.value).strip().lower():
                    report(d, "Designer wrapper permits width 100%, max-width none or display block only")
            if d.name in _THEME and not profile:
                report(d, "consume the K2 theme variable with a fallback instead of defining " + d.name)
            _resources(d.value, report)

    def rules(items, depth=0):
        for rule in items:
            if depth > 12:
                report(rule, "too many nested conditional rules")
                return
            if rule.type == "at-rule":
                if rule.lower_at_keyword in _GROUPS and rule.content is not None:
                    rules(css.parse_rule_list(rule.content, skip_comments=True, skip_whitespace=True), depth + 1)
                elif not profile and rule.lower_at_keyword == "keyframes" and rule.content is not None:
                    names = _parts(rule.prelude)
                    if len(names) != 1 or names[0].type != "ident" or not names[0].value.startswith(tag + "-"):
                        report(rule, "prefix animation names with " + tag + "-")
                    for step in css.parse_rule_list(rule.content, skip_comments=True, skip_whitespace=True):
                        if step.type != "qualified-rule" or not re.fullmatch(
                                r"(?:from|to|\d+(?:\.\d+)?%)(?:\s*,\s*(?:from|to|\d+(?:\.\d+)?%))*",
                                css.serialize(step.prelude).strip()):
                            report(step, "invalid keyframe step")
                        else:
                            declarations(step)
                else:
                    report(rule, "global or unsupported @" + rule.at_keyword + " rule")
            elif rule.type == "qualified-rule":
                wrapper = False
                for branch in _branches(rule.prelude):
                    if profile:
                        # Every branch, including each branch inside @media, must require
                        # the project marker on a non-Designer page before matching.
                        value = css.serialize(branch).strip()
                        rest = value[len(prefix):]
                        if not value.startswith(prefix) or not rest.startswith((".theme-entry", marker, ".runtime-form"+marker)):
                            report(rule, "missing the exact Runtime project guard")
                        continue
                    anchor = _anchor(branch, tag, designer)
                    if not anchor:
                        sample = css.serialize(branch).strip().replace("\n", " ")[:100]
                        report(next(iter(_parts(branch)), rule),
                               f"unscoped selector {sample!r}. Start each selector with {tag} or :host({tag}).")
                    wrapper |= anchor == "wrapper"
                declarations(rule, wrapper)
            else:
                report(rule, "invalid stylesheet syntax")

    if "\x00" in text or "</style" in text.lower():
        return [f"{filename}: invalid CSS text"]
    try:
        rules(css.parse_stylesheet(text, skip_comments=True, skip_whitespace=True))
    except (RecursionError, ValueError, UnicodeError):
        errors.append(f"{filename}: CSS cannot be parsed safely")
    return errors


def _designer_input():
    # CSSOM input from the isolated page. Do not echo selectors, URLs or data.
    import json
    if sys.argv[1:] != ["--designer-stdin"]:
        return 2
    sample = sys.stdin.buffer.read(4 * 1024 * 1024 + 1)
    if len(sample) > 4 * 1024 * 1024:
        return 2
    records = json.loads(sample)
    if not isinstance(records, list) or not records:
        return 2
    for item in records:
        tag = item["tag"]
        if (not re.fullmatch("[a-z][a-z0-9]*(?:-[a-z0-9]+)+", tag)
                or validate_css(item["text"], tag, "Designer", True)):
            return 2
    print("OK")
    return 0


if __name__ == "__main__":
    raise SystemExit(_designer_input())
