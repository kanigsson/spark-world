"""Explore Fast_Strings implementations and subsets of their loop invariants."""

from collections import Counter
from concurrent.futures import ThreadPoolExecutor
from itertools import combinations
import json
import os
from pathlib import Path
import re
from statistics import median
import subprocess
import sys

from count import BASE, OLD, ROOT, git, hashes, snapshot, sources, write_inputs
from proof import PROFILES as COUNT_PROFILES
import scans

PROFILES = {
    **COUNT_PROFILES,
    "500": ["--prover=altergo", "--steps=500", *COUNT_PROFILES["5000"][2:]],
    **{
        "z3-" + budget: ["--prover=z3", *COUNT_PROFILES[budget][1:]]
        for budget in ("5000", "10000")
    },
}

sys.path.insert(0, str(ROOT / "tools"))
from research import gnat, history

SPEC = "src/fast_strings.ads"
BODY = "src/fast_strings.adb"
HERE = Path(__file__).resolve().parent
# In these frozen bodies each invariant is a single pragma without a semicolon
# inside its expression. Leave loop variants and all contracts intact.
INVARIANT = re.compile(r"^ +pragma\s+Loop_Invariant\s*\([^;]*\);\n", re.M)
FAMILIES = {
    "count-scalar": ("prefix",),
    "count-block": ("part", "subtotal", "done", "total", "tail"),
    "find-scalar": ("prefix",),
    "find-block": ("contains", "range", "skipped", "prefix"),
    "probe-direct": ("rejected",),
    "probe-sliding": ("possible",),
    **scans.FAMILIES,
}


def between(text, start, stop):
    first = text.index(start)
    return text[first : text.index(stop, first)]


def implementation(name, isolated):
    if name.startswith("count-"):
        return sources("simple" if name == "count-scalar" else "block", isolated)
    files = sources("block", False)
    spec, body = files[SPEC], files[BODY]
    if name in scans.FAMILIES:
        files[SPEC], files[BODY] = scans.implementation(name, spec, body, isolated)
        return files
    if name.startswith("find-"):
        start = "   function Find (S : String;"
        if name == "find-scalar":
            old = between(snapshot(BODY, OLD), start, "   end Find;")
            body = body.replace(between(body, start, "   end Find;"), old)
        if isolated:
            spec = spec[: spec.index("   function Reverse_Find")]
            code = (
                between(
                    body,
                    start if name == "find-scalar" else "   Scan_Size",
                    "   end Find;",
                )
                + "   end Find;"
            )
    else:
        if name == "probe-direct":
            start = "      --  Sliding the three slices"
            body = body.replace(
                between(body, start, "   end May_Match;"),
                """   begin
      for J in From .. To loop
         if S (J) = A and S (J + Mid) = B and S (J + Tail) = C then
            return True;
         end if;
         pragma
           Loop_Invariant
             (for all K in From .. J =>
                not (S (K) = A and S (K + Mid) = B and S (K + Tail) = C));
      end loop;
      return False;
""",
            )
        if isolated:
            spec = spec[: spec.index("   function Find")] + between(
                spec, "   function Matches", "   function Find (S,"
            )
            spec = spec.replace("Pure,", "Pure, Elaborate_Body,")
            code = (
                between(body, "   Probe_Size", "   end May_Match;")
                + "   end May_Match;"
            )
    if isolated:
        spec += "end Fast_Strings;\n"
        body = body[: body.index("   --  Reduce")] + code + "\nend Fast_Strings;\n"
    return {**files, SPEC: spec, BODY: body}


def generate(families=FAMILIES):
    for family, labels in families.items():
        isolated = implementation(family, True)
        body = isolated[BODY]
        matches = list(INVARIANT.finditer(body))
        if len(matches) != len(labels) or len(labels) != body.count("Loop_Invariant"):
            raise ValueError(f"unexpected guidance in {family}")
        for n in range(len(labels) + 1):
            for drop in combinations(range(len(labels)), n):
                name = family + "".join("-" + labels[i] for i in drop)
                code = body
                for i in reversed(drop):
                    m = matches[i]
                    code = code[: m.start()] + code[m.end() :]
                yield name, {**isolated, BODY: code}
        if family in scans.EDITS:
            forms = ("exists", "bounds", "assert")
            if family == "ascii-block":
                forms += ("bit",)
            for form in forms:
                yield family + "+" + form, {
                    **isolated,
                    BODY: scans.reformulate(body, family, form),
                }


def family(name):
    return "-".join(name.partition("+")[0].split("-")[:2])


def kept(name):
    return [
        label for label in FAMILIES[family(name)] if label not in name.split("-")[2:]
    ]


def inspect(data, name):
    inv = set(kept(name))
    # Independent inventory of entities and invariant ownership. Removing
    # guidance must never remove a helper's postcondition or termination check.
    groups = {
        "count-scalar": {"Count": inv, "Prefix_Count": set()},
        "count-block": {
            "Count": inv & {"done", "total", "tail"},
            "Count.Tally": inv & {"part", "subtotal"},
            "Prefix_Count": set(),
        },
        "reverse-scalar": {"Reverse_Find": inv},
        "reverse-block": {
            "Reverse_Find": inv - {"contains"},
            "Contains": inv & {"contains"},
        },
        "ascii-scalar": {"ASCII_Prefix": inv},
        "ascii-block": {
            "ASCII_Prefix": inv - {"chunk"},
            "ASCII_Chunk": inv & {"chunk"},
        },
        "find-scalar": {"Find": inv},
        "find-block": {"Find": inv - {"contains"}, "Contains": inv & {"contains"}},
        "probe-direct": {"Matches": set(), "May_Match": inv},
        "probe-sliding": {
            "Matches": set(),
            "May_Match": set(),
            "May_Match.Possible": inv,
        },
    }[family(name)]
    expected = {"Fast_Strings." + k for k in groups}
    names, checks = gnat.checked_unit(data, expected | {"Fast_Strings"})
    for op, labels in groups.items():
        rules = [
            c["rule"] for c in checks if names[c["entity"]] == "Fast_Strings." + op
        ]
        required = {"SUBPROGRAM_TERMINATION"}
        if op != "Matches":
            required.add("VC_POSTCONDITION")
        if op not in ("Contains", "ASCII_Chunk"):
            required.add("VC_RANGE_CHECK")
        if op in (
            "Find",
            "Reverse_Find",
            "ASCII_Prefix",
            "May_Match",
            "May_Match.Possible",
            "Prefix_Count",
        ):
            required.add("VC_INDEX_CHECK")
        if op in (
            "Count.Tally",
            "Prefix_Count",
            "Matches",
            "May_Match",
            "May_Match.Possible",
        ):
            required.add("VC_OVERFLOW_CHECK")
        if op == "Prefix_Count":
            required.add("VC_SUBPROGRAM_VARIANT")
        if op in ("Find", "Count", "Reverse_Find", "ASCII_Prefix") and family(
            name
        ).endswith("-block"):
            required.add("VC_LOOP_VARIANT")
        if op in ("ASCII_Prefix", "Reverse_Find") and rules.count("VC_ASSERT") != int(
            name.endswith("+assert")
        ):
            raise ValueError(f"{op} unexpected assertion coverage")
        if required - set(rules):
            raise ValueError(f"{op} missing {required - set(rules)}")
        for rule in ("VC_LOOP_INVARIANT_INIT", "VC_LOOP_INVARIANT_PRESERV"):
            if rules.count(rule) != len(labels):
                raise ValueError(
                    f"{op} expected {len(labels)} {rule}, got {rules.count(rule)}"
                )
    return len(checks), gnat.unproved(names, checks)


def trial(out, tools, key, name, files, profile, rep):
    folder = out / f"{key}-{name}-{profile}-{rep}"
    write_inputs(folder, files)
    flags = [
        "-P",
        "fast_strings.gpr",
        "-j4" if profile == "level2" else "-j2",
        "--checks-as-errors=on",
        "--report=statistics",
        "--output-header",
        *PROFILES[profile],
    ]

    def validate(run):
        run["sources"] = hashes(folder, files)
        data = json.loads(
            (folder / "obj/normal/gnatprove/fast_strings.spark").read_text()
        )
        count, failures = (
            inspect_library(data, files) if profile == "level2" else inspect(data, name)
        )
        if run["exit"] != int(bool(failures)):
            raise ValueError("exit status disagrees with report")
        run.update(status=gnat.proof_status(failures), checks=count, failures=failures)

    run = history.measure(folder, tools[key], flags, rep, validate)
    print(folder.name, run["status"], run.get("detail", ""), flush=True)
    return dict(tool=key, variant=name, profile=profile, rep=rep, **run)


def budget(name, steps):
    # Alt-Ergo cannot close the bitwise ASCII_Chunk invariant in the
    # reference run. Keep that screen and use Z3 throughout the ASCII plot.
    return "z3-" + steps if name.startswith("ascii-") else steps


def batch(out, tools, variants, profile, reps, workers):
    keys = [k for k, t in tools.items() if "unsupported" not in t]
    with ThreadPoolExecutor(workers) as pool:
        jobs = []
        for rep in reps:
            direction = -1 if rep % 2 == 0 else 1
            for i, name in enumerate(list(variants)[::direction]):
                offset = (i + rep) % len(keys) if keys else 0
                for key in (keys[offset:] + keys[:offset])[::direction]:
                    jobs.append(
                        pool.submit(
                            trial, out, tools, key, name, variants[name], profile, rep
                        )
                    )
        return [j.result() for j in jobs]


def full_sources(name, files):
    """Splice exactly the proof body into the frozen library, including callers."""
    base = family(name)
    full = implementation(base, False)

    def fragment(code):
        return between(code, "is\n\n", "\nend Fast_Strings;")[4:]

    old = fragment(implementation(base, True)[BODY])
    # Preserve line numbers in the executable's exception paths. Otherwise
    # deleting a pragma changes the immediate operands of GNAT run-time checks.
    labels = iter(FAMILIES[base])
    new = INVARIANT.sub(
        lambda m: m[0] if next(labels) in kept(name) else "\n" * m[0].count("\n"), old
    )
    form = name.partition("+")[2]
    if form:
        new = scans.reformulate(new, base, form)
    if new.split() != fragment(files[BODY]).split():
        raise ValueError("unexpected executable change")
    if base in scans.EDITS and form != "assert":
        # Give the additional assertion a spare line in the other builds.
        advance = scans.EDITS[base]["advance"]
        new = new.replace(advance, "\n" + advance)
    pairs = (
        zip(scans.fragments(old, base), scans.fragments(new, base), strict=True)
        if base in scans.FAMILIES
        else [(old, new)]
    )
    for before, after in pairs:
        if full[BODY].count(before) != 1:
            raise ValueError("missing or ambiguous library body")
        full[BODY] = full[BODY].replace(before, after)
    return full


def reduction(name):
    return len(kept(name)) < len(FAMILIES[family(name)])


def selected(variants, screen):
    # Replay the union across releases. Keep ties and all original bodies.
    names = set(FAMILIES)
    for run in screen:
        if run["status"] == "pass":
            names.add(run["variant"])
    return {name: files for name, files in variants.items() if name in names}


def native(out, variants):
    build = os.environ.get("GPRBUILD", "gprbuild")
    support = {
        p: git("show", f"{BASE}:{p}")
        for p in git("ls-tree", "-r", "--name-only", BASE, "tools/testing").splitlines()
    }
    write_inputs(out, support)
    runs = {}
    probe = (
        "   function Probe_Test (S, Pattern : String; From : Positive) return Boolean"
    )
    prefix = "   function Prefix_Test (S : String) return Natural"
    for name, files in variants.items():
        folder = out / "libs" / name
        full = full_sources(name, files)
        # Only the benchmark build exposes private operations. Preserve
        # May_Match's original inlining and measure one public call.
        full[SPEC] = full[SPEC].replace(
            "end Fast_Strings;", f"{probe};\n{prefix};\nend Fast_Strings;"
        )
        full[BODY] = full[BODY].replace(
            "end Fast_Strings;",
            f"{probe}\n   is (May_Match (S, Pattern, From));\n"
            f"{prefix}\n   is (ASCII_Prefix (S));\nend Fast_Strings;",
        )
        full.update(
            {
                "tests.gpr": snapshot("tests.gpr").replace(
                    '"string_tests.adb"', '"string_tests.adb", "bench_guidance.adb"'
                ),
                "tests/string_tests.adb": snapshot("tests/string_tests.adb"),
                "tests/bench_guidance.adb": (HERE / "bench_guidance.adb").read_text(),
            }
        )
        write_inputs(folder, full)
        cmd = [build, "-p", "-j4", "-Ptests.gpr", "-XMODE=native"]
        with (folder / "build.log").open("w") as log:
            subprocess.run(
                cmd, cwd=folder, stdout=log, stderr=subprocess.STDOUT, check=True
            )
        tests = subprocess.check_output(
            ["./obj/tests-native/string_tests"], cwd=folder, text=True
        )
        asm = subprocess.check_output(
            ["objdump", "-dr", "obj/native/fast_strings.o"], cwd=folder
        )
        (folder / "native.asm").write_bytes(asm)
        entry = runs[name] = dict(
            command=cmd,
            tests=tests,
            sources=hashes(folder, full),
            assembly=history.digest(asm),
            samples={},
        )
        if entry["assembly"] != runs[family(name)]["assembly"]:
            raise ValueError(f"annotation changed native code in {name}")
    bodies = [n for n in variants if n in FAMILIES]
    for i in range(5):
        for name in bodies[:: 1 if i % 2 == 0 else -1]:
            output = subprocess.check_output(
                ["./obj/tests-native/bench_guidance", name.split("-")[0]],
                cwd=out / "libs" / name,
                text=True,
            )
            for line in output.splitlines():
                workload, value = line.split()
                runs[name]["samples"].setdefault(workload, []).append(float(value))
    return dict(
        compiler=subprocess.check_output(["gcc", "--version"], text=True),
        builder=subprocess.check_output([build, "--version"], text=True),
        testing=hashes(out, support),
        variants=runs,
    )


def inspect_library(data, files):
    # Include both overloads of Find and Reverse_Find. A set alone would
    # accept a report missing a whole body.
    contracts = """Is_UTF8 To_Upper_ASCII Valid_Block Find To_Lower_ASCII Is_ASCII
      Reverse_Find Find Count May_Match Replace Reverse_Find ASCII_Prefix
      Prefix_Count Contains ASCII_Chunk Search""".split()
    if "end ASCII_Chunk;" not in files[BODY]:
        contracts.remove("ASCII_Chunk")
    if "end Tally;" in files[BODY]:
        contracts.append("Count.Tally")
    if "end Possible;" in files[BODY]:
        contracts.append("May_Match.Possible")
    others = "Valid_At Matches Needs_Trail Valid_UTF8 Byte_At Allowed Complete".split()
    expected = ["Fast_Strings." + n for n in contracts + others]
    names, checks = gnat.checked_unit(data, set(expected) | {"Fast_Strings"})

    def found(rule):
        return Counter(names[c["entity"]] for c in checks if c["rule"] == rule)

    if found("SUBPROGRAM_TERMINATION") != Counter(expected) or found(
        "VC_POSTCONDITION"
    ) != Counter("Fast_Strings." + n for n in contracts):
        raise ValueError("incomplete library coverage")
    for rule in ("VC_LOOP_INVARIANT_INIT", "VC_LOOP_INVARIANT_PRESERV"):
        if found(rule).total() != files[BODY].count("Loop_Invariant"):
            raise ValueError(f"missing {rule} in library")
    return len(checks), gnat.unproved(names, checks)


def replay(out, args, result):
    tools = history.tools(args.provers)
    variants = dict(generate(scans.FAMILIES if args.action == "scans" else FAMILIES))
    screen = batch(out, tools, variants, "10000", [0], args.workers)
    ascii_variants = {n: f for n, f in variants.items() if n.startswith("ascii-")}
    screen += batch(out, tools, ascii_variants, "z3-10000", [0], args.workers)
    finalists = selected(variants, screen)
    stress = batch(out, tools, finalists, "5000", [0], args.workers)
    stress += batch(
        out,
        tools,
        {n: f for n, f in finalists.items() if n in ascii_variants},
        "z3-5000",
        [0],
        args.workers,
    )
    # Exploratory follow-up around the observed Alt-Ergo step boundary.
    reverse = {n: f for n, f in finalists.items() if n.startswith("reverse-")}
    stress += batch(out, tools, reverse, "500", [1, 2], args.workers)
    reductions = {n: full_sources(n, f) for n, f in finalists.items() if reduction(n)}
    integration = batch(out, tools, reductions, "level2", [0], args.workers)
    result.update(tools=tools, controls=screen + stress + integration)
    measure(out, args, result, finalists)


def measure(out, args, result, finalists):
    # All discovery jobs have finished. Only the confirmations contribute
    # wall and CPU samples to the graph and the common timing report.
    result.update(
        base=BASE,
        scalar=OLD,
        variants=list(finalists),
        screen_workers=args.workers,
        options={**vars(args), "workers": 1},
        native=native(out, finalists),
        runs=[],
    )
    result["profile_variants"] = profile_variants(finalists)
    for profile, names in result["profile_variants"].items():
        group = {name: finalists[name] for name in names}
        result["runs"].extend(
            batch(out, result["tools"], group, profile, range(1, args.reps + 1), 1)
        )


def profile_variants(names):
    groups = {}
    for name in names:
        groups.setdefault(budget(name, "10000"), []).append(name)
    return groups


def status(rows, reps):
    if sorted(r["rep"] for r in rows) != list(reps):
        return "missing"
    states = {r["status"] for r in rows}
    return states.pop() if len(states) == 1 else "mixed"


def summary(result):
    reps = result["options"]["reps"]
    points = []
    for key in result["tools"]:
        for name in result["variants"]:
            runs = [
                r
                for r in result["runs"]
                if r["tool"] == key
                and r["variant"] == name
                and r["profile"] == budget(name, "10000")
            ]

            def control(profile, reps=(0,)):
                rows = [
                    r
                    for r in result["controls"]
                    if r["tool"] == key
                    and r["variant"] == name
                    and r["profile"] == profile
                ]
                return status(rows, reps)

            state = status(runs, range(1, reps + 1))
            screen = control(budget(name, "10000"))
            library = control("level2") if reduction(name) else "—"
            extra = {}
            if name.startswith("reverse-"):
                extra["tight"] = control("500", (1, 2))
            if name.startswith("ascii-"):
                extra.update(alt10=control("10000"), alt5=control("5000"))
            eligible = screen == state == "pass" and library in ("pass", "—")
            points.append(
                dict(
                    tool=key,
                    name=name,
                    base=family(name),
                    inv=len(kept(name)),
                    screen=screen,
                    status=state,
                    library=library,
                    stress=control(budget(name, "5000")),
                    **extra,
                    passed=sum(r["status"] == "pass" for r in runs),
                    eligible=eligible,
                    wall=[r["wall"] for r in runs] if eligible else [],
                    cpu=[r["cpu"] for r in runs] if eligible else [],
                )
            )
    return points


def guidance_lines(body):
    """Physical lines in pragmas and helper contracts in the frozen source."""
    # Exclude the shared operation contract, including private May_Match.
    # Each helper has one Pre/Post pair immediately before its body.
    contracts = re.findall(r"^ +Pre +=>.*?(?=^ +is$)", body, re.M | re.S)
    if "function May_Match" in body:
        contracts = contracts[1:]
    if len(contracts) != sum(
        "function " + helper + " " in body
        for helper in ("Tally", "Contains", "Possible", "ASCII_Chunk")
    ):
        raise ValueError("unexpected helper contracts")
    return (
        sum(text.count("\n") for text in INVARIANT.findall(body) + contracts)
        + body.count("pragma Loop_Variant")
        + body.count("pragma Assert")
    )


def report(result, out):
    variants = dict(
        generate(scans.FAMILIES if result["options"]["action"] == "scans" else FAMILIES)
    )
    points = summary(result)
    for p in points:
        p["lines"] = guidance_lines(variants[p["name"]][BODY])
    tools = {
        k: t["version"].splitlines()[0] if "version" in t else "unsupported"
        for k, t in result["tools"].items()
    }
    samples = {
        n: entry["samples"]
        for n, entry in result["native"]["variants"].items()
        if n in FAMILIES
    }
    reps = result["options"]["reps"]
    payload = dict(
        tools=tools,
        samples=samples,
        points=points,
        reps=reps,
        reused=any(r.get("reused") for r in result["runs"]),
    )
    # The checked-in, offline plot doubles as the template for future runs.
    page = (HERE / "guidance.html").read_text()
    head, tail = page.split('<script type="application/json" id="data">')
    embedded = json.dumps(payload, separators=(",", ":")).replace("<", "\\u003c")
    embedded = embedded.replace('},{"tool":', '},\n{"tool":')
    (out / "guidance.html").write_text(
        head
        + '<script type="application/json" id="data">'
        + embedded
        + "</script>"
        + tail.split("</script>", 1)[1]
    )
    lines = [
        "# Fast_Strings guidance",
        "",
        "[Explore runtime and proof costs](guidance.html)",
        "",
        "A minus names a deleted invariant. A plus names a proof rewrite. "
        "The main budget is 10,000 steps with Z3 for ASCII_Prefix and Alt-Ergo elsewhere. "
        "Confirmations use the same budget in separate directories. The 5,000-step probe runs once per finalist. "
        "A reduction also needs a full library proof at level 2.",
        "",
        "| Release | Body | Kept | Lines | Screen | Confirmed | Status | Library | Wall s | CPU s | 5,000 |",
        "|---|---|---|---:|---|---:|---|---|---:|---:|---|",
    ]
    for p in points:
        times = [
            f"{median(p[k]):.3f}" if p["eligible"] else "—" for k in ("wall", "cpu")
        ]
        lines.append(
            "| "
            + " | ".join(
                [
                    tools[p["tool"]],
                    p["name"],
                    ", ".join(kept(p["name"])) or "none",
                    str(p["lines"]),
                    p["screen"],
                    f"{p['passed']}/{reps}",
                    p["status"],
                    p["library"],
                    *times,
                    p["stress"],
                ]
            )
            + " |"
        )
    lines += [
        "",
        "## Native medians",
        "",
        "| Body | Workload | ns/call |",
        "|---|---|---:|",
    ]
    for name, rows in samples.items():
        for workload, values in rows.items():
            lines.append(f"| {name} | {workload} | {median(values):.2f} |")
    lines += [
        "",
        "## Additional probes",
        "",
        "Reverse_Find at 500 Alt-Ergo steps is exploratory. Each cell requires agreement between two runs. "
        "The ASCII rows use Alt-Ergo once at each limit to compare with the main Z3 results.",
        "",
        "| Variant | Steps | " + " | ".join(tools.values()) + " |",
        "|---|---:|" + "---|" * len(tools),
    ]
    for name in result["variants"]:
        rows = [p for p in points if p["name"] == name]
        for key, limit in (("tight", 500), ("alt10", 10000), ("alt5", 5000)):
            if rows and key in rows[0]:
                lines.append(
                    f"| {name} | {limit} | " + " | ".join(p[key] for p in rows) + " |"
                )
    lines += [
        "",
        "## All invariant subsets and rewrites",
        "",
        "| Body | Prover | " + " | ".join(tools.values()) + " |",
        "|---|---|" + "---|" * len(tools),
    ]
    screen = {
        (r["variant"], r["tool"], r["profile"]): r["status"]
        for r in result["controls"]
        if r["profile"] in ("10000", "z3-10000")
    }
    for name in variants:
        for profile in (
            ["10000", "z3-10000"] if name.startswith("ascii-") else ["10000"]
        ):
            prover = "Z3" if profile == "z3-10000" else "Alt-Ergo"
            values = [screen.get((name, k, profile), "missing") for k in tools]
            lines.append(f"| {name} | {prover} | " + " | ".join(values) + " |")
    return "\n".join(lines) + "\n"
