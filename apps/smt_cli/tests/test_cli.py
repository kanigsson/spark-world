"""Small SMT-LIB sessions, including state changes and malformed commands."""
from pathlib import Path
import re
import subprocess
import sys
import tempfile

ROOT = Path(__file__).resolve().parents[3]
sys.path.insert(0, str(ROOT / "tools"))
import clitest

CLI = clitest.binary("SMT_BIN", ROOT / "apps/smt_cli/bin/spark-smt")
checks = clitest.Checks()


def run(script, *args, error=False):
    p = subprocess.run([CLI, *args], input=script, text=True, capture_output=True, timeout=10)
    if error:
        checks.ok(p.returncode == 1 and "spark-smt: line" in p.stderr
                  and "unsat" not in p.stdout, (script, p))
    else:
        checks.ok(p.returncode == 0 and not p.stderr, (script, p))
    return p.stdout.strip()


IDL = "(set-logic QF_IDL)"
UF = "(set-logic QF_UF)(declare-sort U 0)"


def sessions():
    checks.ok(run(IDL + """
; Read multiple commands on the same line and nested scopes.
(push 2) (declare-fun |x| () Int)
(declare-const |y z| Int)
(assert (= (- x |y z|) 1))
(assert (= |y z| (- 5)))
(check-sat)
(get-value (x |y z| (+ x 2) (- x |y z|)))
(push 1) (assert (< x |y z|)) (check-sat)
(pop 1) (check-sat)
(pop 1) (declare-const x Bool) (assert x) (check-sat)
(pop 1) (declare-const x Int) (check-sat)
(exit) (unknown)
""") == "sat\n((x (- 4)) (|y z| (- 5)) ((+ x 2) (- 2)) ((- x |y z|) 1))"
          "\nunsat\nsat\nsat\nsat")
    checks.ok(run(IDL + """
(declare-const x Int) (assert (< 2 x 4))
(assert (let ((x 2) (y x)) (distinct x y)))
(check-sat) (get-model)
""") == "sat\n(\n  (define-fun x () Int 3)\n)")
    checks.ok(run(IDL + """
(declare-const b Bool)
(assert (=> b false b))
(assert (xor b true false))
(assert (= (ite b 3 2) 2))
(check-sat) (get-value (b (not b)))
""") == "sat\n((b false) ((not b) true))")
    checks.ok(run(IDL + """
(declare-const x Int)
(assert (<= x (- 2147483648))) (assert (> x (- 2147483648)))
(check-sat)""") == "unsat")
    checks.ok(run(UF + """
(declare-const a U) (declare-const b U)
(declare-fun f (U U) U)
(assert (= a b))
(assert (distinct (f a b) (f b a)))
(check-sat)""") == "unsat")
    checks.ok(run(UF + """
(declare-const x U)
(declare-fun p (U) Bool)
(declare-fun f (Bool) U)
(assert (p x)) (assert (= x (f true)))
(check-sat)
(get-value ((p x) (= x (f (p x))) (= (f false) (f (not (p x))))))
""") == "sat\n(((p x) true) ((= x (f (p x))) true)"
          " ((= (f false) (f (not (p x)))) true))")
    model = run(UF + """
(declare-const x U) (declare-fun f (U) U)
(assert (distinct x (f x)))
(check-sat) (get-value (x (f x))) (get-model)""")
    labels = re.findall(r"\(as @v\d+ U\)", model.splitlines()[1])
    checks.ok(len(set(labels)) == 2 and f"(define-fun x () U {labels[0]})" in model
              and f"(ite (= p1 {labels[0]}) {labels[1]} " in model, model)


def protocol():
    with tempfile.TemporaryDirectory() as tmp:
        path = Path(tmp) / "test session.smt2"
        run("", path, error=True)
        path.write_text('(set-info :source |line\nline|) (set-option :print-success true)\n'
                        + IDL + '(check-sat)')
        checks.ok(run("", path) == "success\nsuccess\nsat")
    checks.ok(run(IDL + "(check-sat)", "-") == "sat")
    checks.ok(run(IDL + "(declare-const x Int)(assert (> x 0))(assert (< x 1))(check-sat)",
                  "--lazy", "-") == "unsat")
    checks.ok("usage:" in run("", "--help"))
    for script in [
        ")", "()", "(check-sat)", "(set-logic ALL)", IDL + UF,
        IDL + "(assert (= 9223372036854775808 0))",
        IDL + "(push -1)", IDL + "(pop 1)", IDL + "(assert true",
        IDL + "(assert |unfinished)", IDL + "(assert 3)",
        IDL + "(declare-const x Int)(declare-const |x| Int)",
        IDL + "(push 1)(declare-const x Bool)(pop 1)(assert x)",
        IDL + "(declare-const x Int)(assert (<= x 2147483648))",
        IDL + "(declare-const x Int)(assert (<= (+ x x) 2))",
        IDL + "(assert (forall ((x Int)) true))", IDL + "(assert (= 0 false))",
        IDL + "(assert (let ((x true) (x false)) x))", IDL + "(assert (ite true 0 false))",
        IDL + "(get-model)", IDL + "(check-sat)(assert true)(get-model)",
        IDL + "(set-option :produce-models false)(check-sat)(get-value (true))",
        UF + "(declare-const x Int)", UF + "(declare-sort S 1)",
        UF + "(declare-const x U)(declare-fun f (U) U)(assert (= (f false) x))",
        UF + "(declare-sort V 0)(declare-const x U)(declare-const y V)(assert (= x y))",
        UF + "(declare-fun p (U U) Bool)(declare-const x U)(assert (p x))",
    ]:
        run(script, error=True)


if __name__ == "__main__":
    sessions()
    protocol()
    checks.passed("SMT-LIB CLI checks")
