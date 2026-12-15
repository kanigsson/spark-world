"""Find a lost commit, then replay it with crash_kv's file-backed Ada driver."""
import argparse
from pathlib import Path
import os
import shutil
import subprocess
import tempfile

ROOT = Path(__file__).resolve().parents[1]
KV = ROOT.parents[1] / "experiments/crash_kv"


class Circuit:
    """One input (crash after this write) and named, single-bit registers."""

    def __init__(self):
        self.regs = {}
        self.gates = []
        self.updates = {}

    def reg(self, name, initial=0):
        assert not self.gates
        wire = 2 * (len(self.regs) + 2)
        self.regs[name] = (wire, wire if initial is None else initial)
        return wire

    def both(self, a, b):
        wire = 2 * (len(self.regs) + len(self.gates) + 2)
        self.gates.append(f"{wire} {a} {b}")
        return wire

    def either(self, a, b):
        return self.both(a ^ 1, b ^ 1) ^ 1

    def mux(self, test, yes, no):
        return self.either(self.both(test, yes), self.both(test ^ 1, no))

    def write(self, enable, dest, src):
        for x, y in zip(dest, src, strict=True):
            self.updates[x] = self.mux(enable, y, x)

    def aag(self, bad):
        n, g = len(self.regs), len(self.gates)
        return "\n".join([f"aag {1+n+g} 1 {n} 1 {g}", "2",
                          *(f"{x} {self.updates.get(x, x)} {init}"
                            for x, init in self.regs.values()), str(bad),
                          *self.gates, "i0 crash",
                          *(f"l{i} {name}" for i, name in enumerate(self.regs)), ""])


def journal(early_clear):
    c = Circuit()
    crash = 2
    # One Put from the empty image. Symbolic request bits remain fixed.
    def word(name, size=3, init=0):
        return [c.reg(f"{name}{i}", init) for i in range(size)]

    key = word("key", 2, None)
    value = word("value", 3, None)
    log_key = word("log_key", 2)
    log_value = word("log_value")
    home = [word(f"home{k}_") for k in range(1, 4)]
    valid = c.reg("valid")
    committed = c.reg("committed")
    observe = c.reg("observe")
    start = c.reg("write_key", 1)
    data, publish, first, second = [c.reg(s) for s in ("write_value", "publish", "first", "second")]
    # Map the spare key code 00 to 01.
    key = [c.either(key[0], key[1] ^ 1), key[1]]
    c.write(start, log_key, key)
    c.write(data, log_value, value)
    copy, clear = (second, first) if early_clear else (first, second)
    next_valid = c.either(publish, c.both(valid, clear ^ 1))
    c.updates[valid] = next_valid
    c.updates[committed] = c.either(committed, publish)

    # Crash drops the program counter. Recovery starts again iff the
    # durable journal entry is still valid. Otherwise no more writes.
    c.updates[start] = 0
    c.updates[data] = c.both(start, crash ^ 1)
    c.updates[publish] = c.both(data, crash ^ 1)
    c.updates[first] = c.either(publish, c.both(crash, next_valid))
    c.updates[second] = c.both(first, crash ^ 1)
    c.updates[observe] = c.either(crash, second)

    def at(bits, k):
        return c.both(*(bit if k & (1 << i) else bit ^ 1 for i, bit in enumerate(bits)))

    # The reference map depends only on the request and publication.
    # Decode the actual image independently, including the log overlay.
    mismatch = 0
    for k, dest in enumerate(home, 1):
        selected = at(log_key, k)
        c.write(c.both(copy, selected), dest, log_value)
        overlay = c.both(valid, selected)
        expected = c.both(committed, at(key, k))
        for i, bit in enumerate(dest):
            got = c.mux(overlay, log_value[i], bit)
            want = c.both(expected, value[i])
            mismatch = c.either(mismatch, c.mux(got, want ^ 1, want))
    return c, c.aag(c.both(observe, mismatch))


def solve(c, text, bound):
    p = subprocess.run([ROOT / "bin/spark-bmc", str(bound)], input=text, text=True,
                       capture_output=True, check=True, timeout=60)
    result, *trace = p.stdout.splitlines()
    print(result, flush=True)
    frames = []
    for line in trace:
        _, _, inputs, latches = line.split()
        state = dict(zip(c.regs, map(int, latches.split("=")[1]), strict=True))
        frames.append((state, inputs == "inputs=1"))
    assert result == (f"unsafe at {len(frames)-1}" if frames else f"safe through {bound}")
    return frames


def word_value(state, name, size=3):
    return sum(state[f"{name}{i}"] << i for i in range(size))


def durable(state):
    return [state["valid"], word_value(state, "log_key", 2), word_value(state, "log_value"),
            *(word_value(state, f"home{k}_") for k in range(1, 4))]


def replay(key, value, frames):
    # Mutate only a disposable copy, using the early_clear mutation of
    # experiments/crash_kv/scripts/negative.py. Keep the original as a control.
    with tempfile.TemporaryDirectory(prefix="bmc-journal-") as tmp:
        project = Path(tmp) / "kv"
        shutil.copytree(KV, project, ignore=shutil.ignore_patterns("bin", "obj", "proof", "local.mk"))
        body = project / "journal/store.adb"
        source = body.read_text()
        copy = "         Device.Write (Device.D (2) + 3, Device.D (3));\n"
        clear = "         Device.Write (1, 0);\n"
        assert source.count(copy + clear) == 1
        for broken in (False, True):
            if broken:
                body.write_text(source.replace(copy + clear, clear + copy))
            subprocess.run(["gprbuild", "-q", "-p", "-P", "crash_kv.gpr", "-XBACKEND=journal",
                            "-f"], cwd=project, check=True)
            image = project / f"image-{broken}"
            driver = project / "bin/journal/driver"

            def run(*args, cut=None):
                env = dict(os.environ, KV_IMAGE=str(image), KV_CUT=str(-1 if cut is None else cut))
                p = subprocess.run([driver, *map(str, args)], capture_output=True, text=True, env=env)
                assert p.returncode == (0 if cut is None else 77), p
                return list(map(int, p.stdout.split()))

            # KV_CUT counts before/after events from zero within each call.
            # The shortest witness finishes three Put writes, then interrupts
            # the first write of Recover. Compare actual words as well as View.
            run(key, value, cut=5 if frames[2][1] else None)
            assert list(map(int, image.read_text().split()))[:6] == durable(frames[3][0])
            before = run()
            run("recover", cut=1)
            if broken:
                assert list(map(int, image.read_text().split()))[:6] == durable(frames[4][0])
            after = run()
            assert before == [value if k == key else 0 for k in range(1, 4)]
            assert after == ([0, 0, 0] if broken else before)
            retry = run("recover")
            assert retry == after
            print(f"Ada replay ({'early clear' if broken else 'original'}): {before} -> {after}")


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--replay", action="store_true", help="also build and crash the Ada drivers")
    args = parser.parse_args()
    print("Original checkpoint: ", end="", flush=True)
    original = solve(*journal(False), 7)
    assert not original
    print("Clear before copy: ", end="", flush=True)
    frames = solve(*journal(True), 7)
    assert len(frames) == 5
    initial = frames[0][0]
    key = max(1, word_value(initial, "key", 2))
    value = word_value(initial, "value")
    cuts = [cut for _, cut in frames[:-1]]
    assert value and not any(cuts[:2]) and cuts[3]
    for step, action in enumerate([f"write key {key}", f"write value {value}",
                                   "publish journal", "clear valid bit"], 1):
        print(f"  {step}. {action}" + (" -> crash" if cuts[step-1] else ""))
    if args.replay:
        replay(key, value, frames)


if __name__ == "__main__":
    main()
