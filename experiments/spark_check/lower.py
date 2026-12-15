"""Project-resolved Ada to finite transition expressions. No solver dependencies."""

from functools import lru_cache
from pathlib import Path
import libadalang as L

from model import Scalar, as_type, boolean, literal, pairs, walk

SUBPROGRAM = (L.SubpDecl, L.SubpBody, L.ExprFunction)


def location(n):
    return f"{Path(n.unit.filename).name}:{n.sloc_range.start}"


def require(ok, n, why="unsupported construct"):
    if not ok:
        raise ValueError(f"{location(n)} {why} ({n.text[:90]})")


def key(decl):
    return decl.p_fully_qualified_name.lower()


def resolve(n):
    d = n.p_referenced_decl()
    require(d, n, "unresolved or ambiguous name")
    return d


def params(d):
    spec = d.f_subp_spec
    result = []
    if spec.f_subp_params:
        for p in spec.f_subp_params.f_params:
            require(len(p.f_ids) == 1 and not p.f_default_expr, p)
            result.append(
                (key(p), p.f_mode.text.lower() or "in", p.f_type_expr.p_designated_type_decl)
            )
    return result


def aspect(d, name):
    a = d.p_get_aspect(name)
    return a.value if a.exists else None


class Project:
    def __init__(self, path, scenario, limit):
        self.project = L.GPRProject(str(path), scenario)
        if self.project.errors:
            raise ValueError(str(self.project.errors))
        self.context = self.project.create_context()
        self.files = {Path(f).name.lower(): f for f in self.project.source_files()}
        self.limit = limit
        self.typ = lru_cache(None)(self.typ)
        self.package = lru_cache(None)(self.package)

    def package(self, name):
        file = self.files[name.replace(".", "-") + ".ads"]
        u = self.context.get_from_file(file)
        if u.diagnostics:
            raise ValueError(str(u.diagnostics))
        pkg = u.root.f_body.f_item
        require(isinstance(pkg, L.PackageDecl), pkg)
        return pkg

    def find(self, name):
        package, short = name.lower().split("(")[0].rsplit(".", 1)
        pkg = self.package(package)
        matches = [
            d
            for d in pkg.f_public_part.f_decls
            if isinstance(d, (*SUBPROGRAM, L.ObjectDecl, L.BaseTypeDecl))
            and key(d) == package + "." + short
        ]
        if "(" in name:
            matches = [
                d
                for d in matches
                if name.lower().endswith("(" + ",".join(key(t) for _, _, t in params(d)) + ")")
            ]
        require(len(matches) == 1, pkg, "missing or ambiguous selection " + name)
        return matches[0]

    def elaborate(self, name, e):
        package = self.package(name.lower())
        body = package.p_body_part
        for part in [package, body]:
            if part is None:
                continue
            if part.unit.diagnostics:
                raise ValueError(str(part.unit.diagnostics))
            for n in part.findall(
                (
                    L.TaskTypeDecl,
                    L.SingleTaskDecl,
                    L.ProtectedTypeDecl,
                    L.SingleProtectedDecl,
                    L.TaskBody,
                    L.AccessDef,
                    L.Allocator,
                )
            ):
                require(False, n, "tasking or unbounded storage")
        sections = [package.f_public_part, package.f_private_part, body.f_decls if body else None]
        for part in sections:
            if part:
                for d in part.f_decls:
                    if isinstance(d, L.ObjectDecl):
                        require(
                            d.f_has_constant.text or key(d) in e.globals,
                            d,
                            "undeclared package state",
                        )
                        if not d.f_has_constant.text:
                            e.initialize(d)
                        else:
                            require(
                                d.f_default_expr and d.f_default_expr.p_is_static_expr(),
                                d,
                                "nonstatic constant",
                            )
        if body and body.f_stmts:
            require(not len(body.f_stmts.f_exceptions) and not body.f_stmts.f_finally_part, body)
            e.statements(body.f_stmts.f_stmts)

    def bounds(self, n):
        if isinstance(n, L.BinOp) and n.f_op.text == "..":
            lo, hi = n.f_left.p_eval_as_int, n.f_right.p_eval_as_int
        else:
            d = n.p_designated_type_decl if isinstance(n, L.SubtypeIndication) else resolve(n)
            t = self.typ(d)
            lo, hi = t.lo, t.hi
        require(hi - lo + 1 <= self.limit, n, "unrolling limit exceeded")
        return range(lo, hi + 1)

    def typ(self, d):
        d = d.p_full_view or d
        name = d.p_fully_qualified_name
        if aspect(d, "Dynamic_Predicate") or aspect(d, "Static_Predicate"):
            require(False, d, "unsupported predicate")
        root = d.p_root_type()
        td = root.f_type_def
        if isinstance(td, L.EnumTypeDef):
            lits = tuple(x.text for x in td.f_enum_literals)
            require(isinstance(d, L.ConcreteTypeDecl), d)
            return Scalar(0, len(lits) - 1, name, lits)
        if isinstance(td, L.ModIntTypeDef):
            m = td.f_expr.p_eval_as_int
            if d == root:
                return Scalar(0, m - 1, name, modulus=m)
        else:
            m = 0
        if d.p_is_int_type():
            bounds = d.p_discrete_range
            lo, hi = bounds.low_bound.p_eval_as_int, bounds.high_bound.p_eval_as_int
            require(lo <= hi and -(2**63) <= lo <= hi < 2**64, d)
            return Scalar(lo, hi, name, modulus=m)
        if isinstance(td, L.ArrayTypeDef):
            require(
                isinstance(td.f_indices, L.ConstrainedArrayIndices)
                and len(td.f_indices.f_list) == 1,
                td,
            )
            r = self.bounds(td.f_indices.f_list[0])
            require(len(r), td)
            t = self.typ(td.f_component_type.f_type_expr.p_designated_type_decl)
            return {i: t for i in r}
        if isinstance(td, L.RecordTypeDef):
            components = td.f_record_def.f_components
            require(not components.f_variant_part and not root.f_discriminants, td)
            return {
                i.text.lower(): self.typ(f.f_component_def.f_type_expr.p_designated_type_decl)
                for f in components.f_components
                for i in f.f_ids
            }
        require(False, d, "expected a finite type")


class Execution:
    def __init__(self, project, program, env, types, external=None):
        self.project, self.c, self.env, self.types = project, program, env.copy(), types.copy()
        self.external = external
        self.guard = self.enabled = 1
        self.entry_failure = 0
        self.checks = []
        self.stack = []
        self.globals = set(types)
        self.old = {}
        self.assigned = {}

    def initialize(self, d):
        require(len(d.f_ids) == 1 and d.f_default_expr, d, "missing or grouped initializer")
        self.env[key(d)] = self.convert(self.expr(d.f_default_expr), self.types[key(d)], d)
        self.invariant(d.f_type_expr.p_designated_type_decl, self.env[key(d)])

    def check(self, ok, n, kind):
        failed = self.c.both(self.guard, ok ^ 1)
        if failed:
            self.checks.append((failed, kind, location(n)))

    def convert(self, value, t, n):
        def cast(x, typ):
            # Do not discard a tighter interval on widening. E.g. storing
            # a checked index in a wider word preserves its membership.
            if typ.lo <= x.lo and x.hi <= typ.hi:
                return x
            self.check(self.c.within(x, typ.lo, typ.hi), n, "range")
            return as_type(x, typ)

        return pairs(value, t, cast)

    def arithmetic(self, n, w):
        root = n.p_expression_type.p_root_type()
        t = self.project.typ(root)
        if t.modulus:
            return self.c.modulo(w, t.modulus)
        # GNAT chooses the smallest signed machine base for a derived range.
        bits = next(b for b in (8, 16, 32, 64) if -(1 << (b - 1)) <= t.lo and t.hi < 1 << (b - 1))
        low, high = -(1 << (bits - 1)), (1 << (bits - 1)) - 1
        if w.lo < low or w.hi > high:
            self.check(self.c.within(w, low, high), n, "overflow")
            return as_type(w, Scalar(low, high))
        return w

    def index(self, a, x, n, new=None):
        if x.lo < min(a) or x.hi > max(a):
            self.check(self.c.within(x, min(a), max(a)), n, "index")
        if new is not None:
            return {k: self.c.select(self.c.eq(x, literal(k)), new, v) for k, v in a.items()}
        v = next(iter(a.values()))
        for k, y in a.items():
            v = self.c.select(self.c.eq(x, literal(k)), y, v)
        return v

    def under(self, cond, node):
        saved = self.guard
        self.guard = self.c.both(saved, cond)
        v = self.expr(node)
        self.guard = saved
        return v

    def loop(self, spec):
        require(isinstance(spec.f_loop_type, L.IterTypeIn) and not spec.f_iter_filter, spec)
        r = self.project.bounds(spec.f_iter_expr)
        for i in reversed(r) if spec.f_has_reverse.text else r:
            self.env[key(spec.f_var_decl)] = literal(i)
            yield i

    def expr(self, n):
        c = self.c
        if isinstance(n, L.ParenExpr):
            return self.expr(n.f_expr)
        if isinstance(n, L.IntLiteral):
            return literal(n.p_eval_as_int)
        if isinstance(n, L.QuantifiedExpr):
            result = 1
            some = isinstance(n.f_quantifier, L.QuantifierSome)
            for _ in self.loop(n.f_loop_spec):
                v = self.under(result, n.f_expr).bits[0]
                result = c.both(result, v ^ some)
            return boolean(result ^ some)
        if isinstance(n, L.IfExpr):
            require(len(n.f_alternatives) == 0, n)
            cond = self.expr(n.f_cond_expr).bits[0]
            return c.select(
                cond,
                self.under(cond, n.f_then_expr),
                self.under(cond ^ 1, n.f_else_expr) if n.f_else_expr else literal(1),
            )
        if isinstance(n, L.MembershipExpr):
            (choice,) = n.f_membership_exprs
            t = self.project.typ(resolve(choice))
            x = self.expr(n.f_expr)
            member = 1 if t.lo <= x.lo and x.hi <= t.hi else c.within(x, t.lo, t.hi)
            return boolean(member ^ (n.f_op.text.lower() != "in"))
        if isinstance(n, L.UnOp):
            op = n.f_op.text.lower()
            x = self.expr(n.f_expr)
            if op == "not" and key(n.p_expression_type) == "standard.boolean":
                return boolean(x.bits[0] ^ 1)
            if op == "-":
                return self.arithmetic(n, c.add(literal(0), x, True))
            require(False, n)
        if isinstance(n, L.BinOp):
            op = n.f_op.text.lower()
            x = self.expr(n.f_left)
            if op in ("and then", "or else"):
                flip = int(op == "or else")
                a = x.bits[0] ^ flip
                return boolean(c.both(a, self.under(a, n.f_right).bits[0] ^ flip) ^ flip)
            y = self.expr(n.f_right)
            if op in ("and", "or", "xor"):
                require(key(n.p_expression_type) == "standard.boolean", n)
                a, b = x.bits[0], y.bits[0]
                return boolean(
                    c.mux(a, b ^ 1, b)
                    if op == "xor"
                    else (c.both if op == "and" else c.either)(a, b)
                )
            if op in ("=", "/="):
                return boolean(c.eq(x, y) ^ (op == "/="))
            if op in ("<", "<=", ">", ">="):
                return boolean((c.lt(x, y) if op in ("<", ">=") else c.lt(y, x)) ^ ("=" in op))
            if op in ("+", "-"):
                return self.arithmetic(n, c.add(x, y, op == "-"))
            if op == "*":
                return self.arithmetic(n, c.multiply(x, y))
            if op in ("/", "mod", "rem"):
                if op == "mod" and y.lo > 0 and all(b <= 1 for b in y.bits):
                    return c.modulo(x, y.constant())
                self.check(c.eq(y, literal(0)) ^ 1, n, "division")
                return self.arithmetic(n, c.divide(x, y, op))
            require(False, n)
        if isinstance(n, L.Aggregate):
            t = self.project.typ(n.p_expression_type)
            result = {}
            for a in n.f_assocs:
                if len(a.f_designators) == 0:
                    fields = [list(t)[len(result)]]
                elif isinstance(a.f_designators[0], L.OthersDesignator):
                    fields = [k for k in t if k not in result]
                else:
                    fields = [
                        d.text.lower() if isinstance(next(iter(t)), str) else d.p_eval_as_int
                        for d in a.f_designators
                    ]
                for k in fields:
                    result[k] = self.convert(self.expr(a.f_r_expr), t[k], a)
            require(t.keys() == result.keys(), n)
            return {k: result[k] for k in t}
        if isinstance(n, L.UpdateAttributeRef):
            (a,) = n.f_values.f_assocs
            (index,) = a.f_designators
            return self.convert(
                self.index(self.expr(n.f_prefix), self.expr(index), n, self.expr(a.f_r_expr)),
                self.project.typ(n.p_expression_type),
                n,
            )
        if isinstance(n, L.AttributeRef):
            attr = n.f_attribute.text.lower()
            if attr == "old":
                return self.old[n]
            if attr == "result":
                return self.env["$result"]
            if attr in ("first", "last"):
                d = resolve(n.f_prefix)
                t = self.project.typ(
                    d if isinstance(d, L.BaseTypeDecl) else n.f_prefix.p_expression_type
                )
                if isinstance(t, dict):
                    return literal((min if attr == "first" else max)(t))
                return literal(t.lo if attr == "first" else t.hi)
            require(False, n)
        if isinstance(n, L.Name):
            if isinstance(n, L.CallExpr) and isinstance(n.f_name, L.AttributeRef):
                (a,) = n.f_suffix
                return self.index(self.expr(n.f_name), self.expr(a.f_r_expr), n)
            d = resolve(n)
            if isinstance(n, L.CallExpr):
                require(all(not a.f_designator for a in n.f_suffix), n)
                args = [self.expr(a.f_r_expr) for a in n.f_suffix]
                if isinstance(d, L.BaseTypeDecl):
                    return self.convert(args[0], self.project.typ(d), n)
                if not isinstance(d, SUBPROGRAM):
                    (idx,) = args
                    return self.index(self.expr(n.f_name), idx, n)
            else:
                args = []
            if isinstance(d, SUBPROGRAM):
                require(d.f_subp_spec.f_subp_returns, n, "side effects in expression")
                return self.invoke(d, args, n)[0]
            if isinstance(d, L.ComponentDecl):
                return self.expr(n.f_prefix)[n.f_suffix.text.lower()]
            if isinstance(d, (L.NumberDecl, L.EnumLiteralDecl)):
                return literal(n.p_eval_as_int)
            k = key(d)
            if k not in self.env and isinstance(d, L.ObjectDecl) and d.f_has_constant.text:
                return literal(n.p_eval_as_int)
            require(k in self.env, n, "missing state or binding " + k)
            if k in self.assigned:
                self.check(self.assigned[k], n, "uninitialized")
            return self.env[k]
        require(False, n)

    def assign(self, n, v):
        d = resolve(n)
        if isinstance(n, L.CallExpr):
            (a,) = n.f_suffix
            return self.assign(
                n.f_name, self.index(self.expr(n.f_name), self.expr(a.f_r_expr), n, v)
            )
        if isinstance(d, L.ComponentDecl):
            return self.assign(n.f_prefix, {**self.expr(n.f_prefix), n.f_suffix.text.lower(): v})
        k = key(d)
        require(k in self.types, n, "missing state " + k)
        t = self.types[k]
        self.env[k] = as_type(self.c.select(self.guard, self.convert(v, t, n), self.env[k]), t)
        if k in self.assigned:
            self.assigned[k] = self.c.either(self.assigned[k], self.guard)

    def statements(self, stmts):
        for n in stmts:
            if isinstance(n, L.NullStmt):
                continue
            if isinstance(n, L.AssignStmt):
                self.assign(n.f_dest, self.expr(n.f_expr))
            elif isinstance(n, L.IfStmt):
                saved = self.guard
                for part in [n, *n.f_alternatives]:
                    cond = self.expr(part.f_cond_expr).bits[0]
                    left = self.guard
                    self.guard = self.c.both(left, cond)
                    if self.guard:
                        self.statements(part.f_then_stmts if part == n else part.f_stmts)
                    self.guard = self.c.both(left, cond ^ 1)
                if self.guard and n.f_else_part:
                    self.statements(n.f_else_part.f_stmts)
                self.guard = saved
            elif isinstance(n, L.ForLoopStmt):
                for _ in self.loop(n.f_spec):
                    self.statements(n.f_stmts)
            elif isinstance(n, L.PragmaNode) and n.f_id.text.lower() == "assert":
                self.check(self.expr(n.f_args[0].f_expr).bits[0], n, "assert")
            elif isinstance(n, L.CallStmt):
                call = n.f_call
                d = resolve(call).p_canonical_part()
                actuals = []
                if isinstance(call, L.CallExpr):
                    require(all(not a.f_designator for a in call.f_suffix), n)
                    actuals = [a.f_r_expr for a in call.f_suffix]
                bindings = list(zip(actuals, params(d), strict=True))
                args = []
                for a, (_, mode, t) in bindings:
                    if mode != "in":
                        require(
                            isinstance(a, L.Identifier)
                            and isinstance(resolve(a), (L.ParamSpec, L.ObjectDecl))
                            and key(resolve(a)) not in self.globals
                            and sum(
                                key(resolve(a)) == key(resolve(b))
                                for b in actuals
                                if isinstance(b, L.Identifier)
                            )
                            == 1,
                            a,
                            "unresolved alias",
                        )
                    args.append(self.expr(a) if mode != "out" else None)
                _, outputs = self.invoke(d, args, n)
                for a, (k, mode, t) in bindings:
                    if mode != "in":
                        self.assign(a, outputs[k])
            else:
                require(False, n)

    def invariant(self, d, value):
        inv = aspect(d, "Type_Invariant")
        if inv:
            self.env[key(d)] = value
            self.check(self.expr(inv).bits[0], inv, "type invariant")

    def invoke(self, d, args, site, public=False, initializing=False):
        d = d.p_canonical_part()
        require(
            all(key(other) != key(d) for other in self.stack),
            site,
            "recursion or colliding overload frames",
        )
        formals = params(d)
        for (k, mode, decl), x in zip(formals, args, strict=True):
            t = self.types[k] = self.project.typ(decl)
            if mode == "out":
                self.env[k] = walk(t, lambda s: literal(s.lo))
                self.assigned[k] = 0
            else:
                self.env[k] = self.convert(x, t, site)
        if self.external and self.external.handles(d):
            return self.external.event(self, d, [self.env[k] for k, _, _ in formals], site), {}
        body = d.p_body_part() if isinstance(d, L.SubpDecl) else d
        require(body, site, "missing body or environment for " + key(d))
        require(
            not aspect(d, "program_exit") or self.external,
            site,
            "missing environment for permitted exits",
        )
        if body.unit.diagnostics:
            raise ValueError(str(body.unit.diagnostics))
        if isinstance(body, L.SubpBody):
            unsupported = body.find(
                (L.ExceptionHandler, L.WhileLoopStmt, L.LoopStmt, L.Allocator, L.RaiseStmt)
            )
            if unsupported:
                require(False, unsupported)
        start = self.external.mark() if self.external else 0
        self.stack.append(d)
        saved, self.old = self.old, {}
        pre = aspect(d, "pre")
        if pre:
            ok = self.expr(pre).bits[0]
            if public and not initializing:
                self.guard = self.enabled = ok
            else:
                self.check(ok, site, "precondition " + key(d))
        if public:
            self.entry_failure = self.c.any(r for r, _, _ in self.checks)
        post, exit_policy = aspect(d, "post"), aspect(d, "program_exit")
        for policy in (post, exit_policy):
            if policy:
                for attr in policy.findall(L.AttributeRef):
                    if attr.f_attribute.text.lower() == "old":
                        self.old[attr] = self.expr(attr.f_prefix)
        result = None
        if isinstance(body, L.ExprFunction):
            require(all(m == "in" for _, m, _ in formals), body)
            ret = d.f_subp_spec.f_subp_returns.p_designated_type_decl
            result = self.convert(self.expr(body.f_expr), self.project.typ(ret), body.f_expr)
        else:
            require(not body.f_subp_spec.f_subp_returns, body, "use a pure expression function")
            require(
                len(body.f_stmts.f_exceptions) == 0 and not body.f_stmts.f_finally_part,
                body,
                "exception handling",
            )
            for local in body.f_decls.f_decls:
                require(isinstance(local, L.ObjectDecl) and len(local.f_ids) == 1, local)
                t = self.types[key(local)] = self.project.typ(
                    local.f_type_expr.p_designated_type_decl
                )
                if local.f_default_expr:
                    self.env[key(local)] = self.convert(self.expr(local.f_default_expr), t, local)
                else:
                    self.env[key(local)] = walk(t, lambda s: literal(s.lo))
                    self.assigned[key(local)] = 0
            self.statements(body.f_stmts.f_stmts)
        outputs = {k: self.env[k] for k, mode, _ in formals if mode != "in"}
        for k, mode, _ in formals:
            if mode == "out":
                self.check(self.assigned[k], site, "uninitialized out")
        previous = self.env.get("$result")
        self.env["$result"] = result
        if public and self.external:
            self.external.finish(self, post, exit_policy)
        else:
            if self.external:
                self.external.leave(start, self.old, exit_policy, d)
            if post:
                self.check(self.expr(post).bits[0], post, "postcondition")
        if public:
            for k, mode, decl in formals:
                if mode != "in":
                    self.invariant(decl, outputs[k])
            if result is not None:
                self.invariant(ret, result)
        self.stack.pop()
        self.old = saved
        self.env["$result"] = previous
        return result, outputs
