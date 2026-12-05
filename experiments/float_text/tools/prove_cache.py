"""Install and replay the Coq proofs of the generated Ada round-trip obligations."""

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


# The marker locates the postcondition in Ada. The suffix identifies its
# editable Why3 file. Some VCs have no suffix after the subprogram name.
checks = [
    ("float_text-powers.ads", "Stored_Numerator (Lookup (Q)) =",
     "powers__check_entry", "cache_entry", "__call_Oeq"),
    ("float_text-scaling.adb", "Numerator (Split (Packed (V))) =",
     "scaling__check_compression", "compression", "__call_Oeq"),
    ("float_text-scale_proof.adb", "Cache_Math.Words.To_Big_Integer (Code) =",
     "scale_proof__word_theorem", "all_words", "__call_Oeq"),
    ("float_text-format_proof.ads", "Post => Window_Errors",
     "format_proof__check_window", "window", "__cmp"),
    ("float_text-unrounded.adb", "Post => Recovered",
     "unrounded__grid_recovery", "recovery", ""),
]
locations = []
for source, marker, entity, script, suffix in checks:
    lines = (root / "src" / source).read_text().splitlines()
    (line,) = [i for i, text in enumerate(lines, 1) if marker in text]
    expression = marker.removeprefix("Post => ")
    column = lines[line - 1].index(expression) + 1
    unit = Path(source).with_suffix(".adb").name
    focus = f"--limit-line={source}:{line}:{column}:VC_POSTCONDITION"
    focused = ["--prover=coq", focus, "--checks-as-errors=off"]
    vc = root / "proof/Coq" / f"Ada___float_text__{entity}__pragargs{suffix}.v"
    # Refresh Why3's declarations before filling the editable section. A new
    # script and other obligations in the same source line may still be open.
    run([unit], *focused)
    # A cached success can leave yesterday's generated declarations on disk.
    # Replay requests the current VC before extracting its local names.
    run([unit], *focused, "--replay")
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
         "float_text-scaling.adb", "float_text-scale_proof.adb", "float_text-format_proof.adb", "float_text-unrounded.adb"]
run(units, "--level=2", f"--timeout={args.timeout}", "--prover=cvc5,z3,altergo")
run(units, "--replay")
if not all(receipt(source, line) for source, line in locations):
    raise SystemExit("Replay did not retain all manual postconditions")
