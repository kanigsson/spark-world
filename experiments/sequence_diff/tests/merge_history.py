"""Select Ada blobs changed on both sides of historical two-parent merges."""
import argparse
import json
import subprocess
import sys
from pathlib import Path
import tempfile
import time


def collect(repo, tip):
    def git(*args):
        return subprocess.check_output(["git", "-C", repo, *args])

    def changes(base, parent):
        raw = git("diff-tree", "--no-commit-id", "-r", "--no-renames",
                  "--diff-filter=M", "--raw", "-z", base, parent)
        fields = iter(raw.split(b"\0")[:-1])
        result = {}
        for entry, path in zip(fields, fields):
            old_mode, mode, old, new, _ = entry.split()
            if (old_mode.startswith(b":100") and mode.startswith(b"100")
                    and path.lower().endswith((b".adb", b".ads"))
                    and old != new):
                result[path] = (old.decode(), new.decode())
        return result

    tip = git("rev-parse", "--verify", tip + "^{commit}").strip().decode()
    merges = git("rev-list", "--parents", "--merges", "--max-parents=2", tip)
    stats = dict(tip=tip, merges=0, non_unique_base=0, linear=0, same=0, cases=0)
    for row in merges.decode().splitlines():
        commit, l, r = row.split()
        stats["merges"] += 1
        p = subprocess.run(["git", "-C", repo, "merge-base", "--all", l, r],
                           stdout=subprocess.PIPE)
        if p.returncode not in (0, 1):
            p.check_returncode()
        bases = p.stdout.decode().split()
        if len(bases) != 1:
            stats["non_unique_base"] += 1
            continue
        base, = bases
        if base in (l, r):
            stats["linear"] += 1
            continue
        left, right = changes(base, l), changes(base, r)
        for path in sorted(left.keys() & right.keys()):
            if left[path] == right[path]:
                stats["same"] += 1
                continue
            stats["cases"] += 1
            print(json.dumps(dict(merge=commit, path=path.decode(errors="surrogateescape"),
                                  blobs=[*left[path], right[path][1]])), flush=True)
    print(json.dumps(stats), file=sys.stderr)


def tokens(data):
    import libadalang as lal
    unit = lal.AnalysisContext().get_from_buffer("merge.adb", data)
    return [(t.kind, t.text) for t in unit.iter_tokens() if not t.is_trivia], len(unit.diagnostics)


def measure(repo, cases, limit, check_tokens):
    binary = Path(__file__).resolve().parents[3] / "apps/spark_diff/bin/spark-merge"
    with tempfile.TemporaryDirectory() as tmp:
        paths = [Path(tmp) / name for name in ("base", "left", "right")]
        for row in cases:
            event = json.loads(row)
            case = {k: event[k] for k in ("merge", "path", "blobs")}
            for path, blob in zip(paths, case["blobs"], strict=True):
                path.write_bytes(subprocess.check_output(
                    ["git", "-C", repo, "cat-file", "blob", blob]))
            normal = subprocess.run([binary, *paths], capture_output=True)
            start = time.monotonic()
            result = subprocess.run([binary, "--analyze", f"--limit={limit}", *paths],
                                    capture_output=True)
            case.update(seconds=time.monotonic() - start, default=normal.returncode)
            if result.returncode:
                case.update(error=result.stderr.decode().strip(), status=result.returncode)
            else:
                label, count, work = result.stdout.decode().splitlines()
                case.update(label=label, count=count.split(maxsplit=1)[1],
                            transitions=int(work.split()[1]), peak=int(work.split()[3]))
                if normal.returncode not in (0, 1):
                    raise ValueError(normal.stderr)
                if "conditional" not in label:
                    assert normal.returncode == int(label == "inevitable conflict")
                if "ambiguous" in label or "conditional" in label:
                    clean = subprocess.check_output([binary, "--analyze", f"--limit={limit}",
                                                     "--witness=clean-1", *paths])
                    if "ambiguous" in label:
                        other = subprocess.check_output([binary, "--analyze", f"--limit={limit}",
                                                         "--witness=clean-2", *paths])
                        assert clean != other
                        if check_tokens:
                            a, x = tokens(clean)
                            b, y = tokens(other)
                            case.update(different_tokens=a != b, diagnostics=[x, y])
                        actual = subprocess.run(["git", "-C", repo, "cat-file", "blob",
                                                 case["merge"] + ":" + case["path"]],
                                                capture_output=True)
                        if actual.returncode == 0:
                            case.update(matches=[name for name, data in (
                                ("clean-1", clean), ("clean-2", other), ("default", normal.stdout))
                                if data == actual.stdout])
                    if "conditional" in label:
                        subprocess.check_output([binary, "--analyze", f"--limit={limit}",
                                                 "--witness=conflict", *paths])
            print(json.dumps(case), flush=True)


if __name__ == "__main__":
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("repo")
    parser.add_argument("--tip", default="HEAD")
    parser.add_argument("--measure", type=argparse.FileType("r"))
    parser.add_argument("--limit", type=int, default=1_000_000)
    parser.add_argument("--ada-tokens", action="store_true",
                        help="compare both clean witnesses with Libadalang")
    args = parser.parse_args()
    if args.measure:
        measure(args.repo, args.measure, args.limit, args.ada_tokens)
    else:
        collect(args.repo, args.tip)
