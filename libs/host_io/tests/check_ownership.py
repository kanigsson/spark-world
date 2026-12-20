"""Require each intentional ownership violation to be diagnosed."""
from pathlib import Path
import re
import subprocess
import sys

expected = {}
for number, line in enumerate(Path("tests/ownership/misuse.adb").read_text().splitlines(), 1):
    if "-- EXPECT " in line:
        expected[number] = line.split("-- EXPECT ")[1]

run = subprocess.run(
    [*sys.argv[1:], "-P", "tests/ownership.gpr", "--subdirs=host-bad",
     "-u", "misuse.adb", "--prover=cvc5", "--steps=500", "--counterexamples=off",
     "--checks-as-errors=on", "--output=oneline"],
    stdout=subprocess.PIPE, stderr=subprocess.STDOUT, text=True,
)
errors = re.findall(r"^misuse.adb:(\d+):\d+: (?:low|medium|high): (.*)$", run.stdout, re.M)
if (run.returncode != 1 or not expected or len(errors) != len(expected)
        or {int(n) for n, _ in errors} != expected.keys()
        or any(expected[int(n)] not in text for n, text in errors)
        or "unproved check messages considered as errors" not in run.stdout):
    sys.exit(run.stdout)
print(f"Confirmed {len(errors)} expected ownership diagnostics")
