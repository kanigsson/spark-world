"""Regression checks for the fixed source and the scope of Count proofs."""

from pathlib import Path
import tempfile
import unittest

from count import BOUND, VARIANTS, WIDTHS, function, hashes, sources, write_inputs
from proof import inspect_report
from replay import frontier


class CountTest(unittest.TestCase):
    def test_same_body_in_proof_and_binary(self):
        spec = sources("block", True)["src/fast_strings.ads"]
        for variant in set(VARIANTS + WIDTHS):
            isolated = sources(variant, True)
            library = sources(variant, False)
            self.assertEqual(isolated["src/fast_strings.ads"], spec)
            self.assertIn(
                function(isolated["src/fast_strings.adb"]),
                library["src/fast_strings.adb"],
            )
        body = sources("block", True)["src/fast_strings.adb"]
        self.assertEqual(
            body.replace(BOUND, ""), sources("omit", True)["src/fast_strings.adb"]
        )

    def test_width_only(self):
        def code(name):
            return [
                line
                for line in sources(name, True)["src/fast_strings.adb"].splitlines()
                if not line.strip().startswith("--")
            ]

        self.assertEqual(
            code("block128"), [line.replace("224;", "128;") for line in code("block")]
        )
        self.assertIn("      Width : constant := 128;", code("block128"))

    def test_changed_inputs(self):
        with tempfile.TemporaryDirectory() as tmp:
            p = Path(tmp)
            files = sources("block", True)
            write_inputs(p, files)
            for name in files:
                with self.subTest(name=name):
                    (p / name).write_text(files[name] + "-- changed")
                    with self.assertRaises(ValueError):
                        hashes(p, files)
                    (p / name).write_text(files[name])

    def test_caller_only(self):
        # The caller can prove against Tally's contract even when its body
        # is outside the selected scope. Never count that as a success.
        data = {
            "entities": {"1": {"name": "Fast_Strings.Count"}},
            "spark": {"1": "all"},
        }
        with self.assertRaisesRegex(ValueError, "scope"):
            inspect_report(data, "omit")

    def test_preservation_is_required(self):
        names = [
            "Fast_Strings",
            "Fast_Strings.Count",
            "Fast_Strings.Prefix_Count",
            "Fast_Strings.Count.Tally",
        ]
        data = dict(
            entities={str(i): {"name": name} for i, name in enumerate(names)},
            spark={str(i): "all" for i in range(4)},
            skip_flow_proof=[],
            skip_proof=[],
            progress="PROGRESS_PROOF",
            stop_reason="STOP_REASON_NONE",
            flow=[],
            proof=[],
        )
        with self.assertRaisesRegex(ValueError, "preservation"):
            inspect_report(data, "omit")
        data["pragma_assume"] = [1]
        with self.assertRaisesRegex(ValueError, "assumed"):
            inspect_report(data, "omit")

    def test_frontier(self):
        costs = {"simple": 1, "a": 5, "b": 5}
        self.assertEqual(
            frontier({"simple": 3, "a": 2, "b": 1}, costs), ["simple", "b"]
        )
        self.assertEqual(frontier({"simple": 1, "a": 1, "b": 2}, costs), ["simple"])
        self.assertEqual(frontier({"a": 1, "b": 1}, costs), ["a", "b"])
        self.assertEqual(frontier({}, costs), [])
