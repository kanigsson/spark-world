"""Run the research suites in order and retain comparable proof observations."""

import argparse
import json
import os
from pathlib import Path
import subprocess
import sys
import tempfile

ROOT = Path(__file__).resolve().parents[2]
sys.path.insert(0, str(ROOT / "tools"))
from research import history

SUITES = {
    "replay": ("proof_frontiers", "replay"),
    "widths": ("proof_frontiers", "widths"),
    "search": ("proof_frontiers", "search"),
    "cases": ("proof_frontiers", "cases"),
    "patterns": ("proof_patterns",),
    "arithmetic": ("proof_frontiers", "arithmetic"),
    "forms": ("proof_frontiers", "forms"),
    "guidance": ("proof_frontiers", "guidance"),
    "scans": ("proof_frontiers", "scans"),
    "utf8-search": ("proof_frontiers", "utf8-search"),
}


def run(args, root, name):
    project, *action = SUITES[name]
    folder = root / name
    folder.mkdir()
    env = dict(
        os.environ,
        SPARK_WORLD_HISTORY=str(args.store / "history.sqlite3"),
        SPARK_WORLD_OUTPUT=str(folder),
        SPARK_WORLD_FRESH="1" if args.fresh else "",
    )
    env.pop("SPARK_WORLD_BASELINE", None)
    if args.baseline:
        env["SPARK_WORLD_BASELINE"] = str(args.baseline / name / "results.json")
    cmd = [
        sys.executable,
        "replay.py",
        *action,
        "--workers",
        str(args.workers),
        "--reps",
        str(args.reps),
    ]
    if name == "patterns":
        cmd += ["--field-steps", str(args.field_steps)]
    print(f"Running {name}", flush=True)
    with (folder / "run.log").open("w") as log:
        process = subprocess.run(
            cmd + args.provers,
            cwd=ROOT / "experiments" / project,
            env=env,
            stdout=log,
            stderr=subprocess.STDOUT,
        )
    entry = dict(suite=name, exit=process.returncode, new=0, reused=0, missing=0)
    report = folder / "results.json"
    if report.exists():
        data = json.loads(report.read_text())
        for trial in data["runs"] + data.get("controls", []):
            field = (
                "missing"
                if trial.get("missing")
                else "reused" if trial["reused"] else "new"
            )
            entry[field] += 1
    if process.returncode:
        print("See", folder / "run.log", file=sys.stderr)
    print(entry, flush=True)
    return entry


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    state = Path(os.environ.get("XDG_STATE_HOME", Path.home() / ".local/state"))
    parser.add_argument("--store", type=Path, default=state / "spark-world/research")
    parser.add_argument(
        "--seed",
        type=Path,
        action="append",
        help="index a trusted prior results directory and exit",
    )
    parser.add_argument(
        "--only",
        action="append",
        choices=SUITES,
        help="repeat to select several suites",
    )
    parser.add_argument("--workers", type=int, default=3)
    parser.add_argument("--reps", type=int, default=2)
    parser.add_argument("--field-steps", type=int, default=2500)
    mode = parser.add_mutually_exclusive_group()
    mode.add_argument(
        "--fresh",
        action="store_true",
        help="force new trials, retaining prior evidence",
    )
    mode.add_argument(
        "--baseline",
        type=Path,
        help="include saved installations from this earlier run",
    )
    parser.add_argument("provers", nargs="*")
    args = parser.parse_args()
    args.store = args.store.expanduser().resolve()
    if args.store.is_relative_to(ROOT):
        parser.error("keep the history outside the checkout")
    if min(args.workers, args.reps, args.field_steps) < 1:
        parser.error("workers, reps and field steps must be positive")
    args.store.mkdir(parents=True, exist_ok=True)
    if args.seed:
        db = history.Store(args.store / "history.sqlite3")
        for path in args.seed:
            print(path, history.seed(db, path.resolve()), "observations")
        return
    args.provers = args.provers or ["gnatprove"]
    # The default guidance run already includes the focused Fast_Strings studies.
    suites = list(
        dict.fromkeys(
            args.only or [s for s in SUITES if s not in ("scans", "utf8-search")]
        )
    )
    if args.baseline:
        args.baseline = args.baseline.resolve()
        for name in suites:
            if not (args.baseline / name / "results.json").is_file():
                parser.error(f"missing baseline for {name}")
    root = Path(tempfile.mkdtemp(dir=args.store, prefix=history.now()[:10] + "-"))
    print("Reports in", root, flush=True)
    entries = []
    lines = [
        "# Release comparison",
        "",
        "Proof trials excluding smoke tests",
        "",
        "| Study | New | Reused | Missing | Run | GNATprove time |",
        "|---|---:|---:|---:|---|---|",
    ]
    for name in suites:
        e = run(args, root, name)
        entries.append(e)
        status = "check log" if e["exit"] else "complete"
        target = "run.log" if e["exit"] else "results.md"
        timing = (
            f"[Wall and CPU]({name}/timings.md)"
            if (root / name / "timings.md").exists()
            else "—"
        )
        lines.append(
            f"| [{name}]({name}/{target}) | {e['new']} | {e['reused']} | {e['missing']} | {status} | {timing} |"
        )
        (root / "index.md").write_text("\n".join(lines) + "\n")
        (root / "index.json").write_text(json.dumps(entries, indent=2))
    if any(e["exit"] for e in entries):
        raise SystemExit(1)


if __name__ == "__main__":
    main()
