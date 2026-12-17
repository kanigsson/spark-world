"""Summarize whole GNATprove invocations, keeping historical evidence visible."""

import argparse
from collections import defaultdict
import json
from pathlib import Path
from statistics import median


def interval(samples):
    return f"{median(samples):.3f} ({min(samples):.3f}–{max(samples):.3f})"


def sections(data):
    reps = data["options"]["reps"]
    workers = data["options"]["workers"]
    tools = data["tools"]
    groups = defaultdict(list)
    for r in data["runs"]:
        groups[r.get("profile", "proof"), r["variant"], r["tool"]].append(r)
    lines = [
        "",
        "Seconds per invocation, median (minimum–maximum). Wall time covers launch to exit. "
        "CPU time includes user and system time charged to GNATprove and its children.",
        "",
        f"{reps} repetitions, {workers} concurrent trial slots. Flow runs are separate commands.",
        "",
    ]
    detail = [
        "## Individual measurements",
        "",
        "| Profile | Body | GNATprove | Outcome | Reused | Wall s | CPU s |",
        "|---|---|---|---|---:|---:|---:|",
    ]
    comparable = workers == 1 and all(r.get("reused") is False for r in data["runs"])
    if comparable:
        lines += [
            "Each total sums the same bodies within a repetition, then summarizes the totals. "
            "Only bodies that passed every repetition on every installation qualify.",
            "",
            "| Profile | GNATprove | Bodies | Total wall s | Total CPU s |",
            "|---|---|---:|---:|---:|",
        ]
    else:
        lines += [
            "**Descriptive timings only.** Trials ran concurrently or include prior measurements. "
            "Run with one worker and fresh proofs to compare releases.",
            "",
        ]
    profiles = data.get("profiles") or sorted({k[0] for k in groups})
    variants = data.get("variants") or list(data["inputs"])
    for profile in profiles:
        common = []
        for name in data.get("profile_variants", {}).get(profile, variants):
            passed = True
            for key, tool in tools.items():
                rows = groups[profile, name, key]
                rows.sort(key=lambda r: r["rep"])
                complete = [r["rep"] for r in rows] == list(range(1, reps + 1))
                states = {r["status"] for r in rows}
                status = next(iter(states)) if len(states) == 1 else "mixed"
                if not complete:
                    status = "missing"
                if "unsupported" in tool:
                    status = "unsupported"
                valid = status not in (
                    "error",
                    "missing",
                    "unsupported",
                    "mixed",
                ) and all("wall" in r and "cpu" in r for r in rows)
                passed &= valid and status == "pass"
                costs = [
                    interval([r[k] for r in rows]) if valid else "—"
                    for k in ("wall", "cpu")
                ]
                label = (
                    tool["version"].splitlines()[0]
                    if "version" in tool
                    else tool["unsupported"]
                )
                reused = sum(bool(r.get("reused")) for r in rows)
                detail.append(
                    f"| {profile} | {name} | {label} | {status} | {reused} | {costs[0]} | {costs[1]} |"
                )
            if passed:
                common.append(name)
        if comparable and common:
            for key, tool in tools.items():
                costs = [
                    interval(
                        [
                            sum(groups[profile, name, key][i][k] for name in common)
                            for i in range(reps)
                        ]
                    )
                    for k in ("wall", "cpu")
                ]
                lines.append(
                    f"| {profile} | {tool['version'].splitlines()[0]} | {len(common)} | {costs[0]} | {costs[1]} |"
                )
        elif comparable:
            lines.append(f"| {profile} | No common successful bodies | 0 | — | — |")
    return "\n".join(lines), "\n".join(detail)


def report(data):
    summary, detail = sections(data)
    return f"# GNATprove time\n{summary}\n\n{detail}\n"


def write(folder, data):
    summary, detail = sections(data)
    (folder / "timings.md").write_text(f"# GNATprove time\n{summary}\n\n{detail}\n")
    return (
        f"\n## GNATprove time\n{summary}\n\n[Wall and CPU times by body](timings.md)\n"
    )


if __name__ == "__main__":
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("suite", type=Path, help="suite folder containing results.json")
    folder = parser.parse_args().suite
    print(report(json.loads((folder / "results.json").read_text())), end="")
