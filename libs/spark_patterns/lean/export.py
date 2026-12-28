"""Translate selected package declarations and their dependencies to Lean."""

import argparse
from pathlib import Path

from spark import (
    BOOL,
    BYTE,
    MAX,
    STANDARD,
    SUBPROGRAM,
    arguments,
    aspects,
    binary,
    builtin,
    ident,
    lal,
    loop,
    named,
    parens,
    parts_of,
    require,
    roots,
    spelling,
    split,
    standard,
    static,
    type_decl,
)


class Module:
    def __init__(self):
        self.definitions = {}
        self.names = {
            "Arr",
            "Text",
            "Byte",
            "Nat",
            "Int",
            "Bool",
            "Fin",
            "BitVec",
            "List",
            "true",
            "false",
            "add",
            "sub",
            "mul",
            "checked",
            "arrayOr",
            "arrayAnd",
            "natBound",
            "maxInt",
            "decide",
        }
        self.lines = ["import Ada\n\nnamespace Ada"]

    def use(self, d):
        if key := standard(d):
            require(key in STANDARD, d)
            return STANDARD[key]
        require(d and not d.unit.diagnostics, d)
        d = d.p_canonical_part()
        if d in self.definitions:
            result = self.definitions[d]
            require(result is not None, d)
            return result
        name = ident(d.p_defining_name)
        if name in self.names:
            name = d.p_fully_qualified_name.replace(".", "_")
        require(name not in self.names, d)
        self.names.add(name)
        self.definitions[d] = None
        if isinstance(d, SUBPROGRAM):
            result = Translation(self, name, d)
            code = result.function()
        elif isinstance(d, lal.ObjectDecl):
            result = name
            code = Translation(self, name, d).constant()
        elif isinstance(d, lal.NumberDecl):
            result = name
            code = f"abbrev {name} : Nat := {static(d.f_expr)}"
        else:
            result, code = type_decl(d, name, self.use)
        self.definitions[d] = result
        self.lines.append(f"-- {Path(d.unit.filename).name}:{d.sloc_range.start.line}\n{code}")
        return result


def constant_type(d):
    require(
        len(d.f_ids) == 1
        and isinstance(d.f_has_constant, lal.ConstantPresent)
        and isinstance(d.f_has_aliased, lal.AliasedAbsent)
        and not d.f_aspects
        and not d.f_renaming_clause
        and d.f_default_expr,
        d,
    )
    return named(d.f_type_expr)


def conjunction(terms):
    return "(" + " ∧ ".join(terms) + ")"


def attr(e, name):
    return (
        isinstance(e, lal.AttributeRef)
        and spelling(e.f_attribute) == name
        and e.token_end == e.f_attribute.token_end
    )


def bound(e):
    return attr(e, "first") or attr(e, "last")


class Translation:
    def __init__(self, module, name, decl):
        self.use, self.name, self.decl = module.use, name, decl
        self.locals = {}
        self.objects = set()
        self.unfold = set()
        self.recursive = self.logical_equal = False
        self.post = []
        self.facts = []
        self.serial = 0
        self.certificates = []
        self.copies = ""

    def finish(self, code):
        tactic = "ada_bounds [" + ", ".join(sorted(self.unfold)) + "]"
        return code.replace("@check", self.copies + tactic).replace("@bounds", tactic)

    def constant(self):
        t = self.use(constant_type(self.decl))
        value = t.store(self.expr(self.decl.f_default_expr))
        return self.finish(f"def {self.name} : {'Nat' if t.bounds else t.name} := {value}")

    def resolve(self, d):
        if d.p_canonical_part() == self.decl:
            require(self.in_body, d)
            self.recursive = True
            return self
        return self.use(d)

    def function(self):
        parts = parts_of(self.decl)
        body = parts[-1]
        spec = self.decl.f_subp_spec
        info = aspects(parts)
        self.in_body = False
        self.result = self.use(named(spec.f_subp_returns)) if spec.f_subp_returns else None
        self.params = {}
        args, checks = [], []
        for p in spec.findall(lal.ParamSpec):
            require(
                isinstance(p.f_mode, (lal.ModeDefault, lal.ModeIn))
                and not p.f_aspects
                and not p.f_default_expr,
                p,
            )
            t = self.use(named(p.f_type_expr))
            for x in p.f_ids:
                # A prime cannot occur in an Ada identifier. It separates
                # locals from global definitions and Lean runtime helpers.
                v = ident(x) + "'"
                self.params[v] = t
                self.locals[spelling(x)] = v
                args.append(f"({v} : {'Nat' if t.bounds else t.name})")
                if t.bounds:
                    checks.append(t.check(v))
                if t.dynamic:
                    self.facts.append(f"have _bounds{v} := {v}.info;")
                if t is BYTE:
                    self.facts.append(f"have _byte{v} := {v}.isLt;")
        ranges = len(checks)
        for pre in info["pre"]:
            checks.extend(self.condition(e, contract=True) for e in split(pre, "and then"))
        self.checks = len(checks)
        # simp skips hypotheses on which the goal depends. Keep independent
        # copies for unfolding predicates and constants inside the body.
        self.copies = "".join(f"have _copy{i} := _h{i}; " for i in range(ranges, len(checks)))
        args.extend(f"(_h{i} : {c.replace('@check', '@bounds')})" for i, c in enumerate(checks))
        header = f"def {self.name}"
        facts = " ".join(self.facts)
        if self.result is None:
            require("ghost" in info and info["post"] and "annotate" not in info, self.decl)
            goal = conjunction([self.condition(e, contract=True) for e in info["post"]])
            quant = f"∀ {' '.join(args)}, " if args else ""
            return self.finish(f"{header} : Prop :=\n  {quant}{facts} {goal}")
        header += " " + " ".join(args)
        if "annotate" in info:
            require(
                isinstance(body, lal.ExprFunction)
                and not checks
                and not info["post"]
                and self.result is BOOL
                and len(args) == 2,
                self.decl,
            )
            x, y = self.params
            require(self.params[x] is self.params[y], spec)
            self.verify_equality(body.f_expr, self.params[x], *self.locals)
            self.logical_equal = True
            return f"{header} : Prop := {x} = {y}"

        t = self.result
        ty = "Nat" if t.bounds else t.name
        if t.bounds:
            self.post.append(t.check("_result"))
        equations = {}
        for e in info["post"]:
            if isinstance(body, lal.ExprFunction) or not self.equations(e, equations):
                self.post.append(self.condition(e, contract=True))
        if self.post:
            ty = f"{{_result : {ty} // {conjunction(self.post)}}}"
        header += f" : {ty} :="
        if isinstance(body, lal.ExprFunction):
            self.in_body = True
            value = self.expr(body.f_expr, tail=True)
        else:
            value = self.contract(equations)
        lines = [header, *["  " + f for f in self.facts], "  " + value]
        variant = info.get("subprogram_variant")
        if variant:
            require(
                isinstance(variant, lal.Aggregate)
                and not variant.f_ancestor_expr
                and len(variant.f_assocs) == 1,
                variant,
            )
            a = variant.f_assocs[0]
            direction = spelling(a.f_designators)
            x = self.locals.get(spelling(a.f_r_expr))
            require(
                direction in ("increases", "decreases")
                and x in self.params
                and self.params[x].bounds,
                variant,
            )
        if self.recursive:
            require(variant, f"missing variant on {self.name}")
            measure = x if direction == "decreases" else f"maxInt - {x}"
            # A nested call may supply the strict increase through a lower
            # bound in its postcondition. Reuse that proof before invoking
            # arithmetic on two occurrences of a dependent recursive call.
            steps = []
            if direction == "increases":
                for v in self.certificates:
                    steps.append(f"exact Nat.sub_lt_sub_left (by @bounds) {v}.property.1")
            tactic = "first | " + " | ".join(steps + ["@bounds"]) if steps else "@bounds"
            lines.extend([f"termination_by {measure}", f"decreasing_by all_goals {tactic}"])
        return self.finish("\n".join(lines))

    def verify_equality(self, e, t, x, y):
        """Only reduce Logical_Equal when the body compares every component."""

        def pair(node):
            if binary(node, "="):
                self.check_equality(node.f_left)
                return node.f_left, node.f_right
            require(
                isinstance(node, lal.CallExpr)
                and self.use(node.f_name.p_referenced_decl()).logical_equal,
                node,
            )
            return arguments(node)

        if t.dynamic:
            terms = split(e, "and then")
            require(len(terms) == 3 and isinstance(terms[2], lal.QuantifiedExpr), e)
            for term, key in zip(terms, ("first", "last")):
                require(binary(term, "=") and spelling(term) == f"{x} ' {key} = {y} ' {key}", term)
            q = terms[2]
            i, domain = loop(q.f_loop_spec)
            require(
                isinstance(q.f_quantifier, lal.QuantifierAll)
                and spelling(domain) == f"{x} ' range",
                q,
            )
            left, right = pair(parens(q.f_expr))
            require(
                spelling(left) == f"{x} ( {i.lower()} )"
                and spelling(right) == f"{y} ( {i.lower()} )",
                q,
            )
            return

        def leaves(t, path):
            if not t.fields:
                return {path}
            return set().union(
                *(leaves(ft, path + " . " + k.lower()) for k, ft in t.fields.items())
            )

        expected = leaves(t, "")
        for term in split(e, "and"):
            left, right = pair(term)
            path = spelling(left).removeprefix(x)
            require(
                path in expected and spelling(left) == x + path and spelling(right) == y + path,
                term,
            )
            expected.remove(path)
        require(not expected, e)

    def condition(self, e, contract=False):
        e = parens(e)
        if contract and isinstance(e, lal.QuantifiedExpr):
            require(isinstance(e.f_quantifier, lal.QuantifierAll), e)
            i, domain = loop(e.f_loop_spec)
            key, v = i.lower(), i + "'"
            require(key not in self.locals, e)
            if attr(domain, "range"):
                a = self.expr(domain.f_prefix)
                require(self.use(domain.f_prefix.p_expression_type).dynamic, domain)
                check = f"{a}.first ≤ ↑{v} ∧ (↑{v} : Int) ≤ {a}.last"
            else:
                require(isinstance(domain, lal.Identifier), domain)
                t = self.use(domain.p_referenced_decl())
                require(t.bounds, domain)
                check = t.check(v)
            self.locals[key] = v
            goal = self.condition(e.f_expr, contract=True)
            del self.locals[key]
            return f"(∀ ({v} : Nat) (_hi : {check}), {goal})"
        if isinstance(e, lal.RelationOp):
            builtin(e)
            op = {"=": "=", "/=": "≠", "<": "<", "<=": "≤", ">": ">", ">=": "≥"}.get(e.f_op.text)
            require(op, e)
            left, right = e.f_left, e.f_right
            if bound(left) or bound(right):

                def integer(a):
                    return self.attribute(a) if bound(a) else f"(↑{self.expr(a)} : Int)"

                return f"({integer(left)} {op} {integer(right)})"
            if op in ("=", "≠"):
                self.check_equality(left)
            return f"({self.expr(left)} {op} {self.expr(right)})"
        if isinstance(e, lal.MembershipExpr):
            require(isinstance(e.f_op, lal.OpIn), e)
            x = self.expr(e.f_expr)
            choices = list(e.f_membership_exprs)
            if len(choices) == 1:
                c = choices[0]
                if attr(c, "range"):
                    a = self.expr(c.f_prefix)
                    require(self.use(c.f_prefix.p_expression_type).dynamic, c)
                    return f"({a}.first ≤ ↑{x} ∧ (↑{x} : Int) ≤ {a}.last)"
                if binary(c, ".."):
                    return f"({self.expr(c.f_left)} ≤ {x} ∧ {x} ≤ {self.expr(c.f_right)})"
            require(
                all(
                    isinstance(c, lal.Identifier)
                    and isinstance(c.p_referenced_decl(), lal.EnumLiteralDecl)
                    for c in choices
                ),
                e,
            )
            return "(" + " ∨ ".join(f"{x} = {self.expr(c)}" for c in choices) + ")"
        if binary(e, "and"):
            return conjunction([self.condition(x, contract) for x in split(e, "and")])
        if isinstance(e, lal.CallExpr) and not isinstance(e.f_name, lal.AttributeRef):
            d = e.f_name.p_referenced_decl()
            if isinstance(d, SUBPROGRAM):
                fn = self.resolve(d)
                if fn.logical_equal:
                    return self.call(e)
                if contract:
                    self.unfold.add(fn.name)
        return f"({self.expr(e)} = true)"

    def check_equality(self, e):
        # Ada equality slides unconstrained arrays. Lean structure equality
        # compares both bounds, so only fixed arrays can use it directly.
        d = e.p_expression_type
        if standard(d) == "string":
            raise ValueError(f"unconstrained array equality at {e!r}")
        if not standard(d):
            t = self.use(d)
            require(not t.dynamic and not t.fields, e)

    def invoke(self, fn, args, raw):
        require(fn.result and len(args) == len(fn.params), self.decl)
        lets, actuals = [], []
        for a in args:
            if self.certified(parens(a)):
                self.serial += 1
                v = f"_arg{self.serial}"
                lets.extend(
                    [
                        f"have {v} := {self.call(parens(a), raw=True)};",
                        f"have _p{v} := {v}.property;",
                    ]
                )
                value = v + ".val"
            else:
                value = self.expr(a)
            actuals.append(value)
        call = " ".join([fn.name, *actuals, *(["(by @check)"] * fn.checks)])
        term = "(" + " ".join([*lets, call]) + ")"
        return term + (".val" if fn.post and not raw else "")

    def call(self, e, raw=False):
        args = arguments(e)
        base = e.f_name
        if attr(base, "pos"):
            require(
                standard(base.f_prefix.p_referenced_decl()) == "character" and len(args) == 1, e
            )
            return self.expr(args[0]) + ".val"
        if isinstance(base, (lal.Identifier, lal.DottedName)):
            decl = base.p_referenced_decl()
            if isinstance(decl, SUBPROGRAM):
                return self.invoke(self.resolve(decl), args, raw)
        require(len(args) == 1, e)
        t = self.use(base.p_expression_type)
        require(t.index, e)
        a, index = self.expr(base), parens(args[0])
        if self.certified(index):
            return f"(have _ix := {self.call(index, raw=True)}; have _p := _ix.property; " + (
                f"{a}.get _ix.val (by @check))" if t.dynamic else f"{a} ⟨_ix.val, by @check⟩)"
            )
        i = self.expr(index)
        if t.dynamic:
            return f"({a}.get {i} (by @check))"
        return f"({a} ⟨{i}, by @check⟩)"

    def attribute(self, e):
        require(self.use(e.f_prefix.p_expression_type).dynamic, e)
        return self.expr(e.f_prefix) + "." + spelling(e.f_attribute)

    def result_value(self, value, certified=False):
        if not self.post:
            return value
        if certified:
            return f"(have _r := {value}; have _p := _r.property; ⟨_r.val, by @check⟩)"
        return f"⟨{value}, by @check⟩"

    def expr(self, e, tail=False):
        e = parens(e)
        if isinstance(e, lal.IfExpr):
            require(len(e.f_alternatives) == 0 and e.f_else_expr, e)
            return (
                f"(if _h : {self.condition(e.f_cond_expr)} then {self.expr(e.f_then_expr, tail)}"
                f" else {self.expr(e.f_else_expr, tail)})"
            )
        if isinstance(e, lal.CaseExpr):
            arms = []
            for arm in e.f_cases:
                require(
                    len(arm.f_choices) == 1
                    and isinstance(arm.f_choices[0], lal.Identifier)
                    and isinstance(arm.f_choices[0].p_referenced_decl(), lal.EnumLiteralDecl),
                    arm,
                )
                arms.append(f"| {self.expr(arm.f_choices[0])} => {self.expr(arm.f_expr, tail)}")
            return f"(match {self.expr(e.f_expr)} with\n      " + "\n      ".join(arms) + ")"
        if isinstance(e, lal.DeclExpr):
            lets = []
            for d in e.f_decls:
                t = self.use(constant_type(d))
                key = spelling(d.f_ids[0])
                x = ident(d.f_ids[0]) + "'"
                require(key not in self.locals, d)
                init = parens(d.f_default_expr)
                if self.certified(init):
                    self.certificates.append(x)
                    lets.extend(
                        [
                            f"have {x} := {self.call(init, raw=True)};",
                            f"have _p{x} := {x}.property;",
                        ]
                    )
                    value = x + ".val"
                    if t.bounds:
                        lets.append(f"have _c{x} : {t.check(value)} := by @check;")
                else:
                    initial = self.expr(init)
                    lets.append(f"let {x} : {'Nat' if t.bounds else t.name} := {t.store(initial)};")
                    value = x
                self.objects.add(d)
                self.locals[key] = value
            value = self.expr(e.f_expr, tail)
            for d in e.f_decls:
                del self.locals[spelling(d.f_ids[0])]
                self.objects.remove(d)
            return "(" + "\n        ".join(lets) + "\n        " + value + ")"
        if tail and self.post and self.certified(e):
            return self.result_value(self.call(e, raw=True), True)
        value = self.simple(e)
        return self.result_value(value) if tail else value

    def certified(self, e):
        if isinstance(e, lal.CallExpr) and isinstance(e.f_name, (lal.Identifier, lal.DottedName)):
            d = e.f_name.p_referenced_decl()
            return isinstance(d, SUBPROGRAM) and self.resolve(d).post
        return False

    def simple(self, e):
        if isinstance(e, lal.Identifier):
            d = e.p_referenced_decl()
            require(d, e)
            if isinstance(d, lal.EnumLiteralDecl):
                if standard(d) in ("true", "false"):
                    return standard(d)
                return self.use(e.p_expression_type).name + "." + ident(d.p_defining_name)
            if isinstance(d, SUBPROGRAM):
                return self.invoke(self.resolve(d), [], False)
            if isinstance(d, (lal.ParamSpec, lal.ForLoopVarDecl)) or d in self.objects:
                return self.locals[spelling(e)]
            require(isinstance(d, (lal.NumberDecl, lal.ObjectDecl)), e)
            name = self.use(d)
            if isinstance(d, lal.NumberDecl):
                self.unfold.add(name)
            return name
        if isinstance(e, lal.IntLiteral):
            return str(static(e))
        if isinstance(e, lal.DottedName):
            field = e.f_suffix.p_referenced_decl()
            require(isinstance(field, lal.ComponentDecl), e)
            name = next(ident(x) for x in field.f_ids if spelling(x) == spelling(e.f_suffix))
            t = self.use(named(field.f_component_def.f_type_expr))
            return self.expr(e.f_prefix) + "." + name + (".val" if t.bounds else "")
        if isinstance(e, lal.AttributeRef):
            if attr(e, "result"):
                require(e.f_prefix.p_referenced_decl().p_canonical_part() == self.decl, e)
                return "_result"
            if bound(e):
                return f"(natBound {self.attribute(e)} (by @check))"
            require(attr(e, "length") and self.use(e.f_prefix.p_expression_type).dynamic, e)
            value = self.expr(e.f_prefix) + ".data.length"
            lo, hi = self.use(e.f_prefix.p_expression_type).index
            return STANDARD["natural"].store(value) if hi + 1 - lo > MAX else value
        if isinstance(e, (lal.MembershipExpr, lal.RelationOp)):
            return f"(decide {self.condition(e)})"
        if isinstance(e, lal.BinOp):
            return self.operation(e)
        if isinstance(e, lal.UnOp):
            builtin(e)
            require(spelling(e.f_op) == "not" and self.use(e.p_expression_type) is BOOL, e)
            return f"(!{self.expr(e.f_expr)})"
        if isinstance(e, lal.CallExpr):
            return self.call(e)
        if isinstance(e, lal.BracketAggregate):
            return self.array(e)
        if isinstance(e, lal.Aggregate):
            t = self.use(e.p_expression_type)
            require(t.fields and not e.f_ancestor_expr and len(t.fields) == len(e.f_assocs), e)
            require(all(len(a.f_designators) == 0 for a in e.f_assocs), e)
            return self.record(t, [self.expr(a.f_r_expr) for a in e.f_assocs])
        raise ValueError(f"unsupported expression {e!r}")

    def operation(self, e):
        op = spelling(e.f_op)
        builtin(e)
        if op == "and then":
            *guards, last = split(e, op)
            value = self.expr(last)
            for g in reversed(guards):
                value = f"(if _h : {self.condition(g)} then {value} else false)"
            return value
        if op == "or else":
            return f"(if _h : {self.condition(e.f_left)} then true else {self.expr(e.f_right)})"
        x = self.expr(e.f_left)
        if op in ("/", "mod"):
            divisor = static(e.f_right)
            require(divisor > 0, e)
            return f"({x} {'/' if op == '/' else '%'} {divisor})"
        y = self.expr(e.f_right)
        if op in ("and", "or", "**"):
            t = self.use(e.p_expression_type)
            if t.modular:
                operator = {"and": "&&&", "or": "|||", "**": "^"}[op]
                return f"(({x} : {t.name}) {operator} {y})"
            require(op != "**", e)
            if t.element is BOOL and not t.dynamic:
                return f"({'arrayAnd' if op == 'and' else 'arrayOr'} {x} {y})"
            require(t is BOOL, e)
            return f"({x} {'&&' if op == 'and' else '||'} {y})"
        require(op in ("+", "-", "*"), e)
        fn = {"+": "add", "-": "sub", "*": "mul"}[op]
        return f"({fn} {x} {y} (by @check))"

    @staticmethod
    def record(t, values):
        fields = [
            f"⟨{x}, by @check⟩" if ft.bounds else x
            for ft, x in zip(t.fields.values(), values, strict=True)
        ]
        return "⟨" + ", ".join(fields) + "⟩"

    def array(self, e):
        require(not e.f_ancestor_expr, e)
        t = self.use(e.p_expression_type)
        require(t.index, e)
        if t.dynamic:
            require(len(e.f_assocs) == 1, e)
            a = e.f_assocs[0]
            require(isinstance(a, lal.IteratedAssoc) and not a.f_key_expr, a)
            i, r = loop(a.f_spec)
            require(binary(r, "..") and i.lower() not in self.locals, r)
            lo, hi = self.expr(r.f_left), self.expr(r.f_right)
            v = self.locals[i.lower()] = i + "'"
            value = self.expr(a.f_r_expr)
            del self.locals[i.lower()]
            return f"(Arr.build {lo} {hi} (by @check) (fun {v} _hi => {value}))"
        cases = []
        for a in e.f_assocs:
            require(isinstance(a, lal.AggregateAssoc) and len(a.f_designators) == 1, a)
            key = a.f_designators[0]
            value = self.expr(a.f_r_expr)
            if isinstance(key, lal.OthersDesignator):
                require(a == e.f_assocs[-1], a)
                return "(fun _j => " + "".join(cases) + value + ")"
            index = static(key)
            require(t.index[0] <= index <= t.index[1], a)
            cases.append(f"if _j.val = {index} then {value} else ")
        raise ValueError(f"incomplete aggregate {e!r}")

    def equations(self, e, equations):
        """Recognize a whole result or a conjunction of defining equations."""
        terms = []
        for term in split(e, "and"):
            q = term if isinstance(term, lal.QuantifiedExpr) else None
            if q:
                require(isinstance(q.f_quantifier, lal.QuantifierAll), q)
                term = parens(q.f_expr)
            if binary(term, "="):
                self.check_equality(term.f_left)
                lhs, rhs = term.f_left, term.f_right
            elif isinstance(term, lal.UnOp) and spelling(term.f_op) == "not":
                builtin(term)
                lhs, rhs = term.f_expr, None
            elif (
                isinstance(term, lal.CallExpr)
                and isinstance(term.f_name, lal.Identifier)
                and isinstance(term.f_name.p_referenced_decl(), SUBPROGRAM)
                and self.use(term.f_name.p_referenced_decl()).logical_equal
            ):
                lhs, rhs = arguments(term)
            else:
                return False
            if q:
                i, domain = loop(q.f_loop_spec)
                require(
                    isinstance(lhs, lal.CallExpr)
                    and len(arguments(lhs)) == 1
                    and spelling(arguments(lhs)[0]) == i.lower(),
                    lhs,
                )
                lhs = lhs.f_name
            field = None
            if isinstance(lhs, lal.DottedName):
                decl = lhs.f_suffix.p_referenced_decl()
                require(isinstance(decl, lal.ComponentDecl), lhs)
                field = next(ident(x) for x in decl.f_ids if spelling(x) == spelling(lhs.f_suffix))
                lhs = lhs.f_prefix
            if not attr(lhs, "result"):
                return False
            require(lhs.f_prefix.p_referenced_decl().p_canonical_part() == self.decl, lhs)
            if rhs:
                require(not any(attr(a, "result") for a in rhs.findall(lal.AttributeRef)), rhs)
            terms.append((field, q, rhs))
        for field, q, rhs in terms:
            require(field not in equations, e)
            equations[field] = q, rhs
        return True

    def contract(self, equations):
        t = self.result
        if set(equations) == {None}:
            q, rhs = equations[None]
            if not q and rhs and self.certified(parens(rhs)):
                return self.result_value(self.call(parens(rhs), raw=True), True)
            value = self.equation(t, q, rhs)
        else:
            require(t.fields and equations.keys() == t.fields.keys(), self.decl)
            value = self.record(t, [self.equation(ft, *equations[k]) for k, ft in t.fields.items()])
        return self.result_value(value)

    def equation(self, t, q, rhs):
        if not q:
            return self.expr(rhs) if rhs else "false"
        i, domain = loop(q.f_loop_spec)
        require(t.index and i.lower() not in self.locals, q)
        v = self.locals[i.lower()] = i + "'"
        value = self.expr(rhs) if rhs else "false"
        del self.locals[i.lower()]
        if not t.dynamic:
            require(
                isinstance(domain, lal.Identifier)
                and self.use(domain.p_referenced_decl()).bounds == t.index,
                q,
            )
            return f"(fun _i => let {v} := _i.val; {value})"
        require(attr(domain, "range") and self.post, q)
        a = self.expr(domain.f_prefix)
        # A quantifier alone need not fix the bounds of the result. Prove
        # they follow from the remaining postconditions before tabulating.
        unique = (
            f"∀ _result : {t.name}, {conjunction(self.post)} → "
            f"_result.first = {a}.first ∧ _result.last = {a}.last"
        )
        self.facts.append(f"have _shape : {unique} := by intro _result _post; @bounds;")
        return (
            f"(Arr.build (natBound {a}.first (by @check)) (natBound {a}.last (by @check)) "
            f"(by @check) (fun {v} _hi => {value}))"
        )


def generate(selectors):
    module = Module()
    for d in roots(selectors):
        module.use(d)
    return "\n\n".join([*module.lines, "end Ada\n"])


if __name__ == "__main__":
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("declarations", nargs="+", metavar="FILE:NAME")
    try:
        print(generate(parser.parse_args().declarations), end="")
    except ValueError as error:
        parser.error(str(error))
