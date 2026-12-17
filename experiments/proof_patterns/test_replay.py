"""Check the experiment's controls, including newly successful proofs."""

import unittest

from alternatives import (
    ACCEPTANCE,
    CAPACITY_CASES,
    CONTRACTS,
    DELTA,
    FUNCTIONAL,
    MODEL_EQUALITY,
    POINTWISE,
    POINTWISE_EQUALITY,
    PREDICATE,
    alternative,
    attempt_contract,
    copy_element,
    copy_whole,
    model_invariant,
    omit_order,
    prefix_steps,
    push_contract,
    replace_contract,
    reverse_goal,
    sorted_contract,
)
from replay import HERE, POST, PRESERVE, TARGETS, classify, inspect_unit


class PatternTests(unittest.TestCase):
    def test_only_expected_edits(self):
        for body in (HERE / "src").glob("*.adb"):
            original = body.read_text()
            changed = alternative(body.stem, original)
            self.assertEqual(original.count("\n"), changed.count("\n"))
            with self.assertRaises(ValueError):
                alternative(body.stem, changed)

    def test_uniqueness_removal_keeps_both_sorts_and_the_lemma(self):
        body = (HERE / "src/permutations.adb").read_text()
        direct = alternative("permutations", body)
        marker = "procedure Agree"
        self.assertEqual(direct.split(marker)[0], body.split(marker)[0])
        clients = direct.split(marker)[1]
        self.assertNotIn("Unique", clients)
        self.assertNotIn("Original", clients)
        for call in ("A := B;", "Selection (A);", "Bubble (B);", "Selection (S);"):
            self.assertEqual(clients.count(call), 1)

    def test_snapshots_leave_both_writes_in_order(self):
        body = (HERE / "src/overlaps.adb").read_text()
        direct = alternative("overlaps", body)
        self.assertNotIn("Middle", direct)
        self.assertNotIn("Assert", direct)
        writes = [
            line.strip()
            for line in direct.splitlines()
            if line.strip().startswith(("Frames.Fill (", "Shift ("))
        ]
        self.assertEqual(
            writes,
            [
                "Frames.Fill (S, A, B, X);",
                "Frames.Fill (S, C, D, Y);",
                "Shift (S, A, B);",
                "Shift (S, A, B);",
            ],
        )

    def test_search_edits_only_change_invariants(self):
        for name, fragment in [
            ("suffixes", "if I = From then"),
            ("searches", "not (for some"),
        ]:
            body = (HERE / f"src/{name}.adb").read_text()
            edited = alternative(name, body)
            changes = [
                new
                for old, new in zip(body.splitlines(), edited.splitlines(), strict=True)
                if old != new
            ]
            self.assertEqual(len(changes), 2)
            for line in changes:
                self.assertIn("pragma Loop_Invariant (" + fragment, line)

    def test_only_push_postcondition_changes(self):
        spec = (HERE / "api/vectors.ads").read_text()
        before, after = spec.split(f"Post => {FUNCTIONAL};")
        self.assertTrue(before.rsplit("procedure ", 1)[-1].startswith("Push "))
        self.assertEqual(push_contract(spec, "functional"), spec)
        for variant in CONTRACTS:
            changed = push_contract(spec, variant)
            self.assertTrue(changed.startswith(before + "Post => "))
            self.assertTrue(changed.endswith(";" + after))
            self.assertEqual(changed.count(FUNCTIONAL), int(variant != "predicate"))
            self.assertEqual(changed.count(PREDICATE), int(variant != "functional"))
        for bad in (spec + spec, spec.replace(FUNCTIONAL, "True")):
            with self.assertRaises(ValueError):
                push_contract(bad, "predicate")

    def test_only_replace_postcondition_changes(self):
        spec = (HERE / "api/vectors-updates.ads").read_text()
        before, after = spec.split(f"Post => {DELTA};")
        self.assertTrue(before.rsplit("procedure ", 1)[-1].startswith("Replace "))
        self.assertEqual(replace_contract(spec, "delta"), spec)
        changed = replace_contract(spec, "pointwise")
        self.assertEqual(changed, before + f"Post => {POINTWISE};" + after)
        for bad in (spec + spec, changed):
            with self.assertRaises(ValueError):
                replace_contract(bad, "pointwise")

    def test_fill_changes_only_two_observations(self):
        body = (HERE / "api/update_clients.adb").read_text()
        changed = model_invariant(body)
        self.assertEqual(changed.count("Model ("), 2)
        self.assertEqual(
            changed.replace("Model (V) (K)", "Element (V, K)").replace(
                "Model (V'Loop_Entry) (K)", "Element (V'Loop_Entry, K)"
            ),
            body,
        )
        with self.assertRaises(ValueError):
            model_invariant(changed)

    def test_copy_invariant_changes_only_the_two_reads(self):
        body = (HERE / "api/copies.adb").read_text()
        changed = copy_element(body)
        self.assertEqual(changed.count("Vectors.Element ("), 2)
        for vector in ("B.V", "B'Loop_Entry.V"):
            changed = changed.replace(
                f"Vectors.Element ({vector}, K)", f"Vectors.Model ({vector}) (K)"
            )
        self.assertEqual(changed, body)
        with self.assertRaises(ValueError):
            copy_element(copy_element(body))

    def test_copy_observer_boundary(self):
        spec = (HERE / "api/copies.ads").read_text()
        self.assertNotIn("model", spec.lower())
        self.assertIn('pragma Annotate (GNATprove, Hide_Info, "Private_Part")', spec)
        for path in (HERE / "api").glob("copy_clients.ad?"):
            for hidden in ("model", "vectors"):
                self.assertNotIn(hidden, path.read_text().lower())
        whole = copy_whole(spec)
        self.assertIn("Model (B) = Copy_Models.Updated", whole)
        self.assertIn("Element'Result = Model (B) (K)", whole)
        self.assertIn("Length'Result = Model (B)'Length", whole)
        self.assertEqual(
            spec.split("procedure Copy")[1].split("Post =>")[0],
            whole.split("procedure Copy")[1].split("Post =>")[0],
        )
        with self.assertRaises(ValueError):
            copy_whole(whole)

    def test_only_reverse_client_goal_changes(self):
        spec = (HERE / "api/reverse_clients.ads").read_text()
        before, after = spec.split(f"Post => {MODEL_EQUALITY};")
        self.assertTrue(before.rsplit("procedure ", 1)[-1].startswith("Compare "))
        self.assertEqual(reverse_goal(spec, "reverse-model"), spec)
        changed = reverse_goal(spec, "reverse-pointwise")
        self.assertEqual(changed, before + f"Post => {POINTWISE_EQUALITY};" + after)
        for bad in (spec + spec, changed):
            with self.assertRaises(ValueError):
                reverse_goal(bad, "reverse-pointwise")

    def test_sortedness_moves_to_both_updates(self):
        spec = (HERE / "api/sorted_vectors.ads").read_text()
        self.assertEqual(sorted_contract(spec, "sorted-invariant"), spec)
        changed = sorted_contract(spec, "sorted-operations")
        self.assertNotIn("Type_Invariant", changed)
        prefix = "Sorted (Contents (V)) and then "
        suffix = " and then Sorted (Contents (V))"
        for name in ("Insert", "Delete"):
            operation = changed.split(f"procedure {name} (")[1].split("private")[0]
            operation = operation.split("procedure ")[0]
            self.assertEqual(operation.count("Pre  => " + prefix), 1)
            self.assertEqual(operation.count(suffix + ";"), 1)
        restored = changed.replace(prefix, "").replace(suffix, "")
        self.assertEqual(
            restored,
            spec.replace(
                "\n   with Type_Invariant => Sorted (Vector.Data (1 .. Vector.N))", ""
            ),
        )
        for bad in (changed, spec + spec):
            with self.assertRaises(ValueError):
                sorted_contract(bad, "sorted-operations")

    def test_only_client_order_premises_are_removed(self):
        spec = (HERE / "api/sorted_clients.ads").read_text()
        changed = omit_order(spec)
        self.assertNotIn("Sorted (Contents (V))", changed)
        self.assertEqual(
            changed.split("procedure Insert_Order")[1],
            spec.split("procedure Insert_Order")[1],
        )
        self.assertEqual(
            changed.replace(
                "Pre  =>\n       ",
                "Pre  =>\n       Sorted (Contents (V))\n       and then ",
                2,
            ),
            spec,
        )
        with self.assertRaises(ValueError):
            omit_order(changed)

    def test_only_try_push_contract_changes(self):
        spec = (HERE / "api/attempts.ads").read_text()
        before, after = spec.split(ACCEPTANCE)
        self.assertEqual(attempt_contract(spec, "capacity-post"), spec)
        self.assertEqual(
            attempt_contract(spec, "capacity-cases"), before + CAPACITY_CASES + after
        )
        for bad in (spec + spec, spec.replace(ACCEPTANCE, "Post => True;")):
            with self.assertRaises(ValueError):
                attempt_contract(bad, "capacity-cases")

    def test_capacity_clients_use_identical_loop_guidance(self):
        body = (HERE / "api/capacity_clients.adb").read_text()
        guarded, reported = body.split("procedure Reported")

        def guidance(code):
            return code.split("pragma Loop_Invariant", 1)[1].split("end loop;")[0]

        self.assertEqual(guidance(guarded), guidance(reported))

    def test_prefix_variants_keep_the_same_loops(self):
        body = (HERE / "src/prefixes.adb").read_text()
        self.assertEqual(prefix_steps(body, lemmas=False, hidden=False), body)
        step = prefix_steps(body, lemmas=True, hidden=False)
        hidden = prefix_steps(body, lemmas=True, hidden=True)
        self.assertEqual(hidden.count("Hide_Info"), 2)
        self.assertEqual(
            "".join(
                line for line in hidden.splitlines(True) if "Hide_Info" not in line
            ),
            step,
        )
        for name in ("Resume", "Maximum"):

            def loop(code):
                return code.split(f"function {name} ", 1)[1].split(f"end {name};")[0]

            self.assertEqual(
                "".join(
                    line
                    for line in loop(step).splitlines(True)
                    if "_Step (" not in line
                ),
                loop(body),
            )
        with self.assertRaises(ValueError):
            prefix_steps(step, lemmas=True, hidden=False)

    def test_alternatives_may_start_proving(self):
        self.assertEqual(classify([], False, 0), "pass")
        for entity, rule in TARGETS.items():
            failure = dict(entity=entity, rule=rule, reason="steps")
            self.assertEqual(classify([failure], False, 1), "open")
            self.assertEqual(classify([failure], True, 1), "unexpected")
            self.assertEqual(classify([failure, failure], False, 1), "unexpected")
            self.assertEqual(
                classify([dict(failure, reason="time")], False, 1), "timeout"
            )
            with self.assertRaises(ValueError):
                classify([failure], False, 0)

    def test_other_failures_are_errors(self):
        for entity, rule in [
            ("Permutations.Unique", POST),
            ("Permutations.Selection", PRESERVE),
            ("Permutations.Bubble", PRESERVE),
            ("Suffixes.Count", POST),
            ("Overlaps.Shift", POST),
            ("Searches.First", PRESERVE),
            ("Frames.Write", POST),
            ("Frames.Fill", PRESERVE),
            ("Clients.Filter", POST),
            ("Vectors.Push", POST),
            ("Vectors.Updates.Replace", POST),
            ("Update_Clients.Swap", POST),
            ("Update_Clients.Fill", PRESERVE),
            ("Reversals.In_Place", PRESERVE),
            ("Reversals.Rebuilt", PRESERVE),
            ("Reverse_Clients.Compare", POST),
            ("Attempts.Try_Push", "VC_CONTRACT_CASE"),
            ("Capacity_Clients.Reported", PRESERVE),
            ("Sorted_Vectors.Insert", "VC_INVARIANT_CHECK"),
            ("Sorted_Vectors.Delete", POST),
            ("Sorted_Clients.After_Insert", "VC_PRECONDITION"),
            ("Sorted_Clients.After_Delete", "VC_PRECONDITION"),
        ]:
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
