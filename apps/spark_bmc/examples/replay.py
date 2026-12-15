"""Replay operations in disposable crash_kv builds and check their disk images."""

from pathlib import Path
import os
import shutil
import subprocess
import tempfile


def survives(events, device, mask):
    """Compute survival from concrete driver events, independently of the AIG."""
    result = [False] * len(events)
    last = max((i for i, (addr, _) in enumerate(events) if not addr), default=-1)
    for i, (addr, value) in enumerate(events):
        if not addr:
            continue
        if device != "sync" and i > last and not mask & (1 << (i - last - 1)):
            if device == "fifo":
                break
            continue
        result[i] = True
    return result


def replay(kv, backend, source, device, trace):
    with tempfile.TemporaryDirectory(prefix="bmc-replay-") as tmp:
        project = Path(tmp) / "crash_kv"
        shutil.copytree(
            kv, project, ignore=shutil.ignore_patterns("bin", "obj", "proof", "local.mk")
        )
        (project / backend / "store.adb").write_text(source)
        subprocess.run(
            ["gprbuild", "-q", "-p", "-P", "crash_kv.gpr", "-XBACKEND=" + backend],
            cwd=project,
            check=True,
        )
        image, log = project / "image", project / "events"
        driver = project / "bin" / backend / "driver"

        def save(words):
            image.write_text("".join(f"{v}\n" for v in words + [0] * (10 - len(words))))

        def run(args, cut=-1):
            log.write_text("")
            env = dict(os.environ, KV_IMAGE=str(image), KV_TRACE=str(log), KV_CUT=str(cut))
            return subprocess.run(
                [driver, *map(str, args)], env=env, text=True, capture_output=True
            )

        def view():
            result = run([])
            if result.returncode and "invalid image" in result.stderr:
                return None
            result.check_returncode()
            return list(map(int, result.stdout.split()))

        save(trace[0]["before"])
        for frame in trace:
            before = view()
            args, cut = frame["args"], frame["cut"]
            expected = before.copy()
            if args[0] == "commit":
                expected = args[1:]
            elif args != ["recover"]:
                expected[args[0] - 1] = args[1]
            # KV_CUT indexes before/after each *write*. Stop at the actual
            # cut even on buffered devices. Executing a mutant beyond it
            # could already violate a later assertion. A barrier between
            # writes is visible immediately before the next write.
            prefix = frame["writes"][:cut]
            point = -1
            if cut is not None:
                n = sum(bool(addr) for addr, _, _ in prefix)
                if prefix and prefix[-1][0]:
                    point = 2 * n - 1
                elif cut < len(frame["writes"]):
                    point = 2 * n
            result = run(args, point)
            assert result.returncode == (77 if point >= 0 else 0), result
            events = [
                (0, None) if s == "flush" else tuple(map(int, s.split()))
                for s in log.read_text().splitlines()
            ]
            if device == "sync":
                events = [e for e in events if e[0]]
            assert events == [(a, v) for a, v, _ in prefix], (events, frame)
            if device != "sync":
                saved = frame["before"].copy()
                keep = survives(events, device, frame["mask"])
                for j, (addr, value) in enumerate(events):
                    if keep[j]:
                        saved[addr - 1] = value
                save(saved)
            disk = list(map(int, image.read_text().split()))
            assert disk == frame["after"] + [0] * (10 - len(frame["after"])), (disk, frame)
            after = view()
            assert before == frame["old"] and after == frame["recovered"], (before, after, frame)
            allowed = [expected] if cut is None else [before, expected]
            assert (after not in allowed) == frame["bad"], (before, expected, after)
            if frame["bad"] or len(trace) <= 3:
                print(f"  Ada view {before} -> {after if after is not None else 'invalid image'}")
