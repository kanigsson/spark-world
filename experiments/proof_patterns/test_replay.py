"""Check the experiment's controls, including newly successful proofs."""

import unittest

from alternatives import alternative
from replay import HERE, POST, PRESERVE, TARGETS, classify, inspect_unit


class PatternTests(unittest.TestCase):
    def test_only_expected_edits(self):
        for body in (HERE / "src").glob("*.adb"):
            original = body.read_text()
            changed = alternative(body.stem, original)
            self.assertEqual(original.count("\n"), changed.count("\n"))
            with self.assertRaises(ValueError):
                alternative(body.stem, changed)

    def test_alternatives_may_start_proving(self):
        self.assertEqual(classify([], False, 0), "pass")
        for entity, rule in TARGETS.items():
            failure = dict(entity=entity, rule=rule, reason="steps")
            self.assertEqual(classify([failure], False, 1), "open")
            self.assertEqual(classify([failure], True, 1), "unexpected")
            self.assertEqual(
                classify([dict(failure, reason="time")], False, 1), "timeout"
            )
            with self.assertRaises(ValueError):
                classify([failure], False, 0)

    def test_other_failures_are_errors(self):
        for entity, rule in [("Frames.Write", POST), ("Frames.Fill", PRESERVE)]:
            failure = dict(entity=entity, rule=rule, reason="steps")
            self.assertEqual(classify([failure], False, 1), "unexpected")

    def test_check_guidance_and_coverage(self):
        data = dict(
            entities={
                1: dict(name="Fields"),
                2: dict(name="Fields.Extract"),
                3: dict(name="Fields.Round_Down"),
            },
            spark={1: "all", 2: "all", 3: "all"},
            skip_proof=[],
            skip_flow_proof=[],
            stop_reason="STOP_REASON_NONE",
            progress="PROGRESS_PROOF",
            flow=[],
            proof=[
                dict(entity=n, rule=r, severity="info")
                for n in (2, 3)
                for r in ("SUBPROGRAM_TERMINATION", POST)
            ],
        )
        self.assertEqual(inspect_unit("Fields", data, False), (4, []))
        with self.assertRaisesRegex(ValueError, "VC_ASSERT"):
            inspect_unit("Fields", data, True)
        data["proof"].pop()
        with self.assertRaisesRegex(ValueError, "VC_POSTCONDITION"):
            inspect_unit("Fields", data, False)
        data["spark"].pop(3)
        with self.assertRaisesRegex(ValueError, "analysis scope"):
            inspect_unit("Fields", data, False)
