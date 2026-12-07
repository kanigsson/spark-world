"""Public CLI scenarios over real repositories, snapshots and byte paths."""
import base64
import json
import os
from pathlib import Path
import subprocess
import tempfile
import unittest

REPO = Path(__file__).resolve().parents[1] / "bin" / "repo"


class Repository(unittest.TestCase):
    def setUp(self):
        tmp = tempfile.TemporaryDirectory()
        self.addCleanup(tmp.cleanup)
        self.root = Path(tmp.name)
        self.git("init", "-qb", "main")
        self.git("config", "user.name", "Tester")
        self.git("config", "user.email", "test@example.test")
        self.file = self.root / "code"
        self.file.write_bytes(b"needle old\r\nkeep\n")
        (self.root / "unchanged").write_bytes(b"needle")
        self.git("add", ".")
        self.git("commit", "-qm", "base")
        self.git("switch", "-qc", "topic")
        self.git("mv", "code", "new")
        self.file = self.root / "new"
        self.file.write_bytes(b"needle old\r\nkeep\nneedle needle")
        self.git("add", ".")
        self.git("commit", "-qm", "topic")

    def git(self, *args):
        return subprocess.check_output(["git", *args], cwd=self.root)

    def cli(self, *args, code=0, data=None):
        p = subprocess.run([REPO, *args], input=data, cwd=self.root, capture_output=True)
        self.assertEqual(p.returncode, code, p.stderr)
        return p.stdout

    def rows(self, *args):
        return [json.loads(line) for line in self.cli(*args, "--json").splitlines()]

    def test_show_partial_view(self):
        lines = [f"row {n}" for n in range(1, 148)]
        for ending in ("", "\n"):
            with self.subTest(ending=ending):
                self.file.write_text("\n".join(lines) + ending)
                page = self.cli("show", "new").decode().splitlines()
                self.assertEqual(page[:-1], [f"{n:>5}  row {n}" for n in range(1, 41)])
                self.assertEqual(page[-1], "Showing lines 1–40 of 147. Continue with --lines 41..80.")
                end = self.cli("show", "new", "--lines", "146..160", "--context", "1")
                self.assertEqual(end.decode().splitlines(), [
                    "  145  row 145", "  146  row 146", "  147  row 147", "Showing lines 145–147 of 147."])

        ref = self.cli("show", "new", "--lines", "60", "--refs").strip()
        self.assertEqual(self.cli("show", ref, "--context", "0").decode().splitlines(),
                         ["   60  row 60", "Showing line 60 of 147."])
        record, = self.rows("show", ref, "--context", "0")
        self.assertEqual((record["ref"], record["line"], record["text"]),
                         (ref.decode(), 60, "row 60\n"))

    def test_show_page_boundaries(self):
        for size in (0, 1, 40, 41):
            with self.subTest(size=size):
                self.file.write_bytes(b"\n" * size)
                expected = [f"{n:>5}  " for n in range(1, min(size, 40) + 1)]
                if size == 41:
                    expected.append("Showing lines 1–40 of 41. Continue with --lines 41..41.")
                self.assertEqual(self.cli("show", "new").decode().splitlines(), expected)
        self.assertEqual(self.cli("show", "new", "--bytes", "41..41"),
                         b"Showing 0 of 41 lines (at end of file).\n")

    def test_changes_hunk_descriptions(self):
        self.file.write_text("keep A\ndelete\nkeep B\nold 1\nold 2\nkeep C\n")
        self.git("add", "new")
        self.git("commit", "-qm", "hunk positions")
        self.file.write_text("a\nb\nc\nd\ne\nkeep A\nkeep B\nnew\nkeep C\n")
        self.assertEqual(self.cli("changes").decode().splitlines()[1:], [
            "  5 lines inserted at line 1",
            "  1 line deleted at line 2",
            "  Replaced old lines 4–5 with new line 8",
        ])

    def test_added_lines_and_pinned_references(self):
        args = ["search", "needle", "--added", "--base", "merge-base:main", "--at", "HEAD"]
        a, b, end = self.rows(*args)
        self.assertEqual([(h["path"], h["line"], h["first"], h["stop"]) for h in (a,b)],
                         [("new", 3, 17, 23), ("new", 3, 24, 30)])
        self.assertFalse(end["truncated"])
        self.assertEqual(self.rows(*args, "--limit", "1")[-1]["truncated"], True)
        self.git("switch", "-q", "main")
        record, = self.rows("show", b["ref"], "--context", "1")
        self.assertEqual(record["text"], "keep\nneedle needle")
        self.assertEqual(record["ref"], b["ref"])

    def test_removed_index_and_pure_rename(self):
        self.file.write_bytes(b"keep\nneedle needle")
        self.git("add", "new")
        deleted, end = self.rows("search", "needle", "--removed", "--at", "index")
        self.assertEqual((deleted["line"], deleted["first"]), (1, 0))
        self.git("mv", "unchanged", "renamed")
        self.assertEqual(len(self.rows("search", "needle", "--added", "--at", "index")), 1)
        self.assertIn(b"renamed", self.cli("changes", "--at", "index"))

    def test_overlapping_and_non_utf8(self):
        path = b"odd\xff\n"
        with open(os.path.join(os.fsencode(self.root), path), "wb") as fp:
            fp.write(b"aaab\n")
        self.git("add", "--", path)
        a, b, _ = self.rows("search", "aa", "--at", "index")
        self.assertEqual((a["first"], b["first"]), (0, 1))
        self.assertEqual(base64.b64decode(a["path_base64"]), path)
        self.assertEqual(self.rows("show", b["ref"])[0]["text"], "aaab\n")

    def test_stale_and_path_scope(self):
        ref = self.cli("show", "new", "--bytes", "0..6", "--refs").strip()
        self.file.write_bytes(self.file.read_bytes() + b"!")
        self.cli("show", ref, code=3)
        (self.root / "dirlink").symlink_to(self.root)
        self.cli("show", "dirlink/new", code=2)
        self.cli("show", "../outside", code=2)
        self.cli("show", "new", "--bytes", "0..1000", code=2)
        self.cli("show", "repo1.invalid", code=2)

    def test_paged_changed_search_against_bytes(self):
        # Enough overlapping hits for several core pages, across empty,
        # unchanged, replaced, and unterminated lines.
        f = self.root / "many"
        old = b"prefix aa\nremoved aaa\nkeep aa\nend\n"
        f.write_bytes(old)
        self.git("add", "many")
        self.git("commit", "-qm", "before")
        new = old.replace(b"removed aaa", b"a" * 74) + b"aaaa"
        f.write_bytes(new)
        expected = [(i, 1 + new[:i].count(b"\n")) for i in range(len(new))
                    if new[i:i + 2] == b"aa" and 1 + new[:i].count(b"\n") in (2, 5)]
        records = self.rows("search", "aa", "--added", "--limit", "100")
        self.assertEqual([(r["first"], r["line"]) for r in records[:-1]], expected)
        self.assertFalse(records[-1]["truncated"])

    def test_literal_path_scopes(self):
        paths = [b"scope/a", b"scope/b\xff", b"scope-extra/a", b"literal[*]", b"literalx"]
        for path in paths:
            name = os.path.join(os.fsencode(self.root), path)
            os.makedirs(os.path.dirname(name), exist_ok=True)
            with open(name, "wb") as f:
                f.write(b"scoped hit\n")
        self.git("add", ".")
        self.git("commit", "-qm", "path scopes")

        for at in ("worktree", "index", "HEAD"):
            with self.subTest(at=at):
                args = ["search", "scoped hit", "--at", at]
                all_hits = self.rows(*args)
                hits = self.rows(*args, "--path", "./scope/", "--path", paths[1],
                                 "--path", "literal[*]")
                expected = [h for h in all_hits[:-1] if h["path"] in ("scope/a", None, "literal[*]")]
                self.assertEqual(hits, [*expected, all_hits[-1]])
                self.assertEqual(len(expected), 3)
                self.assertEqual(self.rows(*args, "--path", ".", "--path", "missing"), all_hits)
                self.assertEqual(self.rows(*args, "--path", "missing"), [all_hits[-1]])
        for path in ("", "/outside", "scope/../other"):
            self.cli("search", "scoped hit", "--path", path, code=2)

    def test_changed_search_scopes_follow_the_selected_side(self):
        old = self.root / "old-dir"
        new = self.root / "new-dir"
        old.mkdir()
        new.mkdir()
        common = b"marker kept\n" * 30
        (old / "source").write_bytes(common + b"marker old\n")
        self.git("add", ".")
        self.git("commit", "-qm", "old path")
        self.git("mv", "old-dir/source", "new-dir/destination")
        (new / "destination").write_bytes(common + b"marker new\n")
        self.git("add", ".")
        for side, visible, absent in (("--added", "new-dir", "old-dir"),
                                      ("--removed", "old-dir", "new-dir")):
            args = ["search", "marker", side, "--at", "index"]
            all_hits = self.rows(*args)
            self.assertEqual(len(all_hits), 2)
            self.assertEqual(self.rows(*args, "--path", visible), all_hits)
            self.assertEqual(self.rows(*args, "--path", absent), [all_hits[-1]])

    def test_unique_result_can_be_used_for_an_edit(self):
        original = b"aaa\nneedle\n"
        self.file.write_bytes(original)
        hit, end = self.rows("search", "needle", "--unique", "--path", "new")
        self.assertEqual((hit["first"], hit["stop"]), (4, 10))
        self.assertEqual(end, {"type": "end", "truncated": False})
        ref = self.cli("search", "needle", "--added", "--unique", "--refs").strip()
        self.assertEqual(ref.decode(), hit["ref"])
        self.assertEqual(self.rows("show", ref, "--context", "0")[0]["text"], "needle\n")
        self.cli("edit", ref, "--replace", "found", "--apply")
        self.assertEqual(self.file.read_bytes(), b"aaa\nfound\n")

    def test_unique_failures_emit_no_locations(self):
        self.file.write_bytes(b"aaa\nneedle\n")
        for pattern, diagnostic in (("missing", b"no occurrence"), ("aa", b"ambiguous"),
                                    ("needle", b"ambiguous")):
            for mode in ([], ["--refs"], ["--json"]):
                with self.subTest(pattern=pattern, mode=mode):
                    p = subprocess.run([REPO, "search", pattern, "--unique", *mode],
                                       cwd=self.root, capture_output=True)
                    self.assertEqual(p.returncode, 1, p.stderr)
                    self.assertEqual(p.stdout, b"")
                    self.assertIn(diagnostic, p.stderr)
        self.assertEqual(self.cli("search", "missing", "--refs"), b"")
        self.assertEqual(self.cli("search", "aa", "--unique", "--limit", "1", code=2), b"")

    def test_preview_and_apply(self):
        self.file.chmod(0o751)
        original = self.file.read_bytes()
        ref = self.cli("show", "new", "--bytes", "7..12", "--refs").strip()
        replacement = b"word\r\nextra\n"
        patch = self.cli("edit", ref, "--replacement-file", "-", "--preview", data=replacement)
        self.assertEqual(self.file.read_bytes(), original)
        expected = original[:7] + replacement + original[12:]
        subprocess.run(["git", "apply", "--whitespace=nowarn", "-"], cwd=self.root, input=patch, check=True)
        self.assertEqual(self.file.read_bytes(), expected)
        self.file.write_bytes(original)
        self.file.chmod(0o751)
        self.cli("edit", ref, "--replacement-file", "-", "--apply", data=replacement)
        self.assertEqual(self.file.read_bytes(), expected)
        self.assertEqual(self.file.stat().st_mode & 0o777, 0o751)
        self.assertEqual(self.git("diff", "--cached"), b"")
        self.cli("edit", ref, "--replace", "again", "--apply", code=3)

    def test_stale_between_read_and_publish(self):
        original = self.file.read_bytes()
        ref = self.cli("show", "new", "--bytes", "0..6", "--refs").strip()
        fifo = self.root / "replacement"
        os.mkfifo(fifo)
        with subprocess.Popen([REPO, "edit", ref, "--replacement-file", fifo, "--apply"],
                              cwd=self.root, stdout=subprocess.PIPE, stderr=subprocess.PIPE) as process:
            # Opening the writer synchronizes with the reader, after it has
            # checked the reference and before it can enter the publisher.
            with fifo.open("wb") as writer:
                self.file.write_bytes(original + b"concurrent")
                writer.write(b"new")
            _, error = process.communicate(timeout=10)
        self.assertEqual(process.returncode, 3, error)
        self.assertEqual(self.file.read_bytes(), original + b"concurrent")

    def test_edit_boundaries(self):
        for old, first, stop, replacement in (
                (b"", 0, 0, b"x"), (b"x", 0, 1, b""), (b"a\n", 2, 2, b"b"),
                (b"a", 1, 1, b"b"), (b"a\r\nb", 1, 3, b""), (b"abc", 1, 2, b"b")):
            with self.subTest(old=old, first=first, stop=stop):
                self.file.write_bytes(old)
                ref = self.cli("show", "new", "--bytes", f"{first}..{stop}", "--refs").strip()
                preview = self.cli("edit", ref, "--replace", replacement)
                expected = old[:first] + replacement + old[stop:]
                if old != expected:
                    subprocess.run(["git", "apply", "--unidiff-zero", "-"], cwd=self.root,
                                   input=preview, check=True)
                    self.assertEqual(self.file.read_bytes(), expected)
                    self.file.write_bytes(old)
                else:
                    self.assertEqual(preview, b"")
                self.cli("edit", ref, "--replace", replacement, "--apply")
                self.assertEqual(self.file.read_bytes(), expected)

    def test_large_worktree_read_preview_and_publish(self):
        # Larger than the normal Unix process stack. Both blob hashing and
        # the splice used to allocate a file-sized concatenation there.
        data = b"line of source text\n" * 500_000
        self.file.write_bytes(data)
        self.git("add", "new")
        self.git("commit", "-qm", "large baseline")
        self.file.write_bytes(data + b"needle")
        hit, end = self.rows("search", "needle", "--added")
        self.assertEqual(hit["first"], len(data))
        self.assertFalse(end["truncated"])
        patch = self.cli("edit", hit["ref"], "--replace", "xyz")
        self.assertIn(b"+xyz", patch)
        self.cli("edit", hit["ref"], "--replace", "xyz", "--apply")
        self.assertEqual(self.file.read_bytes(), data + b"xyz")

    def test_changed_line_coordinates(self):
        # Local diff presentation preferences must never add unchanged lines.
        self.git("config", "diff.interHunkContext", "20")
        self.file.write_bytes(b"first\nneedle unchanged\nlast\n")
        self.git("add", "new")
        self.git("commit", "-qm", "separated edits")
        self.file.write_bytes(b"FIRST\nneedle unchanged\nLAST\n")
        self.assertEqual(self.rows("search", "needle", "--added"), [{"type":"end","truncated":False}])

        # Ordinary line ending conversion preserves line numbers and byte
        # locations still refer to the CRLF bytes in the working file.
        (self.root / ".gitattributes").write_text("new text eol=crlf\n")
        self.file.write_bytes(b"first\r\nneedle unchanged\r\nneedle added\r\n")
        hit, _ = self.rows("search", "needle", "--added")
        self.assertEqual(hit["first"], self.file.read_bytes().rindex(b"needle"))

        # Other clean conversions can shift lines. Reading the worktree at
        # Git's line number would silently produce an incorrect edit location.
        self.git("config", "filter.skip.clean", "sed 1d")
        (self.root / ".gitattributes").write_text("new filter=skip\n")
        self.file.write_bytes(b"preamble\nfirst\nneedle unchanged\nneedle added\n")
        self.cli("search", "needle", "--added", code=2)

    def test_search_limit_on_common_pattern(self):
        # Git line-output would exceed the library's default 16 MiB limit.
        self.file.write_bytes(b"needle " + b"x" * (17 * 1024 * 1024))
        hit, end = self.rows("search", "needle", "--limit", "1")
        self.assertEqual((hit["first"], end["truncated"]), (0, True))

    def test_read_only_refs(self):
        (self.root / "link").symlink_to("new")
        for source, state in (("link", "worktree"), ("new", "index"), ("new", "HEAD")):
            ref = self.cli("show", source, "--at", state, "--refs").strip()
            self.cli("edit", ref, "--replace", "x", "--apply", code=2)



if __name__ == "__main__":
    unittest.main()
