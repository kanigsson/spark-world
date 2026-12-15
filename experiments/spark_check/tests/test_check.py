"""Independent finite Ada executions, BFS, preservation and replay checks."""

from collections import deque
from itertools import product
from pathlib import Path
from tempfile import TemporaryDirectory
import subprocess
import sys
import tomllib

sys.path.insert(0, str(Path(__file__).resolve().parents[1]))
from cases import CASES
from check import run
from examples.variants import FAULTS, prepare
from machine import Machine
from model import bitstring, leaves
from replay import Mismatch, replay


def example(name):
    path = Path("examples", name + ".toml")
    d = tomllib.loads(path.read_text())
    d["project"] = str((path.parent / d["project"]).resolve())
    return d


def finite(ops):
    return dict(
        project="examples/examples.gpr",
        api="Finite",
        operations=ops,
        state=["Finite." + n for n in ("Data", "X", "M", "Ready")],
        calls=1,
    )


def row(m, name, values, state=None, cut=15, mask=0):
    data = [0] * len(m.c.inputs)

    def put(w, v):
        for i, b in enumerate(w.bits):
            data[b // 2 - 1] = (v >> i) & 1

    put(m.selector, list(m.operations).index(name))
    for w, v in zip(leaves(m.args[name]), values, strict=True):
        put(w, v)
    if m.environment:
        put(m.environment.cut, cut)
        if m.environment.policy != "sync":
            put(m.environment.mask, mask)
    return bitstring(data + (m.c.reset if state is None else state))


def schedule(m, requests):
    state = m.c.reset
    trace = []
    for name, args, *environment in requests:
        (get,) = m.c.interpret([row(m, name, args, state, *environment)])
        f = m.frame(get)
        assert f["enabled"] and not f["failure"], f
        state = [get(b) for b in m.c.next]
        trace.append(f)
    return trace


def differential():
    change = "Change(Finite.Small,Finite.Color,Finite.Counter)"
    ops = [change, "Nested", "Narrow", "Fetch", "Broken", "Overflow"]
    m = Machine(finite([*ops, "Arithmetic"]))
    rows = [row(m, change, values) for values in product(range(-2, 3), range(3), range(5))]
    rows.extend(row(m, name, [n]) for name in ops[1:5] for n in range(-2, 3))
    rows.extend(row(m, "Overflow", [n]) for n in (2147483646, 2147483647))
    rows.extend(row(m, "Arithmetic", values) for values in product(range(-2, 3), repeat=3))
    expected = subprocess.check_output(["obj/examples/enumerate"], text=True).splitlines()
    for get, line in zip(m.c.interpret(rows), expected, strict=True):
        f = m.frame(get)
        a = f["after"]
        if f["failure"]:
            result = ["assertion" if f["failure"][0].startswith("precondition") else "constraint"]
        elif not f["enabled"]:
            result = ["assertion"]
        else:
            result = [str(a["finite." + k]) for k in ("x", "m", "ready")]
        assert line.split() == result, (line, f)
    print(f"Matched {len(rows)} compiled Ada calls")
    for name, kind in zip(
        ops[1:],
        ("precondition finite.change", "range", "index", "index", "overflow"),
        strict=True,
    ):
        with TemporaryDirectory() as path:
            r = run(finite([name]), Path(path))
            assert r["failure"][0] == kind and r["replay"] == "matched", r
    with TemporaryDirectory() as path:
        r = run(dict(finite(["Stop"]), constructor="Bad_Initial", calls=0), Path(path))
        assert r["failure"][0] == "postcondition" and r["depth"] == 0 and r["replay"] == "matched"
    with TemporaryDirectory() as path:
        r = run(dict(finite(["Stop"]), constructor="Bad_Entry", calls=0), Path(path))
        assert r["failure"][0] == "precondition finite.bad_entry" and r["depth"] == 0
    with TemporaryDirectory() as path:
        r = run(dict(finite(["Disabled"]), calls=3), Path(path))
        assert r["unreachable"] == ["Disabled"] and r["status"] == "no hit"
    m = Machine(finite(["Stop"]))
    (first,) = m.c.interpret([row(m, "Stop", [])])
    (second,) = m.c.interpret([row(m, "Stop", [], [first(b) for b in m.c.next])])
    assert first(m.success) and not second(m.success) and not second(m.bad)
    invalid = Machine(finite([change]))
    for get in invalid.c.interpret(
        [row(invalid, change, [0, 3, 0]), row(invalid, change, [0, 0, 7])]
    ):
        assert not get(invalid.success) and not get(invalid.bad)
    for cfg in (
        finite(["Illegal"]),
        finite(["Change"]),
        dict(example("queue"), unroll=1),
        dict(example("queue"), nodes=10),
    ):
        try:
            Machine(cfg)
        except ValueError:
            pass
        else:
            raise AssertionError(cfg)


def boundaries():
    # Compile or reject new units in isolated GPR contexts. These source
    # forms must never turn an unsupported operation into a safety result.
    for extra, implementation, reason in [
        ("", "Act;", "recursion"),
        ("", "null; exception when others => null;", "unsupported"),
        ("task Worker;", "null;", "tasking"),
        ("type Ptr is access Integer;", "null;", "storage"),
        ("procedure Pair (X : in out Integer; Y : in out Integer);", "Pair (N,N);", "alias"),
        ("procedure External with Import;", "External;", "missing body"),
        (
            "function Impure return Boolean;",
            "if Impure then N := 1; end if;",
            "expression function",
        ),
    ]:
        with TemporaryDirectory() as tmp:
            path = Path(tmp)
            (path / "probe.gpr").write_text("project Probe is end Probe;")
            (path / "probe.ads").write_text(
                "package Probe is " + extra + " procedure Act; end Probe;"
            )
            helper = ""
            if "Impure" in extra:
                helper = "function Impure return Boolean is begin return False; end Impure;"
            if "Pair" in extra:
                helper = extra[:-1] + " is begin null; end Pair;"
            (path / "probe.adb").write_text(
                "package body Probe is "
                + helper
                + " procedure Act is N : Integer := 0; begin "
                + implementation
                + " end Act; end Probe;"
            )
            try:
                Machine(dict(project=str(path / "probe.gpr"), api="Probe", operations=["Act"]))
            except ValueError as err:
                assert reason in str(err), err
            else:
                raise AssertionError(reason)
    cfg = example("store")
    del cfg["environment"]
    try:
        Machine(cfg)
    except ValueError as err:
        assert "missing environment" in str(err), err
    else:
        raise AssertionError("missing device relation")
    # Illegal selector values must not revive a killed trace.
    m = Machine(finite(["Stop"]))
    invalid = row(m, "Stop", [])
    invalid = "1" + invalid[1:]
    (get,) = m.c.interpret([invalid])
    assert not get(m.success) and not get(2 * m.c.size)
    state = [get(b) for b in m.c.next]
    (dead,) = m.c.interpret([row(m, "Stop", [], state)])
    assert not dead(m.success)
    try:
        m.c.solve(m.property, 65536, 1)
    except ValueError as error:
        assert "cell limit" in str(error)
    else:
        raise AssertionError("cell limit")
    print("unsupported units, missing environment, invalid selector and limits passed")


def bfs(capacity, fault):
    # Deliberately independent of both the lowered operations and the Ada
    # ghost queue. States include stale slots and a mathematical FIFO.
    pending = deque([((0,) * capacity, 0, (), 0)])
    seen = set()
    while pending:
        slots, head, fifo, depth = pending.popleft()
        if (slots, head, fifo) in seen:
            continue
        seen.add((slots, head, fifo))
        if tuple(slots[(head + i) % capacity] for i in range(len(fifo))) != fifo:
            return depth
        if len(fifo) < capacity:
            for x in range(3):
                data = list(slots)
                data[(head + len(fifo)) % capacity] = 0 if fault == "stale_value" else x
                pending.append((tuple(data), head, fifo + (x,), depth + 1))
        if fifo:
            next_head = head if fault == "wrong_index" else (head + 1) % capacity
            pending.append((slots, next_head, fifo[1:], depth + 1))
        pending.append((slots, 0, (), depth + 1))
    return None


def queue():
    for n, fault in product((2, 3), (None, "wrong_index", "stale_value")):
        with TemporaryDirectory() as path:
            cfg = example("queue")
            prepare(cfg, Path(path), fault, n)
            if n == 3 and not fault:
                cfg["calls"] = 3
            r = run(cfg, Path(path))
            expected = bfs(n, fault)
            assert (r["depth"] if r["failure"] else None) == expected, r
            assert not r["unreachable"]
            if fault:
                assert r["replay"] == "matched"
            print("queue", n, fault, r["status"], r["depth"])
    m = Machine(example("queue"))
    trace = schedule(
        m,
        [
            ("Push", [1]),
            ("Push", [2]),
            ("Pop", []),
            ("Push", [0]),
            ("First", []),
            ("Pop", []),
            ("First", []),
            ("Clear", []),
            ("Length", []),
        ],
    )
    assert [f["result"] for f in trace if f["result"] is not None] == [2, 0, 0]
    with TemporaryDirectory() as path:
        replay(m, trace, Path(path))
    trace[0]["after"]["$object"]["head"] = 1
    with TemporaryDirectory() as path:
        try:
            replay(m, trace, Path(path))
        except Mismatch as error:
            assert "observation 3" in str(error), error
        else:
            raise AssertionError("missed divergent state")


def allocator():
    for target in (None, "Arena.Fragmented"):
        with TemporaryDirectory() as path:
            r = run(example("allocator"), Path(path), target=target)
            assert not r["failure"] and not r["unreachable"]
            if target:
                assert r["status"] == "reached" and r["depth"] == 4
    m = Machine(example("allocator"))
    (disabled,) = m.c.interpret([row(m, "Release", [1])])
    assert not disabled(m.success) and not disabled(m.bad)
    trace = schedule(
        m, [("Try_Release", [1]), ("Allocate", [4]), ("Allocate", [1]), ("Release", [1])]
    )
    assert trace[0]["outputs"]["arena.try_release.released"] == 0
    assert trace[2]["outputs"]["arena.allocate.start"] == 0
    with TemporaryDirectory() as path:
        replay(m, trace, Path(path))
    print("allocator exhaustion, misuse and shortest fragmentation passed")


def store():
    for backend, policy in product(("journal", "shadow"), ("sync", "fifo", "reorder")):
        cfg = example("store")
        cfg["scenario"]["BACKEND"] = backend
        cfg["environment"]["policy"] = policy
        with TemporaryDirectory() as path:
            r = run(cfg, Path(path), arbitrary=True)
            assert r["status"] == "no hit" and not r["unreachable"], r
        m = Machine(cfg)
        trace = schedule(
            m,
            [
                ("Commit", [2, 4, 5]),
                ("Recover", [], 2, 5),
                ("Recover", [], 1, 5),
                ("Recover", []),
                ("Put", [2, 0], 3, 5),
                ("Put", [2, 0]),
                ("Recover", []),
            ],
        )
        with TemporaryDirectory() as path:
            replay(m, trace, Path(path))
        print(backend, policy, "preservation and restart replay passed")
    for fault, policy, n in CASES:
        cfg = example("store")
        cfg["scenario"]["BACKEND"] = FAULTS[fault]
        cfg["environment"]["policy"] = policy
        cfg["calls"] = n
        if fault != "early_snapshot":
            cfg["operations"] = ["Put", "Recover"]
        with TemporaryDirectory() as path:
            prepare(cfg, Path(path), fault, None)
            r = run(cfg, Path(path))
            assert r["failure"] and r["depth"] == n and r["replay"] == "matched", r
            print(fault, r["depth"], r["failure"])


if __name__ == "__main__":
    differential()
    boundaries()
    queue()
    allocator()
    store()
