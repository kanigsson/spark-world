"""Translate a single Boolean SPARK entry point and its dependencies to Lean."""

import argparse
import os
from pathlib import Path
import subprocess
import sys

import libadalang as lal


class Unsupported(Exception):
    pass


def require(ok, node, reason):
    if not ok:
        pos = node.sloc_range.start
        raise Unsupported(f"{Path(node.unit.filename).name}:{pos.line}:{pos.column}: {reason}")


def check_unit(unit):
    if unit.diagnostics:
        raise Unsupported(f"{unit.filename}: {unit.diagnostics[0]}")


def entry_point(project, selector):
    source, sep, name = selector.rpartition(":")
    if not sep or not name:
        raise Unsupported("expected FILE:NAME")
    path = Path(source).resolve()
    if path not in map(Path, project.source_files()):
        raise Unsupported(f"{source} is not a source of this project")
    unit = project.create_context().get_from_file(str(path))
    check_unit(unit)
    if not isinstance(unit.root, lal.CompilationUnit) or not isinstance(
        unit.root.f_body, lal.LibraryItem
    ):
        raise Unsupported("expected a single library unit")
    package = unit.root.f_body.f_item
    if isinstance(package, lal.PackageDecl):
        items = package.f_public_part.f_decls
    elif isinstance(package, lal.PackageBody):
        items = package.f_decls.f_decls
    else:
        raise Unsupported("expected a library package specification or body")
    matches = [
        item
        for item in items
        if isinstance(item, (lal.SubpDecl, lal.ExprFunction, lal.SubpBody))
        and item.p_defining_name.text.lower() == name.lower()
    ]
    if len(matches) != 1:
        raise Unsupported(f"missing or ambiguous entry point {selector}")
    return matches[0].p_canonical_part()


def check_type(t):
    require(
        isinstance(t, lal.SubtypeIndication)
        and not t.f_constraint
        and t.f_name.p_referenced_decl() == t.p_bool_type,
        t,
        "expected Standard.Boolean",
    )


def parameters(spec):
    result = {}
    if spec.f_subp_params:
        for group in spec.f_subp_params.f_params:
            require(
                isinstance(group.f_mode, (lal.ModeDefault, lal.ModeIn))
                and isinstance(group.f_has_aliased, lal.AliasedAbsent)
                and not group.f_default_expr
                and not group.f_aspects,
                group,
                "expected plain in parameters without defaults",
            )
            check_type(group.f_type_expr)
            for name in group.f_ids:
                require(name.text.isascii(), name, "expected ASCII identifier")
                # Distinguish binders from Lean keywords and qualified globals.
                result[name] = name.text + "'"
    return result


CONTRACT_PRAGMAS = ("pre", "post", "precondition", "postcondition", "contract_cases")


def aspects(decl, lemma=False):
    result = {}
    for item in decl.f_aspects.f_aspect_assocs if decl.f_aspects else ():
        key = item.f_id.text.lower()
        value = item.f_expr
        if key == "global":
            require(isinstance(value, lal.NullLiteral), item, "expected Global => null")
        elif key == "ghost":
            if value is not None:
                # A local constant may hide Standard.True.
                ghost = value.p_referenced_decl() if isinstance(value, lal.Name) else None
                require(
                    ghost is not None
                    and ghost.unit == value.p_standard_unit
                    and ghost.p_defining_name.text.lower() in ("true", "static"),
                    item,
                    "expected Ghost",
                )
        elif lemma and key in ("pre", "post"):
            require(
                value is not None and item.p_resolve_names, item, "contract resolution failed"
            )
        elif key != "spark_mode":
            require(False, item, f"unsupported aspect {item.f_id.text}")
        require(key not in result, item, "duplicate aspect")
        result[key] = value

    # Pragmas may supply additional contracts even when aspects are present.
    for key in (*CONTRACT_PRAGMAS, "import"):
        pragma = decl.p_get_pragma(key)
        require(not pragma, pragma, f"unsupported pragma {key}")
    if isinstance(decl, lal.SubpBody):
        for item in decl.f_decls.f_decls:
            if isinstance(item, lal.PragmaNode):
                require(
                    item.f_id.text.lower() not in CONTRACT_PRAGMAS,
                    item,
                    "unsupported body contract pragma",
                )
    if lemma:
        for key in ("ghost", "global", "post"):
            require(key in result, decl, f"lemma requires {key.capitalize()}")
    return result


# In proposition contexts keep ordinary connectives and equality visible to Lean.
OPS = {
    lal.OpAnd: ("&&", "∧"),
    lal.OpAndThen: ("&&", "∧"),
    lal.OpOr: ("||", "∨"),
    lal.OpOrElse: ("||", "∨"),
    lal.OpXor: ("!=", "≠"),
    lal.OpEq: ("==", "="),
    lal.OpNeq: ("!=", "≠"),
}


class Translation:
    def __init__(self):
        self.active = []
        self.names = {}
        self.definitions = {}
        self.sources = set()

    def visit(self, decl):
        if decl in self.names:
            return self.names[decl]
        self.active.append(decl)
        try:
            require(decl not in self.active[:-1], decl, "recursive dependency")
            name = "Ada." + decl.p_fully_qualified_name
            require(
                name.isascii() and all(p.isidentifier() for p in name.split(".")),
                decl,
                "expected ASCII identifiers",
            )
            definition = self.definition(decl, name)
            require(name not in self.definitions, decl, f"overloaded name {name}")
            self.definitions[name] = definition
            self.names[decl] = name
        except (lal.PropertyError, lal.PreconditionFailure) as error:
            require(False, decl, f"Libadalang resolution failed ({error})")
        self.active.pop()
        return name

    def check_part(self, decl):
        check_unit(decl.unit)
        package = decl.p_parent_basic_decl
        require(
            isinstance(package, (lal.PackageDecl, lal.PackageBody))
            and package.p_is_compilation_unit_root
            and not decl.p_generic_instantiations,
            decl,
            "expected a direct library package declaration",
        )
        require(decl.p_has_spark_mode_on, decl, "SPARK_Mode On required")
        if isinstance(decl, (lal.ExprFunction, lal.ObjectDecl)):
            require(decl.p_resolve_names, decl, "name resolution failed")
        self.sources.add(Path(decl.unit.filename).name)

    def definition(self, decl, name):
        self.check_part(decl)
        if isinstance(decl, lal.ObjectDecl):
            require(
                isinstance(decl.f_has_constant, lal.ConstantPresent)
                and isinstance(decl.f_has_aliased, lal.AliasedAbsent)
                and len(decl.f_ids) == 1
                and decl.f_default_expr
                and not decl.f_renaming_clause,
                decl,
                "expected a Boolean constant",
            )
            aspects(decl)
            check_type(decl.f_type_expr)
            return f"def {name} : Bool :=\n  {self.expr(decl.f_default_expr, {})}"

        spec = decl.f_subp_spec
        lemma = isinstance(spec.f_subp_kind, lal.SubpKindProcedure)
        require(not lemma or len(self.active) == 1, decl, "procedure dependency")
        contract = aspects(decl, lemma)
        env = parameters(spec)
        body = decl.p_next_part_for_decl() if isinstance(decl, lal.SubpDecl) else decl
        if lemma and body:
            require(
                isinstance(body, (lal.SubpDecl, lal.SubpBody, lal.NullSubpDecl)),
                body,
                "unsupported procedure completion",
            )
        if body and body != decl:
            self.check_part(body)
            aspects(body)

        if lemma:
            prefix = f"∀ ({' '.join(env.values())} : Bool), " if env else ""
            if "pre" in contract:
                prefix += self.expr(contract["pre"], env, prop=True) + " → "
            post = self.expr(contract["post"], env, prop=True)
            return f"def {name} : Prop :=\n  {prefix}{post}"

        check_type(spec.f_subp_returns)
        require(isinstance(body, lal.ExprFunction), decl, "expected an expression function")
        if body != decl:
            check_type(body.f_subp_spec.f_subp_returns)
            env = parameters(body.f_subp_spec)
        args = f" ({' '.join(env.values())} : Bool)" if env else ""
        return f"def {name}{args} : Bool :=\n  {self.expr(body.f_expr, env)}"

    def expr(self, e, env, prop=False):
        require(e.p_expression_type == e.p_bool_type, e, "expected Boolean expression")
        if isinstance(e, lal.ParenExpr):
            return self.expr(e.f_expr, env, prop)
        if isinstance(e, (lal.UnOp, lal.BinOp)):
            op = e.f_op
            # Built-in Boolean operators have no explicit declaration in LAL.
            require(op.p_referenced_decl() is None, op, "overloaded operator")
            if isinstance(op, lal.OpNot):
                return f"({'¬ ' if prop else '!'}{self.expr(e.f_expr, env, prop)})"
            require(type(op) in OPS, op, f"unsupported operator {op.text}")
            symbol = OPS[type(op)][prop]
            logical = symbol in ("∧", "∨")
            left = self.expr(e.f_left, env, logical)
            right = self.expr(e.f_right, env, logical)
            return f"({left} {symbol} {right})"
        if isinstance(e, lal.IfExpr):
            tail = (
                self.expr(e.f_else_expr, env, prop)
                if e.f_else_expr
                else ("True" if prop else "true")
            )
            for arm in reversed([e, *e.f_alternatives]):
                test = self.expr(arm.f_cond_expr, env)
                value = self.expr(arm.f_then_expr, env, prop)
                tail = f"(if {test} then {value} else {tail})"
            return tail

        value = self.reference(e, env)
        if not prop:
            return value
        return value.capitalize() if value in ("true", "false") else f"({value} = true)"

    def reference(self, e, env):
        args = []
        ref = e
        if isinstance(e, lal.CallExpr):
            ref = e.f_name
            require(isinstance(e.f_suffix, lal.AssocList), e, "expected argument list")
            for a in e.f_suffix:
                require(
                    isinstance(a, lal.ParamAssoc) and not a.f_designator,
                    a,
                    "expected positional argument",
                )
                args.append(self.expr(a.f_r_expr, env))
        require(
            isinstance(ref, (lal.Identifier, lal.DottedName)),
            ref,
            f"unsupported expression {ref.kind_name}",
        )
        d = ref.p_referenced_decl()
        require(d is not None, ref, f"unresolved name {ref.text}")
        if isinstance(d, lal.EnumLiteralDecl) and d.unit == e.p_standard_unit:
            return d.p_defining_name.text.lower()
        if isinstance(d, lal.ParamSpec):
            formal = ref.p_referenced_defining_name()
            require(formal in env, ref, "unexpected formal")
            value = env[formal]
        elif isinstance(d, (lal.ExprFunction, lal.SubpDecl, lal.ObjectDecl, lal.SubpBody)):
            value = self.visit(d.p_canonical_part())
            if args:
                value = f"({value} {' '.join(args)})"
        else:
            require(False, ref, f"unsupported reference {ref.text}")
        return value


def translate(project_file, selector):
    project = lal.GPRProject(project_file)
    root = entry_point(project, selector)
    module = Translation()
    try:
        module.visit(root)
    except Unsupported as error:
        chain = " -> ".join(d.p_defining_name.text for d in module.active)
        raise Unsupported(f"{chain}\n{error}") from error

    # LAL's SPARK_Mode flag alone cannot establish SPARK legality.
    check = subprocess.run(
        [
            os.environ.get("GNATPROVE", "gnatprove"),
            "-P",
            project_file,
            "--mode=check_all",
            "-q",
            "-u",
            *sorted(module.sources),
        ],
        stdout=sys.stderr,
    )
    if check.returncode:
        raise Unsupported("GNATprove SPARK legality check failed")
    return "\n\n".join(module.definitions.values())


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("-P", required=True, metavar="PROJECT")
    parser.add_argument("entry", metavar="FILE:NAME")
    args = parser.parse_args()
    try:
        print(translate(args.P, args.entry))
    except (
        Unsupported,
        OSError,
        lal.ProjectError,
        lal.PropertyError,
        lal.PreconditionFailure,
    ) as error:
        parser.exit(1, f"translation failed: {error}\n")


if __name__ == "__main__":
    main()
