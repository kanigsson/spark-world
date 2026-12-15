"""Symbolic calls to the crash_kv store. Each frame starts after a restart."""

from pathlib import Path
import subprocess
import sys

from aig import Circuit, bits
from replay import replay, survives
import extract

ROOT = Path(__file__).resolve().parents[1]
KV = ROOT.parents[1] / "experiments/crash_kv"
sys.path.insert(0, str(KV / "scripts"))
from mutations import FAULTS, mutate


def flatten(words):
    return tuple(bit for word in words for bit in word)


class Machine:
    def __init__(self, backend, source, arbitrary=False, device="sync", transactions=False):
        procs = extract.parse(source)
        self.device = device
        c = self.c = Circuit()
        self.valid, self.decode = extract.recovery(KV / backend / "recovery.ads", c)
        self.cut = c.input("cut", 4)
        self.survive = c.input("survive", 4) if device != "sync" else ()
        (self.recover,) = c.input("recover")
        k = c.input("key", 2)
        self.value = c.input("value", 3)
        self.commit = c.input("commit")[0] if transactions else 0
        self.snapshot = [c.input(f"target{i}_", 3) for i in range(3)] if transactions else None
        n = 9 if backend == "journal" else 7
        self.disk = [
            tuple(c.reg(f"d{i}_{j}", arbitrary) for j in range(3)) for i in range(1, n + 1)
        ]
        self.key_input = k
        self.key = (c.either(k[0], k[1] ^ 1), k[1], 0)
        self.paths = []
        outcome = flatten(self.disk)
        bad = 0
        if self.valid([bits(0)] * n) != 1:
            raise ValueError("all-zero initial image is invalid")
        for guard, initial in self.initial_images():
            old = self.decode(initial)
            operations = [
                (
                    "put",
                    c.both(self.recover ^ 1, self.commit ^ 1),
                    self.update(old, self.key, self.value),
                ),
                ("recover", self.recover, old),
            ]
            if transactions:
                operations.append(("commit", c.both(self.recover ^ 1, self.commit), self.snapshot))
            for operation, enabled, target in operations:
                selected = c.both(guard, enabled)
                writes = extract.execute(procs, self, initial, operation)
                if device == "sync":
                    writes = [w for w in writes if w[0]]
                self.paths.append((selected, writes))
                result, violation = self.call(initial, old, target, writes)
                outcome = c.select(selected, result, outcome)
                bad = c.either(bad, c.both(selected, violation))
        c.updates.update(zip(flatten(self.disk), outcome, strict=True))
        self.bad = c.both(self.valid(self.disk), bad)

    def update(self, data, key, value):
        return [self.c.select(self.c.eq(key, bits(i)), value, x) for i, x in enumerate(data, 1)]

    def initial_images(self):
        # Split on the selector and, only when validity requires it, the
        # log key. Refuse any residual symbolic validity test. These cases
        # must partition *all* valid images, including stale inactive data.
        c = self.c
        for tag in range(8):
            initial = [bits(tag), *self.disk[1:]]
            guard = c.eq(self.disk[0], bits(tag))
            valid = self.valid(initial)
            if valid == 1:
                yield guard, initial
            elif valid:
                for key in range(8):
                    image = [bits(tag), bits(key), *self.disk[2:]]
                    ok = self.valid(image)
                    if ok not in (0, 1):
                        raise ValueError("validity depends on other words")
                    if ok:
                        yield c.both(guard, c.eq(self.disk[1], bits(key))), image

    def call(self, initial, old, target, writes):
        c = self.c
        # Only the last unflushed group at a cut can partially survive.
        # Reuse its choice bits after each barrier. Earlier groups then
        # survive in full. The live reads were evaluated by the extractor.
        if len(writes) >= (1 << len(self.cut)) - 1:
            raise ValueError("no code left for normal return")

        def possible(image, pending, crash, i=0):
            if i == len(pending):
                return (*flatten(image), self.violates(image, target, old if crash else None))
            if i >= len(self.survive):
                raise ValueError("too many writes between barriers")
            addr, value = pending[i]
            saved = image.copy()
            saved[addr - 1] = value
            # Missing a write under FIFO drops the remainder of this group.
            skip = len(pending) if self.device == "fifo" else i + 1
            return c.select(
                self.survive[i],
                possible(saved, pending, crash, i + 1),
                possible(image, pending, crash, skip),
            )

        durable = initial.copy()
        pending = []
        choices = []
        for addr, value, _ in writes:
            choices.append(possible(durable, pending, True))
            if not addr:
                for index, word in pending:
                    durable[index - 1] = word
                pending.clear()
            elif self.device == "sync":
                durable[addr - 1] = value
            else:
                pending.append((addr, value))
        # Codes above the last event denote a successful return followed
        # by an immediate restart. A no-op has no internal crash points.
        if writes:
            choices.append(possible(durable, pending, True))
        result = possible(durable, pending, False)
        for i, outcome in enumerate(choices):
            result = c.select(c.eq(self.cut, bits(i, len(self.cut))), outcome, result)
        return result[:-1], result[-1]

    def violates(self, disk, target, old=None):
        c = self.c
        got = flatten(self.decode(disk))
        allowed = c.eq(got, flatten(target))
        if old is not None:
            allowed = c.either(allowed, c.eq(got, flatten(old)))
        return c.both(self.valid(disk), allowed) ^ 1

    def solve(self, calls):
        p = subprocess.run(
            [ROOT / "bin/spark-bmc", str(calls - 1)],
            input=self.c.aag(self.bad),
            text=True,
            capture_output=True,
            timeout=60,
        )
        if p.returncode:
            raise RuntimeError(p.stderr)
        status, *rows = p.stdout.splitlines()
        if not rows:
            assert status == f"safe through {calls-1}"
            return []
        assert status == f"unsafe at {len(rows)-1}"
        trace = []
        for i, row in enumerate(rows):
            _, _, inputs, state = row.split()
            values = list(map(int, inputs.split("=")[1]))
            disk = list(map(int, state.split("=")[1]))
            frame = self.step(values, disk)
            assert frame["bad"] == (i == len(rows) - 1)
            if frame["bad"]:
                # SAT minimizes the number of calls. For this witness,
                # also select the earliest bad prefix of its last call.
                for cut in range(len(frame["writes"]) + 1):
                    self.set_word(values, self.cut, cut)
                    candidate = self.step(values, disk)
                    if candidate["bad"]:
                        frame = candidate
                        break
            assert not trace or frame["before"] == trace[-1]["after"]
            trace.append(frame)
        return trace

    def step(self, inputs, state):
        read = self.c.evaluate(inputs, state)
        (writes,) = [w for guard, w in self.paths if read([guard])]
        if read([self.recover]):
            args = ["recover"]
        elif read([self.commit]):
            args = ["commit", *map(read, self.snapshot)]
        else:
            args = [read(self.key), read(self.value)]
        cut = read(self.cut)
        if not writes or cut > len(writes):
            cut = None
        before = [read(x) for x in self.disk]
        after = [read([self.c.updates[x] for x in word]) for word in self.disk]

        def view(words):
            # All inputs are concrete here. Constant folding in Circuit
            # reduces each recovery output to a literal zero or one.
            image = list(map(bits, words))
            if self.valid(image) == 0:
                return None
            return [sum(x << i for i, x in enumerate(word)) for word in self.decode(image)]

        return dict(
            args=args,
            cut=cut,
            before=before,
            after=after,
            old=view(before),
            recovered=view(after),
            bad=bool(read([self.bad])),
            mask=read(self.survive),
            writes=[(addr, read(data) if addr else None, line) for addr, data, line in writes],
        )

    @staticmethod
    def set_word(data, word, value):
        for x, b in zip(word, bits(value, len(word))):
            data[x // 2 - 1] = b ^ (x & 1)

    def simulate(self, requests):
        """Evaluate the circuit on a concrete schedule for differential testing."""
        disk = [0] * len(self.disk)
        trace = []
        for args, cut, mask in requests:
            data = [0] * len(self.c.inputs)

            self.set_word(data, self.cut, 15 if cut is None else cut)
            self.set_word(data, self.survive, mask)
            if args == ["recover"]:
                self.set_word(data, [self.recover], 1)
            elif args[0] == "commit":
                self.set_word(data, [self.commit], 1)
                for word, v in zip(self.snapshot, args[1:], strict=True):
                    self.set_word(data, word, v)
            else:
                self.set_word(data, self.key_input, args[0])
                self.set_word(data, self.value, args[1])
            frame = self.step(data, list(flatten(map(bits, disk))))
            assert frame["args"] == args and not frame["bad"]
            trace.append(frame)
            disk = frame["after"]
        return trace


def show(trace, backend, device):
    for i, frame in enumerate(trace, 1):
        args, cut = frame["args"], frame["cut"]
        name = (
            "Recover"
            if args == ["recover"]
            else (f"Commit({args[1:]})" if args[0] == "commit" else f"Put({args[0]}, {args[1]})")
        )
        print(f"{i}. {name}")
        events = frame["writes"][:cut]
        saved = survives([(a, v) for a, v, _ in events], device, frame["mask"])
        for j, (a, v, line) in enumerate(events):
            op = f"Write({a}, {v})" if a else "Flush"
            if device != "sync" and a:
                op += "  durable" if saved[j] else "  lost"
            print(f"   {backend}/store.adb:{line}  {op}")
        print("   " + ("return then restart" if cut is None else "crash"))
        print(f"   disk {frame['before']} -> {frame['after']}")
        print(f"   map  {frame['old']} -> {frame['recovered'] or 'invalid image'}")


def main():
    import argparse

    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--backend", choices=["journal", "shadow"], default="journal")
    parser.add_argument("--device", choices=["sync", "fifo", "reorder"], default="sync")
    parser.add_argument("--fault", choices=FAULTS)
    scope = parser.add_mutually_exclusive_group()
    scope.add_argument("--calls", type=int, default=3)
    scope.add_argument("--arbitrary", action="store_true", help="one call from any valid image")
    parser.add_argument(
        "--transactions", action="store_true", help="also allow full snapshot commits"
    )
    parser.add_argument("--emit", type=Path, help="write the extracted ASCII AIGER circuit")
    parser.add_argument("--replay", action="store_true")
    args = parser.parse_args()
    if args.calls < 1 or (args.fault and FAULTS[args.fault] != args.backend):
        parser.error("expected a positive call count and a fault for the selected backend")
    subprocess.run([sys.executable, KV / "scripts/expand.py", "--check"], check=True)
    source = mutate((KV / args.backend / "store.adb").read_text(), args.fault)
    if args.fault == "early_snapshot" and not args.transactions:
        parser.error("early_snapshot needs --transactions")
    machine = Machine(
        args.backend,
        source,
        arbitrary=args.arbitrary,
        device=args.device,
        transactions=args.transactions,
    )
    if args.emit:
        args.emit.write_text(machine.c.aag(machine.bad))
    trace = machine.solve(1 if args.arbitrary else args.calls)
    if not trace:
        scope = (
            "one call from every valid image"
            if args.arbitrary
            else f"{args.calls} calls from empty"
        )
        print(f"No violation in {scope}")
        return
    print(f"Violation in {len(trace)} call(s) with {args.fault or 'original source'}")
    show(trace, args.backend, args.device)
    if args.replay:
        replay(KV, args.backend, source, args.device, trace)


if __name__ == "__main__":
    main()
