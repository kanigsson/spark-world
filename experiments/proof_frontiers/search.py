"""Compare only complete repeated proofs, always within the same budget."""

from collections import Counter
from html import escape
import statistics


def frontier(times, invariants):
    """Minimize both median runtime and invariant count. Keep exact ties."""

    def dominates(a, b):
        return (
            times[a] <= times[b]
            and invariants[a] <= invariants[b]
            and (times[a] < times[b] or invariants[a] < invariants[b])
        )

    return [v for v in times if not any(dominates(w, v) for w in times)]


def outcome(runs, reps):
    if sorted(r["rep"] for r in runs) != list(range(1, reps + 1)):
        return "missing"
    statuses = {r["status"] for r in runs}
    if "error" in statuses:
        return "error"
    if len(statuses) > 1:
        return "mixed"
    return statuses.pop()


def compare(result):
    rows = {}
    for r in result["runs"]:
        rows.setdefault((r["tool"], r["profile"], r["variant"]), []).append(r)
    return {
        (key, budget): {
            v: outcome(rows.get((key, budget, v), []), result["options"]["reps"])
            for v in result["variants"]
        }
        for budget in result["profiles"]
        for key in result["tools"]
    }


def changes(before, after):
    # An inconclusive pair cannot establish a gain or regression.
    return {
        label: [v for v in before if (before[v], after[v]) == pair]
        for label, pair in [
            ("gained", ("unproved", "pass")),
            ("lost", ("pass", "unproved")),
        ]
    }


def plot(rows, out):
    # Each row is a frontier for one workload. Scale time by that row's
    # simple implementation so the long inputs fit on the same plot.
    costs = sorted({c for _, points, _ in rows for c, _, _ in points})
    column = max(245, 640 // len(costs))
    width = 130 + column * len(costs)
    height = 110 + 46 * len(rows)
    svg = [
        f'<svg xmlns="http://www.w3.org/2000/svg" width="{width}" height="{height}" viewBox="0 0 {width} {height}">',
        "<title>Count Pareto frontiers by input size</title>",
        '<rect width="100%" height="100%" fill="white"/>',
        '<g font-family="sans-serif" font-size="14" fill="#17334c">',
        '<text x="22" y="32" font-size="21" font-weight="bold">Count · median time relative to the simple loop</text>',
        '<text x="22" y="56" fill="#4a5d70">Shorter bars are faster. Each row shows only fully proved, non-dominated implementations.</text>',
        '<text x="22" y="85" font-weight="bold">Bytes</text>',
    ]
    positions = {c: 130 + i * column for i, c in enumerate(costs)}
    for cost, x in positions.items():
        svg.append(
            f'<text x="{x}" y="85" font-weight="bold">{cost} loop invariant{"s" if cost>1 else ""}</text>'
        )
    for i, (size, points, baseline) in enumerate(rows):
        y = 103 + 46 * i
        if i % 2 == 0:
            svg.append(
                f'<rect x="12" y="{y-9}" width="{width-24}" height="46" fill="#f1f5f8"/>'
            )
        svg.append(f'<text x="22" y="{y+18}">{size:,}</text>')
        for cost, ns, labels in points:
            x = positions[cost]
            ratio = ns / baseline
            color = "#536c83" if cost == 1 else "#087560"
            label = escape(labels.split(",")[0]) + ("*" if "," in labels else "")
            svg.extend(
                [
                    f'<rect x="{x}" y="{y}" width="{(column-35)*ratio:.2f}" height="8" rx="2" fill="{color}"/>',
                    f'<text x="{x}" y="{y+26}"><title>{escape(labels)}</title>{label} · {ns:,.2f} ns · {ratio:.2f}×</text>',
                ]
            )
    svg.extend(["</g>", "</svg>"])
    out.write_text("\n".join(svg) + "\n")


def report(result, out):
    matrix = compare(result)
    native = result["native"]["variants"]
    costs = {v: n["invariants"] for v, n in native.items()}
    versions = {
        k: t["version"].splitlines()[0] if "version" in t else t["unsupported"]
        for k, t in result["tools"].items()
    }
    lines = [
        "# Count search",
        "",
        "bN uses N bytes. Suffixes name removed bounds (part, done or both). Every repetition must prove.",
        "",
        "| GNATprove | Steps | Proved | Other outcomes |",
        "|---|---:|---|---|",
    ]
    groups = {}
    for (key, budget), cells in matrix.items():
        passed = tuple(v for v, s in cells.items() if s == "pass")
        other = ", ".join(
            f"{s} {list(cells.values()).count(s)}"
            for s in sorted(set(cells.values()) - {"pass"})
        )
        lines.append(
            f"| {versions[key]} | {budget} | {', '.join(passed) or '—'} | {other or '—'} |"
        )
        if passed:
            groups.setdefault(passed, []).append(f"{versions[key]} at {budget}")
    lines += [
        "",
        "## Annotation removal",
        "",
        "Each entry counts widths proved on every repeat, out of seven. The simple loop is excluded.",
        "",
        "| GNATprove | Steps | Both bounds | Drop Done | Drop Part | Drop both |",
        "|---|---:|---:|---:|---:|---:|",
    ]
    for (key, budget), cells in matrix.items():
        counts = Counter(
            v.partition("-")[2]
            for v, s in cells.items()
            if v != "simple" and s == "pass"
        )
        totals = " | ".join(
            str(counts[tag]) for tag in ("", "done", "part", "part-done")
        )
        lines.append(f"| {versions[key]} | {budget} | {totals} |")
    failures = Counter(
        (f["entity"], f["rule"], f["reason"])
        for run in result["runs"]
        for f in run.get("failures", [])
    )
    if failures:
        lines += ["", "Open checks across all repetitions", ""]
        lines += [
            f"- {n} {name} {rule} ({why})"
            for (name, rule, why), n in sorted(failures.items())
        ]
    lines += [
        "",
        "## Adjacent releases in the supplied order",
        "",
        "Only repeated passes and repeated unproved outcomes count as transitions.",
        "",
    ]
    keys = list(versions)
    for budget in result["profiles"]:
        for a, b in zip(keys, keys[1:]):
            delta = changes(matrix[a, budget], matrix[b, budget])
            comparison = ", ".join(f"{k} {', '.join(v)}" for k, v in delta.items() if v)
            incomplete = sum(
                1
                for v in result["variants"]
                if any(matrix[i, budget][v] not in ("pass", "unproved") for i in (a, b))
            )
            if incomplete:
                comparison += f" ({incomplete} inconclusive)"
            lines.append(
                f"- {budget} · {versions[a]} → {versions[b]} · {comparison or 'no confirmed change'}"
            )
    lines += [
        "",
        "## Frontiers",
        "",
        "Each cell gives the implementation, invariant count and median ns/call. Stars in plots mark ties.",
        "",
    ]
    for index, (passed, settings) in enumerate(groups.items(), 1):
        lines += [
            f"### Group {index}",
            "",
            *["- " + s for s in settings],
            "",
            "| Bytes | Frontier |",
            "|---:|---|",
        ]
        rows = []
        for size in result["native"]["sizes"]:

            def median(v):
                return statistics.median(
                    native[native[v]["timed_as"]]["samples"][str(size)]
                )

            times = {v: median(v) for v in passed}
            winners = frontier(times, costs)
            points = {}
            for v in winners:
                points.setdefault((costs[v], times[v]), []).append(v)
            points = [
                (c, t, ", ".join(names)) for (c, t), names in sorted(points.items())
            ]
            lines.append(
                f"| {size:,} | "
                + " · ".join(f"{n} ({c}, {t:.2f})" for c, t, n in points)
                + " |"
            )
            rows.append((size, points, median("simple")))
        if "simple" in passed and len(passed) > 1:
            name = f"frontier-{index}.svg"
            plot(rows, out / name)
            lines += ["", f"![Group {index} time by invariant count]({name})", ""]
    return "\n".join(lines) + "\n"
