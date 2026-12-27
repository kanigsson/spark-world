#!/usr/bin/env python3
"""Batch correspondence and first-parent traces in a local Git repository."""
import json
import os
from pathlib import Path
import subprocess
import sys
import tempfile

sys.path.insert(0, str(Path(__file__).resolve().parents[3] / "tools"))
import clitest

diff = clitest.binary("DIFF_BIN", "bin/spark-diff")
trace = Path(__file__).resolve().parents[1] / "spark-trace"
checks = clitest.Checks()
check = checks.ok

with tempfile.TemporaryDirectory(prefix="spark-trace-") as tmp:
    root = Path(tmp)
    env = dict(os.environ, DIFF_BIN=diff, GIT_CONFIG_GLOBAL=os.devnull,
               GIT_CONFIG_NOSYSTEM="1", GIT_AUTHOR_NAME="Test", GIT_COMMITTER_NAME="Test",
               GIT_AUTHOR_EMAIL="test@example.org", GIT_COMMITTER_EMAIL="test@example.org")

    def run(*args, data=b"", status=0, cwd=root):
        p = subprocess.run(args, input=data, capture_output=True, cwd=cwd, env=env)
        check(p.returncode == status, (args, p.stdout, p.stderr))
        return p.stdout

    def follow(child, parent, queries, expected):
        (root / "child").write_bytes(child)
        (root / "parent").write_bytes(parent)
        result = run(diff, "--follow", "child", "parent", data=queries,
                     status=int(child != parent))
        check(result == expected, result)

    follow(b"x\nx\n", b"x\n", b"2 1 1\n2\n", b"origin 1\norigin 1\n")
    follow(b"x\ny\n", b"x\ny\n", b"2 1\n1\n", b"keep 1 2\nkeep 1\n")
    follow(b"x", b"x\n", b"1\n", b"origin\n")
    follow(b"x", b"", b"1\n", b"origin\n")
    for bad in [b"0\n", b"2\n", b"1a\n", b"\n"]:
        run(diff, "--follow", "child", "parent", data=bad, status=2)
    run(diff, "--follow", "-", "parent", status=2)
    run(diff, "--follow", "--all-lines", "child", "parent", status=2)
    if "checks" not in Path(diff).parts:
        follow(b"x\n" * 128, b"x\n" * 127, b"1 2\n128\n", b"origin 1 2\norigin 127\n")

    path = "f [1].txt"

    def git(*args):
        return run("git", *args).decode().strip()

    def snapshot(data):
        (root / path).write_bytes(data)
        git("add", "--", path)
        git("commit", "-qm", "snapshot")
        return git("rev-parse", "HEAD")

    def queries(*args, cwd=root):
        return json.loads(run(trace, path, "--json", "--line", "1", *args, cwd=cwd))["queries"]

    git("init", "-q", "-b", "main")
    first = snapshot(b"x\n")
    second = snapshot(b"x\nx\n")
    third = snapshot(b"x\n")
    git("commit", "--allow-empty", "-qm", "unrelated")
    q, = queries()
    check(q["status"] == "multiple" and q["origins"] == [second, first], q)
    check([s["commit"] for s in q["steps"]] == [third, second, first], q)
    check(q["steps"][0]["parents"] == [1, 2], q)
    q, = queries("--limit", "2")
    check(q["status"] == "unresolved" and q["reason"] == "limit"
          and q["origins"] == [second] and q["pending"] == [1], q)
    for q in queries("--at", second, "--line", "2"):
        check(q["origins"] == [second, first], q)
    run(trace, path, "--line", "2", status=2)
    run(trace, path, "--line", "0", status=2)

    # Two possible positions can have just one origin.
    both = snapshot(b"y\ny\n")
    snapshot(b"y\n")
    q, = queries()
    check(q["status"] == "unique" and q["origins"] == [both]
          and q["steps"][0]["parents"] == [1, 2], q)
    git("switch", "-qc", "side")
    snapshot(b"y\nz\n")
    git("switch", "-q", "main")
    git("merge", "-q", "--no-ff", "-m", "integration", "side")
    merge = git("rev-parse", "HEAD")
    a, b = queries("--line", "2")
    check(a["origins"] == [both] and b["origins"] == [merge] and b["steps"][0]["merge"], b)

    git("mv", path, "renamed")
    path = "renamed"
    git("commit", "-qm", "move")
    git("config", "log.follow", "true")
    q, = queries()
    check(q["origins"] == [git("rev-parse", "HEAD")], q)
    git("clone", "-q", "--depth=1", root.as_uri(), "shallow")
    q, = queries(cwd=root / "shallow")
    check(q["reason"] == "shallow" and not q["origins"], q)
    snapshot(b"\0\n")
    snapshot(b"z\n")
    q, = queries()
    check(q["reason"] == "binary parent" and q["status"] == "unresolved", q)

checks.passed("line history checks")
