"""Read only the installed K2 trial runner's receipts. Never execute a candidate file."""
import hashlib
import json
import re
import stat
from datetime import datetime
from pathlib import Path

WAVES = ("native",)
STEPS = [("native", x) for x in ("Generate", "Deploy", "Test", "Inspect", "Export", "Verify")]


class Missing(Exception):
    """No observation. This is different from a failed assertion."""


class Broken(Exception):
    """A receipt contradicts the acceptance test."""


def expect(condition, message):
    if not condition:
        raise Broken(message)


def strict_json(text):
    def object_pairs(items):
        result = {}
        for k, v in items:
            if k.casefold() in result:
                raise ValueError("Duplicate JSON key")
            result[k.casefold()] = (k, v)
        return dict(result.values())

    def invalid(_):
        raise ValueError("Invalid number")

    return json.loads(text, object_pairs_hook=object_pairs, parse_constant=invalid)


def plain(path):
    path = Path(path).absolute()
    # Check the original path before following any directory links.
    for p in (path, *path.parents):
        st = p.lstat()
        if stat.S_ISLNK(st.st_mode) or getattr(st, "st_file_attributes", 0) & stat.FILE_ATTRIBUTE_REPARSE_POINT:
            raise ValueError("Use a plain local path, without junctions or links.")
    return path


def bytes_of(path, limit=16 * 1024**2):
    file = plain(path)
    if not file.is_file() or file.stat().st_size > limit:
        raise ValueError("Expected a bounded regular file.")
    return file.read_bytes()


def digest(raw):
    return hashlib.sha256(raw).hexdigest().upper()


def read(path, limit=16 * 1024**2):
    return strict_json(bytes_of(path, limit).decode("utf-8-sig"))


def stamp(raw):
    date = datetime.fromisoformat(raw.replace("Z", "+00:00"))
    expect(date.utcoffset() is not None, "Receipt needs an explicit UTC offset.")
    return date


def unique(items, message):
    values = list(items)
    expect(len(values) == 1, message)
    return values[0]


def safe_name(name):
    if not re.fullmatch(r"[A-Za-z0-9][A-Za-z0-9_.-]*(?:/[A-Za-z0-9][A-Za-z0-9_.-]*)*", name):
        raise ValueError("Invalid evidence name.")
    return name


class Evidence:
    def __init__(self, directory, *, code=None, release=None, original=None, captured=None, submission=None):
        self.path = plain(directory)
        self.captured = captured
        self.cache, self.parsed, self.used = {}, {}, set()
        self.issues, self.done, self.opened = [], {}, None
        self.code, self.suite, self.revision = code, None, None
        self.root_error, self.answer = None, None
        self.original = original
        self.submission = submission is not None
        if self.submission:
            # The model's answer still exists if generation stops before the first K2 receipt.
            raw = bytes_of(submission, 32768)
            if not original or digest(raw) != original:
                raise ValueError("Original design changed after submission.")
            self.answer = strict_json(raw.decode("utf-8-sig"))
        self.gate = {"status": "incomplete"}
        try:
            start = self.obj("run.json")
            self.code = code or start["code"]
            expect(re.fullmatch("[A-Z]{3,4}", self.code) and start["code"] == self.code and
                   start["kind"] == "smartbox-expenses", "Different project or application type.")
            build = start["build"]
            self.suite, self.revision = build["suite"], build["revision"]
            expect(build["mode"] == "release" and re.fullmatch(r"\d+\.\d+\.\d+", self.suite) and
                   re.fullmatch("[a-f0-9]{40}", self.revision), "No installed release identity.")
            if release is not None:
                expect(build == release, "Run is from a different release.")
            if original is not None:
                expect(start["inputSha256"] == original, "Original model answer differs from the runner input.")
            expect(start["generatedBriefSha256"] == self.hash("brief.json"), "The generated brief has changed.")
            brief = self.obj("brief.json")
            expect(brief["shortCode"] == self.code and brief["pattern"] == "smartbox-expenses" and
                   brief["synthetic"] is True, "Wrong synthetic expense application.")
            if self.submission:
                expect(json.dumps(self.answer, sort_keys=True) == json.dumps(brief, sort_keys=True),
                       "Generated design differs from the submitted design.")
            self.start = start
            self.answer = brief
        except (Broken, Missing) as error:
            self.root_error = error
            return
        except (KeyError, ValueError, TypeError, AttributeError):
            self.root_error = Broken("Invalid release or project receipt.")
            return
        self._timeline()

    def raw(self, name):
        name = safe_name(name)
        self.used.add(name)
        if name not in self.cache:
            try:
                if self.captured is not None and name not in self.captured:
                    raise Missing(f"No original {name} receipt.")
                raw = bytes_of(self.path / name)
                if self.captured is not None:
                    expect(digest(raw) == self.captured[name], f"Changed evidence in {name}.")
                self.cache[name] = raw
            except FileNotFoundError:
                raise Missing(f"No {name} receipt.") from None
            except (OSError, ValueError):
                raise Broken(f"Unreadable or unsafe {name}.") from None
        return self.cache[name]

    def obj(self, name):
        self.used.add(name)
        if name not in self.parsed:
            try:
                self.parsed[name] = strict_json(self.raw(name).decode("utf-8-sig"))
            except (ValueError, RecursionError):
                raise Broken(f"Malformed {name}.") from None
        return self.parsed[name]

    def hash(self, name):
        return digest(self.raw(name))

    def _timeline(self):
        try:
            waves = self.obj("discovery.json")["waves"]
            expect(waves == list(WAVES),
                   "Invalid presentation order.")
            last = stamp(self.start["started"])
            for wave, step in STEPS:
                if wave not in waves:
                    continue
                self.opened = (wave, step)
                try:
                    row = self.obj(f"{wave}-{step}.done.json")
                except Missing:
                    break
                expect(row["code"] == self.code and row["phase"] == wave and row["step"] == step and
                       last <= stamp(row["started"]) <= stamp(row["ended"]), "Mixed or reordered step receipts.")
                last = stamp(row["ended"])
                self.done[wave, step] = row
            else:
                self.opened = None
            self.last = last
            try:
                end = self.obj("run-result.json")
            except Missing:
                self.issues.append("The runner did not finish. Later manual work is excluded.")
                return
            expect(self.opened is None and end["operations"] == list(self.done.values()) and
                   end["code"] == self.code and end["build"] == self.start["build"] and stamp(end["finished"]) >= last,
                   "The completed run and individual receipts disagree.")
        except (Broken, Missing) as error:
            self.issues.append(str(error))
        except (TypeError, KeyError, AttributeError, ValueError):
            self.issues.append("Malformed execution timeline.")

    def step(self, wave, name):
        if (wave, name) not in self.done:
            if wave not in self.obj("discovery.json")["waves"]:
                raise Broken(f"The application omitted the {wave} wave.")
            raise Missing(f"No completed {wave} {name} step.")
        self.used.add(f"{wave}-{name}.done.json")
        return self.done[wave, name]


    def design(self):
        if self.answer is None:
            if self.captured is not None or not self.original or not isinstance(self.root_error, Missing):
                raise Missing("No attributable JSON submission.")
            # Invalid but safe JSON in the private attempt directory can earn design points.
            # Never use it to claim a deployment or repair a damaged evidence capture.
            expect(self.hash("brief.json") == self.original, "Submission changed.")
            self.answer = self.obj("brief.json")
        self.used.add("submission/brief.json" if self.submission and self.root_error else "brief.json")
        return self.answer

    def project(self, name):
        data = self.obj(name)
        expect(data["code"] == self.code, "Different project in " + name + ".")
        return data

    def receipt(self, key):
        return self.project("evidence/" + key + ".json")

    def tables(self):
        return self.receipt("state")["tables"]

    def row(self, name, **fields):
        return unique((r for r in self.tables()[name] if all(r[k] == v for k, v in fields.items())),
                      f"Expected a unique matching {name} row.")

    def events(self, event, phase="journey"):
        data = self.receipt(phase)
        expect(data["journey"] == "smartbox-expenses", "Different browser journey.")
        records = [r for r in data["passed"] if r["event"] == event]
        if not records:
            if data["complete"] is not True:
                raise Missing("Browser stopped before " + event + ".")
            raise Broken("No browser confirmation of " + event + ".")
        return records

    def event(self, event, phase="journey"):
        return unique(self.events(event, phase), "Repeated browser event " + event + ".")

    def claims(self):
        data = self.events("submitted")
        expect([r["claim"] for r in data] == [1, 2, 3, 4, 5], "Expected five different submissions in order.")
        refs = [r["reference"] for r in data]
        expect(len(set(refs)) == 5 and all(type(i) is int and i > 0 for i in refs), "Invalid or repeated reference.")
        return refs

    def claim(self, index):
        return self.row("Review", ClaimId=self.claims()[index - 1])

    def instances(self):
        return self.receipt("history")["instances"]

    def run(self, index):
        record = self.claim(index)
        return unique((r for r in self.instances() if r["claim"] == record["ClaimId"] and
                       r["number"] == record["ProcessId"] and r["state"] == record["Status"]),
                      "No matching completed process for claim " + str(index) + ".")

    def trace(self, index, expected, state):
        r = self.run(index)
        observed = [(d["task"], d["action"], d["actor"]) for d in r["decisions"]]
        required = [(self.code + "." + task, action, "owner" if task == "Correction" else "peer")
                    for task, action in expected]
        expect(r["state"] == state and observed == required, f"Wrong actors, decisions or outcome for scenario {index}.")
        browser = [(self.code+"."+d["stage"], d["action"]) for d in self.events("task completed") if d["claim"] == index]
        expect(browser == [r[:2] for r in required], "Browser and process dispositions differ.")
