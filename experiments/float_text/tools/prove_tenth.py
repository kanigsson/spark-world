"""Check the tenth cache row using the GNATprove Coq driver."""

import argparse
import json
import os
from pathlib import Path
import subprocess

parser = argparse.ArgumentParser(description=__doc__)
parser.add_argument("--gnatprove", required=True)
parser.add_argument("--jobs", type=int, required=True)
parser.add_argument("--timeout", type=int, required=True)
args = parser.parse_args()

root = Path(__file__).resolve().parents[1]
src = root / "coq"
obj = root / "obj/coq_row"
modules = obj / "modules"
modules.mkdir(parents=True, exist_ok=True)
env = os.environ.copy()
env["COQPATH"] = os.pathsep.join(filter(None, [str(modules), env.get("COQPATH")]))

for name in ["FloorSum", "TenthRow"]:
    subprocess.run(
        ["coqc", "-Q", ".", "", "-o", f"{name}.vo", src / f"{name}.v"],
        cwd=modules, env=env, check=True,
    )


def prove(*options, units=("float_text-tenth.adb",)):
    subprocess.run(
        [args.gnatprove, "-P", "coq_row.gpr", "-u", *units,
         f"-j{args.jobs}", "--counterexamples=off", "--report=provers", *options],
        cwd=root, env=env, check=True,
    )

# Why3 locates a postcondition on its expression. Restrict Coq to that VC.
body = "float_text-tenth.adb"
(line,) = [i for i, text in enumerate((src / body).read_text().splitlines(), 1)
           if text.strip() == "(declare"]
focus = ["--prover=coq", f"--limit-line={body}:{line}"]
vc = root / "proof/coq_row/Coq/Ada___float_text__tenth__word_theorem__pragargs.v"
if not vc.exists():
    # First request creates the editable Why3 file with an empty proof.
    # The following runs require every selected obligation to be proved.
    prove(*focus, "--checks-as-errors=off")

header, delimiter, old_proof = vc.read_text().rpartition("\nProof.\n")
if not delimiter or "Theorem def'vc :" not in header or not old_proof.rstrip().endswith("Qed."):
    raise SystemExit(f"Unrecognized Why3 proof file: {vc}")
proof = (src / "word_theorem.proof").read_text() + "Qed.\n"
if proof != old_proof:
    vc.write_text(header + delimiter + proof)

prove(*focus)
# Include the bodies providing Lookup, Cached and Scale in this receipt.
units = ("float_text-powers.adb", "float_text-scaling.adb", body)
prove("--level=2", f"--timeout={args.timeout}", "--prover=cvc5,z3,altergo", units=units)
prove("--replay", units=units)

# Empty line selections can succeed. Require Coq credit on the actual post.
results = json.loads((obj / "gnatprove/float_text-tenth.spark").read_text())
if not any(v["rule"] == "VC_POSTCONDITION" and v["file"] == body and v["line"] == line
           and v.get("stats", {}).get("Coq", {}).get("count") == 1
           for v in results["proof"]):
    raise SystemExit("Missing Coq result for Word_Theorem's postcondition")
