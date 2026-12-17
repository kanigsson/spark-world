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


class SearchTest(unittest.TestCase):
    def test_search_space(self):
        from count import BOUNDS, CANDIDATES, SEARCH

        self.assertEqual(len(SEARCH), 29)
        for v, (width, drop) in CANDIDATES.items():
            files = sources(v, True)
            code = function(files["src/fast_strings.adb"])
            self.assertEqual(
                files["src/fast_strings.ads"],
                sources("block", True)["src/fast_strings.ads"],
            )
            self.assertIn(code, sources(v, False)["src/fast_strings.adb"])
            self.assertIn(f"Width : constant := {width};", code)
            self.assertEqual(code.count("Loop_Invariant"), 5 - len(drop))
            for name, bound in BOUNDS.items():
                self.assertEqual(bound in code, name not in drop)

    def test_missing_or_inconsistent_repetitions(self):
        from search import outcome

        ok = dict(status="pass", rep=1)
        self.assertEqual(outcome([ok], 2), "missing")
        self.assertEqual(outcome([ok, ok], 2), "missing")
        self.assertEqual(outcome([ok, dict(rep=2, status="unproved")], 2), "mixed")
        self.assertEqual(outcome([ok, dict(rep=2, status="pass")], 2), "pass")

    def test_no_change_claims_on_incomplete_data(self):
        from search import changes

        self.assertEqual(
            changes(
                dict(a="pass", b="unproved", c="missing", d="pass", e="timeout"),
                dict(a="unproved", b="pass", c="pass", d="mixed", e="pass"),
            ),
            {"gained": ["b"], "lost": ["a"]},
        )

    def test_report_excludes_incomplete_candidates(self):
        import xml.etree.ElementTree as ET
        from search import report

        result = dict(
            tools={"one": dict(version="GNATprove test")},
            profiles=["7000"],
            options=dict(reps=2),
            variants=["simple", "b32", "b32-done"],
            native=dict(
                sizes=[128],
                variants={
                    "simple": dict(
                        invariants=1, timed_as="simple", samples={"128": [11, 12, 13]}
                    ),
                    "b32": dict(
                        invariants=5, timed_as="b32", samples={"128": [4, 5, 6]}
                    ),
                    "b32-done": dict(invariants=4, timed_as="b32"),
                },
            ),
            runs=[
                dict(tool="one", profile="7000", rep=rep, variant=name, status="pass")
                for rep in (1, 2)
                for name in ("simple", "b32", "b32-done")
                if (rep, name) != (2, "b32-done")
            ],
        )
        with tempfile.TemporaryDirectory() as tmp:
            out = Path(tmp)
            table = report(result, out)
            self.assertIn("missing 1", table)
            self.assertIn("b32 (5, 5.00)", table)
            self.assertNotIn("b32-done (4", table)
            ET.parse(out / "frontier-1.svg")

    def test_kernel_coverage(self):
        from cases import inspect

        with self.assertRaisesRegex(ValueError, "scope"):
            inspect(
                {"entities": {"1": {"name": "Kernels"}}, "spark": {"1": "all"}},
                "baseline",
            )


class ArithmeticTest(unittest.TestCase):
    def test_common_spec_and_single_edit(self):
        import arithmetic

        variants = dict(arithmetic.generate())
        self.assertEqual(len(variants), 18)
        for bits, radix in arithmetic.CONFIGS:
            prefix = f"u{bits}-r{radix}-"
            base = variants[prefix + "reference"]
            for name, (_, before, after) in arithmetic.CHANGES.items():
                files = variants[prefix + name]
                self.assertEqual(
                    base["arithmetic/steps.ads"], files["arithmetic/steps.ads"]
                )
                self.assertEqual(
                    base["arithmetic/steps.adb"].replace(before, after),
                    files["arithmetic/steps.adb"],
                )

    def test_only_the_edited_operation_may_be_open(self):
        from arithmetic import classify

        failure = dict(
            entity="Steps.Places", rule="VC_LOOP_INVARIANT_PRESERV", reason="steps"
        )
        self.assertEqual(classify("divide", [failure]), "open")
        for form in ("reference", "multiply"):
            self.assertEqual(classify(form, [failure]), "unexpected")
        self.assertEqual(
            classify("divide", [dict(failure, rule="VC_RANGE_CHECK")]), "unexpected"
        )
        self.assertEqual(classify("divide", [dict(failure, reason="time")]), "timeout")
        self.assertEqual(classify("divide", []), "pass")


class FormsTest(unittest.TestCase):
    def test_frozen_interface(self):
        import forms

        variants = dict(forms.generate())
        self.assertEqual(len(variants), 7)
        self.assertEqual(len({f["forms/windows.adb"] for f in variants.values()}), 7)
        for files in variants.values():
            self.assertEqual(files.keys(), variants["reference"].keys())
            for name in ("forms.gpr", "forms/windows.ads"):
                self.assertEqual(files[name], variants["reference"][name])
            body = files["forms/windows.adb"]
            self.assertEqual(body.count("Loop_Invariant"), 1)
            self.assertNotIn("From + I - 1", body)

    def test_schedule(self):
        from forms import schedule
        from itertools import product

        order = list(
            schedule({"1": {}, "2": {"unsupported": "absent"}, "3": {}}, ["a", "b"], 3)
        )
        self.assertCountEqual(
            order, product(("1", "3"), ("a", "b"), (1, 2, 3), ("flow", "proof"))
        )
        self.assertEqual(order[0], ("1", "a", 1, "flow"))
        self.assertEqual(order[8][1:], ("b", 2, "proof"))

    def test_scope_and_open_checks(self):
        import forms

        data = dict(
            entities={"1": {"name": "Windows"}, "2": {"name": "Windows.Find"}},
            spark={"1": "all", "2": "all"},
        )
        with self.assertRaisesRegex(ValueError, "scope"):
            forms.inspect(data, False)
        failure = dict(entity="Windows.Find", rule="VC_POSTCONDITION", reason="steps")
        self.assertEqual(forms.classify("local", False, [failure]), "open")
        self.assertEqual(forms.classify("reference", False, [failure]), "unexpected")
        self.assertEqual(forms.classify("local", True, [failure]), "unexpected")
        for update in (
            dict(entity="Windows.Equal"),
            dict(rule="VC_OVERFLOW_CHECK"),
            dict(reason="unknown"),
        ):
            self.assertEqual(
                forms.classify("local", False, [dict(failure, **update)]), "unexpected"
            )


class GuidanceTest(unittest.TestCase):
    def test_search_space(self):
        import guidance as g

        variants = dict(g.generate())
        self.assertEqual(len(variants), 147)
        self.assertEqual(len({v[g.BODY] for v in variants.values()}), 147)
        specs = {}
        for name, files in variants.items():
            op = name.split("-")[0]
            # Blocked substring search additionally includes the two byte
            # overloads. Both implementations must retain identical Matches
            # and substring contracts, including the zero/empty cases.
            spec = files[g.SPEC]
            if op == "substring":
                spec = spec[spec.index("   --  An empty pattern") :]
            self.assertEqual(specs.setdefault(op, spec), spec)
            base = variants[g.family(name)]
            code = files[g.BODY]
            if name.endswith("+assert"):
                self.assertEqual(code.count("pragma Assert"), 1)
                code = "".join(
                    line
                    for line in code.splitlines(keepends=True)
                    if "pragma Assert" not in line
                )
            self.assertEqual(
                g.INVARIANT.sub("", code), g.INVARIANT.sub("", base[g.BODY])
            )
            self.assertEqual(
                files[g.BODY].count("Loop_Invariant"),
                len(g.kept(name)) + g.text_cases.frozen(g.family(name)),
            )
        self.assertIn("function Possible", variants["probe-sliding-possible"][g.BODY])
        self.assertIn("function Tally", variants["count-block-part"][g.BODY])
        full = g.full_sources("count-block-done", variants["count-block-done"])
        original = sources("block", False)
        self.assertEqual(full[g.SPEC], original[g.SPEC])
        self.assertEqual(
            full[g.BODY],
            original[g.BODY].replace(
                "         pragma Loop_Invariant (Done <= S'Length);", "", 1
            ),
        )
        with self.assertRaisesRegex(ValueError, "unexpected executable change"):
            g.full_sources("count-block-done", variants["count-block-part"])

    def test_utf8_and_search_closure(self):
        import guidance as g

        variants = dict(g.generate(g.study_families("utf8-search")))
        self.assertEqual(len(variants), 48)
        self.assertEqual(sum(g.reduction(n) for n in variants), 42)
        original = sources("block", False)
        for n in (
            "utf8-block-range",
            "utf8-block+bounds",
            "substring-block+bounds",
            "substring-block-window-outside-anchor-shrink-excluded",
            "substring-scalar",
        ):
            files = variants[n]
            lib = g.full_sources(n, files)
            self.assertEqual(original[g.SPEC], lib[g.SPEC])
            base = g.family(n)
            target = g.text_cases.target
            self.assertEqual(
                target(lib[g.BODY], base).split(), target(files[g.BODY], base).split()
            )
            self.assertEqual(
                g.budget(n, "5000"), "z3-5000" if n.startswith("utf8-") else "5000"
            )
        for n, count in (("utf8-block", 4), ("substring-block", 8)):
            variants_of_base = [
                f[g.BODY] for k, f in variants.items() if g.family(k) == n
            ]
            self.assertEqual(
                min(b.count("Loop_Invariant") for b in variants_of_base), count
            )
            frozen = g.INVARIANT.findall(variants[n][g.BODY])[:count]
            for body in variants_of_base:
                self.assertEqual(g.INVARIANT.findall(body)[:count], frozen)
        for n, lines in (
            ("utf8-scalar", 2),
            ("utf8-block", 34),
            ("utf8-block-range", 33),
            ("substring-scalar", 6),
            ("substring-block", 86),
        ):
            files = variants[n]
            self.assertEqual(g.guidance_lines(files[g.BODY], files[g.SPEC]), lines)

    def test_both_search_overloads_must_be_proved(self):
        import guidance as g

        # The byte and substring Find have the same name. A name-set test
        # would still succeed if either overload disappeared from the report.
        bodies = [
            ("Fast_Strings", 0, 0),
            ("Matches", 0, 0),
            ("Find", 3, 1),
            ("Reverse_Find", 3, 1),
            ("Find", 0, 0),
            ("Reverse_Find", 0, 0),
            ("Contains", 1, 0),
            ("Search", 5, 2),
            ("May_Match", 0, 0),
            ("May_Match.Possible", 1, 0),
        ]
        data = dict(
            entities={},
            spark={},
            flow=[],
            proof=[],
            skip_proof=[],
            skip_flow_proof=[],
            stop_reason="STOP_REASON_NONE",
            progress="PROGRESS_PROOF",
        )
        for i, (op, count, variants) in enumerate(bodies):
            data["entities"][str(i)] = {"name": ("Fast_Strings." + op if i else op)}
            data["spark"][str(i)] = "all"
            if i:
                rules = ["SUBPROGRAM_TERMINATION"] + ["VC_LOOP_VARIANT"] * variants
                rules += ["VC_LOOP_INVARIANT_INIT", "VC_LOOP_INVARIANT_PRESERV"] * count
                if op != "Matches":
                    rules.append("VC_POSTCONDITION")
                if op != "Contains":
                    rules.append("VC_RANGE_CHECK")
                if variants or op in ("May_Match", "May_Match.Possible", "Matches"):
                    rules.append("VC_OVERFLOW_CHECK")
                if variants or op in ("May_Match", "May_Match.Possible", "Contains"):
                    rules.append("VC_INDEX_CHECK")
                if variants or op == "May_Match":
                    rules.append("VC_PRECONDITION")
                data["proof"].extend(
                    dict(entity=i, rule=r, severity="info") for r in rules
                )
        self.assertFalse(g.inspect(data, "substring-block")[1])
        check = data["proof"].pop()
        with self.assertRaisesRegex(ValueError, "missing .*VC_INDEX_CHECK"):
            g.inspect(data, "substring-block")
        data["proof"].append(check)
        data["spark"].pop("4")
        with self.assertRaisesRegex(ValueError, "missing"):
            g.inspect(data, "substring-block")

    def test_scan_rewrites_and_shared_helper(self):
        import guidance as g

        variants = dict(g.generate(g.scans.FAMILIES))
        self.assertEqual(sum("+" not in name for name in variants), 36)
        self.assertEqual(sum("+" in name for name in variants), 7)
        for base in ("reverse-block", "ascii-block"):
            self.assertEqual(
                g.guidance_lines(variants[base + "+assert"][g.BODY]),
                1 + g.guidance_lines(variants[base][g.BODY]),
            )
        self.assertIn(
            "if Stop < S'Last then (for all J in Stop + 1",
            variants["reverse-block+bounds"][g.BODY],
        )
        self.assertIn("Bits and 16#80#", variants["ascii-block+bit"][g.BODY])
        ref = g.sources("block", False)
        for name in (
            "reverse-block-contains",
            "ascii-block+assert",
            "ascii-scalar",
            "reverse-scalar",
        ):
            full = g.full_sources(name, variants[name])
            self.assertEqual(full[g.SPEC], ref[g.SPEC])
            self.assertEqual(
                g.between(full[g.BODY], "   function Find (S :", "   end Find;"),
                g.between(ref[g.BODY], "   function Find (S :", "   end Find;"),
            )
        self.assertNotIn(
            "function Reverse_Find (S, Pattern", variants["reverse-block"][g.SPEC]
        )

    def test_solver_and_probe_outcomes_are_separate(self):
        import guidance as g

        def point(name, controls):
            run = dict(tool="1", variant=name, status="pass", wall=1, cpu=2)
            result = dict(
                options=dict(reps=1),
                tools={"1": {}},
                variants=[name],
                controls=[
                    dict(run, profile=p, rep=rep, status=s) for p, rep, s in controls
                ],
                runs=[dict(run, rep=1, profile=g.budget(name, "10000"))],
            )
            return g.summary(result)[0]

        rows = [
            ("10000", 0, "unproved"),
            ("z3-10000", 0, "pass"),
            ("5000", 0, "timeout"),
        ]
        p = point("ascii-block+bit", rows)
        self.assertTrue(p["eligible"])
        self.assertEqual(p["alt10"], "unproved")
        self.assertEqual(p["stress"], "missing")
        self.assertEqual(p["alt5"], "timeout")
        self.assertFalse(point("ascii-block", [("10000", 0, "pass")])["eligible"])
        rows = [("10000", 0, "pass"), ("500", 1, "pass")]
        self.assertEqual(point("reverse-block+assert", rows)["tight"], "missing")
        rows.append(("500", 2, "timeout"))
        self.assertEqual(point("reverse-block+assert", rows)["tight"], "mixed")
        rows = [("z3-10000", 0, "pass"), ("z3-5000", 0, "pass")]
        self.assertFalse(point("utf8-block-range", rows)["eligible"])
        rows.append(("level2", 0, "pass"))
        reduced = point("utf8-block-range", rows)
        self.assertTrue(reduced["eligible"])
        self.assertEqual(reduced["inv"], 6)
        self.assertEqual(point("substring-block", [("10000", 0, "pass")])["inv"], 13)

    def test_line_count_excludes_shared_contract(self):
        import guidance as g

        variants = dict(g.generate())
        for name, lines in {
            "probe-direct": 4,
            "probe-sliding": 17,
            "count-block": 19,
            "count-block-done": 18,
            "find-scalar-prefix": 0,
        }.items():
            self.assertEqual(g.guidance_lines(variants[name][g.BODY]), lines)

    def test_sliding_proof_needs_possible(self):
        import guidance as g

        names = ["Fast_Strings", "Fast_Strings.May_Match", "Fast_Strings.Matches"]
        data = dict(
            entities={str(i): dict(name=n) for i, n in enumerate(names)},
            spark={str(i): "all" for i in range(3)},
        )
        with self.assertRaisesRegex(ValueError, "scope"):
            g.inspect(data, "probe-sliding")

    def test_reduction_requires_all_confirmations_and_library(self):
        import guidance as g

        name = "count-block-done"
        run = dict(
            tool="1", variant=name, status="pass", wall=2, cpu=3, rep=0, profile="10000"
        )
        data = dict(
            options=dict(reps=2),
            tools={"1": {}},
            variants=[name],
            controls=[
                dict(run, profile="10000"),
                dict(run, profile="5000", status="timeout"),
            ],
            runs=[dict(run, rep=1), dict(run, rep=2)],
        )

        def point():
            return g.summary(data)[0]

        self.assertFalse(point()["eligible"])
        data["controls"].append(dict(run, profile="level2"))
        self.assertTrue(point()["eligible"])
        self.assertEqual(point()["stress"], "timeout")
        data["runs"][1]["status"] = "unknown"
        self.assertFalse(point()["eligible"])
        self.assertEqual(point()["status"], "mixed")
        data["runs"].pop()
        self.assertEqual(point()["status"], "missing")
        self.assertEqual(point()["cpu"], [])
