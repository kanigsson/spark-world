#!/usr/bin/env python3
"""Repository fixtures for snapshot, comparison, overlay and path boundaries."""
import os
from pathlib import Path
import subprocess
import tempfile

HERE = Path(__file__).resolve().parent
PROBE = HERE.parent / "obj/tests/explorer_probe"
ENV = dict(os.environ, GIT_AUTHOR_NAME="Explorer", GIT_AUTHOR_EMAIL="e@example.org",
           GIT_COMMITTER_NAME="Explorer", GIT_COMMITTER_EMAIL="e@example.org")
checks = 0


def check(condition, message):
    global checks
    assert condition, message
    checks += 1
    print("ok:", message)


with tempfile.TemporaryDirectory(prefix="gitview-explorer-") as tmp:
    repo = Path(tmp)

    def git(*args):
        return subprocess.check_output(["git", "-C", tmp, *args], env=ENV).decode().strip()

    def write(path, text):
        p = repo / path
        p.parent.mkdir(parents=True, exist_ok=True)
        p.write_text(text)

    def commit(message):
        git("add", "-A")
        git("commit", "-qm", message)
        return git("rev-parse", "HEAD")

    def probe(cwd=None, **state):
        """One frame of the navigation state the keywords describe."""
        state.setdefault("tree", "all_files")
        args = [f"{key}={value}" for key, value in state.items()]
        output = subprocess.check_output([str(PROBE), *args], cwd=cwd or tmp,
                                         timeout=30).decode()
        assert "[git error]" not in output, output
        header, history, tree_text, source = output.split("=== ")
        fields = dict(line.split("=", 1) for line in header.splitlines() if "=" in line)
        rows = fields["rows"].split()
        cursor = int(fields["cursor"])
        return dict(header=header, history=history, tree=tree_text, source=source,
                    fields=fields, rows=rows,
                    at_cursor=rows[cursor - 1] if 0 < cursor <= len(rows) else None)

    git("init", "-q", "-b", "main")
    write("src/main.txt", "old first\nkeep middle\nold last\n")
    write("context/unchanged.txt", "unchanged needle\n")
    write("deleted.txt", "base-only text\n")
    write("rename.txt", "rename identity\n" * 20)
    weird = "strange\tname\n[1].txt"
    write(weird, "literal path needle\n")
    (repo / "binary.bin").write_bytes(b"a\0b")
    first = commit("root commit")
    write("src/main.txt", "new first\nkeep middle\nnew last\n")
    (repo / "deleted.txt").unlink()
    git("mv", "rename.txt", "renamed.txt")
    second = commit("modify delete rename")

    f = probe(path="src/main.txt")
    check("context/unchanged.txt" in f["tree"], "full snapshot contains unchanged files")
    t = probe(path="src/main.txt", side="target")
    check("+ 1 | new first" in t["source"] and "old first" not in t["source"],
          "target side keeps the resulting file free of base ghosts")
    check("+ 1 | new first" in f["source"] and "-   | old first" in f["source"],
          "the unified view interleaves target lines and base ghosts")
    check("keep middle" in f["source"], "full file context remains available")
    check("[parents:" in f["history"], "history exposes graph parent information")
    check("[worktree] uncommitted changes" not in f["history"]
          and "[index]    staged changes" not in f["history"],
          "clean history omits the uncommitted snapshots")
    check(f["tree"].splitlines()[1].endswith("COMMIT_MSG"),
          "the commit message heads the tree")
    f = probe(path="COMMIT_MSG")
    check("commit " in f["source"] and "modify delete rename" in f["source"]
          and "Author: Explorer" in f["source"],
          "the commit message reads as the commit's own account of itself")
    check("COMMIT_MSG" not in probe(kind="worktree")["tree"],
          "the working tree has no commit message")
    f = probe(path="src/main.txt", tree="changed_only")
    check("context/unchanged.txt" not in f["tree"], "changed-only tree omits unchanged files")
    check("src/\n" not in f["tree"], "flat changed-only tree")
    check("+ 1 | new first\n  2 | keep middle\n+ 3 | new last" in t["source"],
          "target side is the target content, line by line")
    check("landmarks= 2" in t["header"], "target content retains its hunk landmarks")
    b = probe(path="src/main.txt", side="base")
    check("new first" not in b["source"]
          and "- 1 | old first\n  2 | keep middle\n- 3 | old last" in b["source"],
          "base side is exact old content")
    check("[absent in target]" in probe(path="deleted.txt", side="target")["source"],
          "deleted file is explicitly absent on the target side")
    check("base-only text" in probe(path="deleted.txt", side="base")["source"],
          "deleted file remains readable as base content")
    check("base-only text" in probe(path="deleted.txt")["source"],
          "deleted file reads as ghosts in the unified view")
    check("R renamed.txt" in probe(path="renamed.txt")["tree"], "rename identity from git-changes")
    check("rename identity" in probe(path="renamed.txt")["source"], "renamed file content")
    check("[binary file]" in probe(path="binary.bin")["source"], "unchanged binary placeholder")
    f = probe(path=weird)
    check("literal path needle" in f["source"] and r"strange\tname\n[1].txt" in f["tree"], "control-byte path identity preserved")
    check("old first" in probe(snapshot=first, path="src/main.txt", side="target")["source"],
          "root commit uses empty-tree comparison")
    check("[absent in snapshot]" in probe(snapshot=first, path="renamed.txt")["source"],
          "a followed path does not switch files where it is missing")
    check("unchanged needle" in probe(path="context/unchanged.txt")["source"], "unchanged file can be opened")
    f = probe(search="needle")
    check("context/unchanged.txt:1:" in f["tree"], "snapshot-wide search includes unchanged files")
    check(r"strange\tname\n[1].txt:1:" in f["tree"], "search preserves NUL-delimited path identity")
    f = probe(path="context/unchanged.txt", follows="source_pane")
    check(f["history"].count("[parents:") == 1, "the history follows the open file")
    check(f["fields"]["timeline"] == first,
          "an unchanged file's history row is the commit that last changed it")
    check(probe(path="context/unchanged.txt")["history"].count("[parents:") == 2,
          "the history of the tree pane is the whole repository's")
    check(probe(directory="context/")["history"].count("[parents:") == 1,
          "a directory scopes the tree pane's history")
    check(probe(cwd=repo / "src")["tree"] == probe()["tree"], "subdirectory launch uses repository-root paths")

    write("src/main.txt", "staged first\nkeep middle\nnew last\n")
    git("add", "src/main.txt")
    f = probe()
    check("[index]    staged changes" in f["history"]
          and "[worktree] uncommitted changes" not in f["history"],
          "staged-only history lists only the index")
    write("src/main.txt", "working first\nkeep middle\nnew last\n")
    write("untracked.txt", "untracked content\n")
    f = probe()
    check("[worktree] uncommitted changes" in f["history"]
          and "[index]    staged changes" in f["history"],
          "mixed history lists both uncommitted snapshots")
    f = probe(path="context/unchanged.txt", follows="source_pane")
    check("[worktree]" not in f["history"] and "[index]" not in f["history"],
          "a file's history lists no uncommitted work that leaves it alone")
    f = probe(path="src/main.txt", follows="source_pane")
    check("[worktree]" in f["history"] and "[index]" in f["history"],
          "a file's history lists the uncommitted work on it")
    check("[worktree]" in probe(path="untracked.txt", follows="source_pane")["history"],
          "an untracked file's history is its working-tree row")
    check("working first" in probe(kind="worktree", path="src/main.txt")["source"], "HEAD to worktree includes unstaged content")
    check("staged first" in probe(kind="staging", path="src/main.txt")["source"], "index snapshot is independent of worktree")
    check("new first" in probe(path="src/main.txt")["source"], "commit content is independent of worktree")
    check("? untracked.txt" in probe(kind="worktree", tree="changed_only")["tree"], "untracked path visible in working changes")
    check("untracked content" in probe(kind="worktree", path="untracked.txt")["source"], "untracked file can be read")
    check("old first" in probe(base=first, path="src/main.txt", side="base")["source"],
          "arbitrary comparison base is readable as source")
    f = probe(kind="worktree", path="src/main.txt", blame="true")
    check("not committed yet" in f["source"], "blame names working-tree lines no commit has")

    git("reset", "--hard", "-q", "HEAD")
    (repo / "untracked.txt").unlink()
    write("untracked.txt", "untracked only\n")
    f = probe()
    check("[worktree] uncommitted changes" in f["history"]
          and "[index]    staged changes" not in f["history"],
          "untracked-only history lists only the worktree")
    (repo / "untracked.txt").unlink()
    write("src/main.txt", "new first\nkeep middle\n")
    third = commit("delete at EOF")
    check("-   | new last" in probe(path="src/main.txt")["source"], "deletion anchored after final target line")
    write("src/main.txt", "keep middle\n")
    fourth = commit("delete at BOF")
    check("-   | new first" in probe(path="src/main.txt")["source"], "deletion anchored before first target line")
    git("checkout", "-qb", "feature", second)
    write("feature.txt", "feature branch\n")
    feature = commit("feature commit")
    git("checkout", "-q", "main")
    git("merge", "--no-ff", "-qm", "merge feature", "feature")
    f = probe(path="feature.txt")
    check("A feature.txt" in f["tree"], "merge comparison uses first parent")
    check("feature commit" in probe(root="feature")["history"], "arbitrary branch history")
    check(git("status", "--porcelain") == "", "exploration leaves index and worktree unchanged")

with tempfile.TemporaryDirectory(prefix="gitview-positions-") as tmp:
    repo = Path(tmp)

    def git(*args):
        return subprocess.check_output(["git", "-C", tmp, *args], env=ENV).decode().strip()

    def write(path, text):
        p = repo / path
        p.parent.mkdir(parents=True, exist_ok=True)
        p.write_text(text)

    def commit(message):
        git("add", "-A")
        git("commit", "-qm", message)
        return git("rev-parse", "HEAD")

    lines = [f"line {i:02d}" for i in range(1, 41)]
    git("init", "-q", "-b", "main")
    write("long.txt", "\n".join(lines) + "\n")
    for name in ("a_body.adb", "b_spec.ads", "tests/c_test.adb"):
        write(name, "initial\n")
    c1 = commit("c1 create")
    changed = list(lines)
    changed[4] = "CHANGED 05"
    changed.insert(30, "INSERTED")
    write("long.txt", "\n".join(changed) + "\n")
    c2 = commit("c2 change and insert")
    for name in ("a_body.adb", "b_spec.ads", "tests/c_test.adb"):
        write(name, "reviewed\n")
    review = commit("c-review")
    changed[19] = "CHANGED 20"
    write("long.txt", "\n".join(changed) + "\n")
    c3 = commit("c3 change")

    f = probe(snapshot=c2, path="long.txt")
    check("unchanged lines" in f["source"] and "line 15" not in f["source"]
          and "line 08" in f["source"],
          "unchanged runs far from a change are folded")
    fold = next(int(r[1:]) for r in f["rows"] if r.startswith("F"))
    check("line 15" in probe(snapshot=c2, path="long.txt", expand=fold)["source"],
          "an opened fold shows its lines")
    f = probe(snapshot=c2, path="long.txt", unfolded="true")
    check("line 15" in f["source"] and "unchanged lines" not in f["source"],
          "unfolding everything shows the whole file")
    f = probe(snapshot=c2, path="long.txt", origin=c2, line=15)
    check("line 15" in f["source"] and f["at_cursor"] == "T15"
          and f["fields"]["opened"] == str(fold),
          "a position inside a fold opens it and lands on its line")
    f = probe(snapshot=c3, path="long.txt", origin=c1, line=35)
    check(f["at_cursor"] == "T36",
          "a position carried from an older revision follows the insertion")
    f = probe(snapshot=c3, path="long.txt", origin=c3, line=36, side="base")
    check(f["at_cursor"] == "B36", "blinking to the base keeps the line")
    f = probe(snapshot=c3, path="long.txt", origin=c3, line=20, side="base")
    check(f["at_cursor"] == "B20", "a changed line blinks to the line it replaced")
    f = probe(snapshot=c2, path="long.txt", origin=c1, line=5)
    check(f["at_cursor"] == "B5",
          "a base position on a replaced line lands on its ghost row")
    f = probe(snapshot=c2, path="long.txt", base_mode="no_base")
    check("line 15" in f["source"] and "unchanged lines" not in f["source"]
          and "\n+ " not in f["source"] and "landmarks= 0" in f["header"]
          and "b_spec.ads" in f["tree"] and f["fields"]["base"] == "",
          "no base is plain browsing of the whole snapshot")
    f = probe(snapshot=review, tree="changed_only")
    order = [line.split()[-1] for line in f["tree"].splitlines()[2:] if line.strip()]
    check(order == ["b_spec.ads", "a_body.adb", "tests/c_test.adb"],
          "changed files are listed specs first, tests last: " + repr(order))
    f = probe(snapshot=c3, path="long.txt", blame="true", unfolded="true")
    marked = {line.split("|", 1)[1].strip(): line for line in f["source"].splitlines() if "|" in line}
    check(marked["CHANGED 20"].startswith(c3[:7]) and marked["line 01"].startswith(c1[:7])
          and marked["CHANGED 05"].startswith(c2[:7]),
          "the blame column names the commit behind each line")
    f = probe(snapshot=c3, path="long.txt", origin=c3, line=36, trace="trace_here")
    check(f["fields"]["traced"] == f"{c1} long.txt:35" and f["at_cursor"] == "T35",
          "tracing a line arrives where the commit that wrote it had it")
    f = probe(snapshot=c3, path="long.txt", origin=c3, line=20, trace="trace_parent")
    check(f["fields"]["traced"] == f"{c1} long.txt:20",
          "tracing at the parent steps over the comparison's own change")
    f = probe(snapshot=c3, path="long.txt", origin=c3, line=20, trace="trace_here")
    check(f["fields"]["traced"] == f"{c3} long.txt:20",
          "a line the snapshot changed traces to the snapshot itself")
    f = probe(snapshot=c3, path="long.txt", follows="source_pane",
              range_origin=c3, range="20-20")
    check("c3 change" in f["history"] and "c1 create" in f["history"]
          and "c2 change" not in f["history"],
          "a range's history lists only the commits that changed it")
    f = probe(snapshot=c2, path="long.txt", follows="source_pane",
              range_origin=c2, range="20-20")
    check("c3 change" in f["history"] and f["fields"]["timeline"] == c1,
          "a range drawn in an older version is carried to the tip")
    f = probe(snapshot=c3, path="b_spec.ads", follows="source_pane")
    check(f["fields"]["timeline"] == review,
          "the history row of a file is the last commit that changed it")
    f = probe(snapshot=c3, path="b_spec.ads", tree="changed_only", reseed="true")
    check(f["fields"]["scope"] == "long.txt",
          "a move that does not follow the file reseeds a path the comparison lacks")
    f = probe(snapshot=c3, path="b_spec.ads", tree="changed_only")
    check(f["fields"]["scope"] == "b_spec.ads", "a followed path is kept")

print(f"{checks} explorer fixture checks passed")
