"""Differential map tests and crash/reopen tests of the linked file adapter."""
import bisect
import fcntl
import os
from pathlib import Path
import random
import struct
import subprocess
import sys
import tempfile

ROOT = Path(__file__).resolve().parents[3]
sys.path.insert(0, str(ROOT / "tools"))
import clitest

MODE = sys.argv[1]
DRIVER = clitest.binary("BT_DRIVER", f"obj/tests-{MODE}/driver")
checks = clitest.Checks()
MAX = 2**32 - 1
CAPACITY = 4096


def run(path, action, ops=(), *, step=0, fault="", code=0):
    commands = "".join(" ".join(map(str, op)) + "\n" for op in ops)
    result = subprocess.run([DRIVER, action, path], input=commands, text=True,
                            env=dict(os.environ, BT_STEP=str(step), BT_ACTION=fault),
                            capture_output=True, timeout=30)
    checks.ok(result.returncode == code and not result.stderr,
              (action, step, fault, result.returncode, result.stderr))
    return result.stdout.splitlines()


def check_image(path, model):
    height, *entries = run(path, "dump")
    checks.ok(int(height) == 1 + (len(model) > 16) + (len(model) > 256))
    checks.ok([tuple(map(int, row.split())) for row in entries] == sorted(model.items()))
    # Decode the active bank independently, including both levels of fences.
    image = path.read_bytes()
    checks.ok(image[0] in (0, 1))
    start = 4096 + image[0] * 36864
    checks.ok(struct.unpack_from("=Ii", image, start) == (0x42503101, len(model)))
    rows = image[start + 4096 : start + 4096 + 8 * len(model)]
    checks.ok(list(struct.iter_unpack("=II", rows)) == sorted(model.items()))
    keys = sorted(model)
    for offset in (8, 1032):
        groups = [keys[i:i + 16] for i in range(0, len(keys), 16)]
        if len(groups) > 1 and len(groups[-1]) < 8:
            tail = groups[-2] + groups[-1]
            groups[-2:] = [tail[:-8], tail[-8:]]
        keys = [group[-1] for group in groups]
        checks.ok(struct.unpack_from(f"={len(keys)}I", image, start + offset) == tuple(keys))


def apply(path, before, ops, commit=True):
    model = before.copy()
    keys = sorted(model)
    old = keys.copy()
    expected = []
    for op, k, *args in ops:
        if op == "?":
            # A file lookup sees only the last committed version.
            expected.append(f"{str(k in before).upper()} {bisect.bisect_left(old, k)} {before.get(k, 0)}")
            continue
        n = bisect.bisect_left(keys, k)
        if op == "+":
            if k in model:
                status = "REPLACED"
            elif len(keys) == CAPACITY:
                status = "FULL"
            else:
                keys.insert(n, k)
                status = "INSERTED"
            if status != "FULL":
                model[k] = args[0]
        else:
            status = str(k in model).upper()
            if k in model:
                keys.pop(n)
                del model[k]
        expected.append(f"{status} {n}")
    actual = run(path, "commit" if commit else "discard", ops)
    checks.ok(actual == expected, (actual[:5], expected[:5]))
    after = model if commit else before
    check_image(path, after)
    return after


def exercise(path):
    run(path, "create")
    run(path, "create", code=1)
    check_image(path, {})
    model = apply(path, {}, [("?", 0), ("+", MAX, 0), ("+", 0, MAX), ("?", 0)])
    apply(path, model, [("-", 0), ("+", 9, 99), ("?", MAX)], commit=False)
    for size in (16, 17, 24, 32, 33, 255, 256, 257, 273):
        model = apply(path, model, [("+", i * 2, i) for i in range(len(model) - 1, size - 1)])
        checks.ok(len(model) == size)
        queries = [("?", k) for k in range(2 * size)] + [("?", MAX - 1), ("?", MAX)]
        apply(path, model, queries, commit=False)
    run(path, "pair")
    model[min(model)] = 100
    model[max(model)] = 200
    check_image(path, model)
    rng = random.Random(915)
    for _ in range(20):
        ops = []
        for _ in range(32):
            k = rng.randrange(600)
            op = rng.choice(["+", "-", "?"])
            ops.append((op, k, rng.getrandbits(32)) if op == "+" else (op, k))
        model = apply(path, model, ops)
    model = apply(path, model, [("-", k) for k in model])
    checks.ok(not model)
    if MODE == "normal":
        keys = list(range(CAPACITY))
        rng.shuffle(keys)
        model = apply(path, model, [("+", k, MAX - k) for k in keys])
        apply(path, model, [("?", k) for k in range(CAPACITY + 1)], commit=False)
        apply(path, model, [("+", MAX, 1), ("+", 0, 0), ("-", 1), ("+", MAX, MAX)])


def recovery(path):
    run(path, "create")
    old = apply(path, {}, [("+", k, k) for k in range(256)])
    # Exercise both directions of publication and the 2/3 level transition.
    for extra in (300, 400):
        ops = [("-", 0), ("+", 42, 0), ("+", extra, MAX), ("+", extra + 1, 1)]
        original = path.read_bytes()
        new = apply(path, old, ops)
        # Open syncs first. Then leaves, index, sync, selector, final sync.
        for step in range(1, 7):
            faults = ["before", "after", "error"]
            if step in (2, 3):
                faults.extend(("tear", "short"))
            for fault in faults:
                path.write_bytes(original)
                code = 1 if fault in ("error", "short") else 77
                run(path, "commit", ops, step=step, fault=fault, code=code)
                published = step > 5 or (step == 5 and fault == "after")
                expected = new if published else old
                check_image(path, expected)
                # The next writer must safely reuse even a partially written bank.
                apply(path, expected, [("+", 888, 0)])
        path.write_bytes(original)
        old = apply(path, old, ops)
    with path.open("rb") as file:
        fcntl.flock(file, fcntl.LOCK_EX | fcntl.LOCK_NB)
        run(path, "dump", code=1)
    image = path.read_bytes()
    base = 4096 + image[0] * 36864
    for offset, damage in ((0, b"\xff"), (base, b"BAD!"),
                           (base + 4, struct.pack("=i", -1)),
                           (base + 4, struct.pack("=I", CAPACITY + 1)),
                           (base + 8, bytes(4)), (base + 1032, bytes(4)),
                           (base + 4096, struct.pack("=I", MAX))):
        path.write_bytes(image[:offset] + damage + image[offset + len(damage):])
        run(path, "dump", code=1)
    path.write_bytes(image[:base + 4097])
    run(path, "dump", code=1)


if __name__ == "__main__":
    with tempfile.TemporaryDirectory() as tmp:
        exercise(Path(tmp) / "tree")
        recovery(Path(tmp) / "crashes")
    checks.passed(f"{MODE} B+ tree checks, including 44 interrupted or failed calls")
