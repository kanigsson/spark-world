"""Frozen inputs for Fast_Strings.Count. Only the body varies."""

from hashlib import sha256
from itertools import combinations
from pathlib import Path
import subprocess

ROOT = Path(__file__).resolve().parents[2]
BASE = "dcbe2de1419cc264062e83f1ae6ecbea951b13b2"
OLD = "0d8e5a7acd3f0905e488e2389e21b42d661055c5"
VARIANTS = ("simple", "block", "omit")
WIDTHS = ("simple", "block128", "block")
BOUND = "            pragma Loop_Invariant (Natural (Part) <= J);"

BOUNDS = {"part": BOUND, "done": "         pragma Loop_Invariant (Done <= S'Length);"}
# All nonempty multiples of a 32-byte vector below byte-counter wraparound.
# Freeze the three prefix equalities, Tally's contract and the loop variant.
CANDIDATES = {
    f"b{w}" + ("-" + "-".join(drop) if drop else ""): (w, drop)
    for w in range(32, 256, 32)
    for n in range(len(BOUNDS) + 1)
    for drop in combinations(BOUNDS, n)
}
SEARCH = ("simple", *CANDIDATES)


def removed(variant):
    if variant == "omit":
        return ("part",)
    return CANDIDATES.get(variant, (None, ()))[1]


def candidate(original, variant):
    width, drop = CANDIDATES[variant]
    code = original
    for old, new in [
        ("Seven 32-byte", f"{width // 32} 32-byte"),
        ("Width : constant := 224;", f"Width : constant := {width};"),
        *((BOUNDS[key], "") for key in drop),
    ]:
        if code.count(old) != 1:
            raise ValueError(f"unexpected Count source: {old}")
        code = code.replace(old, new)
    return code


def git(*args):
    return subprocess.check_output(["git", *args], cwd=ROOT).decode()


def snapshot(path, rev=BASE):
    return git("show", f"{rev}:libs/fast_strings/{path}")


def function(body):
    return body[
        body.index("   function Count ") : body.index("   end Count;")
        + len("   end Count;")
    ]


def sources(variant, isolated):
    """Generate the same Count for the proof project and the full library."""
    spec = snapshot("src/fast_strings.ads")
    body = snapshot("src/fast_strings.adb")
    original = function(body)
    if variant == "simple":
        code = function(snapshot("src/fast_strings.adb", OLD))
    elif variant in CANDIDATES:
        code = candidate(original, variant)
    elif variant == "block":
        code = original
    elif variant == "block128":
        code = original.replace("Seven 32-byte", "Four 32-byte").replace(
            "Width : constant := 224;", "Width : constant := 128;"
        )
    elif variant == "omit":
        if original.count(BOUND) != 1:
            raise ValueError("expected one subtotal bound")
        code = original.replace(BOUND, "")
    else:
        raise ValueError(variant)

    if isolated:
        spec = (
            spec[: spec.index("   function Find")]
            + spec[
                spec.index("   --  Reference count") : spec.index(
                    "   procedure Replace"
                )
            ]
            + "end Fast_Strings;\n"
        )
        body = body[: body.index("   --  Reduce")] + code + "\nend Fast_Strings;\n"
    else:
        body = body.replace(original, code)
    return {
        "src/fast_strings.ads": spec,
        "src/fast_strings.adb": body,
        "fast_strings.gpr": snapshot("fast_strings.gpr"),
    }


def write_inputs(directory, files):
    for name, content in files.items():
        path = directory / name
        path.parent.mkdir(parents=True, exist_ok=True)
        path.write_text(content)


def hashes(directory, files):
    # A closed set of Git inputs and reviewed transformations. No candidate can
    # supply its own specification, project switches or extra proof assumptions.
    result = {}
    for name, content in files.items():
        data = (directory / name).read_bytes()
        if data != content.encode():
            raise ValueError(f"changed input: {name}")
        result[name] = sha256(data).hexdigest()
    return result
