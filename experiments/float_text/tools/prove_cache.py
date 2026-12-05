"""Install and replay the manual parts of the actual Ada cache proof."""

import argparse
import json
import os
from pathlib import Path
import subprocess

from cache_entry_proof import proof_body

parser = argparse.ArgumentParser(description=__doc__)
parser.add_argument("gnatprove")
parser.add_argument("jobs")
parser.add_argument("timeout")
args = parser.parse_args()
root = Path(__file__).resolve().parents[1]
obj = root / "obj/lib/gnatprove"
env = os.environ.copy()
env["COQPATH"] = os.pathsep.join(filter(None, [str(root / "obj/coq"), env.get("COQPATH")]))


def run(units, *options):
    subprocess.run([args.gnatprove, "-P", "float_text.gpr", "-u", *units,
                    f"-j{args.jobs}", "--report=provers", "--counterexamples=off", *options],
                   cwd=root, env=env, check=True)


def receipt(source, line):
    results = json.loads((obj / Path(source).with_suffix(".spark")).read_text())
    return any(v["rule"] == "VC_POSTCONDITION" and v["file"] == source
               and v["line"] == line and v.get("stats", {}).get("Coq", {}).get("count") == 1
               for v in results["proof"])


checks = [
    ("float_text-powers.ads", "Stored_Numerator (Lookup (Q)) =", "float_text__powers__check_entry", "cache_entry", "call_Oeq"),
    ("float_text-scaling.adb", "Numerator (Split (Packed (V))) =", "float_text__scaling__check_compression", "compression", "call_Oeq"),
    ("float_text-scale_proof.adb", "Cache_Math.Words.To_Big_Integer (Code) =", "float_text__scale_proof__word_theorem", "all_words", "call_Oeq"),
    ("float_text-format_proof.ads", "Window_Errors (M, Lo, Hi, U, Q, Skew) <", "float_text__format_proof__check_window", "window", "cmp"),
]
locations = []
for source, marker, entity, script, suffix in checks:
    ((line, column),) = [(i, text.index(marker) + 1) for i, text in enumerate((root / "src" / source).read_text().splitlines(), 1)
               if marker in text and "Pre =>" not in text and "Pre  =>" not in text]
    unit = Path(source).with_suffix(".adb").name
    focused = ["--prover=coq", f"--limit-line={source}:{line}:{column}:VC_POSTCONDITION", "--checks-as-errors=off"]
    vc = root / "proof/Coq" / f"Ada___{entity}__pragargs__{suffix}.v"
    # Refresh Why3's declarations before filling the editable section. A new
    # script and other obligations in the same source line may still be open.
    run([unit], *focused)
    text = vc.read_text()
    header, delimiter, old = text.rpartition("\nProof.\n")
    if not delimiter or "Theorem def'vc :" not in header or not old.rstrip().endswith("Qed."):
        raise SystemExit(f"Unrecognized Why3 proof file: {vc}")
    new = proof_body(header, script) + "Qed.\n"
    if old != new:
        vc.write_text(header + delimiter + new)
    run([unit], *focused)
    if not receipt(source, line):
        raise SystemExit(f"Coq did not discharge {source}:{line}")
    locations.append((source, line))

units = ["float_text-powers.adb", "float_text-cache_math.ads",
         "float_text-scaling.adb", "float_text-scale_proof.adb", "float_text-format_proof.adb"]
run(units, "--level=2", f"--timeout={args.timeout}", "--prover=cvc5,z3,altergo")
run(units, "--replay")
if not all(receipt(source, line) for source, line in locations):
    raise SystemExit("Replay did not retain all manual postconditions")
