"""End-to-end tests. Each translation runs on a fresh copy of the Ada project."""

from html import escape
import os
from pathlib import Path
import shutil
import subprocess
import sys
from tempfile import TemporaryDirectory
import unittest


HERE = Path(__file__).resolve().parent
LEAN = os.environ.get("LEAN", "lean")


class Export(unittest.TestCase):
    def setUp(self):
        temp = TemporaryDirectory()
        self.addCleanup(temp.cleanup)
        self.work = Path(temp.name)
        for f in (HERE / "example").iterdir():
            if f.is_file():
                shutil.copy(f, self.work)

    def run_tool(self, *args, success=True):
        result = subprocess.run(
            args,
            cwd=self.work,
            text=True,
            capture_output=True,
            env=dict(os.environ, LEAN_PATH="."),
        )
        self.assertEqual(result.returncode == 0, success, result.stdout + result.stderr)
        return result

    def export(self, selector, error=None, module="Generated"):
        result = self.run_tool(
            sys.executable,
            "-B",
            HERE / "translate.py",
            "-P",
            "demo.gpr",
            *([selector] if isinstance(selector, str) else selector),
            success=error is None,
        )
        if error:
            self.assertEqual(result.stdout, "")
            self.assertNotIn("Traceback", result.stderr)
            self.assertIn(error, result.stderr)
            return result.stderr
        (self.work / f"{module}.lean").write_text(result.stdout)
        self.run_tool(LEAN, "-DwarningAsError=true", "-o", f"{module}.olean", f"{module}.lean")
        return result.stdout

    def model(self, declarations, mode="with SPARK_Mode", context=""):
        (self.work / "model.ads").write_text(
            f"{context}package Model {mode} is\n{declarations}\nend Model;\n"
        )

    def proof(self, source):
        (self.work / "Check.lean").write_text("import Generated\n" + source)
        self.run_tool(LEAN, "-DwarningAsError=true", "Check.lean")

    def check_example(self, sources, proof, theorem):
        guide = (HERE / "guide.html").read_text()
        for name in (*sources, proof + ".lean"):
            snippet = (self.work / name).read_text().rstrip()
            self.assertIn(escape(snippet, quote=False) + "</pre>", guide, name)
        result = self.run_tool(LEAN, "-DwarningAsError=true", proof + ".lean")
        self.assertNotIn("sorryAx", result.stdout)
        self.assertIn(theorem, result.stdout)

    def test_example(self):
        generated = self.export("switches.ads:lemma_open")
        self.assertEqual(generated.count("def "), 3)
        self.assertNotIn("Unrelated", generated)
        self.check_example(
            ("switches.ads", "gates.ads", "Generated.lean"), "Proof", "lemma_open"
        )

    def test_multiple_roots(self):
        selectors = ["switches.ads:Lemma_Open", "gates.ads:Choose", "counters.ads:Next"]
        expected = self.export(selectors[0]) + "\n" + self.export(selectors[-1])
        self.assertEqual(self.export(selectors), expected)
        self.export(selectors + ["gates.ads:Unrelated"], "Unrelated")

    def test_mutated_contract_breaks_proof(self):
        spec = self.work / "switches.ads"
        spec.write_text(spec.read_text().replace(" = Input;", " /= Input;"))
        self.export("switches.ads:Lemma_Open")
        result = self.run_tool(LEAN, "Proof.lean", success=False)
        self.assertIn("unsolved goals", result.stdout)

    def test_boolean_truth_tables(self):
        self.model(
            """
          Default : constant Boolean := False;
          function Off return Boolean is (Default);
          function Mix (X, Y : in Boolean) return Boolean is
            (if x and Y then Off elsif X or else y then True else False);
          function Test (A, B : Standard.Boolean) return Boolean is
            ((Mix (A, B) = (A xor B)) and then
             ((A /= B) = ((A or B) and not (A and B))));
        """
        )
        code = self.export("model.ads:Test")
        self.assertEqual(
            code,
            """def Ada.Model.Default : Bool :=
  false

def Ada.Model.Off : Bool :=
  Ada.Model.Default

def Ada.Model.Mix (X' Y' : Bool) : Bool :=
  (if (X' && Y') then Ada.Model.Off else (if (X' || Y') then true else false))

def Ada.Model.Test (A' B' : Bool) : Bool :=
  (((Ada.Model.Mix A' B') == (A' != B')) && ((A' != B') == ((A' || B') && (!(A' && B')))))
""",
        )
        self.proof(
            """
          example : ∀ a b : Bool, Ada.Model.Test a b = true := by decide
          example : ∀ a b : Bool, Ada.Model.Mix a b = Bool.xor a b := by decide
        """
        )

    def test_separate_expression_and_shared_dependency(self):
        self.model(
            """
          function F (X : Boolean) return Boolean with Global => null;
          procedure Lemma (X : Boolean) with Ghost, Global => null,
            Post => (if X then F (X) else not F (X));
        """
        )
        (self.work / "model.adb").write_text(
            """
          package body Model with SPARK_Mode is
             function F (X : Boolean) return Boolean is (X);
             procedure Lemma (X : Boolean) is null;
          end Model;
        """
        )
        code = self.export("model.ads:Lemma")
        self.assertEqual(
            code,
            """def Ada.Model.F (X' : Bool) : Bool :=
  X'

def Ada.Model.Lemma : Prop :=
  ∀ (X' : Bool), (if X' then ((Ada.Model.F X') = true) else (¬ ((Ada.Model.F X') = true)))
""",
        )
        self.proof("example : Ada.Model.Lemma := by intro x; cases x <;> decide\n")

    def test_no_parameters(self):
        self.model(
            """
          procedure Lemma with Ghost => True, Global => null, Post => True;
        """
        )
        (self.work / "model.adb").write_text(
            """
          package body Model with SPARK_Mode is
             procedure Lemma is null;
          end Model;
        """
        )
        code = self.export("model.ads:Lemma")
        self.assertEqual(code, "def Ada.Model.Lemma : Prop :=\n  True\n")
        self.proof("example : Ada.Model.Lemma := by trivial\n")

    def test_signals(self):
        self.export("signals.ads:Lemma_Disabled", module="Signals")
        self.check_example(("signals.ads", "Signals.lean"), "SignalsProof", "lemma_disabled")

    def test_nested_aggregates_and_equality(self):
        self.model(
            """
          type Pair is record Left, Right : Boolean; end record;
          type Frame is record
             Flags : Pair;
             State : Signals.Color;
          end record;
          use type Signals.Color;
          Idle : constant Pair := (others => False);
          function Build (C : Signals.Color; A, B : Boolean) return Frame is
            (Frame'(State => C, Flags => (Right => B, Left => A)));
          function Test (C : Signals.Color; A, B : Boolean) return Boolean is
            ((Build (C, A, B) = (Idle, Signals.Red))
             or else (Build (C, A, B).Flags.Left and
                      Build (C, A, B).State /= Signals.Green));
        """,
            context="with Signals;\n",
        )
        code = self.export("model.ads:Test")
        self.assertNotIn("Ada.Signals.Signal ", code)
        self.assertEqual(code.count("inductive Ada.Signals.Color "), 1)
        self.proof(
            """
          open Ada.Signals.Color
          example (c : Ada.Signals.Color) (a b : Bool) :
              Ada.Model.Test c a b =
              (((!a && !b) && (c == Red')) || (a && (c != Green'))) := by
            cases c <;> cases a <;> cases b <;> decide
        """
        )

    def test_overloaded_literals_and_grouped_fields(self):
        self.model(
            """
          type First is (Same, Other);
          type Second is (Other, Same);
          type Item is record A, B : First; C : Second; end record;
          function F return Item is ((A | B => Same, C => Same));
        """
        )
        self.export("model.ads:F")
        self.proof(
            """
          open Ada.Model
          example : F = Item.mk First.Same' First.Same' Second.Same' := by rfl
        """
        )

    def test_shadowed_boolean_is_an_enum(self):
        self.model(
            """
          type Boolean is (False, True);
          function F return Boolean is (True);
          function G (X : Boolean) return Standard.Boolean is (F = X);
        """
        )
        self.export("model.ads:G")
        self.proof(
            """
          example : Ada.Model.F = Ada.Model.Boolean.True' := by rfl
          example : Ada.Model.G Ada.Model.Boolean.False' = false := by decide
        """
        )

    def test_null_record(self):
        self.model("type Empty is null record; function F return Empty is ((null record));")
        self.export("model.ads:F")
        self.proof("example : Ada.Model.F = Ada.Model.Empty.mk := by rfl\n")

    def test_reject_hidden_equality(self):
        self.model(
            """
          type Inner is record X : Boolean; end record;
          function "=" (X, Y : Inner) return Boolean is (True);
          type Outer is record Data : Inner; end record;
          function F (X, Y : Outer) return Boolean is (X = Y);
        """
        )
        error = self.export("model.ads:F", "user-defined equality")
        self.assertIn("F -> Outer -> Inner", error)

    def test_reject_unsupported_types_and_aggregates(self):
        for decl, error in [
            ("type T is (A, B) with Static_Predicate => T = A;", "type aspects"),
            ("type T is (A, B); pragma Predicate (T, T = A);", "unsupported pragma"),
            ("type T is new Boolean;", "expected Standard.Boolean"),
            ("type T (D : Boolean) is null record;", "discriminants"),
            ("type T is tagged null record;", "plain record"),
            ("type T is limited null record;", "plain record"),
            ("type T is record X : Integer; end record;", "expected Standard.Boolean"),
            ("type T is record X : Boolean := False; end record;", "without defaults"),
            ("type T is ('a', 'b');", "ASCII identifier"),
        ]:
            with self.subTest(decl=decl):
                self.model(decl + " function F (X : T) return Boolean is (True);")
                self.export("model.ads:F", error)
        self.model(
            "type R is record X : Boolean; end record; function F return R is ((others => <>));"
        )
        self.export("model.ads:F", "defaulted component")
        self.model(
            """
          type E is (A, B);
          subtype Only_A is E range A .. A;
          function F (X : E) return E is (Only_A'(X));
        """
        )
        self.export("model.ads:F", "expected Standard.Boolean")

    def test_record_updates(self):
        self.model(
            """
          type Flags is record Left, Right, Saved : Boolean; end record;
          function Swap (X : Flags) return Flags is
            ((X with delta right => X.Left, Left => X.Right));
          function Set (X : Flags) return Flags is
            ((Swap (X) with delta Left | Saved => X.Right));
        """
        )
        self.export("model.ads:Set")
        self.proof(
            """
          open Ada.Model
          example (x : Flags) : (Swap x).Saved' = x.Saved' := by rfl
          example : Swap ⟨true, false, true⟩ = ⟨false, true, true⟩ := by rfl
          example : Set ⟨false, true, false⟩ = ⟨true, false, true⟩ := by rfl
        """
        )

    def test_reject_record_update_dependencies(self):
        for expr, error in [
            ("Bad (X) with delta A => False", "unsupported aspect Pre"),
            ("X with delta A => Bad (X).A", "unsupported aspect Pre"),
            ("X with delta Part.On_Flag => True", "expected a direct field"),
        ]:
            with self.subTest(expr=expr):
                self.model(
                    f"""
                  type Inner is record On_Flag : Boolean; end record;
                  type R is record A : Boolean; Part : Inner; end record;
                  function Bad (X : R) return R is (X) with Pre => False;
                  function F (X : R) return R is (({expr}));
                """
                )
                self.export("model.ads:F", error)

    def test_declare_expression(self):
        self.model(
            """
          Flag : constant Boolean := False;
          function Flip (B : Boolean) return Boolean is (not B);
          function F (X : Boolean) return Boolean is
            (declare
               Flag : constant Boolean := Flip (X);
               Saved : constant Boolean := Flag;
               Unused : constant Boolean := True;
             begin
               (declare Flag : constant Boolean := Model.Flag;
                begin Flag xor Saved) and Flag);
          procedure Lemma (X : Boolean) with Ghost, Global => null,
            Post => (declare Y : constant Boolean := F (X); begin Y = not X);
        """
        )
        self.export("model.ads:Lemma")
        self.proof(
            """
          example : Ada.Model.Lemma := by intro x; cases x <;> rfl
        """
        )

    def test_declare_big_integer(self):
        self.big_model(
            """
          function Distance (X, Y : Big_Integer) return Big_Integer is
            (declare D : constant Big_Integer := X - Y;
             begin (if D < 0 then -D else D));
        """
        )
        self.export("model.ads:Distance")
        self.proof("example : Ada.Model.Distance 2 7 = 5 := by decide")

    def test_reject_local_declarations(self):
        for decl, error in [
            ("Z : constant Integer := 0;", "expected Standard.Boolean"),
            ("Z : constant Boolean := Bad;", "unsupported aspect Pre"),
            ("Z : Boolean renames X;", "single initialized constant"),
        ]:
            with self.subTest(decl=decl):
                self.model(
                    f"""
                  function Bad return Boolean is (True) with Pre => False;
                  function F (X : Boolean) return Boolean is
                    (declare {decl} begin X);
                """
                )
                self.export("model.ads:F", error)

    def test_enum_case(self):
        self.model(
            """
          type Color is (Red, Amber, Green);
          function Next (C : Color) return Color is
            (case C is when Red => Green, when Green => Amber, when Amber => Red);
          function Stop (C : Color) return Boolean is
            (case C is when Model.Red | Amber => True, when others => False);
          procedure Lemma (C : Color) with Ghost, Global => null, Post =>
            (case Stop (Next (C)) is
               when True => C /= Red, when False => C = Red);
        """
        )
        self.export("model.ads:Lemma")
        self.proof(
            """
          open Ada.Model
          example : Next Color.Green' = Color.Amber' := by rfl
          example : Lemma := by
            intro c
            cases c <;> simp [Stop, Next]
        """
        )

    def test_reject_case_choices(self):
        for selector, choices, error in [
            ("C", "Red .. Amber => True, when others => False", "enumeration literal"),
            ("C", "Special => True, when others => False", "enumeration literal"),
            ("B", "0 => True, when others => False", "enumeration case selector"),
            ("Red", "Red => True, when others => Bad", "unsupported aspect Pre"),
            ("C", "Red | Amber | Green => True, when others => Bad", "unsupported aspect Pre"),
        ]:
            with self.subTest(choices=choices):
                self.model(
                    f"""
                  type Color is (Red, Amber, Green);
                  type Bit is mod 2;
                  Special : constant Color := Red;
                  function Bad return Boolean is (True) with Pre => False;
                  function F (C : Color; B : Bit) return Boolean is
                    (case {selector} is when {choices});
                """
                )
                self.export("model.ads:F", error)

    def test_offsets(self):
        self.export("offsets.ads:Lemma_Distance", module="Offsets")
        self.check_example(("offsets.ads", "Offsets.lean"), "OffsetsProof", "lemma_distance")

    def use_light_sparklib(self):
        project = self.work / "sparklib.gpr"
        project.write_text(
            project.read_text().lower().replace("sparklib_internal", "sparklib_light_internal")
        )

    def test_light_big_integers(self):
        # The light library has a separate ghost spec instead of a renaming.
        self.use_light_sparklib()
        spec = self.work / "offsets.ads"
        spec.write_text(
            spec.read_text()
            .replace("Delta_X);", "Delta_X) with Ghost => Static;")
            .replace("Ghost,", "Ghost => Static,")
        )
        self.export("offsets.ads:Lemma_Distance", module="Offsets")
        self.run_tool(LEAN, "-DwarningAsError=true", "OffsetsProof.lean")

    def big_model(self, declarations):
        self.model(declarations, context="with SPARK.Big_Integers; use SPARK.Big_Integers;\n")

    def test_big_arithmetic(self):
        self.big_model(
            """
          Scale : constant Big_Integer := 100_000_000_000_000_000_000;
          type Bounds is record Low, High : Big_Integer; end record;
          function Sorted (X, Y : Big_Integer) return Bounds is
            ((Min (X, Y), SPARK.Big_Integers.Max (X, Y)));
          function F (X : Valid_Big_Integer) return Big_Integer is
            (Scale * (Sorted (X, 16#FF#).High - Sorted (X, 16#FF#).Low)
              + (abs (-X)) - (+1_0E2));
        """
        )
        self.export("model.ads:F")
        self.proof(
            """
          example : Ada.Model.F (-45) = 29999999999999999999045 := by decide
          example : Ada.Model.F 255 = -745 := by decide
          example : Ada.Model.F 260 = 499999999999999999260 := by decide
        """
        )

    def test_big_comparisons(self):
        self.big_model(
            """
          function Classify (X, Y : Big_Integer) return Big_Integer is
            (if X < Y and then X <= Y and then X /= Y then Big_Integer'(-1)
             elsif X > Y and then X >= Y then Big_Integer'(1)
             elsif X = Y then Big_Integer'(0)
             else Big_Integer'(2));
        """
        )
        self.export("model.ads:Classify")
        self.proof(
            """
          example : Ada.Model.Classify (-1) 0 = -1 := by decide
          example : Ada.Model.Classify 99 99 = 0 := by decide
          example : Ada.Model.Classify 1 0 = 1 := by decide
        """
        )

    def test_big_comparison_boundaries(self):
        self.big_model(
            """
          type Relations is record
             Eq, Ne, Lt, Le, Gt, Ge : Boolean;
          end record;
          function Compare (X, Y : Big_Integer) return Relations is
            ((X = Y, X /= Y, X < Y, X <= Y, X > Y, X >= Y));
        """
        )
        self.export("model.ads:Compare")
        self.proof(
            """
          open Ada.Model
          example : Compare 7 7 = ⟨true, false, false, true, false, true⟩ := by decide
          example : Compare 0 1 = ⟨false, true, true, true, false, false⟩ := by decide
          example : Compare 1 0 = ⟨false, true, false, false, true, true⟩ := by decide
        """
        )

    def test_runtime_big_integers(self):
        self.model(
            """
          function F (X : Big_Integer) return Big_Integer is
            ("+" (Big_Integer'(3), X));
        """,
            context="with Ada.Numerics.Big_Numbers.Big_Integers; use Ada.Numerics.Big_Numbers.Big_Integers;\n",
        )
        self.export("model.ads:F")
        self.proof("example : Ada.Model.F (-5) = -2 := by decide\n")

    def test_reject_partial_or_bounded_arithmetic(self):
        for expr, error in [
            ("X / Y", "unsupported big integer operation"),
            ("X rem Y", "unsupported big integer operation"),
            ("X mod Y", "unsupported big integer operation"),
            ("X ** 2", "Big_Integer literal"),
            ("To_Big_Integer (1)", "Big_Integer literal"),
            ("if True then X else X / 1", "unsupported big integer operation"),
        ]:
            with self.subTest(expr=expr):
                self.big_model(
                    f"function F (X, Y : Big_Integer) return Big_Integer is ({expr});"
                )
                self.export("model.ads:F", error)
        self.big_model("function F (X : Big_Integer) return Boolean is (Is_Valid (X));")
        self.export("model.ads:F", "unsupported big integer operation")
        self.big_model("function F return Boolean is (1 < 2);")
        self.export("model.ads:F", "overloaded operator")

    def test_characters(self):
        self.export("characters.ads:Lemma_Read", module="Characters")
        self.check_example(
            ("characters.ads", "Characters.lean"), "CharactersProof", "lemma_read_character"
        )

    def test_character_operations(self):
        self.sequence_model(
            """
          package Text is new SPARK.Containers.Functional.Infinite_Sequences (Character);
          function Alphabet return Text.Sequence is (['A', 'B']);
          function Ord (C : Character) return Big_Natural is
            (To_Big_Integer (Standard.Character'Pos (C)));
          function Matches (C : Character) return Boolean is
            (case C is when 'A' | 'B' => True, when others => C >= 'a' and C <= 'z');
          function Up (C : Character) return Character is
            (if C < 'Z' then Up ('Z') else C)
            with Subprogram_Variant => (Increases => C);
        """
        )
        self.export(["model.ads:" + n for n in ("Alphabet", "Ord", "Matches", "Up")])
        self.proof(
            """
          open Ada.Model
          #guard Alphabet == [65, 66]
          #guard Matches 65 && Matches 97 && !Matches 67 && !Matches 255
          #guard Up 0 == 90 && Up 255 == 255
          example (c : Fin 256) : Ord c = c.val := rfl
        """
        )

    def test_reject_other_characters_and_conversions(self):
        for decl, error in [
            (
                "function F (C : Wide_Character) return Boolean is (True);",
                "expected Standard.Boolean",
            ),
            ("function F return Character is (Character'Val (256));", "unsupported expression"),
            (
                "function F (B : Boolean) return Big_Integer is (To_Big_Integer (Boolean'Pos (B)));",
                "Character'Pos",
            ),
            (
                "type Character is (A, B); function F (C : Character) return Big_Integer is (To_Big_Integer (Character'Pos (C)));",
                "Character'Pos",
            ),
        ]:
            with self.subTest(decl=decl):
                self.big_model(decl)
                self.export("model.ads:F", error)

    def test_natural_values(self):
        self.big_model(
            """
          type Span is record Start : Big_Natural; Width : Big_Positive; end record;
          First : constant Big_Positive := 1;
          function Step (N : Big_Natural) return Big_Positive is
            (if N = 0 then First else N);
          function Append (S : Span; N : Big_Natural) return Span is
            ((S with delta Width => Step (S.Width + N)));
          function Build (X : Big_Integer; N : Big_Natural) return Span is
            ((Max (X, 0), Big_Positive'(N + 1)));
          function Difference (X, Y : Big_Natural) return Big_Integer is (X - Y);
          function Down (N : Big_Natural) return Big_Natural is
            (if N = 0 then Big_Natural'(0) else Down (N - 1))
            with Subprogram_Variant => (Decreases => N);
          function Down_Pos (N : Big_Positive) return Big_Positive is
            (if N > 1 then Down_Pos (N - 1) else N)
            with Subprogram_Variant => (Decreases => N);
        """
        )
        code = self.export(
            ["model.ads:" + n for n in ("Append", "Build", "Difference", "Down", "Down_Pos")]
        )
        self.assertIn("termination_by N'\n", code)
        self.assertIn("termination_by N'.val", code)
        self.proof(
            """
          open Ada.Model
          #guard Step 0 == ⟨1, by decide⟩
          #guard Append (Build (-3) 0) 4 == ⟨0, ⟨5, by decide⟩⟩
          #guard Difference 0 1 == -1
          #guard Down 10 == 0 && Down_Pos ⟨10, by decide⟩ == ⟨1, by decide⟩
        """
        )

    def test_natural_sequences(self):
        self.sequence_model(
            """
          package Ns is new SPARK.Containers.Functional.Infinite_Sequences (Big_Natural);
          package Ps is new SPARK.Containers.Functional.Infinite_Sequences (Big_Positive);
          function Extend (N : Big_Natural) return Ps.Sequence is
            (Ps.Add (Ps.Sequence'([N + 1]), N + 2));
          function First (S : Ps.Sequence) return Big_Natural is
            (if Ps.Length (S) > 0 then Ps.Get (S, 1) else Big_Natural'(0));
          function L (S : Ns.Sequence) return Big_Natural is (Ns.Length (S));
          function X (S : Ns.Sequence) return Big_Integer is
            (if Ns.Length (S) > 0 then Ns.Get (S, 1) - 1 else Big_Integer'(0));
        """
        )
        self.export(["model.ads:Extend", "model.ads:First", "model.ads:L", "model.ads:X"])
        self.proof(
            """
          open Ada.Model
          #guard First (Extend 6) == 7 && First [] == 0
          #guard L [0, 1] == 2 && X [0, 1] == -1
        """
        )

    def test_guarded_narrowing(self):
        self.big_model(
            """
          function Check (Y : Big_Positive) return Boolean is (Y > 0);
          function F (X : Big_Integer) return Boolean is
            (X > 0 and then Check (X));
          procedure Lemma (X : Big_Integer) with Ghost, Global => null,
            Pre => X > 0, Post => Check (X);
        """
        )
        self.export(["model.ads:F", "model.ads:Lemma"])
        self.proof(
            """
          open Ada.Model
          #guard !F (-1) && F 1
          example : Lemma := by
            intro x h
            unfold Check
            simp
            omega
        """
        )

    def test_light_narrowing(self):
        self.use_light_sparklib()
        self.big_model(
            """
          function Prev (X : Big_Positive) return Big_Natural is (X - 1)
            with Ghost => Static;
        """
        )
        self.export("model.ads:Prev")
        self.proof("#guard Ada.Model.Prev ⟨1, by decide⟩ == 0\n")

    def test_reject_narrowing(self):
        for declaration, subtype in [
            ("function F (N : Big_Natural) return Big_Natural is (N - 1);", "Natural"),
            ("function F (N : Big_Natural) return Big_Positive is (N);", "Positive"),
            ("function F return Big_Integer is (Big_Positive'(0));", "Positive"),
            (
                "function F (X : Big_Integer) return Big_Integer is (Big_Natural (X));",
                "Natural",
            ),
            (
                "Bad : constant Big_Positive := 0; function F return Big_Integer is (Bad);",
                "Positive",
            ),
            (
                "function F (X : Big_Integer) return Boolean is ((declare P : constant Big_Positive := X; begin True));",
                "Positive",
            ),
            (
                "function Ignore (N : Big_Natural) return Boolean is (True); function F (X : Big_Integer) return Boolean is (X >= 0 and Ignore (X));",
                "Natural",
            ),
            (
                "type R is record N : Big_Positive; end record; function F return R is ((N => 0));",
                "Positive",
            ),
            (
                "type R is record N : Big_Positive; end record; function F (X : R) return R is ((X with delta N => 0));",
                "Positive",
            ),
            (
                "function F (N : Big_Positive) return Boolean is (F (N - 1)) with Subprogram_Variant => (Decreases => N);",
                "Positive",
            ),
        ]:
            with self.subTest(declaration=declaration):
                self.big_model(declaration)
                self.export("model.ads:F", "unproved Big_" + subtype + " predicate")

    def test_reject_narrow_elements(self):
        for expr in ("[0]", "Ps.Add (Ps.Empty_Sequence, 0)"):
            with self.subTest(expr=expr):
                self.sequence_model(
                    f"""
                  package Ps is new SPARK.Containers.Functional.Infinite_Sequences (Big_Positive);
                  function F return Ps.Sequence is ({expr});
                """
                )
                self.export("model.ads:F", "unproved Big_Positive predicate")

    def test_big_operation_identity(self):
        self.big_model(
            """
          function Min (X, Y : Big_Integer) return Big_Integer is (X + Y);
          function F (X, Y : Big_Integer) return Big_Integer is (Min (X, Y));
        """
        )
        self.export("model.ads:F")
        self.proof("example : Ada.Model.F 1 2 = 3 := by decide\n")
        self.big_model(
            """
          function "+" (X, Y : Big_Integer) return Big_Integer is (X);
          function F (X, Y : Big_Integer) return Big_Integer is (X + Y);
        """
        )
        self.export("model.ads:F", "overloaded operator")

    def test_reject_substitute_sparklib(self):
        (self.work / "demo.gpr").write_text("project Demo is end Demo;")
        (self.work / "spark.ads").write_text("package SPARK with SPARK_Mode is end SPARK;")
        (self.work / "spark-big_integers.ads").write_text(
            """
          package SPARK.Big_Integers with SPARK_Mode is
             type Big_Integer is range 0 .. 10;
          end SPARK.Big_Integers;
        """
        )
        self.big_model("function F (X : Big_Integer) return Big_Integer is (X);")
        self.export("model.ads:F", "unrecognized Big_Integers source")

    def test_histories(self):
        self.export("histories.ads:Lemma_Append", module="Histories")
        self.check_example(
            ("histories.ads", "Histories.lean"), "HistoriesProof", "lemma_append"
        )

    def test_light_histories(self):
        self.use_light_sparklib()
        spec = self.work / "histories.ads"
        spec.write_text(
            spec.read_text()
            .replace("with SPARK_Mode", "with SPARK_Mode, Ghost => Static")
            .replace("Ghost,", "Ghost => Static,")
        )
        self.export("histories.ads:Lemma_Append", module="Histories")
        self.check_example(("Histories.lean",), "HistoriesProof", "lemma_append")

    def sequence_model(self, declarations):
        self.model(
            declarations,
            context="with SPARK.Big_Integers; use SPARK.Big_Integers;\n"
            "with SPARK.Containers.Functional.Infinite_Sequences;\n",
        )

    def test_sequence_operations(self):
        self.sequence_model(
            """
          package Numbers is new SPARK.Containers.Functional.Infinite_Sequences
            (Element_Type => Big_Integer);
          use Numbers;
          function Extend (S : Sequence; X : Big_Integer) return Sequence is (Add (S, X));
          function Check (S : Sequence; X : Big_Integer) return Boolean is
            (S /= Empty_Sequence and then First = 1 and then Last (S) = Length (S)
             and then Extend (S, X) = Add (Add (Empty_Sequence, 1), 2));
        """
        )
        self.export("model.ads:Check")
        self.proof(
            """
          example : Ada.Model.Extend [1, -2] 3 = [1, -2, 3] := by rfl
          example : Ada.Model.Check [1] 2 = true := by decide
          example : Ada.Model.Check [2] 1 = false := by decide
          example : Ada.Model.Check [] 2 = false := by decide
        """
        )

    def test_cycles(self):
        self.export("cycles.ads:Lemma_Advance", module="Cycles")
        self.check_example(("cycles.ads", "Cycles.lean"), "CyclesProof", "lemma_advance")

    def test_prefix_relations(self):
        self.sequence_model(
            """
          package Bits is new SPARK.Containers.Functional.Infinite_Sequences (Boolean);
          use Bits;
          function Prefix (L, R : Sequence) return Boolean is (L <= R);
          function Strict (L, R : Sequence) return Boolean is (L < R);
          procedure Lemma (X : Sequence; B : Boolean) with Ghost, Global => null,
            Post => X <= Add (X, B) and then Prefix (X, X) and then Strict (X, Add (X, B));
        """
        )
        self.export("model.ads:Lemma")
        self.proof(
            """
          open Ada.Model
          example : Prefix [] [] = true := by decide
          example : Prefix [true] [true] = true := by decide
          example : Strict [true] [true] = false := by decide
          example : Strict [] [true] = true := by decide
          example : Prefix [false] [true, false] = false := by decide
          example : Strict [false] [true, false] = false := by decide
          example : Lemma := by
            intro x b
            simp [Prefix, Strict, List.prefix_append]
        """
        )

    def test_sequence_aggregates(self):
        self.sequence_model(
            """
          package Numbers is new SPARK.Containers.Functional.Infinite_Sequences (Big_Integer);
          use Numbers;
          function Empty return Sequence is ([]);
          function Make (X : Big_Integer) return Sequence is
            (if X = 0 then Empty else [X, X + 1, X]);
        """
        )
        self.export("model.ads:Make")
        self.proof(
            """
          example : Ada.Model.Make 0 = [] := by decide
          example : Ada.Model.Make (-1) = [-1, 0, -1] := by decide
        """
        )

    def test_reject_sequence_aggregates(self):
        for aggregate, error in [
            ("[True, Bad]", "unsupported aspect Pre"),
            ("[for X in 1 .. 5 => True]", "positional sequence element"),
            ("[1 => True]", "positional sequence element"),
        ]:
            with self.subTest(aggregate=aggregate):
                self.sequence_model(
                    f"""
                  package Bits is new SPARK.Containers.Functional.Infinite_Sequences (Boolean);
                  function Bad return Boolean is (True) with Pre => False;
                  function F return Bits.Sequence is ({aggregate});
                """
                )
                self.export("model.ads:F", error)

    def test_library_sequence_instance(self):
        (self.work / "bits.ads").write_text(
            """
          pragma SPARK_Mode (On);
          with SPARK.Containers.Functional.Infinite_Sequences;
          package Bits is new SPARK.Containers.Functional.Infinite_Sequences (Boolean);
        """
        )
        self.model(
            "function Push (S : Bits.Sequence) return Bits.Sequence is (Bits.Add (S, True));",
            context="with Bits;\n",
        )
        self.export("model.ads:Push")
        self.proof("example : Ada.Model.Push [false] = [false, true] := by rfl\n")

    def test_sequence_instances(self):
        self.sequence_model(
            """
          type Event is record Done : Boolean; end record;
          package Events is new SPARK.Containers.Functional.Infinite_Sequences (Event);
          package Flags is new SPARK.Containers.Functional.Infinite_Sequences (Boolean);
          type Log is record Entries : Events.Sequence; Bits : Flags.Sequence; end record;
          function Save (L : Log; E : Event) return Log is
            ((Events.Add (L.Entries, E), Flags.Add (L.Bits, E.Done)));
        """
        )
        self.export("model.ads:Save")
        self.proof(
            """
          open Ada.Model
          example : Save ⟨[], [false]⟩ ⟨true⟩ = ⟨[⟨true⟩], [false, true]⟩ := by rfl
        """
        )

    def test_lookups(self):
        report = self.work / "obj" / "gnatprove" / "gnatprove.out"
        report.parent.mkdir(parents=True)
        report.write_text("earlier proof report")
        self.export("lookups.ads:Lemma_Read", module="Lookups")
        self.assertEqual(report.read_text(), "earlier proof report")
        self.check_example(("lookups.ads", "Lookups.lean"), "LookupsProof", "lemma_read")

    def test_light_lookups(self):
        self.use_light_sparklib()
        spec = self.work / "lookups.ads"
        spec.write_text(
            spec.read_text()
            .replace("with SPARK_Mode", "with SPARK_Mode, Ghost => Static")
            .replace("Ghost,", "Ghost => Static,")
        )
        self.export("lookups.ads:Lemma_Read", module="Lookups")
        self.run_tool(LEAN, "-DwarningAsError=true", "LookupsProof.lean")

    def bits_model(self, declarations):
        self.sequence_model(
            "package Bits is new SPARK.Containers.Functional.Infinite_Sequences (Boolean);\n"
            "use Bits;\n" + declarations
        )

    def test_indices(self):
        self.export("indices.ads:Lemma_Clear", module="Indices")
        self.check_example(("indices.ads", "Indices.lean"), "IndicesProof", "lemma_clear")

    def test_light_indices(self):
        self.use_light_sparklib()
        spec = self.work / "indices.ads"
        spec.write_text(
            spec.read_text()
            .replace("with SPARK_Mode", "with SPARK_Mode, Ghost => Static")
            .replace("Ghost,", "Ghost => Static,")
        )
        self.export("indices.ads:Lemma_Clear", module="Indices")
        self.run_tool(LEAN, "-DwarningAsError=true", "IndicesProof.lean")

    def test_index_quantifiers(self):
        self.bits_model(
            """
          function One (I : Big_Positive) return Boolean is (I = 1);
          function All_Set (S : Sequence) return Boolean is (for all I in S => Get (S, I));
          function Nonempty (S : Sequence) return Boolean is (for some I in S => True);
          function First_Only (S : Sequence) return Boolean is
            (for all I in S => (case Get (S, I) is
               when True => One (I), when False => I > 1));
          function Prefix (A, B : Sequence) return Boolean is
            (Length (A) <= Length (B) and then
             (for all I in A => Get (A, I) = Get (B, I)));
          function Later (A, B : Sequence) return Boolean is
            (for all I in A =>
               (for some J in B => J > I and then Get (A, I) = Get (B, J)));
          function Last_Set (S : Sequence) return Boolean is
            (for some I in Add (S, True) => I = Length (S) + 1 and then Get (Add (S, True), I));
        """
        )
        names = ("All_Set", "Nonempty", "First_Only", "Prefix", "Later", "Last_Set")
        self.export([f"model.ads:{name}" for name in names])
        self.proof(
            """
          open Ada.Model
          #guard All_Set []
          #guard !All_Set [true, false]
          #guard !Nonempty []
          #guard Nonempty [false]
          #guard First_Only [true, false]
          #guard !First_Only [true, true]
          #guard Prefix [false] [false, true]
          #guard !Prefix [true] []
          #guard Later [false, true] [true, false, true]
          #guard !Later [false, true] [false, true]
          #guard Last_Set [false, false]
        """
        )

    def test_reject_quantifier_reads(self):
        for expr in (
            "for all I in A => Get (A, I - 1)",
            "for some I in A => Get (A, I + 1)",
            "for all I in A => Get (B, I)",
            "for all I in A => I <= Length (B) and Get (B, I)",
            "for some I in Add (A, Get (A, 1)) => True",
        ):
            with self.subTest(expr=expr):
                self.bits_model(f"function F (A, B : Sequence) return Boolean is ({expr});")
                self.export("model.ads:F", "unproved Get bounds")

    def test_reject_quantifier_forms(self):
        for expr, error in (
            ("for all I of S => I", "plain sequence index"),
            ("for all I in reverse S => True", "plain sequence index"),
            ("for some I in S when I = 1 => True", "plain sequence index"),
            ("for some I in 1 .. 2 => True", "Infinite_Sequences value"),
            ("for all I in S => True or else Bad", "unsupported aspect Pre"),
        ):
            with self.subTest(expr=expr):
                self.bits_model(
                    "function Bad return Boolean is (True) with Pre => False;\n"
                    f"function F (S : Sequence) return Boolean is ({expr});"
                )
                self.export("model.ads:F", error)

    def test_lookup_branches(self):
        self.bits_model(
            """
          function Head (S : Sequence) return Boolean is
            (Length (S) > 0 and then Get (S, First));
          function Tail (S : Sequence) return Boolean is
            (Length (S) = 0 or else Get (S, Last (S)));
          function Test (S : Sequence) return Boolean is
            (case Length (S) > 0 is
               when True => Get (S, 1), when False => False);
          function Inverse (S : Sequence; I : Big_Integer) return Boolean is
            (if I < 1 then False elsif I > Length (S) then False else Get (S, I));
          function Both (S : Sequence) return Boolean is
            (Length (S) > 0 and then Get (S, 1) and then Get (S, Last (S)));
          function Nonempty (S : Sequence) return Boolean is
            (if S /= Empty_Sequence then Get (S, 1) else False);
        """
        )
        code = self.export(
            ["lookups.ads:Read_Or"]
            + [
                f"model.ads:{f}"
                for f in ("Head", "Tail", "Test", "Inverse", "Nonempty", "Both")
            ]
        )
        self.assertEqual(code.count("private abbrev sparkGet"), 1)
        self.proof(
            """
          open Ada.Model Ada.Lookups
          example : Both [true, false] = false := by rfl
          example : Both [true, true] = true := by rfl
          example : Head [] = false := by rfl
          example : Tail [] = true := by rfl
          example : Head [true, false] = true := by rfl
          example : Tail [true, false] = false := by rfl
          example : Test [true] = true := by rfl
          example : Nonempty [false] = false := by rfl
          example : Inverse [false, true] 2 = true := by rfl
          example : Read_Or [true] (-1) false = false := by rfl
          example : Read_Or [true] 0 false = false := by rfl
          example : Read_Or [true] 1 false = true := by rfl
          example : Read_Or [true, false] 2 true = false := by rfl
          example : Read_Or [true] 2 false = false := by rfl
          example : Read_Or [] 1 true = true := by rfl
        """
        )

    def test_lookup_elements(self):
        self.sequence_model(
            """
          type Item is record Done : Boolean; end record;
          package Items is new SPARK.Containers.Functional.Infinite_Sequences (Item);
          use Items;
          function Last_Done (S : Sequence; X : Item) return Boolean is
            (Get (Add (S, X), Length (S) + 1).Done);
          function First_Done (X, Y : Item) return Boolean is
            (Get (Sequence'([X, Y]), 1).Done);
        """
        )
        self.export(["model.ads:Last_Done", "model.ads:First_Done"])
        self.proof(
            """
          example : Ada.Model.Last_Done [⟨false⟩] ⟨true⟩ = true := by rfl
          example : Ada.Model.First_Done ⟨false⟩ ⟨true⟩ = false := by rfl
        """
        )

    def test_lookup_contract(self):
        self.bits_model(
            """
          procedure P (S : Sequence) with Ghost, Global => null,
            Pre => Length (S) > 0 and then Get (S, 1),
            Post => Get (S, 1) and (Length (S) = 0 or else Get (S, Last (S)));
        """
        )
        self.export("model.ads:P")

    def test_reject_unsafe_lookup(self):
        for expr in (
            "Get (S, 1)",
            "if I <= Length (S) then Get (S, I) else False",
            "if I >= 1 then Get (S, I) else False",
            "if Length (S) > 0 then Get (S, 0) else False",
            "if Length (S) > 0 then Get (T, 1) else False",
            "Get (S, Length (S) + 1)",
            "Length (S) > 0 and Get (S, 1)",
            "Length (S) = 0 or Get (S, 1)",
            "(declare X : constant Boolean := Get (S, 1); begin False)",
        ):
            with self.subTest(expr=expr):
                self.bits_model(
                    f"function F (S, T : Sequence; I : Big_Integer) return Boolean is ({expr});"
                )
                error = self.export(
                    ["lookups.ads:Read_Or", "model.ads:F"], "unproved Get bounds"
                )
                self.assertIn("model.ads:6:", error)

    def test_lookup_helper_guard(self):
        # A true property may still be outside the local arithmetic tactic.
        self.bits_model(
            """
          function Has_Items (S : Sequence) return Boolean is (Length (S) > 0);
          function F (S : Sequence) return Boolean is
            (Has_Items (S) and then Get (S, 1));
        """
        )
        self.export("model.ads:F", "unproved Get bounds")

    def test_lookup_scope(self):
        self.bits_model(
            """
          function Head (S : Sequence) return Boolean is (Get (S, 1));
          function Caller (S : Sequence) return Boolean is
            (Length (S) > 0 and then Head (S));
          procedure P (S : Sequence) with Ghost, Global => null,
            Pre => Bits.Get (S, 1), Post => Length (S) > 0;
          procedure Q (S : Sequence) with Ghost, Global => null,
            Post => Length (S) > 0 and Bits.Get (S, 1);
          function Redundant (S : Sequence; B : Boolean) return Boolean is
            (case B is when True => True, when False => False, when others => Get (S, 1));
          function Get (S : Sequence; I : Big_Integer) return Boolean is
            (False) with Pre => False;
          function Lookalike (S : Sequence) return Boolean is
            (Length (S) > 0 and then Get (S, 1));
        """
        )
        for name in ("Caller", "P", "Q"):
            with self.subTest(name=name):
                self.export("model.ads:" + name, "unproved Get bounds")

        self.export("model.ads:Redundant", "Get in redundant case arm")
        self.export("model.ads:Lookalike", "unsupported aspect Pre")

    def test_reject_sequence_operations(self):
        for expr in [
            "Set (S, 1, True) = S",
            "Remove (S, 1) = S",
            "Add (S, 1, True) = S",
            "Equivalent_Sequences (S, S)",
            "Find (S, True) = 0",
        ]:
            with self.subTest(expr=expr):
                self.sequence_model(
                    f"""
                  package Bits is new SPARK.Containers.Functional.Infinite_Sequences (Boolean);
                  use Bits;
                  function F (S : Sequence) return Boolean is ({expr});
                """
                )
                self.export("model.ads:F", "unsupported sequence operation")

    def test_reject_sequence_comparators(self):
        for op, actuals, error in [
            ('"="', "Boolean", "structural element equality"),
            ("Equal", 'Boolean, "=" => Equal', "default sequence comparisons"),
            ("Equal", "Boolean, Equivalent_Elements => Equal", "default sequence comparisons"),
        ]:
            with self.subTest(actuals=actuals):
                self.sequence_model(
                    f"""
                  function {op} (X, Y : Boolean) return Boolean is (True);
                  package Bits is new SPARK.Containers.Functional.Infinite_Sequences ({actuals});
                  function F return Bits.Sequence is (Bits.Empty_Sequence);
                """
                )
                self.export("model.ads:F", error)

    def test_counters(self):
        self.export("counters.ads:Lemma_Wrap", module="Counters")
        self.check_example(("counters.ads", "Counters.lean"), "CountersProof", "lemma_wrap")

    def test_modular_arithmetic(self):
        self.model(
            """
          type Word is mod 16#10#;
          type Results is record
             Sum, Difference, Product, Negated, Both, Either, Exclusive, Inverted : Word;
          end record;
          function F (X, Y : Word) return Results is
            ((X + Y, X - Y, X * Y, -X, X and Y, X or Y, X xor (+Y), not X));
        """
        )
        self.export("model.ads:F")
        self.proof(
            """
          open Ada.Model
          example : F 3 14 = ⟨1, 5, 10, 13, 2, 15, 13, 12⟩ := by decide
          example : F 8 4 = ⟨12, 4, 0, 8, 0, 12, 12, 7⟩ := by decide
        """
        )

    def test_unsigned_order(self):
        self.model(
            """
          type Word is mod (2 ** 8);
          function High (X : Word) return Boolean is
            (127 < X and X >= 128 and X > 0 and X <= 16#FF#);
          procedure Lemma (X : Word) with Ghost, Global => null,
            Pre => X >= 128, Post => (High (X) and then X < 1 + X) or else X = 255;
        """
        )
        self.export("model.ads:Lemma")
        self.proof(
            """import Std.Tactic.BVDecide
          open Ada.Model
          example : High 127 = false := by decide
          example : High 128 = true := by decide
          example : High 255 = true := by decide
          example : Lemma := by
            intro x h
            unfold High
            bv_decide
        """
        )

    def test_modular_elements(self):
        self.sequence_model(
            """
          type Word is mod 2 ** 64;
          package Words is new SPARK.Containers.Functional.Infinite_Sequences (Word);
          function Save (S : Words.Sequence; X : Word) return Words.Sequence is
            (Words.Add (S, X + Word'(1)));
        """
        )
        self.export("model.ads:Save")
        self.proof(
            """
          example : Ada.Model.Save [7] 0xffffffffffffffff = [7, 0] := by decide
        """
        )

    def test_reject_modular_operations(self):
        for expr, error in [
            ("X / Y", "unsupported modular operation"),
            ("X mod Y", "unsupported modular operation"),
            ("if True then X else X rem 1", "unsupported modular operation"),
            ("X ** 2", "unsupported modular operation"),
            ("X + 256", "modular literal out of range"),
            ("Word (Y)", "unsupported reference"),
            ("Small'(Y)", "expected Standard.Boolean"),
        ]:
            with self.subTest(expr=expr):
                self.model(
                    f"""
                  type Word is mod 256;
                  subtype Small is Word range 0 .. 5;
                  function F (X, Y : Word) return Word is ({expr});
                """
                )
                self.export("model.ads:F", error)
        self.model(
            """
          type Word is mod 256;
          function "+" (X, Y : Word) return Word is (X);
          function F (X, Y : Word) return Word is (X + Y);
        """
        )
        self.export("model.ads:F", "overloaded operator")

    def test_reject_moduli(self):
        for modulus in ("10", "3 ** 2", "2 ** 0", "512 / 2"):
            with self.subTest(modulus=modulus):
                self.model(
                    f"type Word is mod {modulus}; function F (X : Word) return Word is (X);"
                )
                self.export("model.ads:F", "expected a power-of-two modulus")

    def test_recursion(self):
        self.export(["recursion.ads:Any_Set", "recursion.ads:Remaining"], module="Recursion")
        self.check_example(
            ("recursion.ads", "Recursion.lean"), "RecursionProof", "any_set_prefix"
        )

    def test_recursive_dependency(self):
        # The variant belongs to the spec. Its formal and the completion's
        # formal have different declaration identities and spelling.
        self.big_model(
            """
          function Count (N : Big_Integer) return Big_Integer
            with Subprogram_Variant => (Decreases => Max (N, 0));
          procedure Lemma (N : Big_Integer) with Ghost, Global => null,
            Post => Count (N) >= 0;
        """
        )
        (self.work / "model.adb").write_text(
            """
          package body Model with SPARK_Mode is
            function Count (n : Big_Integer) return Big_Integer is
              (if n <= 0 then Big_Integer'(0) else 1 + Count (n - 1));
            procedure Lemma (N : Big_Integer) is null;
          end Model;
        """
        )
        code = self.export(["model.ads:Lemma", "model.adb:Count"])
        self.assertEqual(code.count("def Ada.Model.Count "), 1)
        self.assertIn("termination_by sparkRank (max n'", code)
        self.proof(
            """
          #guard Ada.Model.Count 4 == 4
          #guard Ada.Model.Count (-3) == 0
        """
        )

    def test_recursive_expressions(self):
        self.big_model(
            """
          function Cursor (I, Last : Big_Integer) return Big_Integer is
            (if I >= Last then I else Cursor (I + 1, Last))
            with Subprogram_Variant => (Decreases => Max (Last - I, 0));
          function Fib (N : Big_Integer) return Big_Integer is
            (if N <= 1 then N else Fib (N - 1) + Fib (N - 2))
            with Subprogram_Variant => (Decreases => Max (N, 0));
        """
        )
        code = self.export(["model.ads:Cursor", "model.ads:Fib"])
        self.assertEqual(code.count("private abbrev sparkRank"), 1)
        self.proof(
            """
          #guard Ada.Model.Cursor (-2) 2 == 2
          #guard Ada.Model.Fib 7 == 13
        """
        )

    def test_discrete_variants(self):
        self.model(
            """
          type Word is mod 2 ** 32;
          function Down (X : Word) return Boolean is (X = 0 or else Down (X - 1))
            with Subprogram_Variant => (Decreases => X);
          function Up (X : Word) return Boolean is
            (if X < 5 then Up (X + 1) else X = 5)
            with Subprogram_Variant => (Increases => X);
          type State is (Zulu, Alpha, Ended);
          function Forward (S : State) return Boolean is
            (case S is when Zulu => Forward (Alpha), when Alpha => Forward (Ended),
             when Ended => True)
            with Subprogram_Variant => (Increases => S);
          function Backward (S : State) return Boolean is
            (case S is when Zulu => True, when Alpha => Backward (Zulu),
             when Ended => Backward (Alpha))
            with Subprogram_Variant => (Decreases => S);
          function Onward (B : Boolean) return Boolean is (B or else Onward (True))
            with Subprogram_Variant => (Increases => B);
          function Offward (B : Boolean) return Boolean is (B and then Offward (False))
            with Subprogram_Variant => (Decreases => B);
        """
        )
        names = ("Down", "Up", "Forward", "Backward", "Onward", "Offward")
        code = self.export(["model.ads:" + name for name in names])
        self.assertNotIn("sparkRank", code)
        self.assertNotIn("sparkGet", code)
        self.assertIn("termination_by 2^32 - 1 - X'.toNat", code)
        self.assertIn("| .Zulu' => 0 | .Alpha' => 1 | .Ended' => 2", code)
        self.proof(
            """
          open Ada.Model
          #guard Down 4 && Up 2 && !Up 6
          #guard Forward .Zulu' && Backward .Ended'
          #guard Onward false && !Offward true
        """
        )

    def test_sequence_variant(self):
        self.bits_model(
            """
          function Clear (S : Sequence) return Sequence is
            (if Length (S) = 0 then S else Clear (Empty_Sequence))
            with Subprogram_Variant => (Decreases => Length (S));
        """
        )
        self.export("model.ads:Clear")
        self.proof("#guard Ada.Model.Clear [true, false] == []\n")

    def test_reject_big_variants(self):
        for variant, error in [
            ("Decreases => N", "unproved variant nonnegativity"),
            ("Increases => N", "Big_Integer variant must decrease"),
            ("Decreases => Max (N, 0), Decreases => Max (N, 0)", "single numeric"),
            ("Decreases => Max (N, 0) / 2", "unsupported"),
            ("Decreases => Max (N + 1, 2)", "unproved recursive decrease"),
        ]:
            with self.subTest(variant=variant):
                self.big_model(
                    f"""
                  function F (N : Big_Integer) return Boolean is (N <= 0 or else F (N - 1))
                    with Subprogram_Variant => ({variant});
                """
                )
                self.export(["recursion.ads:Remaining", "model.ads:F"], error)

    def test_reject_recursive_calls(self):
        for expr, variant in [
            ("F (N - 1)", "Decreases"),
            ("F (N + 1)", "Increases"),
            ("N = 0 or else F (N + 1)", "Increases"),
            ("N = 0 or F (N - 1)", "Decreases"),
            ("N /= 0 and F (N - 1)", "Decreases"),
            ("if N = 0 then True else F (N + 1)", "Decreases"),
            ("(declare X : constant Boolean := F (N - 1); begin True)", "Decreases"),
        ]:
            with self.subTest(expr=expr):
                self.model(
                    f"""
                  type Byte is mod 256;
                  function F (N : Byte) return Boolean is ({expr})
                    with Subprogram_Variant => ({variant} => N);
                """
                )
                self.export("model.ads:F", "unproved recursive decrease")

    def test_reject_recursive_dependencies(self):
        for declarations, message in [
            ("function F (B : Boolean) return Boolean is (F (not B));", "recursive dependency"),
            (
                """
              function F (B : Boolean) return Boolean is (B)
                with Subprogram_Variant => (Increases => B);
             """,
                "variant without recursive call",
            ),
            (
                """
              function F (B : Boolean) return Boolean is (B or else F (True))
                with Subprogram_Variant => (Increases => F (B));
             """,
                "recursive dependency",
            ),
            (
                """
              function F (B : Boolean) return Boolean is (B or else F (True))
                with Pre => B, Subprogram_Variant => (Increases => B);
             """,
                "unsupported aspect Pre",
            ),
            (
                """
              function F (B : Boolean) return Boolean is (B or else F (True))
                with Subprogram_Variant => (Structural => B);
             """,
                "expected Decreases or Increases",
            ),
        ]:
            with self.subTest(declarations=declarations):
                self.model(declarations)
                self.export("model.ads:F", message)

    def test_reject_mutual_recursion(self):
        self.model(
            """
          function F (B : Boolean) return Boolean with
            Subprogram_Variant => (Increases => B);
          function G (B : Boolean) return Boolean with
            Subprogram_Variant => (Increases => B);
        """
        )
        (self.work / "model.adb").write_text(
            """
          package body Model with SPARK_Mode is
             function F (B : Boolean) return Boolean is (B or else G (True));
             function G (B : Boolean) return Boolean is (B or else F (True));
          end Model;
        """
        )
        error = self.export("model.ads:F", "recursive dependency")
        self.assertIn("F -> G -> F", error)

    def test_dependency_path_even_in_dead_branch(self):
        self.model(
            """
          function Risky return Boolean is (True) with Pre => False;
          function Middle return Boolean is (if True then False else Risky);
          function F return Boolean is (Middle);
        """
        )
        diagnostic = self.export("model.ads:F", "F -> Middle -> Risky")
        self.assertIn("model.ads:3:", diagnostic)
        self.assertIn("unsupported aspect Pre", diagnostic)

    def test_reject_non_total_lemma_premise(self):
        self.model(
            """
          function Risky return Boolean is (False) with Pre => False;
          procedure Lemma with Ghost, Global => null, Pre => Risky, Post => True;
        """
        )
        error = self.export("model.ads:Lemma", "Lemma -> Risky")
        self.assertIn("unsupported aspect Pre", error)

    def test_reject_imperative_and_non_spark_completions(self):
        self.model("function F return Boolean;")
        for completion, error in [
            ("is begin return True; end F;", "expected an expression function"),
            ("is (True) with SPARK_Mode => Off;", "SPARK_Mode On required"),
            ("is (True) with Post => True;", "unsupported aspect Post"),
        ]:
            with self.subTest(completion=completion):
                (self.work / "model.adb").write_text(
                    f"""
                    package body Model with SPARK_Mode is
                       function F return Boolean {completion}
                    end Model;
                """
                )
                self.export("model.ads:F", error)

    def test_reject_functions(self):
        for decls, error in [
            ("function F return Integer is (1);", "Standard.Boolean"),
            (
                "subtype B is Boolean range False .. False; function F (X : B) return Boolean is (X);",
                "Standard.Boolean",
            ),
            ("function F (X : String) return Boolean is (True);", "Standard.Boolean"),
            ("function F return Boolean is (F);", "recursive dependency"),
            ("function F return Boolean is (raise Constraint_Error);", "RaiseExpr"),
            (
                "function F return Boolean is (True) with Post => True;",
                "unsupported aspect Post",
            ),
            (
                "function F return Boolean is (True); pragma Precondition (False);",
                "unsupported pragma",
            ),
            ("function F return Boolean is (True); pragma Post (False);", "unsupported pragma"),
            ("function F return Boolean with Import;", "unsupported aspect Import"),
            ("function F return Boolean;", "expected an expression function"),
            ("function F (X : Boolean := False) return Boolean is (X);", "without defaults"),
            ("V : Boolean := True; function F return Boolean is (V);", "initialized constant"),
            (
                'function "=" (X, Y : Boolean) return Boolean is (True); function F (X, Y : Boolean) return Boolean is (X /= Y);',
                "overloaded operator",
            ),
            (
                "function F return Boolean is (True); function F (X : Boolean) return Boolean is (X);",
                "ambiguous",
            ),
            ("function F return Boolean is (Missing);", "resolution"),
        ]:
            with self.subTest(decls=decls):
                self.model(decls)
                self.export("model.ads:F", error)

    def test_shadowed_literal(self):
        self.model(
            """
          True : constant Boolean := False;
          procedure Lemma with Ghost => True, Global => null, Post => Standard.True;
        """
        )
        self.export("model.ads:Lemma", "expected Ghost")

    def test_reject_lemmas(self):
        for spec, error in [
            ("with Global => null, Post => True", "requires Ghost"),
            ("with Ghost => False, Global => null, Post => True", "expected Ghost"),
            ("with Ghost, Post => True", "requires Global"),
            ("with Ghost, Global => X, Post => True", "Global => null"),
            ("with Ghost, Global => null", "requires Post"),
            (
                "with Ghost, Global => null, Post => True; pragma Postcondition (False)",
                "unsupported pragma",
            ),
            ("(X : out Boolean) with Ghost, Global => null, Post => X", "plain in"),
            ("(X : in out Boolean) with Ghost, Global => null, Post => X", "plain in"),
            ("(X : Integer) with Ghost, Global => null, Post => True", "Standard.Boolean"),
        ]:
            with self.subTest(spec=spec):
                self.model(f"procedure Lemma {spec};")
                self.export("model.ads:Lemma", error)

    def test_spark_legality(self):
        for mode in ("", "with SPARK_Mode => Off"):
            self.model("function F return Boolean is (True);", mode)
            self.export("model.ads:F", "SPARK_Mode On required")
        self.model(
            """
          function Secret return Boolean is (True) with Ghost;
          function F return Boolean is (Secret);
        """
        )
        self.export("model.ads:F", "GNATprove SPARK legality check failed")


if __name__ == "__main__":
    unittest.main(verbosity=2)
