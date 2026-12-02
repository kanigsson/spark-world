"""Require GNATprove to diagnose both intentionally leaked owners."""

from pathlib import Path
import re
import subprocess
import sys

here = Path(__file__).resolve().parent
source = here / "missing_destroy.adb"
expected = [
    line for line, text in enumerate(source.read_text().splitlines(), 1)
    if "--  Expect a leak" in text
]
result = subprocess.run(
    [*sys.argv[1:], "-P", str(here / "reclamation.gpr"),
     "--no-subprojects", "-XSPARKLIB_EXTERNALLY_BUILT=true", "--mode=all",
     "--output=oneline", "--timeout=3", "--checks-as-errors=on"],
    stdout=subprocess.PIPE, stderr=subprocess.STDOUT, text=True,
)
diagnostics = re.findall(
    r"^missing_destroy\.adb:(\d+):\d+: (?:low|medium|high): "
    r"resource or memory leak might occur at end of scope", result.stdout, re.M,
)
if (len(expected) != 2 or result.returncode != 1
        or sorted(map(int, diagnostics)) != expected
        or "2 checks remain." not in result.stdout):
    sys.exit(result.stdout or "Expected two end-of-scope leak diagnostics")
print("GNATprove detected both missing Destroy calls")
