"""Check cleanup failures through the fault-injected Linux CLI."""
import json
import os
from pathlib import Path
import subprocess
import sys
import tempfile


def check(fault, reason, code, diagnostic=b"", wall=False):
    with tempfile.TemporaryDirectory() as directory:
        report = Path(directory) / "status"
        # Even if the group signal failed, the direct child must be stopped.
        command = ([sys.executable, "-c", "import time; time.sleep(3); print('survived')"]
                   if wall else ["sh", "-c", "exit 37"])
        p = subprocess.run(
            [sys.argv[1], "--status", report, "--wall", str(int(wall)), "--", *command],
            env=dict(os.environ, SLOTRUN_FAULT=fault), capture_output=True, timeout=5)
        last = json.loads(report.read_text().splitlines()[-1])
        assert p.returncode == code and not p.stdout, p
        assert diagnostic in p.stderr, p
        assert last["reason"] == reason, last
        assert last["code"] == (37 if reason == "exit" else 0), last


check("absent", "exit", 37)
check("setup", "error", 125, b"setting command group")
check("group", "error", 125, b"stopping command group")
check("leader", "error", 125, b"stopping command")
check("drain", "error", 125, b"waiting for command group")
check("group", "wall", 124, b"stopping command group", wall=True)
print("PASS: Linux cleanup failure reporting")
