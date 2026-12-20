"""Read only the installed K2 trial runner's receipts. Never execute a candidate file."""
import hashlib
import json
import re
import stat
from datetime import datetime
from pathlib import Path

WAVES = ("native", "style", "control")
STEPS = [("native", x) for x in ("Generate", "Deploy", "Test", "Inspect", "Simulate", "Verify", "Analyze")]
STEPS += [(wave, x) for wave in WAVES[1:] for x in (wave, "Inspect", "Verify", "Analyze")]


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
    def __init__(self, directory, *, code=None, release=None, original=None, captured=None):
        self.path = plain(directory)
        self.captured = captured
        self.cache, self.parsed, self.used = {}, {}, set()
        self.issues, self.done, self.opened = [], {}, None
        self.code, self.suite, self.revision = code, None, None
        self.root_error = None
        try:
            start = self.obj("run.json")
            self.code = code or start["code"]
            expect(re.fullmatch("[A-Z]{3,4}", self.code) and start["code"] == self.code and
                   start["kind"] == "investigation", "Different project or application type.")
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
            expect(brief["shortCode"] == self.code and brief["pattern"] == "investigation" and
                   brief["synthetic"] is True, "Not this synthetic investigation.")
            self.start = start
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
            expect(waves in (["native"], ["native", "style"], ["native", "control"], list(WAVES)),
                   "Invalid presentation order.")
            last = stamp(self.start["started"])
            for wave, step in STEPS:
                if wave not in waves or (step == "Simulate" and not self.start["simulation"]):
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
            if name == "Simulate" and self.start["simulation"] is False:
                raise Broken("The requested simulation was omitted.")
            raise Missing(f"No completed {wave} {name} step.")
        self.used.add(f"{wave}-{name}.done.json")
        return self.done[wave, name]

    def project(self, name):
        data = self.obj(name)
        expect(data["code"] == self.code, f"Wrong project in {name}.")
        return data

    def deployed(self):
        self.step("native", "Deploy")

    def event(self, journey, event):
        self.deployed()
        if journey in WAVES:
            phase, step, stem = journey, "Inspect", journey + "-proof"
        elif journey == "connector":
            phase, step, stem = "native", "Simulate", "connector-proof"
        else:
            phase, step, stem = "native", "Test", journey
        # Completed checks in the original stopped browser log count individually.
        # A continuation, a later completion or a later state dump cannot backfill them.
        partial = self.opened == (phase, step)
        if not partial:
            slot = self.step(phase, step)
        elif journey != "investigation":
            raise Missing(f"No completed {phase} {step} step.")
        rec = self.project(f"evidence/{stem}.json")
        expect(rec["journey"] == "investigation" and rec["schema"] == 1, "Wrong browser journey.")
        if partial:
            if rec["complete"] is not False or not rec.get("stoppedAt") or stamp(rec["started"]) < self.last:
                raise Missing("No attributable first-attempt receipt.")
        else:
            expect(rec["complete"] is True and not rec.get("stoppedAt") and
                   stamp(slot["started"]) <= stamp(rec["started"]) < stamp(rec["finished"]) <= stamp(slot["ended"]),
                   "Browser journey was incomplete or outside the recorded step.")
        entries = rec["passed"]
        for identity in ("owner identity", "peer identity"):
            unique((r for r in entries if r["event"] == identity), "Missing or duplicate account verification.")
        matches = [r for r in entries if r["event"] == event]
        if not matches and partial:
            raise Missing("The original browser journey stopped before this observation.")
        return unique(matches, "Expected one browser observation of " + event + ".")

    def state(self, *labels):
        self.step("native", "Test")
        state = self.project("evidence/state.json")
        expect(state["kind"] == "investigation" and state["id"] == self.project("evidence/scenario.json")["id"],
               "Database state is from a different test.")
        for label in labels:
            expect(label in state["verified"], "SQL did not confirm " + label + ".")
        return state

    def history(self):
        state = self.state("one process per launch")
        report = self.project("evidence/workflows.json")
        ids = [item["number"] for item in report["instances"]]
        expect(report["process"] == self.project("trial.json")["process"] and len(set(ids)) == len(ids) and
               state["instances"] == ids, "Native process IDs do not reconcile with SQL.")
        return report

    def transaction(self, label):
        self.deployed()
        tx = self.raw("evidence/transactions.log").decode("utf-8-sig").splitlines()
        expect("PASS " + label in tx and "PASS local database checks complete" in tx,
               "The isolated transaction checks did not confirm " + label + ".")

    def verified(self, phase):
        slot = self.step(phase, "Verify")
        check = self.project(f"evidence/{phase}-verify.json")
        expect(check["kind"] == "investigation" and phase == check["wave"] and
               stamp(slot["started"]) <= stamp(check["verifiedUtc"]) <= stamp(slot["ended"]),
               f"Wrong {phase} verification or time.")
        return check["sha256"]

    def manifest(self, phase):
        files = {"native": "style/forms-before.json", "style": "control/forms-before.json",
                 "control": "forms.json"}
        path = files[phase]
        if phase == "native" and "style" not in self.obj("discovery.json")["waves"]:
            path = "control/forms-before.json" if ("control", "control") in self.done else "forms.json"
        if phase == "style" and "control" not in self.obj("discovery.json")["waves"]:
            path = "forms.json"
        hashes = self.verified(phase)
        expect(self.hash(path) == hashes["forms.json"], f"The {phase} Forms changed after verification.")
        app = self.obj(path)["application"]
        expect(app["solutionCode"] == self.code, "Wrong project on Form.")
        return app

    def designer(self, phase):
        self.step(phase, "Inspect")
        result = self.project(f"evidence/{phase}-designer.json")
        expect(result["wave"] == phase, "Designer wave differs.")
        return result

    def package(self, phase):
        self.step(phase, "Analyze")
        plan = self.project(f"plan-{phase}/inventory.json")
        expect(plan["planSha256"] == self.hash(f"plan-{phase}/plan.log") and
               plan["formsSha256"] == self.verified(phase)["forms.json"], "Package plan fingerprint differs.")
        return plan
