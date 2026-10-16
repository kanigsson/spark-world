#!/usr/bin/env python3
"""Differential test against the reference decoder: the `brotli` CLI.

Two parts:

  matrix  compress a set of inputs with the reference encoder at every
          quality and a spread of window sizes, and check that this decoder
          restores each one exactly;
  fuzz    damage reference streams (bit flips, byte overwrites, truncation,
          splices) and check that this decoder accepts exactly the streams
          the reference accepts, with the same output.

Needs `brotli` on PATH. The decoder under test is the debug build, so that a
language check that the proof somehow missed would surface as a crash here.

Usage: run_diff.py [--fuzz N] [--seed S] [--quick]
"""

from __future__ import annotations

import argparse
import os
import random
import shutil
import subprocess
import sys
import tempfile
from pathlib import Path

sys.path.insert(0, str(Path(__file__).resolve().parents[3] / "tools"))
import clitest  # noqa: E402

HERE = Path(__file__).resolve().parent
PROJECT = HERE.parent
DECODER = clitest.binary("BROTLI_UNDER_TEST", PROJECT / "bin" / "debug" / "brotli")
REFERENCE = shutil.which("brotli")

TIMEOUT = 60


def inputs() -> dict[str, bytes]:
    """Deterministic inputs covering text, binary, runs and tiny sizes."""
    rng = random.Random(7932)
    text = b"".join(
        p.read_bytes()
        for p in sorted((PROJECT / "src").glob("*.ad?"))
        if "dictionary_data" not in p.name
    )
    words = text.split()
    prose = b" ".join(rng.choice(words) for _ in range(40_000))
    utf8 = ("Grüße, ÇA VA? Привет мир. नमस्ते दुनिया. 你好，世界。" * 300).encode()
    result = {
        "empty": b"",
        "one": b"a",
        "two": b"ab",
        "sources": text,
        "prose": prose,
        "utf8": utf8,
        "zeros": bytes(200_000),
        "random": bytes(rng.getrandbits(8) for _ in range(50_000)),
        "mixed": bytes(
            rng.choice(b"ab") if k % 1000 < 900 else rng.getrandbits(8)
            for k in range(100_000)
        ),
        "signed": bytes((128 + int(60 * ((k % 97) - 48) / 48)) % 256 for k in range(60_000)),
    }
    for n in range(3, 40, 7):
        result[f"small{n}"] = bytes(rng.getrandbits(3) + 97 for _ in range(n))
    return result


def run(args: list[str], data: bytes | None = None) -> subprocess.CompletedProcess:
    return subprocess.run(args, input=data, capture_output=True, timeout=TIMEOUT)


def compress(data: bytes, quality: int, lgwin: int) -> bytes:
    p = run([REFERENCE, "-c", "-q", str(quality), "-w", str(lgwin)], data)
    assert p.returncode == 0, p.stderr
    return p.stdout


def ours(stream: bytes, work: Path) -> tuple[bool, bytes, str]:
    src = work / "in.br"
    dst = work / "out"
    src.write_bytes(stream)
    if dst.exists():
        dst.unlink()
    p = run([DECODER, "-d", str(src), str(dst)])
    if p.returncode < 0 or b"raised" in p.stderr or b"exception" in p.stderr.lower():
        raise AssertionError(f"decoder crashed: {p.stderr.decode(errors='replace')}")
    ok = p.returncode == 0
    return ok, dst.read_bytes() if ok else b"", p.stderr.decode(errors="replace").strip()


def reference(stream: bytes) -> tuple[bool, bytes]:
    p = run([REFERENCE, "-d", "-c"], stream)
    return p.returncode == 0, p.stdout if p.returncode == 0 else b""


def matrix(checks: clitest.Checks, work: Path, quick: bool) -> None:
    qualities = [0, 1, 5, 9, 11] if quick else list(range(12))
    windows = [10, 16, 24] if quick else [10, 12, 16, 18, 22, 24]
    for name, data in inputs().items():
        for q in qualities:
            for w in windows:
                stream = compress(data, q, w)
                ok, out, err = ours(stream, work)
                checks.ok(ok and out == data, f"matrix {name} q{q} w{w}: {err}")
        print(f"matrix {name}: ok", flush=True)


def streaming_large(checks: clitest.Checks, work: Path) -> None:
    """Cross output chunks, meta-blocks, the largest window and compaction.

    Keep these out of the quality/window Cartesian product: each output is
    larger than the decoder's entire bounded history buffer.
    """
    rng = random.Random(7932)
    block = rng.randbytes(8_000_000)
    for name, data, quality, window in (
        ("long-run", bytes(40_000_000), 5, 24),
        ("long-distance", block * 5, 1, 24),
        ("raw", rng.randbytes(36_000_000), 0, 24),
        ("small-window", block[:100_000] * 400, 1, 10),
    ):
        stream = compress(data, quality, window)
        ok, out, err = ours(stream, work)
        checks.ok(ok and out == data, f"streaming {name}: {err}")
        # EOF and trailing-data decisions after many successful writes.
        ok, _, _ = ours(stream[:-1], work)
        checks.ok(not ok, f"streaming {name}: truncated tail")
        ok, _, _ = ours(stream + b"trailing", work)
        checks.ok(not ok, f"streaming {name}: trailing bytes")
        print(f"streaming {name}: ok", flush=True)

    # Metadata can exceed the caller's maximum header buffer, but its payload
    # must be skipped incrementally. WBITS=16, a 3-byte MSKIPLEN, zero padding,
    # then an empty last meta-block. This is not emitted by the encoder.
    size = 3_000_000
    header = ((3 << 2) | (3 << 5) | ((size - 1) << 7)).to_bytes(4, "little")
    stream = header + bytes(size) + b"\x03"
    rok, rout = reference(stream)
    checks.ok(rok and rout == b"", "reference accepts large metadata fixture")
    ok, out, err = ours(stream, work)
    checks.ok(ok and out == b"", f"streaming metadata: {err}")
    ok, _, _ = ours(stream[:-2], work)
    checks.ok(not ok, "streaming metadata: truncated payload")
    ok, _, _ = ours(stream + b"trailing", work)
    checks.ok(not ok, "streaming metadata: trailing bytes")
    print("streaming metadata: ok", flush=True)


def mutate(rng: random.Random, stream: bytes) -> bytes:
    b = bytearray(stream)
    kind = rng.randrange(5)
    if kind == 0 and b:
        for _ in range(rng.randint(1, 3)):
            i = rng.randrange(len(b))
            b[i] ^= 1 << rng.randrange(8)
    elif kind == 1 and b:
        i = rng.randrange(len(b))
        b[i] = rng.getrandbits(8)
    elif kind == 2 and b:
        del b[rng.randrange(len(b)) :]
    elif kind == 3:
        i = rng.randrange(len(b) + 1)
        b[i:i] = bytes(rng.getrandbits(8) for _ in range(rng.randint(1, 8)))
    else:
        b = bytearray(rng.getrandbits(8) for _ in range(rng.randint(1, 64)))
    return bytes(b)


def fuzz(checks: clitest.Checks, work: Path, count: int, seed: int) -> None:
    rng = random.Random(seed)
    seeds = []
    for name, data in inputs().items():
        piece = data[: rng.randint(0, 4000)]
        for q in (0, 2, 5, 11):
            seeds.append(compress(piece, q, rng.choice([10, 16, 22])))
    disagreements = 0
    for k in range(count):
        stream = mutate(rng, rng.choice(seeds))
        ok, out, err = ours(stream, work)
        rok, rout = reference(stream)
        same = ok == rok and (not ok or out == rout)
        if not same:
            disagreements += 1
            keep = work.parent / f"disagreement-{seed}-{k}.br"
            keep.write_bytes(stream)
            print(f"fuzz {k}: ours ok={ok} ({err}), reference ok={rok}; kept {keep}")
        if same:
            checks.counted()
        if (k + 1) % 500 == 0:
            print(f"fuzz: {k + 1} cases", flush=True)
    assert disagreements == 0, f"{disagreements} fuzz disagreements"


def main() -> None:
    ap = argparse.ArgumentParser()
    ap.add_argument("--fuzz", type=int, default=2000)
    ap.add_argument("--seed", type=int, default=1)
    ap.add_argument("--quick", action="store_true")
    a = ap.parse_args()
    if REFERENCE is None:
        sys.exit("run_diff.py: needs the reference `brotli` CLI on PATH")
    checks = clitest.Checks()
    (HERE / "work").mkdir(exist_ok=True)
    with tempfile.TemporaryDirectory(dir=HERE / "work") as tmp:
        work = Path(tmp)
        failures = 0
        for part in (lambda: matrix(checks, work, a.quick),
                     lambda: streaming_large(checks, work),
                     lambda: fuzz(checks, work, a.fuzz, a.seed)):
            try:
                part()
            except AssertionError as e:
                failures += 1
                print(f"FAIL: {e}")
    checks.passed("differential checks")
    sys.exit(1 if failures else 0)


if __name__ == "__main__":
    main()
