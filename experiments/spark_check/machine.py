"""Assemble all operations into a single transition and decode its observations."""

import importlib
from dataclasses import asdict
from lower import Project, Execution, params, key, require, aspect
from model import Program, Word, Scalar, literal, walk, leaves, decode, as_type


def bits(v):
    return [b for w in leaves(v) for b in w.bits]


def domain(c, value):
    return c.all(c.within(w, w.lo, w.hi) for w in leaves(value))


class Machine:
    def __init__(self, cfg, arbitrary=False, target=None):
        self.cfg, self.arbitrary, self.target = cfg, arbitrary, target and target.lower()
        p = self.project = Project(cfg["project"], cfg.get("scenario", {}), cfg.get("unroll", 64))
        self.api = cfg["api"]
        if not cfg["operations"] or len(cfg["operations"]) != len(set(cfg["operations"])):
            raise ValueError("select one or more distinct operations")
        self.operations = {name: p.find(self.api + "." + name) for name in cfg["operations"]}
        if "environment" not in cfg:
            for d in self.operations.values():
                require(
                    not aspect(d, "program_exit"), d, "missing environment for permitted exits"
                )
        self.constructor = None
        self.types = {}
        if "constructor" in cfg:
            self.constructor = p.find(self.api + "." + cfg["constructor"])
            self.object_type = self.constructor.f_subp_spec.f_subp_returns.p_designated_type_decl
            self.types["$object"] = p.typ(self.object_type)
        self.globals = [p.find(name) for name in cfg.get("state", [])]
        for d in self.globals:
            self.types[key(d)] = p.typ(d.f_type_expr.p_designated_type_decl)
        self.observer = p.find(cfg["observe"]) if "observe" in cfg else None
        self.invariant = p.find(cfg["invariant"]) if "invariant" in cfg else None
        if arbitrary and not self.invariant:
            raise ValueError("preservation needs an explicit invariant")
        if self.target and (
            not isinstance(self.types.get(self.target), Scalar)
            or self.types[self.target].name.lower() != "standard.boolean"
        ):
            raise ValueError("target must be a Boolean state component")
        c = self.c = Program(cfg.get("nodes", 65535))
        self.environment = None
        if "environment" in cfg:
            spec = cfg["environment"]
            module = importlib.import_module("examples." + spec["model"])
            self.environment = module.Environment(spec, c)
        self.selector = c.source("operation", Scalar(0, len(self.operations) - 1))
        self.args = {}
        self.arg_types = {}
        self.objects = {}
        for name, d in self.operations.items():
            self.args[name] = {}
            for k, mode, t in params(d):
                if self.constructor and key(t) == key(self.object_type):
                    require(name not in self.objects, d, "object alias")
                    self.objects[name] = k
                elif mode != "out":
                    self.args[name][k] = p.typ(t)
        # An operation selects a variant of the argument tuple. Share inputs
        # across variants so the SAT search has no unrelated arguments.
        counts = [sum(t.size for t in leaves(fields)) for fields in self.args.values()]
        pool = [c.source(f"arg{i}", Scalar(0, 1)).bits[0] for i in range(max(counts))]
        for name, types in self.args.items():
            self.arg_types[name] = types
            remaining = iter(pool)

            def take(t):
                return Word(tuple(next(remaining) for _ in range(t.size)), t.lo, t.hi)

            self.args[name] = walk(types, take)
        self.state = {k: c.source(k, t, True) for k, t in self.types.items()}
        self.live = c.source("live", Scalar(0, 1), True).bits[0]
        e = Execution(p, c, {}, self.types)
        packages = list(dict.fromkeys(key(d).rsplit(".", 1)[0] for d in self.globals))
        if self.api.lower() not in packages:
            packages.append(self.api.lower())
        for name in packages:
            if self.environment and self.environment.owns(name):
                for d in self.globals:
                    if key(d).rsplit(".", 1)[0] == name:
                        e.initialize(d)
            else:
                p.elaborate(name, e)
        if self.constructor:
            e.env["$object"] = e.invoke(
                self.constructor, [], self.constructor, public=True, initializing=True
            )[0]
        self.initial = {k: as_type(e.env[k], t) for k, t in self.types.items()}
        if self.invariant:
            self.check_invariant(e)
        self.init_failure = next(((kind, loc) for r, kind, loc in e.checks if r), None)
        if any(r > 1 for r in bits(self.initial)) or any(r > 1 for r, _, _ in e.checks):
            raise ValueError("initialization must be deterministic")
        c.reset = [*(bits(self.state) if arbitrary else bits(self.initial)), 1]
        self.paths = []
        self.reach = {name: 0 for name in self.operations}
        self.bad = self.hit = self.admitted = 0
        outcome = self.state
        for select, state in self.partitions():
            for i, (name, d) in enumerate(self.operations.items()):
                args = self.args[name]
                guard = c.all([select, c.eq(self.selector, literal(i)), domain(c, args)])
                ext = self.environment.start(state) if self.environment else None
                e = Execution(p, c, state, self.types, ext)
                if ext:
                    ext.invariant = self.check_invariant
                actuals = [
                    state["$object"] if k == self.objects.get(name) else args.get(k)
                    for k, _, _ in params(d)
                ]
                result, outputs = e.invoke(d, actuals, d, True)
                if name in self.objects:
                    e.env["$object"] = outputs.pop(self.objects[name], state["$object"])
                if self.invariant and not ext:
                    self.check_invariant(e)
                after = {k: e.env[k] for k in self.types}
                failure = c.any(r for r, _, _ in e.checks)
                legal = c.all([guard, e.enabled, e.entry_failure ^ 1])
                self.reach[name] = c.either(self.reach[name], legal)
                self.bad = c.either(self.bad, c.both(guard, failure))
                admitted = c.both(guard, c.either(e.enabled, e.entry_failure))
                self.admitted = c.either(self.admitted, admitted)
                if self.target:
                    ok = c.both(legal, failure ^ 1)
                    self.hit = c.either(self.hit, c.both(ok, after[self.target].bits[0]))
                self.paths.append((guard, name, result, outputs, e.checks, ext))
                outcome = c.select(guard, after, outcome)
        self.observations = []
        if self.observer:
            for image in (self.state, outcome):
                e = Execution(p, c, image, self.types)
                v = e.invoke(self.observer, [], self.observer)[0]
                require(not e.checks, self.observer, "partial observer")
                self.observations.append(v)

        objects = [self.state, outcome, self.args, *self.observations]
        for _, _, result, outputs, _, ext in self.paths:
            objects.append(outputs)
            if result is not None:
                objects.append(result)
            if ext:
                objects.extend(ext.fields())
        c.fields = list(dict.fromkeys(w for obj in objects for w in leaves(obj)))
        if len(c.fields) > 65535 or any(len(w.bits) > 64 for w in c.fields):
            raise ValueError("observation limit")
        self.outcome = outcome
        self.property = c.hit = c.either(self.bad, self.hit)
        c.admitted = self.admitted
        c.failure = self.bad
        c.closed = True
        self.success = 2 * (c.size - 1)
        c.next = [*bits(as_type(outcome, self.types)), self.success]

    def check_invariant(self, e):
        d = self.invariant
        e.check(e.invoke(d, [], d)[0].bits[0], d, "invariant")

    def partitions(self):
        """Only specialize under an invariant checked initially and on return."""

        def valid(state):
            e = Execution(self.project, self.c, state, self.types)
            result = e.invoke(self.invariant, [], self.invariant)[0].bits[0]
            if e.checks:
                raise ValueError("partial partition predicate")
            return result

        guard = domain(self.c, self.state) if self.arbitrary else 1
        parts = [(guard, self.state)]
        if self.environment:
            if not self.invariant or not self.observer:
                raise ValueError("environment requires an invariant and an observer")
            parts = self.environment.partitions(self.c, guard, self.state, valid)
        for selection, part in parts:
            if self.arbitrary:
                selection = self.c.both(selection, valid(part))
            yield selection, part

    def mapping(self):
        return dict(
            inputs=self.c.inputs,
            latches=self.c.state,
            types=walk(self.types, asdict),
            reset=self.c.reset,
            next=self.c.next,
            operations=list(self.operations),
            argument_types=walk(self.arg_types, asdict),
            arguments=walk(self.args, asdict),
            admitted=self.admitted,
            bad=self.bad,
            hit=self.hit,
            success=self.success,
            property=2 * self.c.size,
            checks=[(g, n, checks) for g, n, _, _, checks, _ in self.paths],
            inverted=[
                i
                for i, (op, _, _) in enumerate(
                    self.c.code, len(self.c.inputs) + len(self.c.state) + 1
                )
                if op == 2
            ],
        )

    def frame(self, get):
        (path,) = [path for path in self.paths if get(path[0])]
        _, name, result, outputs, checks, ext = path
        f = dict(
            operation=name,
            args=decode(self.args[name], get),
            before=decode(self.state, get),
            after=decode(self.outcome, get),
            outputs=decode(outputs, get),
            result=decode(result, get) if result is not None else None,
            failure=next(([kind, loc] for r, kind, loc in checks if get(r)), None),
            target=bool(get(self.hit)),
            enabled=bool(get(self.reach[name])),
        )
        if ext:
            f["external"] = ext.decode(get)
        if self.observer:
            f["observations"] = [decode(x, get) for x in self.observations]
        return f

    def trace(self, rows):
        result = []
        state = self.c.reset
        for j, (row, get) in enumerate(zip(rows, self.c.interpret(rows), strict=True)):
            if any(
                b <= 1 and int(actual) != b
                for b, actual in zip(state, row[len(self.c.inputs) :], strict=True)
            ):
                raise ValueError(f"interpreter state mismatch at call {j+1}")
            if (
                not get(self.live)
                or not get(self.admitted)
                or bool(get(2 * self.c.size)) != (j == len(rows) - 1)
            ):
                raise ValueError(f"interpreter admission mismatch at call {j+1}")
            f = self.frame(get)
            if not (f["enabled"] or f["failure"]) or bool(f["failure"] or f["target"]) != (
                j == len(rows) - 1
            ):
                raise ValueError(f"interpreter verdict mismatch at call {j+1}")
            state = [get(b) for b in self.c.next]
            result.append(f)
        return result
