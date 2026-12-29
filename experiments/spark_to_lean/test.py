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

    def export(self, selector, error=None):
        result = self.run_tool(
            sys.executable,
            "-B",
            HERE / "translate.py",
            "-P",
            "demo.gpr",
            selector,
            success=error is None,
        )
        if error:
            self.assertEqual(result.stdout, "")
            self.assertNotIn("Traceback", result.stderr)
            self.assertIn(error, result.stderr)
            return result.stderr
        (self.work / "Generated.lean").write_text(result.stdout)
        self.run_tool(LEAN, "-DwarningAsError=true", "-o", "Generated.olean", "Generated.lean")
        return result.stdout

    def model(self, declarations, mode="with SPARK_Mode"):
        (self.work / "model.ads").write_text(
            f"package Model {mode} is\n{declarations}\nend Model;\n"
        )

    def proof(self, source):
        (self.work / "Check.lean").write_text("import Generated\n" + source)
        self.run_tool(LEAN, "-DwarningAsError=true", "Check.lean")

    def test_example(self):
        generated = self.export("switches.ads:lemma_open")
        self.assertEqual(generated.count("def "), 3)
        self.assertNotIn("Unrelated", generated)
        guide = (HERE / "guide.html").read_text()
        for name in ("switches.ads", "gates.ads", "Generated.lean", "Proof.lean"):
            snippet = (self.work / name).read_text().rstrip()
            self.assertIn(escape(snippet, quote=False) + "</pre>", guide, name)
        result = self.run_tool(LEAN, "-DwarningAsError=true", "Proof.lean")
        self.assertNotIn("sorryAx", result.stdout)
        self.assertIn("lemma_open", result.stdout)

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
        self.assertEqual(code.count("def Ada.Model.Mix "), 1)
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
        self.assertEqual(code.count("def Ada.Model.F "), 1)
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
        self.export("model.ads:Lemma")
        self.proof("example : Ada.Model.Lemma := by trivial\n")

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
                "type Boolean is (False, True); function F return Boolean is (True);",
                "Standard.Boolean",
            ),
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
            ("V : Boolean := True; function F return Boolean is (V);", "Boolean constant"),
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
