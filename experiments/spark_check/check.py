"""Find a shortest legal failing call sequence or a reachable Boolean target."""

import argparse
import resource
import json
from pathlib import Path
import subprocess
import tempfile
import time
import tomllib

from machine import Machine
from model import decode, walk
from dataclasses import asdict
import libadalang as L
from replay import replay, Mismatch


def config(args, folder):
    path = args.config.resolve()
    cfg = tomllib.loads(path.read_text())
    cfg["project"] = str((path.parent / cfg["project"]).resolve())
    for item in args.scenario:
        k, v = item.split("=", 1)
        cfg.setdefault("scenario", {})[k] = v
    if args.operations:
        cfg["operations"] = args.operations.split(",")
    if args.policy:
        cfg["environment"]["policy"] = args.policy
    if args.calls is not None:
        cfg["calls"] = args.calls
    if args.fault or args.capacity is not None:
        from examples.variants import prepare

        prepare(cfg, folder, args.fault, args.capacity)
    return cfg


def save(path, obj):
    path.write_text(json.dumps(obj, indent=2) + "\n")


def run(cfg, folder, arbitrary=False, target=None, timeout=60, external=False):
    start = time.monotonic()
    calls = 1 if arbitrary else cfg["calls"]
    if calls < 0:
        raise ValueError("negative call bound")
    save(
        folder / "settings.json",
        dict(config=cfg, arbitrary=arbitrary, target=target, timeout=timeout, external=external),
    )
    m = Machine(cfg, arbitrary, target)
    c = m.c
    save(folder / "map.json", m.mapping())
    (folder / "model.aag").write_text(c.aag(m.property))
    extracted = time.monotonic()
    rows = [] if m.init_failure or not calls else c.solve(m.property, calls, timeout, external)
    solved = time.monotonic()
    save(folder / "solver-inputs.json", rows)
    try:
        if m.environment and rows:
            m.environment.minimize(c, rows)
        save(folder / "inputs.json", rows)
        trace = m.trace(rows)
    except ValueError as error:
        raise Mismatch(str(error)) from error
    save(folder / "trace.json", trace)
    failure = m.init_failure or (trace[-1]["failure"] if trace else None)
    depth = len(trace) if trace or failure else calls
    unreachable = []
    for name, r in m.reach.items():
        if m.init_failure or not calls or not c.solve(r, calls, timeout, external):
            unreachable.append(name)
    replayed = "no witness"
    if failure or trace:
        replayed = replay(m, trace, folder, m.init_failure)
    result = dict(
        peak_KiB=max(
            resource.getrusage(who).ru_maxrss
            for who in (resource.RUSAGE_SELF, resource.RUSAGE_CHILDREN)
        ),
        status="violation" if failure else "reached" if trace else "no hit",
        scope=(
            "one call from invariant states (possibly unreachable)"
            if arbitrary
            else "from initialization"
        ),
        project=cfg["project"],
        api=cfg["api"],
        initial=m.cfg.get("constructor", "elaboration"),
        elaborated=decode(m.initial, lambda r: r),
        invariant=cfg.get("invariant"),
        target=target,
        domains=walk(m.arg_types, asdict),
        state_types=walk(m.types, asdict),
        assumptions=[
            "sequential, nonrecursive calls",
            "GNAT integer bases, checks enabled",
            "only declared state, inputs and environment effects",
        ],
        limits=dict(unroll=m.project.limit, nodes=c.limit + 3, cells=65536, timeout=timeout),
        operations=cfg["operations"],
        calls=calls,
        depth=depth,
        environment=cfg.get("environment"),
        scenario=cfg.get("scenario", {}),
        failure=failure,
        unreachable=unreachable,
        trace=trace,
        state=len(c.state),
        inputs=len(c.inputs),
        gates=c.size - len(c.state) - len(c.inputs),
        clauses=3 * (c.size + 1) * depth + 1 if depth else 0,
        extraction_s=round(extracted - start, 4),
        solve_s=round(solved - extracted, 4),
        replay=replayed,
    )
    save(folder / "result.json", result)
    return result


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("config", type=Path)
    parser.add_argument(
        "--json", action="store_true", help="print the full result including all fields"
    )
    parser.add_argument(
        "--out", type=Path, help="new directory for the model, inputs and replay sources"
    )
    parser.add_argument("-X", dest="scenario", action="append", default=[])
    parser.add_argument("--operations")
    parser.add_argument("--policy")
    parser.add_argument("--fault")
    parser.add_argument("--capacity", type=int)
    scope = parser.add_mutually_exclusive_group()
    scope.add_argument("--arbitrary", action="store_true")
    scope.add_argument("--calls", type=int)
    parser.add_argument("--target")
    parser.add_argument("--external", action="store_true", help="check external proofs in spark-bmc")
    parser.add_argument("--timeout", type=float, default=60)
    args = parser.parse_args()
    folder = args.out.resolve() if args.out else Path(tempfile.mkdtemp(prefix="spark-check-"))
    if args.out:
        folder.mkdir(parents=True, exist_ok=False)
    if not args.json:
        print("Artifacts in", folder, flush=True)
    try:
        cfg = config(args, folder)
        result = run(cfg, folder, args.arbitrary, args.target, args.timeout, args.external)
    except Mismatch as err:
        print("Replay mismatch", err)
        return 2
    except (
        L.ProjectError,
        L.PropertyError,
        ValueError,
        KeyError,
        TypeError,
        AttributeError,
        IndexError,
        OSError,
        subprocess.SubprocessError,
        ImportError,
    ) as err:
        print("Incomplete", err)
        return 1
    if args.json:
        print(json.dumps(dict(result, folder=str(folder)), indent=2))
    else:
        print(f"{result['api']} {result['scope']} through {result['calls']} call(s)")
        print("Operations", ", ".join(result["operations"]))
        if result["unreachable"]:
            print("Unreachable", ", ".join(result["unreachable"]))
        if result["failure"]:
            kind, loc = result["failure"]
            print(f"Violation after {result['depth']} call(s), {kind} at {loc}")
        elif result["trace"]:
            print(f"Reached {result['target']} after {result['depth']} call(s)")
        else:
            print(
                "No violation" + (" or target" if result["target"] else "") + " within this bound"
            )
            print("Initial values", result["elaborated"])
            print("Argument domains", result["domains"])
            print("Invariant", result["invariant"], "scenario", result["scenario"])
            print("Environment", result["environment"], "limits", result["limits"])
            print("Assumes", ", ".join(result["assumptions"]))
        for i, f in enumerate(result["trace"], 1):
            actuals = ", ".join(str(x) for x in f["args"].values())
            print(f"  {i}. {f['operation']}" + (f" ({actuals})" if actuals else ""))
            if "external" in f:
                print("    ", f["external"])
                print("     Observations", f["observations"])
            if f["result"] is not None or f["outputs"]:
                print("     Returned", f["outputs"] or f["result"])
        if result["trace"] or result["failure"]:
            print(f"Ada replay {result['replay']}. Run sh {folder}/run.sh")
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
