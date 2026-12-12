"""Validate a single-job Langkit solver trace and write Boolean snapshots as JSON."""
import argparse
from collections import Counter
from contextlib import nullcontext
from itertools import combinations
import json
from pathlib import Path
import sys


SOLVE = "[LANGKIT.SOLVER.SOLVE] "
END = "[LANGKIT.SOLVER.TIMING] Solver:"


def require(condition, message):
    if not condition:
        raise ValueError(message)


def rows(text, n):
    for part in text.split(" & "):
        require(part.startswith("(") and part.endswith(")"), "invalid clause")
        row = [int(x.replace("¬", "-")) for x in part[1:-1].split(" | ")]
        if row[0] == 0:
            require(len(row) == 3 and 1 <= row[1] <= row[2] <= n, "invalid AMO")
        else:
            require(all(1 <= abs(x) <= n for x in row), "invalid literal")
        yield row


class Call:
    def __init__(self, number, n, formula):
        self.number = number
        self.n = n
        self.formula = formula
        self.models = []
        self.ends = []  # Clause count at each proposal, before the next explanation.
        self.pairwise = 0

    def validate(self):
        # Bit i denotes candidate i. Verify every clause against all candidates
        # after its introduction in one pass, without expanding large AMOs.
        masks = [0] * (self.n + 1)
        for i, model in enumerate(self.models):
            for x in model:
                masks[x] |= 1 << i
        first = 0
        total = size = 0
        # Include a possible final rejection with no subsequent proposal.
        for step, end in enumerate(self.ends + [len(self.formula)]):
            valid = (1 << len(self.models)) - 1
            for row in self.formula[first:end]:
                seen = 0
                if row[0] == 0:
                    _, lo, hi = row
                    for x in range(lo, hi + 1):
                        valid &= ~(seen & masks[x])
                        seen |= masks[x]
                    size += (hi - lo + 1) * (hi - lo) // 2
                else:
                    for x in row:
                        seen |= masks[x] if x > 0 else ~masks[-x]
                    valid &= seen
                    size += 1
            require(valid >> step == (1 << (len(self.models) - step)) - 1,
                    f"call {self.number}: invalid candidate after step {step}")
            if step and first < end:
                require(not valid & (1 << (step - 1)),
                        f"call {self.number}: explanation accepts rejected model")
            if step < len(self.models):
                total += size
            first = end
        self.pairwise = total

    def snapshot(self, step, sequential):
        n = self.n
        candidate = self.models[step]
        model = set(candidate)
        formula = []
        for row in self.formula[:self.ends[step]]:
            if row[0] != 0:
                formula.append(row)
                continue
            _, lo, hi = row
            if not sequential or hi - lo < 5:
                formula.extend([-i, -j] for i, j in combinations(range(lo, hi + 1), 2))
                continue
            # Each prefix flag equals the disjunction of the inputs so far.
            # A previous flag forbids the next input. Project away all flags.
            for x in range(lo, hi + 1):
                if x > lo:
                    formula.append([-x, -n])
                if x < hi:
                    n += 1
                    formula.append([-x, n])
                    if x > lo:
                        formula.append([1 - n, n])
                        formula.append([-n, x, n - 1])
                    else:
                        formula.append([-n, x])
                    if x in model or (x > lo and n - 1 in model):
                        model.add(n)
        require(all(any((x > 0) == (abs(x) in model) for x in c) for c in formula),
                "CNF encoding rejected witness")
        case = dict(call=self.number, n=n, formula=formula, step=step, candidate=candidate)
        if n > self.n:
            case["original_n"] = self.n
        return case


def extract(trace, compact, stats):
    def log(**record):
        if compact:
            print(json.dumps(record, separators=(",", ":")), file=compact)

    def read():
        line = next(trace, "")
        require(line.startswith(SOLVE), "missing formula or clause count")
        return line[len(SOLVE):].strip()

    stack = []
    prefixes = (END, SOLVE + " ", SOLVE + "clauses:", SOLVE + "Trying with:",
                SOLVE + "Learning the following clauses:", SOLVE + "(")
    for line in trace:
        if not line.startswith(prefixes):
            continue
        if line.startswith(SOLVE + " "):
            n, blocks = map(int, line[len(SOLVE):].split(" vs "))
            require(n == blocks and n > 0, "unexpected block counts")
            header = read()
            require(header.startswith("clauses:"), "missing clause count")
            formula = list(rows(read(), n))
            require(len(formula) == int(header.split(":", 1)[1]), "clause count mismatch")
            stats["calls"] += 1
            stats["nested"] += bool(stack)
            stats["max_n"] = max(stats["max_n"], n)
            call = Call(stats["calls"], n, formula)
            stack.append(call)
            log(call=call.number, n=n, formula=formula)
            continue
        require(stack, "solver event outside a call")
        call = stack[-1]
        if line.startswith(END):
            stack.pop()
            log(call=call.number, end=True)
            stats["max_steps"] = max(stats["max_steps"], len(call.models))
            call.validate()
            stats["pairwise_clauses"] += call.pairwise
            yield call, None
        elif line.startswith(SOLVE + "Trying with:"):
            model = sorted(map(int, line.split(":", 1)[1].split("&")))
            require(1 <= model[0] and model[-1] <= call.n and len(set(model)) == len(model),
                    "invalid candidate variables")
            require(not call.ends or call.ends[-1] < len(call.formula),
                    "new candidate without explanation")
            log(call=call.number, step=len(call.models), candidate=model)
            call.models.append(model)
            call.ends.append(len(call.formula))
            stats["candidates"] += 1
            yield call, len(call.models) - 1
        elif line.startswith(SOLVE + "Learning"):
            require(call.ends and call.ends[-1] == len(call.formula),
                    "explanation without candidate")
            delta = list(rows(read(), call.n))
            log(call=call.number, delta=delta)
            call.formula.extend(delta)
            stats["explanations"] += 1
        else:
            raise ValueError("unexpected formula or clause count")
    require(not stack and stats["calls"], "missing or incomplete solver trace")


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("trace", type=Path)
    parser.add_argument("--max-variables", type=int, default=256,
                        help="omit larger calls from stdout (default 256)")
    parser.add_argument("--sequential", action="store_true",
                        help="use prefix flags for large at-most-one ranges on stdout")
    parser.add_argument("--compact", type=Path, help="save all native events as JSON Lines")
    parser.add_argument("--sample", type=Path, help="save a small stratified sequential sample")
    args = parser.parse_args()
    if args.max_variables < 0:
        parser.error("--max-variables must be nonnegative")
    stats = Counter()
    largest = {}
    context = args.compact.open("x") if args.compact else nullcontext()
    with args.trace.open(encoding="utf-8", errors="surrogateescape") as trace, context as compact:
        print("[")
        for call, step in extract(trace, compact, stats):
            if step is None:
                if args.sample and call.n > 1 and call.models:
                    group = sum(call.n > bound for bound in (32, 128, 1024))
                    for key, size in ((group, call.pairwise), ("widest", call.n)):
                        if key not in largest or size > largest[key][0]:
                            largest[key] = size, call
            elif call.n <= args.max_variables:
                if stats["emitted"]:
                    print(",")
                print(json.dumps(call.snapshot(step, args.sequential)), end="")
                stats["emitted"] += 1
        print("]")
    if args.sample:
        cases = []
        for call in sorted({c for _, c in largest.values()}, key=lambda c: c.number):
            count = len(call.models)
            cases.extend(call.snapshot(i, True) for i in sorted({0, count // 2, count - 1}))
        with args.sample.open("x") as out:
            json.dump(cases, out)
    print(json.dumps(stats), file=sys.stderr)


if __name__ == "__main__":
    main()
