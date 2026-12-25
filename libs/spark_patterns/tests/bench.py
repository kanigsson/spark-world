#!/usr/bin/env python3
"""Compare paired operations on identically matched input records."""

import argparse
import csv
import math
from pathlib import Path
import subprocess
import statistics as st

ROOT = Path(__file__).resolve().parents[1]


def corpus(folder):
    if folder:
        return (folder / "source.txt").read_bytes(), (folder / "paths.txt").read_bytes()
    source = b"".join(p.read_bytes() for p in sorted((ROOT / "src").glob("*.ad?")))
    paths = subprocess.check_output(["git", "ls-files", "--full-name", ":/"], cwd=ROOT)
    return source, paths


def cases(source, paths):
    # Each line is a separate subject. Regexp needs dot-star on either
    # side of the expression to simulate an unanchored substring search.
    special = {
        "short": b"b\nab\naab\naaab\n" * 64,
        "needle": b"x" * 4090 + b"needle",
        "near": b"n" * 4090 + b"needle",
        "identifier": b"Test" + b"a" * 4091 + b"0",
        "fields": b"a" * 500 + b"," + b"b" * 500,
        "list": b"abc," * 63 + b"xyz",
    }
    for name, search, whole in [
        ("short", "^a{1,2}b$", "aa?b"),
        ("needle", "needle", ".*needle.*"),
        ("near", "needle", ".*needle.*"),
        ("identifier", "^[A-Za-z][A-Za-z_0-9]*$", "[A-Za-z][A-Za-z_0-9]*"),
        ("fields", "^[^,]+,[^,]+$", "[^,]+,[^,]+"),
        ("list", "^[a-z]+(,[a-z]+)*$", "[a-z]+(,[a-z]+)*"),
        ("literal", "SPARK_Mode", ".*SPARK_Mode.*"),
        ("alternation", "procedure|function", ".*(procedure|function).*"),
        ("keywords", "(is|begin|end) +", ".*(is|begin|end) +.*"),
        (
            "declaration",
            "^ +((procedure|function) +[A-Za-z][A-Za-z_0-9]*)",
            " +((procedure|function) +[A-Za-z][A-Za-z_0-9]*).*",
        ),
        ("digits", "[0-9]+", ".*[0-9]+.*"),
        ("comments", "--.*(loop|match)", ".*--.*(loop|match).*"),
        ("leading", "^ *[0-9]+", " *[0-9]+.*"),
        ("contains", "^.*procedure.*$", ".*procedure.*"),
        ("names", "[A-Z][A-Za-z_0-9]* +:", ".*[A-Z][A-Za-z_0-9]* +:.*"),
        (
            "qualified",
            r"([A-Za-z][A-Za-z_0-9]*\.)+[A-Za-z][A-Za-z_0-9]*",
            r".*([A-Za-z][A-Za-z_0-9]*\.)+[A-Za-z][A-Za-z_0-9]*.*",
        ),
    ]:
        data = special.get(name, source)
        yield name, "regular", whole, data
        yield name, "ordered", search, data
    yield "paths", "glob", "*.ad?", paths
    yield "libs", "glob", "libs/*.{adb,ads}", paths
    yield "constraint", "regular", "[a-z]" * 80, b"a" * 80
    yield "capture", "captures", "([A-Z][A-Za-z_0-9]* +:)", source
    yield "ref", "captures", r"^([a-z]+)-\1$", b"abcd-abcd\na-a\n!ba-abc\n-abc\n" * 16
    yield "lazy", "captures", "<(.*?)>", b"<one><two>\nx<y><z>\n<>\nabc\n" * 16
    yield "bounded", "ordered", "^a{1,128}b$", b"a" * 96 + b"b"


def stress(source, paths):
    """Keep potential exponential backtracking out of the ordinary averages."""
    for name, data in [
        ("absent", b"a" * 16 + b"c"),
        ("wrong_end", b"a" * 16 + b"bc"),
        ("wrong_middle", b"a" * 16 + b"cb"),
        ("success", b"a" * 16 + b"b"),
    ]:
        yield name, "regular", "(a|aa)*[b]", data
        yield name, "ordered", "^(a|aa)*[b]$", data
    for name, data in [
        ("long_tag", b"<" + b"a" * 4094 + b">"),
        ("open_tag", b"<" + b"a" * 4095),
    ]:
        yield name, "regular", "<.*>", data
        yield name, "captures", "<(.*?)>", data
    # Many overlapping starts of a long literal, a nested quantifier,
    # and a repeated group whose first interpretation has to be undone.
    for name, expr, data in [
        ("late_miss", "a" * 127 + "b", b"a" * 4096),
        ("nested", r"(a+)+[b]", b"a" * 12 + b"cb"),
        ("unwind", r"(ab|a)*ab", b"ab" * 64),
    ]:
        yield name, "regular", expr if name != "late_miss" else ".*" + expr + ".*", data
        yield name, "ordered", expr if name == "late_miss" else "^" + expr + "$", data


def limits(source, paths):
    """Cross the position-word and transition-width boundaries."""
    yield "suffix64", "regular", "a" * 63 + "b+", b"a" * 63 + b"b" * 65
    yield "groups80", "regular", "(a|b)" * 16, b"ab" * 8
    yield "groups225", "regular", "(ab|cd)" * 32 + "z+", b"abcd" * 16 + b"zz"
    yield "suffix256", "regular", "a" * 255 + "b+", b"a" * 255 + b"b" * 65
    yield "glob165", "glob", "*" + "ab" * 80 + ".???", b"x" * 64 + b"ab" * 80 + b".adb"
    yield "subsets", "regular", "(a|b)*a" + "(a|b)" * 8, b"ab" * 63 + b"a"


def fallback(source, paths):
    """Go beyond each Regexp table limit, including overlapping glob starts."""
    yield "suffix4096", "regular", "a" * 4095 + "b+", b"a" * 4095 + b"b"
    yield "runs4096", "regular", "a*" + "b" * 4094 + "c+", b"aa" + b"b" * 4094 + b"cc"
    yield "glob4100", "glob", "*" + "a" * 4095 + ".adb", b"src/" + b"a" * 4095 + b".adb"
    yield "subsets8192", "regular", "(a|b)*a" + "(a|b)" * 12, b"ab" * 63 + b"a"


SUITES = {"standard": cases, "limits": limits, "stress": stress, "fallback": fallback}


def paired(binary, name, mode, expr, data, args, writer):
    def call(engine, operation):
        return (
            subprocess.check_output(
                [binary, engine, mode, expr, operation, str(args.seconds)], input=data
            )
            .decode()
            .strip()
        )

    call("runtime", "check")
    ratios = {}
    for operation in args.operations:
        measured = {"runtime": [], "spark": []}
        for i in range(args.samples):
            for engine in list(measured)[:: 1 if i % 2 == 0 else -1]:
                rows, size, hits, count, elapsed = call(engine, operation).split()
                ns = float(elapsed) * 1e9 / int(count)
                if operation == "search":
                    ns /= int(rows)
                measured[engine].append(ns)
                writer.writerow(
                    [
                        name,
                        mode,
                        expr,
                        engine,
                        operation,
                        i,
                        rows,
                        size,
                        hits,
                        count,
                        elapsed,
                        f"{ns:.5f}",
                    ]
                )
        g, s = measured.values()
        ratio = st.median(y / x for x, y in zip(g, s, strict=True))
        print(
            f"{mode:9s} {name:13s} {operation:7s} {st.median(g):11.2f} {st.median(s):11.2f} {ratio:8.3f}",
            flush=True,
        )
        ratios[operation] = ratio
    return ratios


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--corpus", type=Path)
    parser.add_argument("--binary", type=Path, default=ROOT / "bin/release/bench_patterns")
    parser.add_argument("--csv", type=Path)
    parser.add_argument("--samples", type=int, default=3)
    parser.add_argument("--seconds", type=float, default=0.005)
    parser.add_argument(
        "--operations", nargs="+", choices=("search", "compile"), default=["search", "compile"]
    )
    parser.add_argument("--only", nargs="+")
    parser.add_argument("--suite", choices=SUITES, default="standard")
    parser.add_argument("--modes", nargs="+")
    args = parser.parse_args()
    if args.samples <= 0 or not (0 < args.seconds < 60):
        parser.error("use positive samples and a duration under 60 seconds")
    totals = {}
    with (args.csv or Path("/dev/null")).open("w") as out:
        writer = csv.writer(out)
        writer.writerow(
            "case mode expression engine operation sample records bytes sink runs seconds ns".split()
        )
        print("dialect   workload      action      GNAT(ns)   SPARK(ns)  S/G time")
        workloads = SUITES[args.suite]
        for name, mode, expr, data in workloads(*corpus(args.corpus)):
            if args.only and name not in args.only or args.modes and mode not in args.modes:
                continue
            for op, value in paired(args.binary, name, mode, expr, data, args, writer).items():
                family = "regexp" if mode in ("regular", "glob") else "regpat"
                totals.setdefault((family, op), []).append(value)
    if not totals:
        parser.error("no matching workloads")
    for key, values in sorted(totals.items()):
        print(
            *key,
            len(values),
            "pairs",
            f"geomean {math.exp(st.mean(map(math.log, values))):.3f}",
            f"median {st.median(values):.3f}",
            "faster",
            sum(x < 1 for x in values),
        )


if __name__ == "__main__":
    main()
