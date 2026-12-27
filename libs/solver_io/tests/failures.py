"""Faulty producers must never answer on behalf of the checker."""
import os
from pathlib import Path
import subprocess
import sys
from tempfile import TemporaryDirectory

ROOT = Path(__file__).resolve().parents[3]
sys.path.insert(0, str(ROOT / "tools"))
import clitest

checks = clitest.Checks()
mode = "contracts" if "--contracts" in sys.argv else ""
sat = ROOT / "apps/sat_cli/bin" / mode / "spark-sat"
smt = ROOT / "apps/smt_cli/bin" / mode / "spark-smt"
bmc = ROOT / "apps/spark_bmc/bin" / mode / "spark-bmc"

with TemporaryDirectory() as tmp:
    fake = Path(tmp) / "producer"
    fake.write_text("""#!/bin/sh
echo 's UNSATISFIABLE'
printf '%s\\n' "$REPLY" > "$1"
case "$FAULT" in
  crash) exit 1 ;;
  timeout) sleep 5 ;;
  missing) unlink "$1" ;;
esac
""")
    fake.chmod(0o700)

    def check(binary, data, reply, expected, code=0, fault=""):
        env = dict(os.environ, SPARK_PROVER=str(fake), REPLY=reply, FAULT=fault,
                   SPARK_PROVER_TIMEOUT="0.1" if fault == "timeout" else "3")
        args = ["2"] if binary == bmc else []
        p = subprocess.run([binary, "--external", *args], text=True, input=data,
                           cwd=tmp, env=env, capture_output=True, timeout=4)
        checks.ok((p.stdout.strip(), p.returncode) == (expected, code), p)
        checks.ok(set(Path(tmp).iterdir()) == {fake}, list(Path(tmp).iterdir()))

    unit = "p cnf 1 1\n1 0\n"
    contradiction = "p cnf 1 2\n1 0\n-1 0\n"
    proof = "20 0 0 0 1 2 0 1 2 2"
    check(sat, contradiction, proof, "s UNSATISFIABLE", 20)
    check(sat, unit, "10 1 0", "s SATISFIABLE\nv 1 0", 10)
    for fault in ("crash", "timeout", "missing"):
        check(sat, contradiction, proof, "s UNKNOWN", fault=fault)
    for bad in ("", "20", "10 -1 0", "10 1", "10 1 0 junk", "20 0 0 0 0 0",
                proof, "20 0 0 0 1 2 0 1 -2 2", "20 0 0 1 1 1 0 1 1 1",
                "20 0 0 0 1 1 0 2 1", "20 0 0 0 1 1 0 1 9999999999999999"):
        check(sat, unit, bad, "s UNKNOWN")
    # A valid propositional proof using a made-up theory premise.
    check(smt, "(set-logic QF_IDL)(check-sat)", "20 1 1 0 1 2 1 -1 0 1 2 2", "unknown")
    check(smt, "(set-logic QF_UF)(check-sat)(get-model)", "", "unknown", 1)
    check(bmc, "aag 0 0 0 1 0\n0\n", "", "unknown at 0", 1)

checks.passed("external producer checks")
