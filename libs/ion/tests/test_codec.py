"""Codec writer/framing tests; optional independent Amazon Ion oracle."""
from __future__ import annotations

import argparse
import hashlib
import json
import random
import struct
import subprocess
import sys
from pathlib import Path

ROOT = Path(__file__).resolve().parents[3]
sys.path.insert(0, str(ROOT / "tools"))
import clitest

HERE = Path(__file__).resolve().parent
DRIVER = HERE.parent / "obj/tests/codec_driver"
CHECKS = clitest.Checks()
BVM = bytes.fromhex("e00100ea")


def driver(command, payload=b"", flags="normal"):
    result = subprocess.run(
        [str(DRIVER), command, flags, payload.hex()], capture_output=True,
        check=True, timeout=10,
    )
    return result.stdout.decode().splitlines()


def encode(kind, payload=b"", flags="normal"):
    lines = driver(kind, payload, flags)
    CHECKS.ok(lines[0] == "OK", (kind, flags, lines))
    return bytes.fromhex(lines[1])


def basic():
    subprocess.run([str(HERE.parent / "obj/tests/unit_tests")], check=True)
    manifest = json.loads((HERE / "fixtures/manifest.json").read_text())
    for name, digest in manifest["sha256"].items():
        CHECKS.ok(hashlib.sha256((HERE / "fixtures" / name).read_bytes()).hexdigest() == digest, name)
    kinds = ["null", "bool", "int", "float", "decimal", "timestamp", "symbol",
             "string", "clob", "blob", "list", "sexp", "struct"]
    codes = [0, 1, 2, 4, 5, 6, 7, 8, 9, 10, 11, 12, 13]
    for kind, code in zip(kinds, codes):
        CHECKS.ok(encode(kind + "_kind", flags="null") == bytes([code * 16 + 15]))
    CHECKS.ok(encode("int_kind", b"\xff") == b"\x21\xff")
    CHECKS.ok(encode("int_kind", b"\x01", "negative") == b"\x31\x01")
    CHECKS.ok(encode("bool_kind", flags="true") == b"\x11")
    CHECKS.ok(encode("bool_kind") == b"\x10")
    for length in [0, 1, 13, 14, 127, 128, 1024]:
        wire = encode("string_kind", b"x" * length)
        CHECKS.ok(driver("frame", wire)[0] == f"OK {len(wire)}")
        for n in range(min(len(wire), 8)):
            frame = driver("frame", wire[:n])[0]
            CHECKS.ok(frame.startswith("NEED_INPUT") or frame == f"OK {len(wire)}", frame)
    for kind, payload in [("float_kind", b"\0"), ("string_kind", b"\xff"),
                          ("int_kind", b"\0"), ("decimal_kind", b"\0"),
                          ("timestamp_kind", b"")]:
        flags = "negative" if kind == "int_kind" else "normal"
        CHECKS.ok(driver(kind, payload, flags)[0] in ["INVALID_DATA", "INVALID_UTF8"])
    CHECKS.ok(encode("list_kind", b"\x20\x11") == b"\xb2\x20\x11")
    CHECKS.ok(driver("annotate", b"\x20")[1] == "e3818420")
    for payload in [b"\x00", b"\xe3\x81\x84\x20", b"\x20\x20", b"\xe0\x01\x00\xea"]:
        CHECKS.ok(driver("annotate", payload)[0] == "INVALID_DATA")


def reference():
    from amazon.ion import simpleion
    from amazon.ion.equivalence import ion_equals
    simpleion.c_ext = False  # preserve arbitrary precision in the oracle

    def roundtrip(kind, payload=b"", flags="normal"):
        encoded = encode(kind, payload, flags)
        value = simpleion.loads(BVM + encoded)
        CHECKS.ok(value is not None or kind == "null_kind")
        return value

    rng = random.Random(20261018)
    for _ in range(150):
        n = rng.getrandbits(rng.randrange(1, 2048))
        raw = n.to_bytes((n.bit_length() + 7) // 8, "big")
        CHECKS.ok(roundtrip("int_kind", raw) == n)
        if n:
            CHECKS.ok(roundtrip("int_kind", raw, "negative") == -n)
    for _ in range(200):
        bits = rng.getrandbits(64)
        raw = bits.to_bytes(8, "big")
        actual = roundtrip("float_kind", raw)
        expected = simpleion.loads(BVM + b"\x48" + raw)
        CHECKS.ok(ion_equals(actual, expected), struct.unpack(">d", raw))
    for text in ["hello", "\u0000\u001b\n", "caf\u00e9", "\U0001f600"]:
        CHECKS.ok(roundtrip("string_kind", text.encode()) == text)
    for kind in ["clob_kind", "blob_kind"]:
        raw = bytes(range(256))
        CHECKS.ok(roundtrip(kind, raw) == raw)
    CHECKS.passed("Ion codec checks including independent reference")


if __name__ == "__main__":
    parser = argparse.ArgumentParser()
    parser.add_argument("--reference", action="store_true")
    args = parser.parse_args()
    basic()
    if args.reference:
        reference()
    else:
        CHECKS.passed("Ion codec checks")
