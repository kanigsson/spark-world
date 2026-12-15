"""Small structurally hashed AIGER builder. Tuples are little-endian words."""


def bits(value, width=3):
    if not 0 <= value < 1 << width:
        raise ValueError(value)
    return tuple((value >> i) & 1 for i in range(width))


class Circuit:
    def __init__(self):
        self.inputs, self.regs, self.gates = [], [], {}
        self.initial, self.updates = {}, {}

    def input(self, name, width=1):
        assert not self.regs and not self.gates
        start = 1 + len(self.inputs)
        self.inputs.extend(f"{name}{i}" for i in range(width))
        return tuple(2 * (start + i) for i in range(width))

    def reg(self, name, arbitrary=False):
        assert not self.gates
        self.regs.append(name)
        x = 2 * (len(self.inputs) + len(self.regs))
        self.initial[x] = x if arbitrary else 0
        return x

    def both(self, a, b):
        a, b = sorted((a, b))
        if a == 0 or a == (b ^ 1):
            return 0
        if a == 1 or a == b:
            return b
        return self.gates.setdefault(
            (a, b), 2 * (len(self.inputs) + len(self.regs) + len(self.gates) + 1)
        )

    def either(self, a, b):
        return self.both(a ^ 1, b ^ 1) ^ 1

    def mux(self, test, yes, no):
        if yes == no:
            return yes
        return self.either(self.both(test, yes), self.both(test ^ 1, no))

    def select(self, test, yes, no):
        return tuple(self.mux(test, a, b) for a, b in zip(yes, no, strict=True))

    def eq(self, a, b):
        same = 1
        for x, y in zip(a, b, strict=True):
            if x != y:
                same = self.both(same, self.mux(x, y, y ^ 1))
        return same

    def evaluate(self, inputs, state):
        if len(inputs) != len(self.inputs) or len(state) != len(self.regs):
            raise ValueError("wrong witness width")
        values = [0, *map(int, inputs + state)]

        def read(lit):
            return values[lit // 2] ^ (lit & 1)

        for a, b in self.gates:
            values.append(read(a) & read(b))
        return lambda word: sum(read(w) << i for i, w in enumerate(word))

    def aag(self, bad):
        n, r, g = len(self.inputs), len(self.regs), len(self.gates)
        return "\n".join(
            [
                f"aag {n+r+g} {n} {r} 1 {g}",
                *(str(2 * i) for i in range(1, n + 1)),
                *(f"{x} {self.updates[x]} {init}" for x, init in self.initial.items()),
                str(bad),
                *(f"{x} {a} {b}" for (a, b), x in self.gates.items()),
                *(f"i{i} {name}" for i, name in enumerate(self.inputs)),
                *(f"l{i} {name}" for i, name in enumerate(self.regs)),
                "",
            ]
        )
