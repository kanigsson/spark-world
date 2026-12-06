"""Independent patch producers and rejected inputs, including late failures."""
import os
from pathlib import Path
import shutil
import stat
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

    # Ordinary Git output may name two different files when comparing outside
    # a repository. Single-file mode still opens only the explicit source.
    old.write_bytes(b"first\n\xff\r\nlast")
    target.write_bytes(b"first\nnew\r\nlast\n")
    g = subprocess.run(["git", "diff", "--no-index", old, target], capture_output=True)
    checks.ok(g.returncode == 1, g)
    apply(old.read_bytes(), g.stdout, target.read_bytes())
    apply(old.read_bytes(), g.stdout + g.stdout, None)
    apply(old.read_bytes(), g.stdout.replace(b"--- ", b"--- wrong", 1), None)
    apply(old.read_bytes(), b"diff --git a/x b/x\n--- a/x\n", None)

    apply(b"", b"diff --git a/new b/new\nnew file mode 100644\nindex 0000000..60aecbd\n", None)
    if os.name != "posix":
        checks.passed("single-file patch checks")
        sys.exit(0)

    import fcntl

    source, work = root / "source", root / "work"
    source.mkdir()

    def git(*args):
        return subprocess.run(["git", *args], cwd=source, check=True, capture_output=True).stdout

    def tree(wire, status):
        p = subprocess.run([binary, "--directory", work, "-"], input=wire, capture_output=True)
        checks.ok(p.returncode == status and not p.stdout, (status, wire[:200], p))
        return p

    def snapshot(path):
        result = {}
        for f in path.rglob("*"):
            name = f.relative_to(path)
            if ".git" in name.parts:
                continue
            if f.is_symlink():
                result[name] = ("link", os.readlink(f))
            elif f.is_dir():
                result[name] = ("directory",)
            else:
                result[name] = (stat.S_IMODE(f.stat().st_mode), f.read_bytes())
        return result

    git("init", "-q")
    for name in ("edit space", "empty deletion", 'obsolete"file', "mode only", "é\ttab"):
        (source / name).write_bytes(b"" if name.startswith("empty") else b"a\r\nold")
    git("add", "-A")
    git("-c", "user.email=test@example.org", "-c", "user.name=Test", "commit", "-qm", "base")
    shutil.copytree(source, work, ignore=shutil.ignore_patterns(".git"))
    before = snapshot(work)
    (source / "edit space").write_bytes(b"b\r\nnew")
    (source / "empty deletion").unlink()
    (source / 'obsolete"file').unlink()
    (source / "mode only").chmod(0o755)
    (source / "é\ttab").write_bytes(b"changed\n")
    (source / "nested" / "new dir").mkdir(parents=True)
    (source / "nested" / "new dir" / "created").write_bytes(b"some content\n")
    (source / "empty addition").touch()
    git("add", "-A")
    wire = git("diff", "--no-renames", "--cached")
    # This late hunk fails after creates, deletes and mode changes were planned.
    tree(wire.replace(b"+changed\n", b"+changed\n-wrong\n"), 1)
    checks.ok(snapshot(work) == before, "late failure changed the directory")
    tree(wire, 0)
    checks.ok(snapshot(work) == snapshot(source), "Git worktree differs after apply")
    tree(wire, 1)
    checks.ok(snapshot(work) == snapshot(source), "retry changed the applied tree")

    def edit(path):
        return (b"--- a/" + path + b"\n+++ b/" + path +
                b"\n@@ -1 +1 @@\n-original\n+edited\n")

    def create(path):
        return b"--- /dev/null\n+++ b/" + path + b"\n@@ -0,0 +1 @@\n+created\n"

    (work / "safe").write_bytes(b"original\n")
    (work / "safe").chmod(0o640)
    (work / "literal").write_bytes(b"-- old header\n")
    (work / "link").symlink_to(root)
    (work / "leaf").symlink_to(work / "safe")
    # Rows that look like unified headers still belong to their hunk.
    literal = (b"--- literal\tstamp\n+++ literal\tstamp\n@@ -1 +1 @@\n"
               b"--- old header\n+++ new header\n")
    before = snapshot(work)
    for invalid in [
        edit(b"missing"), edit(b"leaf"), create(b"link/outside"),
        create(b"../outside"), create(b"/absolute"), create(b".git/config"),
        create(b"foo//bar"), create(b"nested/./x"), create(b"safe"),
        create(b".spark-patch-scratch/x"), create(b"nested"),
        create(b"x/y") + create(b"x"), create(b"x") + create(b"x/y"),
        edit(b"safe"), b"diff --git a/x b/x\nGIT binary patch\n",
        b"diff --git a/x b/y\nsimilarity index 100%\nrename from x\nrename to y\n",
    ]:
        tree(edit(b"safe") + invalid, 1)
        checks.ok(snapshot(work) == before, ("partial application", invalid))
    checks.ok(not (root / "outside").exists(), "wrote outside the root")

    if os.geteuid() != 0:
        # Installation fails in the read-only directory after another
        # replacement was published. Its original contents and mode return.
        locked = work / "locked"
        locked.mkdir()
        (locked / "file").write_bytes(b"original\n")
        locked.chmod(0o555)
        try:
            state = snapshot(work)
            tree(edit(b"locked/file") + edit(b"safe") + create(b"fresh/sub/file"), 2)
            checks.ok(snapshot(work) == state, "publication rollback left changes")
        finally:
            locked.chmod(0o755)

    fd = os.open(work, os.O_RDONLY)
    try:
        fcntl.flock(fd, fcntl.LOCK_EX)
        tree(edit(b"safe"), 2)
    finally:
        os.close(fd)

    tree(edit(b"safe") + literal + create(b"new/x"), 0)
    checks.ok((work / "safe").read_bytes() == b"edited\n"
              and stat.S_IMODE((work / "safe").stat().st_mode) == 0o640
              and (work / "literal").read_bytes() == b"++ new header\n"
              and (work / "new/x").read_bytes() == b"created\n", "plain unified batch")
    tree(b"", 0)

checks.passed("single-file and directory patch checks")
