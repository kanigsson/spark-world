"""Common SMT-LIB command lines for differential tests and timings."""
import os
from pathlib import Path
import subprocess
import sys
from time import perf_counter

ROOT = Path(__file__).resolve().parents[1]
sys.path.insert(0, str(ROOT.parents[1] / "tools"))
import clitest

SOLVERS = {
    "spark-smt": [clitest.binary("SMT_BIN", ROOT / "bin/spark-smt")],
    "spark-lazy": [clitest.binary("SMT_BIN", ROOT / "bin/spark-smt"), "--lazy"],
    "z3": [os.getenv("Z3", "z3"), "-in", "-smt2"],
    "cvc5": [os.getenv("CVC5", "cvc5"), "--lang=smt2"],
}


def run(name, script, expected, timeout=5):
    start = perf_counter()
    p = subprocess.run(SOLVERS[name], input=script, text=True,
                       capture_output=True, timeout=timeout)
    elapsed = (perf_counter() - start) * 1000
    answer, _, values = p.stdout.strip().partition("\n")
    if p.returncode or answer != expected or (values and "(get-value" not in script):
        raise ValueError(f"{name} expected {expected}, got {p.stdout!r} {p.stderr!r}\n{script}")
    return elapsed, values
