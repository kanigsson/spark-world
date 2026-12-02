"""Require GNATprove to reject missing releases and a live observer at release."""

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
     "-u", source.name, "--no-subprojects", "-XSPARKLIB_EXTERNALLY_BUILT=true", "--mode=all",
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

observer = here / "destroy_while_observed.adb"
lines = observer.read_text().splitlines()
observed = next(i for i, line in enumerate(lines, 1) if "Constant_Reference (" in line)
destroy = next(i for i, line in enumerate(lines, 1) if "Owned.Destroy (" in line)
result = subprocess.run(
    [*sys.argv[1:], "-P", str(here / "reclamation.gpr"), "-u", observer.name,
     "--no-subprojects", "-XSPARKLIB_EXTERNALLY_BUILT=true", "--mode=flow",
     "--output=oneline"],
    stdout=subprocess.PIPE, stderr=subprocess.STDOUT, text=True,
)
if result.returncode != 1 or not re.search(
    rf"^destroy_while_observed.adb:{destroy}:\d+: error: object was observed at line {observed}$",
    result.stdout, re.M,
):
    sys.exit(result.stdout or "Expected rejection of Destroy with a live observer")
print("GNATprove rejected Destroy with a live observer")
