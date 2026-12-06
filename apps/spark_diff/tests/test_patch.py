"""Independent patch producers and rejected inputs, including late failures."""
from pathlib import Path
import subprocess
import sys
import tempfile

sys.path.insert(0, str(Path(__file__).resolve().parents[3] / "tools"))
import clitest

binary = clitest.binary("PATCH_BIN", "bin/spark-patch")
checks = clitest.Checks()
header = b"--- original\tstamp\n+++ updated\tstamp\n"
marker = b"\\ No newline at end of file\n"

with tempfile.TemporaryDirectory(prefix="spark-patch-") as directory:
    root = Path(directory)
    old, target, patch = (root / name for name in ("old", "new", "change"))

    def apply(source, wire, expected):
        old.write_bytes(source)
        p = subprocess.run([binary, old, "-"], input=wire, capture_output=True)
        if expected is None:
            checks.ok(p.returncode == 1 and p.stdout == b"", (wire, p))
        else:
            checks.ok(p.returncode == 0 and p.stdout == expected, (wire, p))
        checks.ok(old.read_bytes() == source, "modified source")

    for source, result in [
        (b"", b"x"), (b"\x80\r\n", b""), (b"repeat\n" * 25, b"repeat\n" * 17 + b"tail"),
        (b"a\nb\nc\nd\ne\nf\n", b"x\nb\nc\nd\ne\ny\n"),
        (b"tail", b"tail\n"), (b"tail\n", b"tail"),
    ]:
        old.write_bytes(source)
        target.write_bytes(result)
        for context in (0, 1, 3):
            g = subprocess.run(["diff", "-U", str(context), old, target], capture_output=True)
            checks.ok(g.returncode == 1, g)
            apply(source, g.stdout, result)

    apply(b"a\nb\n", header + b"@@ -2 +2 @@ section\n-b\n+B\n", b"a\nB\n")
    apply(b"tail", header + b"@@ -1 +1 @@\n tail\n" + marker, b"tail")
    apply(b"x\ny\n", header + b"@@ -0,0 +1 @@\n+a\n@@ -2,0 +4 @@\n+b\n", b"a\nx\ny\nb\n")
    apply(b"x\ny\n", b"", b"x\ny\n")
    for malformed in [
        header, b"arbitrary\n", b"--- x\n+++ y", b"--- \n+++ y\n",
        header + b"@@ -1 +1 @@\n-a\n+B", header + b"@@ -1 +1 @@\n-z\n+B\n",
        header + b"@@ -2 +2 @@\n-a\n+B\n",  # matching line exists elsewhere
        header + b"@@ -1,0 +3 @@\n+B\n", header + b"@@ -0 +0 @@\n-a\n+A\n",
        header + b"@@ -1,2 +1 @@\n-a\n+A\n", header + b"@@ -1 +1 @@\n-a\n+A\n+extra\n",
        header + b"@@ -1 +1 @@\n-a\n+A\n@@ -1 +1 @@\n-a\n+B\n",
        header + b"@@ -1 +1 @@\n-a\n+A\n@@ -2 +2 @@\n-wrong\n+B\n",
        header + b"@@ -1 +1 @@\n-a\n+A\n" + marker,  # following source bytes after incomplete output
        header + b"@@ -1 +1 @@\n-a\n" + marker + b"+A\n",
        header + b"@@ -1 +1 @@\n-a\n+\n" + marker,  # empty incomplete line
        header + b"@@ -1 +1 @@\n-a\n+A\n" + marker * 2,
        header + b"@@ -1 +1 @@\n-a\n+A\x00\n",
        header + b"@@ -" + b"9" * 64 + b" +1 @@\n-a\n+A\n",
        header + b"@@ -,1 +1 @@\n-a\n+A\n", header + b"@@ -1 +1 @@junk\n-a\n+A\n",
    ]:
        apply(b"a\nb\n", malformed, None)

    patch.write_bytes(header + b"@@ -1 +1 @@\n-a\n+b\n")
    p = subprocess.run([binary, "--", "-", patch], input=b"a\n", capture_output=True)
    checks.ok((p.returncode, p.stdout) == (0, b"b\n"), p)
    for args in [[], ["-", "-"], [root / "missing", patch]]:
        p = subprocess.run([binary, *args], input=b"", capture_output=True)
        checks.ok(p.returncode == 2 and not p.stdout, p)

checks.passed("strict patch checks")
