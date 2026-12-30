"""Drive the real terminal, filesystem, edit history and recovery path."""

import fcntl
import os
from pathlib import Path
import pty
import re
import select
import signal
import struct
import subprocess
import sys
import tempfile
import termios
import time
import unittest

SHX = Path(__file__).resolve().parents[1] / "bin/shx"
ESC = b"\x1b"
FRAME_END = ESC + b"[?2026l"
PAGE_UP = ESC + b"[5~"
PAGE_DOWN = ESC + b"[6~"
WRITE = b":wq\r"


class Session:
    def __init__(self, path):
        self.master, slave = pty.openpty()
        self.resize(12, 72)
        self.process = subprocess.Popen(
            [SHX, path], stdin=slave, stdout=slave, stderr=slave,
            env=dict(os.environ, XDG_STATE_HOME=str(path.parent)),
        )
        os.close(slave)
        self.output = b""

    def resize(self, rows, cols):
        fcntl.ioctl(self.master, termios.TIOCSWINSZ, struct.pack("HHHH", rows, cols, 0, 0))

    def expect(self, text):
        deadline = time.monotonic() + 4
        data = b""
        while text not in data and time.monotonic() < deadline:
            if select.select([self.master], [], [], 0.1)[0]:
                try:
                    data += os.read(self.master, 65536)
                except OSError:
                    break
        self.output += data
        if text not in data:
            raise AssertionError((text, self.output[-800:]))
        return data

    def send(self, keys):
        os.write(self.master, keys)

    def frame(self, keys):
        self.send(keys)
        return self.expect(FRAME_END)

    def repaint(self):
        # SIGWINCH requests a complete frame even with unchanged geometry.
        self.process.send_signal(signal.SIGWINCH)
        return self.expect(FRAME_END)

    def finish(self, keys=WRITE):
        self.send(keys)
        self.expect(b"\x1b[?1049l")
        assert self.process.wait(timeout=3) == 0, self.output[-500:]

    def kill(self):
        self.process.kill()
        self.process.wait(timeout=3)

    def close(self):
        if self.process.poll() is None:
            self.kill()
        os.close(self.master)


class TestEditor(unittest.TestCase):
    def setUp(self):
        tmp = tempfile.TemporaryDirectory()
        self.addCleanup(tmp.cleanup)
        self.root = Path(tmp.name)
        self.path = self.root / "example.adb"

    def start(self, content=None, ready=b"NORMAL"):
        if content is not None:
            self.path.write_bytes(content)
        s = Session(self.path)
        self.addCleanup(s.close)
        s.expect(ready)
        return s

    def snapshots(self):
        return list((self.root / "shx").glob("*.recover"))

    def test_edit(self):
        for before, keys, after in [
            ("abc", b"\x1b[200~:q!\n  text\x1b[201~", ":q!\n  textabc"),
            ("abc", b"i\x1b[200~hi\n  :wq\x1b[201~" + ESC + b"u", "abc"),
            ("abc", b"vlcHi" + ESC, "Hic"),
            ("abc", b"llvhd", "a"),
            ("abc", b"vllrZ", "ZZZ"),
            ("abc", b"%d", ""),
            ("", b"ia\tb\rc\x7fd" + ESC, "a\tb\nd"),
            ("one two", b"6li\x17" + ESC, "one o"),
            ("one αβ\t tail", b"8li\x17X" + ESC, "one Xtail"),
            ("one.two", b"A\x17\x17" + ESC, "one"),
            ("one two", b"A\x17new" + ESC + b"u", "one two"),
            ("abc", b"i\x17X" + ESC, "Xabc"),
            ("abc", b"l\x17i\x1b[200~\x17\x1b[201~" + ESC, "abc"),
            ("one two three", b"wd", "two three"),
            ("one two three", b"2wd", "three"),
            ("one two three", b"wwd", "one three"),
            ("one two three", b"ed", " two three"),
            ("one two three", b"glbd", "one two "),
            ("one\ntwo\nthree\n", b"2xd", "three\n"),
            ("one\ntwo\nthree\n", b"xxd", "three\n"),
            ("a\nb\n", b"xyjp", "a\nb\na\n"),
            ("a\nb", b"xyjp", "a\nb\na\n"),
            ("a\nb\nc", b"3ggrX", "a\nb\nX"),
            ("a\nb\nc", b"262144" + PAGE_DOWN + b"rX", "a\nb\nX"),
            ("a\nb\nc", b"i!" + PAGE_DOWN + b"?" + ESC, "!a\nb\nc?"),
            ("a\nb\nc", b"i!" + PAGE_DOWN + b"?" + ESC + b"u", "a\nb\nc"),
            ("a\nb\nc", b"gev" + PAGE_UP + b"d", ""),
            ("  a\nb", b"ohello" + ESC, "  a\n  hello\nb"),
            ("  a\nb", b"Ob" + ESC, "  b\n  a\nb"),
            ("abcdef\nx\n123456", b"4ljjrQ", "abcdef\nx\n1234Q6"),
            ("abc", b"i123" + ESC + b"u", "abc"),
            ("abc", b"i123" + ESC + b"uU", "123abc"),
            ("abc", b"%cde" + ESC + b"uU", "de"),
            ("abc", b"duiX" + ESC + b"U", "Xabc"),
            ("a b a b", b"/b\rNcz" + ESC, "a b a z"),
            ("a b a b", b"/b\rnncz" + ESC, "a z a b"),
            ("abc", b"l/xyz\rrQ", "aQc"),
            ("abc", b"llvhdurX", "aXX"),
            ("abc", b"lI." + ESC + b"urX", "Xbc"),
            ("abc", b"lvA." + ESC + b"urX", "aXX"),
            ("abc", b"\x1b[200~:q!\x1b[201~u", "abc"),
            ("a b a b", b"/b\rncz" + ESC, "a b a z"),
            ("αβ界", b"lci" + ESC, "αi界"),
            ("a\r\nb\r\n", b"oj" + ESC, "a\r\nj\r\nb\r\n"),
            ("a", b"a" + "É界🙂".encode() + ESC, "aÉ界🙂"),
        ]:
            with self.subTest(before=before, keys=keys):
                s = self.start(before.encode())
                s.finish(keys + WRITE)
                self.assertEqual(self.path.read_bytes(), after.encode())

    def test_soft_wrap(self):
        # 72 columns minus the gutter leaves 69. The last word would
        # straddle the margin. Only the first row gets a line number.
        content = b"a" * 64 + b" hello world\r\nnext"
        s = self.start(content)
        frame = re.sub(rb"\x1b\[[0-9;]*m", b"", s.output)
        self.assertIn(b"\x1b[2;1H   hello world", frame)
        self.assertIn(b"\x1b[3;1H 2 next", frame)
        s.send(b"j")
        s.expect(b"66")
        s.finish()
        self.assertEqual(self.path.read_bytes(), content)

        # Whole-line commands still use the original file lines.
        self.start(content).finish(b"jxd" + WRITE)
        self.assertEqual(self.path.read_bytes(), b"next")

    def test_nonumber(self):
        content = b"a" * 72 + b"tail\nnext"
        s = self.start(content)
        s.send(b":nonumber\r")
        s.expect(b"Line numbers hidden")
        # Force a full repaint and check that text fills the former gutter.
        s.resize(10, 72)
        s.process.send_signal(signal.SIGWINCH)
        frame = re.sub(rb"\x1b\[[0-9;]*m", b"", s.expect(b"\x1b[10;1H"))
        self.assertIn(b"\x1b[1;1H" + b"a" * 72 + b"\x1b[2;1Htail", frame)
        self.assertIn(b"\x1b[3;1Hnext", frame)
        s.finish(b":q\r")

        # A new session restores numbers. A motion in the same input
        # burst as the command must already see the wider layout.
        s = self.start()
        frame = re.sub(rb"\x1b\[[0-9;]*m", b"", s.output)
        self.assertIn(b"\x1b[1;1H 1 " + b"a" * 69, frame)
        s.finish(b":nonumber\rjrX" + WRITE)
        self.assertEqual(self.path.read_bytes(), b"a" * 72 + b"Xail\nnext")

    def test_nowrap(self):
        first = b"a" * 80 + b"finish"
        content = first + b"\nnext"
        s = self.start(content)
        s.send(b":nowrap\r")
        s.expect(b"Soft wrapping disabled")
        s.send(b"gl")
        s.expect(b"finish")
        s.finish(b"ghjrX" + WRITE)
        self.assertEqual(self.path.read_bytes(), first + b"\nXext")

        # The option lasts for this session only.
        self.start(content).finish(b"jrX" + WRITE)
        self.assertEqual(self.path.read_bytes(), b"a" * 69 + b"X" + content[70:])

    def test_wrapped_motions(self):
        for content, keys, expected in [
            # A wide glyph cannot start in the last available cell.
            ("a" * 68 + "界b", b"jrX", "a" * 68 + "Xb"),
            # Keep the display column across a wrap, a tab and a short row.
            ("a" * 69 + "\tx\nab\n012345", b"4ljjjrX", "a" * 69 + "\tx\nab\n0123X5"),
            # Edits, motion and command submission in the same input burst.
            ("end", b"i" + b"a" * 69 + ESC + b"ghjrX", "a" * 69 + "Xnd"),
            ("a" * 75 + "\nend", b":nowrap\rjrX", "a" * 75 + "\nXnd"),
            # After disabling wrapping, use the current file column.
            ("a" * 75 + "\n" + "b" * 70, b"j:nowrap\rjrX",
             "a" * 75 + "\n" + "b" * 69 + "X"),
            ("a" * 69 + "abcd", b"glkrX", "aaaaX" + "a" * 64 + "abcd"),
            ("a" * 69 + "\tx", b"4ljrX", "a" * 69 + "\tX"),
            ("a" * 76, b"vjd", "a" * 6),
            ("a" * 710, PAGE_DOWN + b"rX", "a" * 690 + "X" + "a" * 19),
        ]:
            with self.subTest(keys=keys):
                self.start(content.encode()).finish(keys + WRITE)
                self.assertEqual(self.path.read_bytes(), expected.encode())

    def test_wrap_resize(self):
        s = self.start(b"a" * 55)
        s.resize(6, 28)
        s.process.send_signal(signal.SIGWINCH)
        s.expect(b"\x1b[6;1H")
        s.finish(b"2jrX" + WRITE)
        self.assertEqual(self.path.read_bytes(), b"a" * 50 + b"Xaaaa")

    def test_position_view(self):
        lines = [b"line%02d" % i for i in range(1, 41)]
        s = self.start(b"\n".join(lines), ready=FRAME_END)
        for keys, row, line in [
            (b"20zz", 6, 20), (b"zt", 1, 20), (b"zb", 10, 20),
            (b"zz", 6, 20), (b"25zt", 1, 25), (b"30zb", 10, 30),
            (b"10gg", 6, 10), (b"/line35\r", 6, 35), (b"40zt", 1, 40),
        ]:
            with self.subTest(keys=keys):
                s.frame(keys)
                frame = re.sub(rb"\x1b\[[0-9;]*m", b"", s.repaint())
                self.assertIn(b"\x1b[%d;1H %d line%02d" % (row, line, line), frame)
        # Paging down at EOF must not scroll back to the last full page.
        s.frame(PAGE_DOWN + b"l")
        self.assertIn(b"\x1b[1;1H 40 line40", re.sub(rb"\x1b\[[0-9;]*m", b"", s.repaint()))
        # An uncounted view command preserves the selection and its direction.
        s.finish(b"lvhhzzd" + WRITE)
        lines[-1] = b"e40"
        self.assertEqual(self.path.read_bytes(), b"\n".join(lines))

    def test_wrapped_view(self):
        # A file-line count ignores the ten screen rows above the target.
        content = b"a" * 680 + b"\n" + b"b" * 69 + b"tail"
        s = self.start(content, ready=FRAME_END)
        s.frame(b"2zz")
        frame = re.sub(rb"\x1b\[[0-9;]*m", b"", s.repaint())
        self.assertIn(b"\x1b[6;1H 2 bbb", frame)
        s.frame(b"jzt")
        frame = re.sub(rb"\x1b\[[0-9;]*m", b"", s.repaint())
        self.assertIn(b"\x1b[1;1H   tail", frame)
        s.finish(b":q\r")

    def test_eink(self):
        lines = [b"procedure Line%02d is" % i for i in range(1, 21)]
        s = self.start(b"\n".join(lines), ready=FRAME_END)
        s.frame(b":eink\r")
        s.frame(b"vl")
        raw = s.repaint()
        self.assertNotRegex(raw, rb"(38|48);")
        self.assertIn(b"\x1b[0;1;4mp", raw)  # bold keyword, selected
        self.assertIn(b"\x1b[0;7mr", raw)    # inverse cursor
        s.frame(ESC + b"10zb")
        s.frame(b"j")
        frame = re.sub(rb"\x1b\[[0-9;]*m", b"", s.repaint())
        self.assertIn(b"\x1b[1;1H  8 procedure", frame)
        self.assertIn(b"\x1b[4;1H 11 procedure", frame)
        # Cross the upper edge to recover the previous page.
        s.frame(b"4k")
        frame = re.sub(rb"\x1b\[[0-9;]*m", b"", s.repaint())
        self.assertIn(b"\x1b[1;1H  1 procedure", frame)
        s.frame(b":noeink\r")
        self.assertIn(b"38;5;141m", s.repaint())
        s.finish(b":q\r")

    def test_eink_typing_at_end(self):
        content = b"row\n" * 9 + b"end"
        s = self.start(content, ready=FRAME_END)
        s.frame(b":eink\r10zbA")
        s.frame(b"\rnew")
        frame = re.sub(rb"\x1b\[[0-9;]*m", b"", s.repaint())
        self.assertIn(b"\x1b[4;1H 11 new", frame)
        s.finish(ESC + WRITE)
        self.assertEqual(self.path.read_bytes(), content + b"\nnew")

    def test_small_redraw(self):
        s = self.start("abcdefghijk 界".encode(), ready=FRAME_END)
        s.frame(b"8l")
        # Crossing column 9 to 10 leaves both the filename and the wide
        # glyph untouched. Only the cursor pair and two digits are sent.
        diff = re.sub(rb"\x1b\[[?0-9;]*[A-Za-z]", b"", s.frame(b"l"))
        self.assertEqual(diff, b"ij10")
        s.finish(b":q\r")

    def test_page_motion(self):
        # The 12-row terminal displays ten lines. Paging from the first
        # row should reveal line 20 and carry the column past a short line.
        lines = [b"abc"] * 30
        lines[10] = b"x"
        lines[19] = b"bottom"
        s = self.start(b"\n".join(lines))
        s.send(b"2l" + PAGE_DOWN)
        s.expect(b"bottom")
        s.finish(PAGE_DOWN + b"rZ2" + PAGE_UP + b"rA" + WRITE)
        lines[20] = b"abZ"
        lines[0] = b"abA"
        self.assertEqual(self.path.read_bytes(), b"\n".join(lines))

    def test_page_after_resize(self):
        s = self.start(b"a\nb\nc\nd\ne\nf\ng\nh\ni\nj\nk")
        s.resize(6, 28)
        s.process.send_signal(signal.SIGWINCH)
        s.expect(b"\x1b[6;1H")
        s.finish(b"v2" + PAGE_DOWN + b"d" + WRITE)
        self.assertEqual(self.path.read_bytes(), b"\nj\nk")

    def test_history_eviction(self):
        # 130 replacements fill the entry budget. Large documents instead
        # hit the text budget after sixteen complete snapshots.
        for count, retained, size in [(130, 128, 4), (18, 16, 262144)]:
            with self.subTest(size=size):
                s = self.start(b"_" * size)
                chars = bytes(65 + i % 26 for i in range(count))
                s.finish(b"".join(b"r" + bytes([c]) for c in chars)
                         + b"u" * count + WRITE)
                self.assertEqual(self.path.read_bytes(),
                                 bytes([chars[count - retained - 1]]) + b"_" * (size - 1))

    def test_draft_text_and_selection(self):
        original = "ab界🙂\r\n".encode()
        self.start(original).finish(b"rX3lvhh:stash\r")
        snapshot, = self.snapshots()
        self.assertEqual(snapshot.read_bytes()[64:], " 4 2\nXb界🙂\r\n".encode())
        self.start(ready=b"Recovery").finish(b"r;rZ" + WRITE)
        self.assertEqual(self.path.read_bytes(), "XZ界🙂\r\n".encode())

    def test_corrupt_draft(self):
        self.start(b"disk").finish(b"ix" + ESC + b":stash\r")
        snapshot, = self.snapshots()
        prefix = snapshot.read_bytes()[:64]
        for data in (b" 0 1\nx", b" 999999999 1\nx", b" 1 3\nx", b" 1 1\n\xff"):
            snapshot.write_bytes(prefix + data)
            s = self.start(ready=b"Recovery")
            s.send(b"r")
            s.expect(b"RECOVERY")
            s.finish(b"q")
            self.assertEqual(snapshot.read_bytes(), prefix + data)
            self.assertEqual(self.path.read_bytes(), b"disk")

    def test_capacity(self):
        content = b"a" * 262144
        s = self.start(content)
        s.send(b"262144geib")
        s.expect(b"Buffer full")
        s.finish(ESC + WRITE)
        self.assertEqual(self.path.read_bytes(), content)

    def test_stash_new_file(self):
        self.start().finish(b"ihello" + ESC + b":stash\r")
        self.assertFalse(self.path.exists())
        self.start(ready=b"Recovery").finish(b"r" + WRITE)
        self.assertEqual(self.path.read_bytes(), b"hello")

    def test_new_file_conflict(self):
        s = self.start()
        self.path.write_bytes(b"created elsewhere")
        s.send(b"idraft" + ESC + WRITE)
        s.expect(b"save refused")
        s.finish(b":stash\r")
        self.assertEqual(self.path.read_bytes(), b"created elsewhere")
        self.assertTrue(self.snapshots())

    def test_save_point(self):
        s = self.start(b"abc")
        s.send(b"rX:w\ru:q\r")
        s.expect(b"Unsaved changes")
        s.finish(b"U:q\r")
        self.assertEqual(self.path.read_bytes(), b"Xbc")
        self.assertFalse(self.snapshots())

    def test_no_overwrite_on_quit(self):
        s = self.start(b"before")
        s.send(b"%cafter" + ESC + b":q\r")
        s.expect(b"Unsaved changes")
        s.finish(b":q!\r")
        self.assertEqual(self.path.read_bytes(), b"before")
        self.assertFalse(self.snapshots())

    def test_recovery(self):
        s = self.start(b"abc")
        s.send(b"ixyz")
        s.expect(b"INSERT")
        for _ in range(80):
            if self.snapshots():
                break
            time.sleep(0.05)
        s.kill()
        self.assertEqual(self.path.read_bytes(), b"abc")
        snapshot, = self.snapshots()
        self.assertEqual(snapshot.stat().st_mode & 0o777, 0o600)
        self.start(ready=b"Recovery").finish(b"q")
        self.start(ready=b"Recovery").finish(b"rrZ" + WRITE)
        self.assertEqual(self.path.read_bytes(), b"xyzZbc")
        self.assertFalse(self.snapshots())

    def test_external_change(self):
        s = self.start(b"before")
        self.path.write_bytes(b"other")
        s.send(b"ix" + ESC + WRITE)
        s.expect(b"save refused")
        s.process.terminate()
        self.assertEqual(s.process.wait(timeout=3), 0)
        self.assertEqual(self.path.read_bytes(), b"other")
        self.start(ready=b"Disk changed").finish(b"d:q\r")
        self.assertFalse(self.snapshots())

    def test_new_file(self):
        self.start().finish(b"ihello" + ESC + WRITE)
        self.assertEqual(self.path.read_bytes(), b"hello")
        self.path.chmod(0o750)
        self.start().finish(b"rH" + WRITE)
        self.assertEqual(self.path.stat().st_mode & 0o777, 0o750)

    def test_refusals(self):
        for data in [b"a\0b", b"\xff", b"a\r\nb\n", b"a" * 262145]:
            self.path.write_bytes(data)
            s = self.start(ready=b"shx:")
            self.assertNotEqual(s.process.wait(timeout=3), 0)
            self.assertEqual(self.path.read_bytes(), data)
        self.path.unlink()
        self.path.symlink_to("other")
        self.start(ready=b"shx:")

    def test_syntax_resize_and_lock(self):
        s = self.start(b"procedure A is\n" + b"null;\n" * 70)
        self.assertIn(b"38;5;141m", s.output)
        self.start(ready=b"already open")
        s.resize(6, 28)
        s.process.send_signal(signal.SIGWINCH)
        s.expect(b"\x1b[6;1H")
        s.finish(b"70ggrX" + WRITE)
        self.assertIn(b"Xull;", self.path.read_bytes())


if __name__ == "__main__":
    if sys.argv[1:] and not sys.argv[1].startswith("-"):
        SHX = Path(sys.argv.pop(1)).resolve()
    unittest.main()
