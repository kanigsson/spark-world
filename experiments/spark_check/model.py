"""Lower finite Ada values to bit-sliced SSA. All references are logical."""

from dataclasses import dataclass
from pathlib import Path
import subprocess

HERE = Path(__file__).resolve().parent
ENGINE = HERE / "bin/engine"
BMC = HERE.parents[1] / "apps/spark_bmc/bin/spark-bmc"


def width(lo, hi):
    # Signed only when necessary. Keep one bit even for singleton domains.
    return max(
        1, hi.bit_length() if lo >= 0 else 1 + max((~lo).bit_length(), max(0, hi).bit_length())
    )


@dataclass(frozen=True)
class Scalar:
    lo: int
    hi: int
    name: str = "Integer"
    literals: tuple = ()
    modulus: int = 0

    @property
    def size(self):
        return width(self.lo, self.hi)


@dataclass(frozen=True)
class Word:
    bits: tuple
    lo: int
    hi: int

    def extend(self, n):
        return (self.bits + (self.bits[-1] if self.lo < 0 else 0,) * n)[:n]

    def constant(self):
        if any(b > 1 for b in self.bits):
            raise ValueError("expected a static value")
        return self.read(lambda r: r)

    def read(self, get):
        if isinstance(get, Frame):
            return get.words[self]
        val = sum(get(b) << i for i, b in enumerate(self.bits))
        return val - (1 << len(self.bits)) if self.lo < 0 and get(self.bits[-1]) else val


def literal(x):
    return Word(tuple((x >> i) & 1 for i in range(width(x, x))), x, x)


def boolean(r):
    return Word((r,), 0, 1)


def walk(value, fn):
    if isinstance(value, dict):
        return {k: walk(v, fn) for k, v in value.items()}
    return fn(value)


def leaves(value):
    if isinstance(value, dict):
        for v in value.values():
            yield from leaves(v)
    else:
        yield value


def pairs(a, b, fn):
    if isinstance(a, dict):
        if a.keys() != b.keys():
            raise ValueError("incompatible aggregates")
        return {k: pairs(v, b[k], fn) for k, v in a.items()}
    return fn(a, b)


def decode(value, get):
    return walk(value, lambda x: x.read(get))


def as_type(value, typ):
    return pairs(value, typ, lambda x, t: Word(x.extend(t.size), t.lo, t.hi))


def bitstring(bits):
    return "".join(map(str, bits))


class Frame:
    def __init__(self, fields, row):
        self.bits, *data = row.split()
        self.words = dict(zip(fields, map(int, data), strict=True))

    def __call__(self, r):
        return int(self.bits[r // 2]) ^ (r & 1)


class Program:
    def __init__(self, limit=65535):
        self.inputs, self.state, self.code = [], [], []
        self.memo = {}
        self.limit = min(limit, 65535) - 3
        self.closed = False
        self.reset, self.next = [], []

    @property
    def size(self):
        return len(self.inputs) + len(self.state) + len(self.code) + 3 * int(self.closed)

    def source(self, name, typ, latch=False):
        if isinstance(typ, dict):
            return {k: self.source(f"{name}.{k}", v, latch) for k, v in typ.items()}
        if self.code or (self.state and not latch):
            raise ValueError("late source")
        start = self.size + 1
        group = self.state if latch else self.inputs
        if self.size + typ.size > self.limit:
            raise ValueError("source bit limit exceeded")
        group.extend(f"{name}[{i}]" for i in range(typ.size))
        return Word(tuple(2 * (start + i) for i in range(typ.size)), typ.lo, typ.hi)

    def both(self, a, b):
        if a == 0 or b == 0 or a == b ^ 1:
            return 0
        if a == 1 or a == b:
            return b
        if b == 1:
            return a
        key = tuple(sorted((a, b)))
        if key not in self.memo:
            if self.size >= self.limit:
                raise ValueError("node limit exceeded")
            self.code.append((1, *key))
            self.memo[key] = 2 * self.size
        return self.memo[key]

    def either(self, a, b):
        if a <= 1 or b <= 1 or a // 2 == b // 2:
            return self.both(a ^ 1, b ^ 1) ^ 1
        key = tuple(sorted((a ^ 1, b ^ 1)))
        if key not in self.memo:
            if self.size >= self.limit:
                raise ValueError("node limit exceeded")
            self.code.append((2, a, b))
            self.memo[key] = 2 * self.size + 1
        return self.memo[key] ^ 1

    def all(self, refs):
        r = 1
        for x in refs:
            r = self.both(r, x)
        return r

    def any(self, refs):
        return self.all(x ^ 1 for x in refs) ^ 1

    def mux(self, cond, a, b):
        if a == b:
            return a
        return self.either(self.both(cond, a), self.both(cond ^ 1, b))

    def select(self, cond, a, b):
        if cond <= 1:
            return a if cond else b

        def choose(x, y):
            lo, hi = min(x.lo, y.lo), max(x.hi, y.hi)
            n = width(lo, hi)
            return Word(
                tuple(self.mux(cond, i, j) for i, j in zip(x.extend(n), y.extend(n))), lo, hi
            )

        return pairs(a, b, choose)

    def eq(self, a, b):
        if isinstance(a, dict):
            return self.all(self.eq(v, b[k]) for k, v in a.items())
        n = width(min(a.lo, b.lo), max(a.hi, b.hi))
        return self.all(self.mux(i, j, j ^ 1) for i, j in zip(a.extend(n), b.extend(n)))

    def lt(self, a, b):
        n = width(min(-1, a.lo, b.lo), max(0, a.hi, b.hi))
        carry = 0
        for j, (x, y) in enumerate(zip(a.extend(n), b.extend(n))):
            if j == n - 1:
                x, y = x ^ 1, y ^ 1
            if x != y:
                carry = self.mux(x, self.both(y, carry), self.either(y, carry))
        return carry

    def within(self, w, lo, hi):
        return self.both(self.lt(w, literal(lo)) ^ 1, self.lt(literal(hi), w) ^ 1)

    def add(self, a, b, sub=False):
        lo, hi = (a.lo - b.hi, a.hi - b.lo) if sub else (a.lo + b.lo, a.hi + b.hi)
        n = width(lo, hi)
        carry = int(sub)
        result = []
        for x, y in zip(a.extend(n), b.extend(n)):
            y ^= int(sub)
            diff = self.mux(x, y ^ 1, y)
            result.append(self.mux(diff, carry ^ 1, carry))
            carry = self.mux(diff, carry, x)
        return Word(tuple(result), lo, hi)

    def multiply(self, x, y):
        result = literal(0)
        for i, bit in enumerate(y.bits):
            term = Word((0,) * i + x.bits, x.lo << i, x.hi << i)
            negative = y.lo < 0 and i == len(y.bits) - 1
            result = self.add(result, self.select(bit, term, literal(0)), negative)
        return result

    def divide(self, x, y, op):
        # Unsigned long division followed by Ada's sign rules. The caller
        # records a zero divisor before inspecting the (then unused) result.
        def magnitude(a):
            sign = self.lt(a, literal(0))
            t = Scalar(0, max(abs(a.lo), abs(a.hi)))
            return sign, as_type(self.select(sign, self.add(literal(0), a, True), a), t)

        neg_x, a = magnitude(x)
        neg_y, b = magnitude(y)
        r = literal(0)
        q = []
        for bit in reversed(a.bits):
            d = Word((bit, *r.bits), 0, 2 * r.hi + 1)
            take = self.lt(d, b) ^ 1
            q.append(take)
            r = as_type(self.select(take, self.add(d, b, True), d), Scalar(0, b.hi))
        if op == "/":
            v = Word(tuple(reversed(q)), 0, a.hi)
            return self.select(
                self.mux(neg_x, neg_y ^ 1, neg_y), self.add(literal(0), v, True), v
            )
        rem = self.select(neg_x, self.add(literal(0), r, True), r)
        if op == "rem":
            return rem
        adjust = self.both(self.eq(r, literal(0)) ^ 1, self.mux(neg_x, neg_y ^ 1, neg_y))
        return self.select(adjust, self.add(rem, y), rem)

    def modulo(self, w, m):
        if m <= 0:
            raise ValueError("expected positive modulus")
        t = Scalar(0, m - 1)
        if m & (m - 1) == 0:
            return literal(0) if m == 1 else as_type(w, t)
        # Positive bias divisible by m makes signed input nonnegative.
        if w.lo < 0:
            w = self.add(w, literal((-w.lo + m - 1) // m * m))
        r = literal(0)
        for x in reversed(w.bits):
            d = Word((x, *r.bits), 0, 2 * m - 1)
            r = as_type(self.select(self.lt(d, literal(m)), d, self.add(d, literal(m), True)), t)
        return r

    def run(self, tail, hit):
        rows = [f"{self.size} {len(self.inputs)} {len(self.state)}"]
        rows.extend(f"{op} {a} {b}" for op, a, b in self.code)
        rows.append(f"{self.admitted} {self.failure} {hit}")
        p = subprocess.run(
            [ENGINE],
            input="\n".join([*rows, *tail, ""]),
            text=True,
            capture_output=True,
            timeout=30,
        )
        if p.returncode:
            raise ValueError(p.stderr)
        return p.stdout

    def aag(self, bad):
        updates = [f"{x} {r}" for x, r in zip(self.next[:-1], self.reset[:-1], strict=True)]
        return self.run(["0", *updates], bad)

    def interpret(self, rows):
        if not rows:
            return []
        descriptors = [
            f"{len(w.bits)} {int(w.lo<0)} " + " ".join(map(str, w.bits)) for w in self.fields
        ]
        results = self.run(
            [str(len(rows)), str(len(descriptors)), *descriptors, *rows], self.hit
        ).splitlines()
        if len(results) != len(rows):
            raise ValueError("missing interpreter output")
        return [Frame(self.fields, s) for s in results]

    def solve(self, bad, calls, timeout, external=False):
        if calls < 1 or (self.size + 1) * calls > 65536:
            raise ValueError("BMC cell limit or invalid depth")
        args = ["--external"] if external else []
        p = subprocess.run(
            [BMC, *args, str(calls - 1)],
            input=self.aag(bad),
            text=True,
            capture_output=True,
            timeout=timeout,
        )
        if p.returncode:
            raise ValueError(f"BMC failed {p.returncode} {p.stdout} {p.stderr}")
        status, *rows = p.stdout.splitlines()
        if status == f"safe through {calls-1}" and not rows:
            return []
        if not rows or status != f"unsafe at {len(rows)-1}":
            raise ValueError(p.stdout)
        return ["".join(field.split("=")[1] for field in row.split()[2:]) for row in rows]
