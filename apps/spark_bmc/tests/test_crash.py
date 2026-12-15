"""End-to-end checks for extraction, device choices and shortest counterexamples."""

from pathlib import Path
import sys

sys.path.insert(0, str(Path(__file__).resolve().parents[1] / "examples"))
from crash import KV, Machine, FAULTS, mutate
from replay import replay


def positive(backend, device):
    source = (KV / backend / "store.adb").read_text()
    all_images = Machine(backend, source, arbitrary=True, device=device, transactions=True)
    assert not all_images.solve(1)
    if device == "sync":
        assert not Machine(backend, source).solve(3)
    # Drive actual operations including a snapshot, recovery interrupted
    # twice, deletion, replacement, and a return to a nonempty image.
    mask = 0 if device == "sync" else 5
    trace = all_images.simulate(
        [
            (["commit", 2, 4, 5], None, mask),
            (["recover"], 2, mask),
            (["recover"], 1, mask),
            (["recover"], None, mask),
            ([2, 0], 3, mask),
            ([2, 0], None, mask),
            ([3, 7], None, mask),
            ([1, 4], 1, mask),
            (["commit", 1, 2, 0], None, mask),
            ([2, 0], None, mask),
        ]
    )
    print(f"{backend} {device} passed one-step closure, replaying {len(trace)} calls")
    replay(KV, backend, source, device, trace)


def negative(fault, device, calls):
    backend = FAULTS[fault]
    source = mutate((KV / backend / "store.adb").read_text(), fault)
    trace = Machine(backend, source, device=device, transactions=fault == "early_snapshot").solve(
        calls
    )
    assert len(trace) == calls, (fault, trace)
    print(f"{fault} {device} failed in {calls} call(s)")
    replay(KV, backend, source, device, trace)


for backend in ("journal", "shadow"):
    for device in ("sync", "fifo", "reorder"):
        positive(backend, device)

for fault, device, count in [
    ("early_clear", "sync", 2),
    ("skip_checkpoint", "sync", 2),
    ("skip_checkpoint", "reorder", 2),
    ("early_publish", "sync", 3),
    ("early_snapshot", "sync", 1),
    ("no_log_flush", "reorder", 1),
    ("no_home_flush", "reorder", 2),
    ("no_bank_flush", "reorder", 2),
    ("no_commit_flush", "fifo", 1),
]:
    negative(fault, device, count)

# Preserving issue order is sufficient for the three publication barriers.
for fault in ("no_log_flush", "no_home_flush", "no_bank_flush"):
    backend = FAULTS[fault]
    source = mutate((KV / backend / "store.adb").read_text(), fault)
    assert not Machine(backend, source, arbitrary=True, device="fifo", transactions=True).solve(1)

source = (KV / "journal/store.adb").read_text()
for bad in ("Unknown;", "Device.Write (1, 8);", "Device.Write (V, 0);", "loop null; end loop;"):
    try:
        Machine("journal", source.replace("Device.Write (2, K);", bad))
    except ValueError:
        pass
    else:
        raise AssertionError("accepted unsupported statement: " + bad)
print("PASS: closure, sequences, eight mutations, FIFO controls and syntax rejection")
