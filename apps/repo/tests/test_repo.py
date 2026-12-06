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


if __name__ == "__main__":
    unittest.main()
