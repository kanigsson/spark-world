"""Regression tests for incremental proof replay, without a GNAT installation."""

import json
import os
from pathlib import Path
import tempfile
import unittest
from unittest.mock import patch

from run import history
from research import gnat, timings


class ReportTests(unittest.TestCase):
    def test_legacy_attempts(self):
        def reason(*results):
            attempts = {k: {"result": v} for k, v in enumerate(results)}
            goal = dict(proof_attempts=attempts, transformations={})
            return gnat.failure_reason({"check_tree": [goal]})

        steps = "Step limit\nexceeded"
        unknown = "Unknown\n(unrecognized prover answer)"
        self.assertEqual(reason(steps, steps), "steps")
        self.assertEqual(reason(steps, "Timeout"), "time")
        self.assertEqual(reason(unknown, steps), "unknown")
        self.assertEqual(reason("Valid", unknown), "unknown")
        self.assertEqual(reason(), "unknown")
        with self.assertRaises(KeyError):
            gnat.failure_reason({})

    def test_nested_timeout(self):
        child = dict(proof_attempts={"Z3": {"result": "Timeout"}}, transformations={})
        goal = dict(
            proof_attempts={"Z3": {"result": "Step limit\nexceeded"}},
            transformations={"introduce_premises": [child]},
        )
        self.assertEqual(gnat.failure_reason({"check_tree": [goal]}), "time")

    def test_explicit_status_takes_precedence(self):
        check = dict(unproved_status={"time": True}, check_tree=[])
        self.assertEqual(gnat.failure_reason(check), "time")
        failures = [{"reason": "steps"}]
        self.assertEqual(gnat.proof_status(failures), "unproved")
        failures.append({"reason": "unknown"})
        self.assertEqual(gnat.proof_status(failures), "unknown")


class HistoryTests(unittest.TestCase):
    def setUp(self):
        temp = tempfile.TemporaryDirectory()
        self.addCleanup(temp.cleanup)
        self.root = Path(temp.name)
        self.store = history.Store(self.root / "history.sqlite3")
        self.tool = dict(
            exe="gnatprove",
            version="test build",
            sha256={"z3": "a"},
            runtime="test",
            sparklib="unused",
        )
        self.calls = 0
        self.number = 0
        self.enterContext(patch.object(history, "STORE", self.store))
        self.enterContext(patch.object(history.gnat, "run_proof", self.cold))
        self.enterContext(patch.dict(os.environ, SPARK_WORLD_FRESH=""))

    def cold(self, folder, command):
        self.calls += 1
        (folder / "log").write_text("trial")
        (folder / "obj").mkdir()
        (folder / "obj/unit.spark").write_text(str(self.calls))
        return dict(wall=1, cpu=2, peak_kib=3, exit=0)

    def trial(
        self,
        *,
        tool=None,
        src="source",
        project="project",
        rep=1,
        steps=10,
        status="pass",
        reason="steps",
    ):
        self.number += 1
        folder = self.root / str(self.number)
        folder.mkdir()
        (folder / "unit.adb").write_text(src)
        (folder / "test.gpr").write_text(project)

        def validate(run):
            run["report"] = (folder / "obj/unit.spark").read_text()
            if status == "bad scope":
                raise ValueError("missing entity")
            run.update(
                status=status,
                failures=[] if status == "pass" else [dict(reason=reason)],
            )

        return history.measure(
            folder, tool or self.tool, [f"--steps={steps}"], rep, validate
        )

    def test_identity_and_repetitions(self):
        old = self.trial()
        for change in [
            dict(src="new"),
            dict(project="new"),
            dict(steps=11),
            dict(rep=2),
            dict(rep=0),
            dict(tool=dict(self.tool, sha256={"z3": "b"})),
        ]:
            self.assertFalse(self.trial(**change)["reused"])
        self.assertEqual(self.trial()["observation"], old["observation"])
        self.assertEqual(self.calls, 7)

    def test_cached_reports_are_revalidated(self):
        self.trial()
        r = self.trial(status="bad scope")
        self.assertEqual(r["status"], "error")
        self.assertEqual(r["report"], "1")
        self.assertEqual(self.calls, 1)

    def test_forced_timeout_supersedes_pass(self):
        self.trial()
        with patch.dict(os.environ, SPARK_WORLD_FRESH="1"):
            self.assertFalse(self.trial(status="timeout", reason="time")["reused"])
        self.assertFalse(self.trial()["reused"])
        self.assertEqual(self.calls, 3)

    def test_only_conclusive_failures_reused(self):
        self.trial(status="unproved")
        self.assertTrue(self.trial(status="unproved")["reused"])
        for i, reason in enumerate(("unknown", "memory", "time"), 2):
            self.trial(status="unproved", reason=reason, rep=i)
            self.assertFalse(self.trial(rep=i)["reused"])

    def test_replaced_binary_cannot_stand_in_for_baseline(self):
        old = self.trial()
        report = self.root / "results.json"
        report.write_text(json.dumps(dict(tools={"1": self.tool})))
        self.enterContext(patch.dict(os.environ, SPARK_WORLD_BASELINE=str(report)))
        identify = self.enterContext(patch.object(history.gnat, "identify"))
        identify.return_value = dict(self.tool, exe="moved")
        self.assertEqual(history.tools(["moved"]), {"1": identify.return_value})
        identify.return_value = dict(self.tool, sha256={"z3": "replacement"})
        installations = history.tools(["gnatprove"])
        archived = installations["1"]
        self.assertTrue(archived["historical"])
        self.assertEqual(installations["2"], identify.return_value)
        self.assertEqual(self.trial(tool=archived)["observation"], old["observation"])
        self.assertTrue(self.trial(tool=archived, steps=42)["missing"])
        self.assertEqual(self.calls, 1)
        self.assertFalse(self.trial(tool=installations["2"])["reused"])

    def test_damaged_evidence_rejected(self):
        self.trial()
        db = self.store.connect()
        self.addCleanup(db.close)
        with db:
            db.execute("UPDATE observations SET evidence = X'00'")
        with self.assertRaisesRegex(ValueError, "damaged proof observation"):
            self.trial()

    def test_seed_includes_discovery_controls(self):
        run = self.trial(rep=0)
        run.update(tool="1", rep=0, sources=history.inputs(self.root / "1"))
        data = dict(
            tools={"1": self.tool},
            start=run["measured"],
            host={},
            runs=[],
            controls=[run],
        )
        (self.root / "results.json").write_text(json.dumps(data))
        self.assertEqual(history.seed(self.store, self.root), 1)

    def test_reject_changed_seed(self):
        self.trial()
        run = dict(
            status="pass",
            tool="1",
            folder="1",
            command=["gnatprove"],
            sources={"unit.adb": "wrong"},
        )
        (self.root / "results.json").write_text(
            json.dumps(dict(tools={"1": self.tool}, runs=[run]))
        )
        with self.assertRaisesRegex(ValueError, "source mismatch"):
            history.seed(self.store, self.root)


class TimingTests(unittest.TestCase):
    def setUp(self):
        self.data = dict(
            options=dict(workers=1, reps=3),
            variants=["first", "second", "third"],
            tools={"1": dict(version="FSF 1"), "2": dict(version="FSF 2")},
            runs=[
                dict(
                    tool=key,
                    variant=variant,
                    rep=i + 1,
                    wall=wall,
                    cpu=2 * wall,
                    status="open" if key == "2" and variant == "third" else "pass",
                    reused=False,
                )
                for key in ("1", "2")
                for variant, times in (
                    ("first", [1, 1, 5]),
                    ("second", [3, 5, 3]),
                    ("third", [99, 99, 99]),
                )
                for i, wall in enumerate(times)
            ],
        )

    def test_only_expected_profile_pairs_are_reported(self):
        self.data["profile_variants"] = {"proof": ["first", "second"], "alt": ["third"]}
        for run in self.data["runs"]:
            if run["variant"] == "third":
                run["profile"] = "alt"
        table = timings.report(self.data)
        self.assertNotIn("missing", table)
        self.assertIn("| alt | third | FSF 1 | pass", table)
        self.data["runs"].pop()
        self.assertIn("| alt | third | FSF 2 | missing", timings.report(self.data))

    def test_same_sources_and_median_of_sums(self):
        table = timings.report(self.data)
        # Per-repetition sums 4, 6 and 8. Summing separate medians would give 4.
        self.assertEqual(
            table.count("2 | 6.000 (4.000–8.000) | 12.000 (8.000–16.000)"), 2
        )
        self.assertIn("third | FSF 2 | open", table)

    def test_missing_or_mixed(self):
        self.data["runs"][0]["status"] = "timeout"
        self.data["runs"].pop(3)
        table = timings.report(self.data)
        self.assertIn("mixed", table)
        self.assertIn("missing", table)
        self.assertIn("No common successful bodies", table)

    def test_history_and_parallel_runs_are_descriptive(self):
        self.data["options"]["workers"] = 2
        self.assertNotIn("Total wall", timings.report(self.data))
        self.data["options"]["workers"] = 1
        self.data["runs"][0]["reused"] = True
        table = timings.report(self.data)
        self.assertIn("Descriptive timings only", table)
        self.assertNotIn("Total wall", table)

    def test_flow_is_separate(self):
        for r in self.data["runs"]:
            if r["variant"] == "first":
                r["profile"] = "flow"
        self.data["variants"] = ["second", "third", "first"]
        table = timings.report(self.data)
        self.assertIn("| flow | FSF 1 | 1 | 1.000", table)
        self.assertIn("| proof | FSF 1 | 1 | 3.000", table)
