"""Binary fixtures, stream behavior, and optional independent comparisons."""
from __future__ import annotations

import argparse
import base64
import random
import selectors
import subprocess
import sys
import tempfile
from pathlib import Path

ROOT = Path(__file__).resolve().parents[3]
sys.path.insert(0, str(ROOT / "tools"))
import clitest

EXE = clitest.binary("DISPLAY_BIN", ROOT / "apps/display/bin/ion-display")
FIXTURES = ROOT / "libs/ion/tests/fixtures/iontestdata"
BVM = bytes.fromhex("e00100ea")
CHECKS = clitest.Checks()


def varuint(value):
    groups = [0x80 | (value & 127)]
    value >>= 7
    while value:
        groups.append(value & 127)
        value >>= 7
    return bytes(reversed(groups))


def wrap(code, payload):
    size = len(payload)
    return bytes([code * 16 + min(size, 14)]) + (varuint(size) if size >= 14 else b"") + payload


def run(data=b"", *args):
    return subprocess.run([EXE, *args], input=data, capture_output=True, timeout=10)


def basic():
    for size in [0, 1, 2, 3, 4, 5, 255, 256, 257]:
        data = bytes(i % 256 for i in range(size))
        blob = run(BVM + wrap(10, data))
        expected = b"{{" + base64.b64encode(data) + b"}}\n"
        CHECKS.ok(blob.returncode == 0 and blob.stdout == expected, blob)
    for path in sorted((FIXTURES / "good").rglob("*.10n")):
        result = run(path.read_bytes())
        if path.name == "item1.10n":
            CHECKS.ok(result.returncode != 0 and b"MISSING_SYMBOL_TABLE" in result.stderr, path)
        else:
            CHECKS.ok(result.returncode == 0, (path, result.stderr))
    for path in sorted((FIXTURES / "bad").rglob("*.10n")):
        result = run(path.read_bytes())
        CHECKS.ok(result.returncode != 0 and b"raised " not in result.stderr, (path, result.stderr))
    for source, expected in [(b"\x20", b"0\n"), (b"\x11", b"true\n"),
                             (b"\xb2\x20\x11", b"[\n  0,\n  true\n]\n")]:
        result = run(BVM + source)
        CHECKS.ok(result.returncode == 0 and result.stdout == expected, result)
    for source in [b"{}", BVM[:1], BVM[:3], BVM + b"\x8e\x85ab",
                   bytes.fromhex("e00101ea"), BVM + b"\xee\x00\x00\x00\x00\x80"]:
        result = run(source)
        CHECKS.ok(result.returncode != 0 and b"raised " not in result.stderr, result)
    CHECKS.ok(run().returncode == 0)
    CHECKS.ok(run(b"", "--help").stdout.startswith(b"Usage:"))
    CHECKS.ok(run(b"", "--unknown").returncode != 0)
    CHECKS.ok(run(b"", "--help", "extra", "extra").returncode != 0)
    CHECKS.ok(run(b"", "--help", "--type").returncode != 0)
    CHECKS.ok(run(b"", "--type", "/nonexistent/ion/input").returncode == 0)
    CHECKS.ok(run(b"", "--type", "-").stdout == run(b"", "--type").stdout)
    CHECKS.ok(run(b"", "--ion", "--type").stdout == run(b"", "--type").stdout)
    CHECKS.ok(run(b"", "/nonexistent/ion/input").returncode != 0)
    contract = run(b"", "--type")
    CHECKS.ok(contract.returncode == 0 and contract.stdout.startswith(BVM))
    CHECKS.ok(b"stdout" in run(contract.stdout).stdout)
    CHECKS.ok(run(BVM + b"\x20" + BVM + b"\x11").stdout == b"0\ntrue\n")
    controls = run(BVM + b"\x82\x1ba")
    CHECKS.ok(b"\x1b" not in controls.stdout and b"\\x1b" in controls.stdout)
    for source in [bytes.fromhex("e58183d28a0f"), bytes.fromhex("e48283aad0")]:
        CHECKS.ok(run(BVM + source).returncode != 0, "invalid SID inside a symbol table")
    CHECKS.ok(run(BVM + bytes.fromhex("e68183d386b1d0") + b"\x20").stdout == b"0\n",
              "ignore an import without a name")
    nested = b"\x20"
    for _ in range(129):
        nested = wrap(11, nested)
    CHECKS.ok(b"RESOURCE_LIMIT" in run(BVM + nested).stderr)
    oversized = BVM + b"\x8e" + varuint(16 * 1024 * 1024 + 1)
    CHECKS.ok(b"RESOURCE_LIMIT" in run(oversized).stderr)
    annotations = wrap(14, varuint(33) + b"\x84" * 33 + b"\x20")
    CHECKS.ok(b"RESOURCE_LIMIT" in run(BVM + annotations).stderr)
    with tempfile.NamedTemporaryFile() as f:
        f.write(BVM + b"\x20"); f.flush()
        CHECKS.ok(run(b"", f.name).stdout == b"0\n")
    # A complete value must appear before the producer closes its pipe.
    p = subprocess.Popen([EXE], stdin=subprocess.PIPE, stdout=subprocess.PIPE, stderr=subprocess.PIPE)
    try:
        for byte in BVM + b"\x20":
            p.stdin.write(bytes([byte])); p.stdin.flush()
        with selectors.DefaultSelector() as selector:
            selector.register(p.stdout, selectors.EVENT_READ)
            CHECKS.ok(bool(selector.select(timeout=3)), "display waited for EOF")
        CHECKS.ok(p.stdout.read(2) == b"0\n")
        p.stdin.close()
        CHECKS.ok(p.wait(timeout=3) == 0)
    finally:
        if p.poll() is None:
            p.kill(); p.wait()


def presentation_reference():
    from amazon.ion import simpleion
    def binary(text):
        return simpleion.dumps(simpleion.loads(text, single_value=False), sequence_as_stream=True)
    def same(text):
        data = binary(text)
        result = run(data)
        generic = run(data, "--ion")
        CHECKS.ok(result.returncode == 0 and result.stdout == generic.stdout, result)
    for text in [
        'unknown::{path:{raw:{{YQ==}}},kind:file}',
        'extra::filesystem_entry_v1::{path:{raw:{{YQ==}}},kind:file}',
        'filesystem_entry_v1::{path:{raw:{{YQ==}}},kind:file,extra:true}',
        'filesystem_entry_v1::{path:{raw:{{YQ==}},text:"different"},kind:file}',
        'filesystem_entry_v1::{path:{raw:{{YQ==}}},kind:file,kind:file}',
        'filesystem_entry_v1::{path:{raw:{{YQ==}}},kind:weird}',
        'filesystem_tree_v1::{path:{raw:{{Lg==}}},kind:directory,children:[]}',
        'filesystem_tree_v1::{path:{raw:{{Lg==}}},kind:directory,children:[unknown::{}],complete:true}',
        'command_help_v1::{usage:"oops"}',
    ]:
        same(text)
    # Struct field order is not significant; a child list may precede the path.
    source = ('filesystem_tree_v1::{children:['
              'filesystem_tree_v1::{kind:file,path:{raw:{{YQ==}}}}],'
              'complete:false,kind:directory,path:{raw:{{Lg==}}}} 123')
    result = run(binary(source))
    CHECKS.ok(result.returncode == 0 and result.stdout == b'[directory] "." [incomplete]\n`-- [file] "a"\n123\n', result)
    result = run(binary('filesystem_entry_v1::{kind:file,path:{raw:{{G/8K}}}}'))
    CHECKS.ok(result.returncode == 0 and result.stdout == b'[file] "\\x1b\\xff\\x0a"\n', result)
    # Whole-value validation precedes pretty output, even on a shape that could
    # otherwise hide malformed nested values or an invalid symbol identifier.
    data = binary('filesystem_tree_v1::{path:{raw:{{Lg==}}},kind:directory,children:[],complete:true}')
    CHECKS.ok(run(data[:-1]).returncode != 0 and run(data[:-1]).stdout == b"")
    data = binary('filesystem_tree_v1::{path:{raw:{{Lg==}}},kind:directory,children:[filesystem_tree_v1::{path:{raw:{{YQ==}}},kind:file}],complete:true}')
    # The final one-byte symbol is the child's kind. Change its SID to one
    # outside the local table without damaging the enclosing lengths.
    index = data.rfind(b"\x71")
    CHECKS.ok(index >= 0)
    corrupted = data[:index + 1] + b"\xff" + data[index + 2:]
    result = run(corrupted)
    CHECKS.ok(result.returncode != 0 and result.stdout == b"" and b"INVALID_DATA" in result.stderr, result)
    # Complete specialized values must appear before the producer closes.
    data = binary('filesystem_entry_v1::{path:{raw:{{YQ==}}},kind:file}')
    p = subprocess.Popen([EXE], stdin=subprocess.PIPE, stdout=subprocess.PIPE, stderr=subprocess.PIPE)
    try:
        for byte in data:
            p.stdin.write(bytes([byte])); p.stdin.flush()
        with selectors.DefaultSelector() as selector:
            selector.register(p.stdout, selectors.EVENT_READ)
            CHECKS.ok(bool(selector.select(timeout=3)), "specialized display waited for EOF")
        CHECKS.ok(p.stdout.read(11) == b'[file] "a"\n')
        p.stdin.close()
        CHECKS.ok(p.wait(timeout=3) == 0)
    finally:
        if p.poll() is None:
            p.kill(); p.wait()
    # Help prose also escapes terminal controls and bidirectional Unicode.
    text = ('command_help_v1::{command:"x",summary:"safe\\x1b\\u202e",usage:"x",'
            'arguments:[],options:[],examples:[]}')
    result = run(binary(text))
    CHECKS.ok(result.returncode == 0 and b"\x1b" not in result.stdout and b"\xe2\x80\xae" not in result.stdout, result)
    CHECKS.ok(b"\\x1b" in result.stdout)

def reference(corpus):
    from amazon.ion import simpleion
    from amazon.ion.equivalence import ion_equals
    def loads(data):
        # The native reader normalizes superfluous timestamp offsets correctly;
        # the Python reader supports exponents beyond native integer ranges.
        simpleion.c_ext = True
        try:
            return simpleion.loads(data, single_value=False)
        except Exception:
            simpleion.c_ext = False
            try:
                return simpleion.loads(data, single_value=False)
            finally:
                simpleion.c_ext = True

    def compare(binary):
        expected = loads(binary)
        result = run(binary, "--ion")
        CHECKS.ok(result.returncode == 0, result.stderr)
        actual = loads(result.stdout)
        CHECKS.ok(ion_equals(expected, actual), (expected, actual, result.stdout))

    for path in sorted((FIXTURES / "good").rglob("*.10n")):
        if path.name != "item1.10n":
            compare(path.read_bytes())
    for text in [
        "null null.int null.struct true false 0 -1 123456789012345678901234567890",
        "1.20 -0.00 1d9999 -0e0 0e0 1e0 0.1e0 +inf -inf nan",
        'ann::{a:1,a:2,b:[foo,"hi\\n\\u00e9",{{YWJj}},{{"\\x00\\xff"}}],c:(a + b)}',
        "2000T 2000-01T 2000-02-29 2000-02-29T23:59:59.123+01:00",
    ]:
        compare(simpleion.dumps(simpleion.loads(text, single_value=False), sequence_as_stream=True))
    rng = random.Random(20261018)
    for width in [4, 8]:
        for _ in range(200):
            compare(BVM + bytes([0x40 + width]) + rng.getrandbits(width * 8).to_bytes(width, "big"))
    if corpus:
        rejected = []
        for path in sorted((Path(corpus) / "iontestdata/good").rglob("*.ion")):
            try:
                # Some text fixtures request enormous shared-table catalogs.
                # Do not fall back to allocating those placeholder tables.
                simpleion.c_ext = True
                expected = simpleion.loads(path.read_bytes(), single_value=False)
            except Exception as exc:
                rejected.append((str(path), str(exc)))
                continue
            compare(simpleion.dumps(expected, sequence_as_stream=True))
        for path, reason in rejected:
            print(f"REFERENCE REJECTED: {path}: {reason}")
        print(f"Reference rejected {len(rejected)} text fixtures; these were not validated.")


if __name__ == "__main__":
    parser = argparse.ArgumentParser()
    parser.add_argument("--reference", action="store_true")
    parser.add_argument("--corpus", help="optional full upstream ion-tests checkout")
    args = parser.parse_args()
    basic()
    if args.reference:
        presentation_reference()
        reference(args.corpus)
    CHECKS.passed("display checks" + (" including independent reference" if args.reference else ""))
