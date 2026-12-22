"""Optional sensitivity tests for the live grader against a sealed, complete capture.

Run only on the test VM. Change one in-memory copy at a time, without changing
the original, writing receipts, starting a browser or talking to the K2 server.
"""
import os
from pathlib import Path
import sys
import unittest
from unittest.mock import patch

sys.path.insert(0,str(Path(__file__).resolve().parents[2]/"benchmark"/"runner"))
import author, live, logic, outcomes, report, validate, work


def set_value(key,value):
    return lambda o:o.update({key:value})


def controls(project):
    def change(s,kind,field,value):
        for row in s["tables"][project.obj(kind)]:
            row[project.records[kind][field]]=value
    def reassign(s):
        s["work"]["tasks"][0]["actor"]="owner"
    def duplicate(s):
        s["work"]["tasks"].append(s["work"]["tasks"][0].copy())
    def rewrite(e):
        for item in e["tables"][project.obj("snapshot")]:
            item[project.records["snapshot"]["receipt"]]["sha256"]="0"*64
    def unpaid(e):
        e["seen"]=[True]*len(e["seen"])
    return {
        "F1": ("queries","Drop a deployed Query",lambda r:r["queries"].pop()),
        "F2": ("inventory","Omit a checked-in Form",lambda r:r["artifacts"].remove(
                next(a for a in r["artifacts"] if a["kind"]=="Form"))),
        "F3": ("event-session","Reuse the claimant session for review",lambda r:r["peer"].update(identity="owner")),
        "F4": ("event-denial-policy","Allow direct reviewer access to policy",set_value("denied",False)),
        "F5": ("permissions","Give a reviewer draft access",lambda r:r["entries"].append(
                dict(subject="peer",object=project.obj("claim"),methods=["Load"]))),
        "G1": ("event-reopen","Fail to restore the cost centre",lambda r:r["values"].update(costCentre=False)),
        "G2": ("sample-invalid-receipt","Start work without a receipt",lambda r:r["work"].update(states=["Running"])),
        "G3": ("sample-overall-edit","Discard the edited amount",lambda s:change(s,"line","amount","402.00")),
        "G4": ("event-total","Present a smaller total",set_value("value","499.99")),
        "G5": ("sample-overall-submitted","Duplicate the assignment",duplicate),
        "H1": ("sample-policy-lowered","Remove the policy reason",lambda s:change(s,"change","reason","")),
        "H2": ("sample-overall-manager-decision","Assign Finance to claimant",reassign),
        "H3": ("sample-below-submitted","Round up a below-threshold expense",lambda s:change(s,"review","total","500.00")),
        "H4": ("sample-split-manager-decision","Lose Finance after policy revision",lambda r:r["work"].update(tasks=[])),
        "H5": ("sample-hotel-manager-decision","Omit Finance at hotel limit",lambda r:r["work"].update(tasks=[])),
        "I1": ("event-always-question","Hide the manager question",set_value("visible",False)),
        "I2": ("event-always-answer","Record the wrong reply",set_value("body","Unrelated reply")),
        "I3": ("state","Change the saved receipt content",rewrite),
        "I4": ("accounting","Allow withdrawn payment",set_value("skipped",[])),
        "I5": ("sample-overall-submitted","Set a stale manager deadline",lambda s:change(s,"review","due","2001-01-01")),
        "J1": ("event-phone","Force horizontal overflow",lambda r:r["entry"].update(fits=False)),
        "J2": ("event-chart","Fail to reset the filter",set_value("after",[])),
        "J3": ("event-guide","Hide the instructions",set_value("visible",[])),
        "J4": ("event-register","Include nonpayable claims",unpaid),
        "J5": ("accounting","Include a duplicate export",lambda r:r["exports"].append(r["exports"][0].copy())),
    }


@unittest.skipUnless(os.environ.get("K2_TEST_CAPTURE"),"Supply a completed private capture for sensitivity checks")
class LiveSensitivity(unittest.TestCase):
    def test_observations_change_the_verdict(self):
        base=work.plain(work.private(Path(os.environ["K2_TEST_CAPTURE"])))
        run,delivery,_=author.verify(base)
        self.assertTrue(delivery["accepted"])
        folder=live.captured(base)
        self.assertIsNotNone(folder)
        self.assertIsNotNone(report.verify_retirement(base))
        docs,errors=validate.assemble(work.files(base/"source"))
        self.assertFalse(errors)
        proof=outcomes.Proof(folder,docs,run["code"])
        trials=controls(proof.p)
        self.assertEqual(set(outcomes.RULES),set(trials))
        before=outcomes.application(folder,docs,run["code"])
        for check,(name,description,mutate) in trials.items():
            with self.subTest(check=check,scenario=description):
                if before[check]["status"]!="pass":
                    self.skipTest("No positive observation for this check in this capture")
                def changed(path):
                    record=work.read(path)
                    if path==proof.ev/(name+".json"):
                        mutate(record)
                    return record
                method=outcomes.RULES[check][0]
                with patch.object(outcomes,"read",side_effect=changed):
                    with self.assertRaises(logic.Broken):
                        method(proof)
        self.assertEqual(live.captured(base),folder)
        self.assertEqual(outcomes.application(folder,docs,run["code"]),before)


if __name__=="__main__":
    unittest.main()
