"""Symbolically execute the restricted Store bodies with Libadalang.

Each path has a concrete selector and, for an active log, concrete log key.
Consequently control flow and addresses are static even when values are symbolic.
"""

from functools import cache

import libadalang as lal

from aig import bits


def require(condition, node):
    if not condition:
        raise ValueError(f"unsupported Store construct at {node.sloc_range.start}: {node.text}")


def parse(source):
    unit = lal.AnalysisContext().get_from_buffer("store.adb", source.encode())
    if unit.diagnostics:
        raise ValueError(str(unit.diagnostics))
    body = unit.root.f_body.f_item
    require(
        isinstance(body, lal.PackageBody)
        and body.f_package_name.text.lower() == "store"
        and not body.f_stmts,
        body,
    )
    procs = {}
    for decl in body.f_decls.f_decls:
        if isinstance(decl, lal.SubpDecl):
            continue
        require(isinstance(decl, lal.SubpBody), decl)
        spec = decl.f_subp_spec
        name = spec.f_subp_name.text.lower()
        params = [
            (p.f_ids.text.lower(), p.f_type_expr.text.lower()) for p in spec.findall(lal.ParamSpec)
        ]
        require(
            name not in procs
            and spec.f_subp_kind.text.lower() == "procedure"
            and params
            == {"put": [("k", "key"), ("v", "value")], "commit": [("target", "map")]}.get(name, [])
            and not len(decl.f_stmts.f_exceptions)
            and not decl.f_stmts.f_finally_part,
            decl,
        )
        procs[name] = decl
    return procs


def execute(procs, machine, disk, operation):
    memory = list(disk)
    actions = []

    def integer(word, node):
        require(isinstance(word, tuple) and all(x in (0, 1) for x in word), node)
        return sum(x << i for i, x in enumerate(word))

    def arguments(call):
        require(all(not a.f_designator for a in call.f_suffix), call)
        return [a.f_r_expr for a in call.f_suffix]

    def expr(node, env):
        if isinstance(node, lal.IntLiteral):
            number = int(node.text)
            return bits(number, max(3, number.bit_length()))
        if isinstance(node, lal.Identifier):
            name = node.text.lower()
            if name == "view":
                return machine.decode(memory)
            if name in env:
                return env[name]
        if isinstance(node, lal.BinOp) and node.f_op.text == "+":
            return bits(
                integer(expr(node.f_left, env), node) + integer(expr(node.f_right, env), node)
            )
        if isinstance(node, lal.CallExpr):
            name = node.f_name.text.lower()
            args = [expr(a, env) for a in arguments(node)]
            if name == "updated" and len(args) == 3:
                return machine.update(*args)
            array = memory if name == "device.d" else env.get(name)
            require(isinstance(array, list) and len(args) == 1, node)
            i = integer(args[0], node)
            require(1 <= i <= len(array), node)
            return array[i - 1]
        require(False, node)

    def statements(stmts, env, stack):
        for stmt in stmts:
            if isinstance(stmt, lal.NullStmt):
                continue
            if isinstance(stmt, lal.IfStmt):
                cond = stmt.f_cond_expr
                require(
                    isinstance(cond, lal.RelationOp)
                    and cond.f_op.text == "="
                    and not len(stmt.f_alternatives),
                    stmt,
                )
                if integer(expr(cond.f_left, env), cond) == integer(expr(cond.f_right, env), cond):
                    statements(stmt.f_then_stmts, env, stack)
                elif stmt.f_else_part:
                    statements(stmt.f_else_part.f_stmts, env, stack)
                continue
            require(isinstance(stmt, lal.CallStmt), stmt)
            call = stmt.f_call
            name = call.text.lower()
            line = stmt.sloc_range.start.line
            if name in procs:
                require(name not in stack and name not in ("put", "commit"), stmt)
                invoke(name, stack)
            elif isinstance(call, lal.CallExpr) and call.f_name.text.lower() == "commit":
                require("commit" not in stack, stmt)
                (target,) = arguments(call)
                invoke("commit", stack, expr(target, env))
            elif name == "device.flush":
                actions.append((0, None, line))
            else:
                require(
                    isinstance(call, lal.CallExpr) and call.f_name.text.lower() == "device.write",
                    stmt,
                )
                addr, val = (expr(a, env) for a in arguments(call))
                i = integer(addr, call)
                require(1 <= i <= len(memory) and isinstance(val, tuple) and len(val) == 3, stmt)
                memory[i - 1] = val
                actions.append((i, val, line))

    def invoke(name, stack, target=None):
        body = procs[name]
        env = {"k": machine.key, "v": machine.value} if name == "put" else {}
        if name == "commit":
            require(isinstance(target, list) and len(target) == 3, body)
            env["target"] = target
        for decl in body.f_decls.f_decls:
            require(
                isinstance(decl, lal.ObjectDecl)
                and decl.f_has_constant
                and decl.f_type_expr.text.lower() == "map"
                and len(decl.f_ids) == 1,
                decl,
            )
            env[decl.f_ids.text.lower()] = expr(decl.f_default_expr, env)
        statements(body.f_stmts.f_stmts, env, stack + [name])

    invoke(operation, [], machine.snapshot)
    return actions


def recovery(path, c):
    """Lift Recovery.Valid and Decode over symbolic disk words."""
    unit = lal.AnalysisContext().get_from_file(str(path))
    if unit.diagnostics:
        raise ValueError(str(unit.diagnostics))
    functions = {
        f.f_subp_spec.f_subp_name.text.lower(): f.f_expr
        for f in unit.root.findall(lal.ExprFunction)
    }

    def evaluate(node, disk):
        def sub(child):
            return evaluate(child, disk)

        if isinstance(node, lal.ParenExpr):
            return sub(node.f_expr)
        if isinstance(node, lal.IntLiteral):
            return bits(int(node.text))
        if isinstance(node, lal.CallExpr):
            (arg,) = node.f_suffix
            require(
                node.f_name.text.lower() == "d"
                and not arg.f_designator
                and isinstance(arg.f_r_expr, lal.IntLiteral),
                node,
            )
            index = int(arg.f_r_expr.text)
            require(1 <= index <= len(disk), node)
            return disk[index - 1]
        if isinstance(node, lal.Aggregate):
            require(
                not node.f_ancestor_expr
                and len(node.f_assocs) == 3
                and all(not len(a.f_designators) for a in node.f_assocs),
                node,
            )
            return [sub(a.f_r_expr) for a in node.f_assocs]
        if isinstance(node, lal.IfExpr):
            require(not len(node.f_alternatives), node)
            test, yes = sub(node.f_cond_expr), sub(node.f_then_expr)
            no = sub(node.f_else_expr) if node.f_else_expr else 1
            if isinstance(yes, list):
                return [c.select(test, a, b) for a, b in zip(yes, no, strict=True)]
            if isinstance(yes, tuple):
                return c.select(test, yes, no)
            return c.mux(test, yes, no)
        if isinstance(node, lal.MembershipExpr):
            require(
                node.f_op.text.lower() == "in" and node.f_membership_exprs.text.lower() == "key",
                node,
            )
            word = sub(node.f_expr)
            return c.both(word[2] ^ 1, c.either(*word[:2]))
        if isinstance(node, lal.BinOp):
            op = node.f_op.text.lower()
            if op == "=":
                return c.eq(sub(node.f_left), sub(node.f_right))
            if op == "and":
                return c.both(sub(node.f_left), sub(node.f_right))
            if op == "<=" and isinstance(node.f_right, lal.IntLiteral):
                word, limit = sub(node.f_left), int(node.f_right.text)
                require(0 <= limit <= 7, node)
                result = 0
                for i in range(limit + 1):
                    result = c.either(result, c.eq(word, bits(i)))
                return result
        require(False, node)

    # Many cuts share a durable image. Keep the cache local to this
    # circuit because literals are identifiers in one AIG.
    @cache
    def apply(name, words):
        return evaluate(functions[name], words)

    return (lambda disk: apply("valid", tuple(disk)), lambda disk: apply("decode", tuple(disk)))
