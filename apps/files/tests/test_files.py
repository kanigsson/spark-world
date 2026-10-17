"""Filesystem behavior, discovery, and independent Ion/ISL validation."""
from __future__ import annotations

import argparse
import base64
import os
import re
import subprocess
import sys
import tempfile
from pathlib import Path

ROOT = Path(__file__).resolve().parents[3]
sys.path.insert(0, str(ROOT / "tools"))
import clitest

FILES = clitest.binary("FILES_BIN", ROOT / "apps/files/bin/files")
DISPLAY = clitest.binary("DISPLAY_BIN", ROOT / "apps/display/bin/display")
CHECKS = clitest.Checks()
BVM = bytes.fromhex("e00100ea")


def run(*args, cwd=None):
    return subprocess.run([FILES, *args], cwd=cwd, input=b"unused stdin", capture_output=True, timeout=5)


def render(data):
    result = subprocess.run([DISPLAY], input=data, capture_output=True, timeout=5)
    CHECKS.ok(result.returncode == 0, result.stderr)
    return result.stdout.decode("ascii")


def raw_paths(data):
    return [base64.b64decode(raw) for raw in re.findall(r"'raw': \{\{([^}]*)\}\}", render(data))]


def discovery_without_input(args):
    p = subprocess.Popen(args, stdin=subprocess.PIPE, stdout=subprocess.PIPE, stderr=subprocess.PIPE)
    try:
        CHECKS.ok(p.wait(timeout=3) == 0, "discovery read stdin or accessed an operand")
        return p.stdout.read()
    finally:
        p.stdin.close()
        if p.poll() is None:
            p.kill(); p.wait()


def basic(directory):
    root = Path(directory)
    (root / "z-file").write_bytes(b"abc")
    (root / "a-file").write_bytes(b"")
    (root / ".hidden").write_bytes(b"hidden")
    (root / "nested").mkdir()
    (root / "nested/inner").write_bytes(b"not traversed")
    (root / "link-dir").symlink_to("nested", target_is_directory=True)
    (root / "dangling").symlink_to("missing")
    os.mkfifo(root / "pipe")
    names = [b"bad-\xff", b"line\nbreak", b"escape-\x1b", "caf\u00e9".encode(), b"--metadata"]
    for name in names:
        fd = os.open(os.fsencode(root) + b"/" + name, os.O_WRONLY | os.O_CREAT, 0o600)
        os.close(fd)
    expected = sorted([b"a-file", b"z-file", b"nested", b"link-dir", b"dangling", b"pipe", *names])
    result = run(cwd=root)
    CHECKS.ok(result.returncode == 0 and result.stderr == b"", result)
    CHECKS.ok(raw_paths(result.stdout) == [b"./" + name for name in expected])
    text = render(result.stdout)
    CHECKS.ok("inner" not in text and "filesystem_entry_v1" in text)
    CHECKS.ok("'size':" not in text)
    CHECKS.ok("'kind': 'special'" in text and text.count("'kind': 'symlink'") == 2)
    CHECKS.ok("\x1b" not in text and "\\x1b" in text)
    CHECKS.ok(run("-a", cwd=root).stdout == run("--all", cwd=root).stdout)
    CHECKS.ok(raw_paths(run("--all", cwd=root).stdout) == [b"./" + name for name in sorted([*expected, b".hidden"])])
    CHECKS.ok(raw_paths(run(".hidden", cwd=root).stdout) == [b".hidden"])
    CHECKS.ok(raw_paths(run("nested/", cwd=root).stdout) == [b"nested/inner"])
    CHECKS.ok(raw_paths(run("link-dir", cwd=root).stdout) == [b"link-dir"])
    CHECKS.ok(raw_paths(run("--", "--metadata", cwd=root).stdout) == [b"--metadata"])
    CHECKS.ok(raw_paths(run("z-file", "a-file", cwd=root).stdout) == [b"z-file", b"a-file"])
    metadata = run("--metadata", "z-file", "a-file", cwd=root)
    CHECKS.ok(metadata.returncode == 0 and metadata.stderr == b"")
    CHECKS.ok("'size': 3" in render(metadata.stdout) and "'size': 0" in render(metadata.stdout))
    CHECKS.ok("filesystem_entry_metadata_v1" in render(metadata.stdout))
    with (root / "sparse").open("wb") as f:
        f.truncate(5 * 1024**3)
    CHECKS.ok("'size': 5368709120" in render(run("--metadata", "sparse", cwd=root).stdout))
    (root / "empty").mkdir()
    CHECKS.ok(run("empty", cwd=root).stdout == BVM)
    partial = run("a-file", "not-found", "z-file", cwd=root)
    CHECKS.ok(partial.returncode != 0 and partial.stderr)
    CHECKS.ok(raw_paths(partial.stdout) == [b"a-file", b"z-file"])
    CHECKS.ok(b"\x1b" not in run("missing-\x1b", cwd=root).stderr)
    empty_operand = run("", cwd=root)
    CHECKS.ok(empty_operand.returncode != 0 and b"raised " not in empty_operand.stderr)
    for args in [("--tree",), ("--unknown", "--help"), ("--help", "--type"), ("--type", "--unknown")]:
        invalid = run(*args, cwd=root)
        CHECKS.ok(invalid.returncode != 0 and invalid.stdout == b"" and invalid.stderr, args)
    contract = run("--type", "not-found", cwd=root)
    CHECKS.ok(contract.returncode == 0 and contract.stderr == b"")
    CHECKS.ok(contract.stdout == run("--all", "--type", cwd=root).stdout)
    CHECKS.ok(contract.stdout != run("--metadata", "--type", cwd=root).stdout)
    CHECKS.ok("'type': 'document'" in render(contract.stdout))
    CHECKS.ok("'size':" not in render(contract.stdout))
    CHECKS.ok("'size':" in render(run("--metadata", "--type", cwd=root).stdout))
    help_result = run("--help", "not-found", cwd=root)
    CHECKS.ok(help_result.returncode == 0 and help_result.stderr == b"")
    CHECKS.ok(help_result.stdout == run("-h", cwd=root).stdout)
    help_text = render(help_result.stdout)
    CHECKS.ok("command_help_v1" in help_text and "'changes_type': true" in help_text)
    for args in [[FILES, "--help", "/missing/path"], [FILES, "--type", "/missing/path"],
                 [DISPLAY, "--type", "/missing/path"], [DISPLAY, "--help", "/missing/path"]]:
        CHECKS.ok(bool(discovery_without_input(args)))
    # The display operand selects file input in the normal execution contract.
    input_contract = subprocess.run([DISPLAY, "--type", "missing"], capture_output=True, timeout=3)
    CHECKS.ok(input_contract.returncode == 0 and b"file_input" in input_contract.stdout)
    (root / "--input").write_bytes(BVM + b"\x20")
    displayed = subprocess.run([DISPLAY, "--", "--input"], cwd=root, capture_output=True, timeout=3)
    CHECKS.ok(displayed.returncode == 0 and displayed.stdout == b"0\n")
    if os.geteuid() != 0:
        locked = root / "locked"
        locked.mkdir(); locked.chmod(0)
        try:
            failure = run("locked", cwd=root)
            CHECKS.ok(failure.returncode != 0 and b"cannot read directory" in failure.stderr)
        finally:
            locked.chmod(0o700)
    else:
        print("NOT VALIDATED: permission-denied directory test requires an unprivileged user")


def reference(directory, oracle):
    from amazon.ion import simpleion

    def values(data):
        return simpleion.loads(data, single_value=False)

    def check_schema(contract, data, valid=True, type_name="output"):
        if not oracle:
            return
        with tempfile.TemporaryDirectory() as work:
            c, d = Path(work) / "contract.ion", Path(work) / "data.ion"
            c.write_bytes(contract); d.write_bytes(data)
            result = subprocess.run([oracle, str(c), type_name, str(d)], capture_output=True, timeout=10)
            CHECKS.ok((result.returncode == 0) == valid, result.stderr.decode())

    default_contract = run("--type").stdout
    metadata_contract = run("--metadata", "--type").stdout
    plain_data = run("--all", cwd=directory).stdout
    rich_data = run("--metadata", "--all", cwd=directory).stdout
    for contract, data, annotation in [(default_contract, plain_data, "filesystem_entry_v1"),
                                       (metadata_contract, rich_data, "filesystem_entry_metadata_v1")]:
        signature, = values(contract)
        CHECKS.ok([a.text for a in signature.ion_annotations] == ["command_type_v1"])
        CHECKS.ok(signature["protocol_version"] == 1 and signature["stdin"]["mode"].text == "unused")
        CHECKS.ok(signature["stdout"]["encoding"].text == "ion_binary_1_0")
        CHECKS.ok(signature["schemas"][0].text == "$ion_schema_2_0")
        rows = values(data)
        for row in rows:
            CHECKS.ok([a.text for a in row.ion_annotations] == [annotation])
            raw = row["path"]["raw"]
            try:
                decoded = raw.decode("utf-8")
                CHECKS.ok(row["path"]["text"] == decoded)
            except UnicodeDecodeError:
                CHECKS.ok("text" not in row["path"])
        CHECKS.ok([r["path"]["raw"] for r in rows] == sorted(r["path"]["raw"] for r in rows))
        check_schema(contract, data)
        check_schema(contract, BVM)
    check_schema(default_contract, rich_data, False)
    check_schema(metadata_contract, plain_data, False)
    one = values(run("--metadata", "z-file", cwd=directory).stdout)[0]
    CHECKS.ok(one["size"] == 3 and one["kind"].text == "file")
    one["size"] = -1
    check_schema(metadata_contract, simpleion.dumps([one], sequence_as_stream=True), False)
    one = values(run("a-file", cwd=directory).stdout)[0]
    one["kind"] = simpleion.loads("impossible_kind")
    check_schema(default_contract, simpleion.dumps([one], sequence_as_stream=True), False)
    one = values(run("a-file", cwd=directory).stdout)[0]
    one["path"]["raw"] = "wrong type"
    check_schema(default_contract, simpleion.dumps([one], sequence_as_stream=True), False)
    one = values(run("a-file", cwd=directory).stdout)[0]
    one.add_item("kind", one["kind"])
    check_schema(default_contract, simpleion.dumps([one], sequence_as_stream=True), False)
    one = values(run("a-file", cwd=directory).stdout)[0]
    one["unexpected"] = True
    check_schema(default_contract, simpleion.dumps([one], sequence_as_stream=True), False)
    del one["unexpected"]; del one["path"]
    check_schema(default_contract, simpleion.dumps([one], sequence_as_stream=True), False)
    help_value, = values(run("--help").stdout)
    CHECKS.ok([a.text for a in help_value.ion_annotations] == ["command_help_v1"])
    CHECKS.ok([o["long"] for o in help_value["options"]] == ["--help", "--type", "--all", "--metadata"])
    CHECKS.ok([o["long"] for o in help_value["options"] if o["changes_type"]] == ["--metadata"])
    for arg in [[], ["missing-file"], ["-"]]:
        result = subprocess.run([DISPLAY, "--type", *arg], capture_output=True, timeout=3)
        signature, = values(result.stdout)
        is_file = arg == ["missing-file"]
        CHECKS.ok(signature["stdin"]["mode"].text == ("unused" if is_file else "stream"))
        CHECKS.ok(("file_input" in signature) == is_file)
        CHECKS.ok(signature["stdout"]["encoding"].text == "text_utf8" and "type" not in signature["stdout"])
        check_schema(result.stdout, plain_data, type_name="input")
        check_schema(result.stdout, BVM, type_name="input")
        check_schema(result.stdout, simpleion.dumps(simpleion.loads("null 1 [true]", single_value=False), sequence_as_stream=True), type_name="input")


if __name__ == "__main__":
    parser = argparse.ArgumentParser()
    parser.add_argument("--reference", action="store_true")
    parser.add_argument("--schema-oracle", help="official ion-schema-rust test helper")
    args = parser.parse_args()
    if args.schema_oracle and not args.reference:
        parser.error("--schema-oracle requires --reference")
    with tempfile.TemporaryDirectory() as directory:
        basic(directory)
        if args.reference:
            reference(directory, args.schema_oracle)
    CHECKS.passed("files and command-protocol checks" + (" with independent Ion/ISL references" if args.schema_oracle else ""))
