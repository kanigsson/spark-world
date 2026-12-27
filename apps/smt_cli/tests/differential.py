"""Check SMT-LIB decisions and returned models against exhaustive finite oracles."""
from itertools import combinations, product
from pathlib import Path
from random import Random
import re
import sys

sys.path.insert(0, str(Path(__file__).resolve().parents[1] / "bench"))
from solvers import SOLVERS, run
import clitest


def idl():
    # Explicit domains make the enumeration complete over the integers.
    names = "xyz"
    header = ["(set-logic QF_IDL)"]
    for x in names:
        header += [f"(declare-const {x} Int)", f"(assert (and (>= {x} 0) (<= {x} 3)))"]
    models = set(product(range(4), repeat=3))
    atoms = []
    for i, j in combinations(range(3), 2):
        for bound in (-2, -1, 0, 1, 2):
            k = str(bound) if bound >= 0 else f"(- {-bound})"
            term = f"(- {names[i]} {names[j]})"
            atoms.append((f"(<= {term} {k})", {m for m in models if m[i] - m[j] <= bound}))
            atoms.append((f"(> {term} {k})", {m for m in models if m[i] - m[j] > bound}))
    return header, names, models, atoms


def partitions(n, p=()):
    if len(p) == n:
        yield p
    else:
        for label in range(max(p, default=-1) + 2):
            yield from partitions(n, p + (label,))


def uf():
    names = "xyzuvw"
    header = ["(set-logic QF_UF)", "(declare-sort U 0)", "(declare-fun f (U U) U)"]
    header += [f"(declare-const {x} U)" for x in names]
    header += ["(assert (= u (f x y)))", "(assert (= v (f y x)))", "(assert (= w (f u z)))"]
    # Each consistent table on the three observed pairs can be extended
    # to a total function by picking any value for the other pairs.
    models = set()
    for p in partitions(len(names)):
        x, y, z, u, v, w = p
        table = {(x, y): u, (y, x): v, (u, z): w}
        if (table[x, y], table[y, x], table[u, z]) == (u, v, w):
            models.add(p)
    atoms = [(f"(= {names[i]} {names[j]})", {m for m in models if m[i] == m[j]})
             for i, j in combinations(range(len(names)), 2)]
    return header, names, models, atoms


def cases(domain):
    header, names, models, atoms = domain()
    rng = Random(82)
    for _ in range(48):
        lines = [header[0], "(set-option :produce-models true)", *header[1:]]
        valid = models.copy()
        for _ in range(rng.randint(2, 7)):
            (a, left), (b, right) = rng.sample(atoms, 2)
            if rng.randrange(2):
                a, left = f"(not {a})", models - left
            op = rng.choice(("and", "or", "xor", "=>", "ite"))
            if op == "ite":
                c, other = rng.choice(atoms)
                valid &= (left & right) | (other - left)
                lines.append(f"(assert (ite {a} {b} {c}))")
            else:
                valid &= {"and": left & right, "or": left | right, "xor": left ^ right,
                          "=>": (models - left) | right}[op]
                lines.append(f"(assert ({op} {a} {b}))")
        lines.append("(check-sat)")
        if valid:
            lines.append(f"(get-value ({' '.join(names)}))")
        yield "\n".join(lines) + "\n", names, valid


def assignment(domain, names, text):
    # Uninterpreted values can be bare symbols or qualified identifiers.
    pair = re.compile(r"\(\s*(\w+)\s+([^()\s]+|\(as\s+\S+\s+U\))\s*\)")
    pairs = pair.findall(text)
    values = dict(pairs)
    if (len(pairs) != len(names) or set(values) != set(names)
            or not re.fullmatch(r"\(\s*\)", pair.sub("", text))):
        raise ValueError(f"invalid get-value response: {text!r}")
    if domain is idl:
        return tuple(int(values[x]) for x in names)
    labels = {}
    return tuple(labels.setdefault(values[x], len(labels)) for x in names)


def long_conflicts():
    # Both signs of b imply the final constraint. The contradiction
    # needs the whole chain, wider than the SAT cache can store.
    for logic, sort, op, last in [
        ("QF_IDL", "Int", "<", "(< x13 x0)"),
        ("QF_UF", "U", "=", "(distinct x0 x13)"),
    ]:
        lines = [f"(set-logic {logic})", "(declare-const b Bool)"]
        if sort == "U":
            lines.append("(declare-sort U 0)")
        lines.extend(f"(declare-const x{i} {sort})" for i in range(14))
        lines.extend(f"(assert ({op} x{i} x{i+1}))" for i in range(13))
        lines.extend([f"(assert (or b {last}))",
                      f"(assert (or (not b) {last}))", "(check-sat)"])
        yield "\n".join(lines) + "\n"


def main():
    if "--external" in sys.argv:
        binary = SOLVERS["spark-smt"][0]
        SOLVERS.clear()
        SOLVERS["external"] = [binary, "--external"]
    checks = clitest.Checks()
    for domain in (idl, uf):
        for script, names, valid in cases(domain):
            for solver in SOLVERS:
                _, values = run(solver, script, "sat" if valid else "unsat")
                if valid:
                    checks.ok(assignment(domain, names, values) in valid, (solver, values, script))
                else:
                    checks.counted()
    for script in long_conflicts():
        for solver in SOLVERS:
            run(solver, script, "unsat")
            checks.counted()
    checks.passed("SMT decisions including every SAT model")


if __name__ == "__main__":
    main()
