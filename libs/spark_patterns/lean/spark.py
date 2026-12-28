"""Read the supported SPARK declarations with Libadalang."""

from dataclasses import dataclass
from pathlib import Path
import re

try:
    import libadalang as lal
except (ImportError, OSError) as exc:
    raise SystemExit(f"Set LEAN_PYTHON to a Python with Libadalang ({exc})") from exc


MAX = 2**31 - 1
SUBPROGRAM = (lal.ExprFunction, lal.SubpDecl, lal.SubpBody)


def require(ok, where):
    if not ok:
        raise ValueError(f"unsupported Ada at {where!r}")


def spelling(node):
    return " ".join(t.text.lower() for t in node.tokens if not t.is_trivia)


def ident(node):
    name = node.text
    require(re.fullmatch("[A-Za-z][A-Za-z0-9_]*", name), node)
    return name


def parens(node):
    while isinstance(node, lal.ParenExpr):
        node = node.f_expr
    return node


def standard(decl):
    if decl and Path(decl.unit.filename).name == "__standard":
        return decl.p_defining_name.text.lower()
    return None


def builtin(e):
    op = e.f_op.p_referenced_decl()
    require(op is None or isinstance(op, lal.SyntheticSubpDecl), e)


def binary(e, op):
    if isinstance(e, lal.BinOp) and spelling(e.f_op) == op:
        builtin(e)
        return True
    return False


def split(e, op):
    e = parens(e)
    if binary(e, op):
        return split(e.f_left, op) + split(e.f_right, op)
    return [e]


def arguments(e):
    require(
        isinstance(e.f_suffix, lal.AssocList) and all(not p.f_designator for p in e.f_suffix), e
    )
    return [p.f_r_expr for p in e.f_suffix]


def static(e):
    """Evaluate only checked, nonnegative static bounds and divisors."""
    e = parens(e)
    if isinstance(e, lal.IntLiteral):
        require(e.text.isdecimal(), e)
        value = int(e.text)
    elif isinstance(e, lal.Identifier):
        d = e.p_referenced_decl()
        require(isinstance(d, lal.NumberDecl), e)
        value = static(d.f_expr)
    elif isinstance(e, lal.AttributeRef):
        require(
            standard(e.f_prefix.p_referenced_decl()) == "natural"
            and spelling(e.f_attribute) == "last"
            and e.token_end == e.f_attribute.token_end,
            e,
        )
        value = MAX
    else:
        require(isinstance(e, lal.BinOp), e)
        builtin(e)
        x, y = static(e.f_left), static(e.f_right)
        op = spelling(e.f_op)
        require(op in ("+", "-", "*", "/") and (op != "/" or y > 0), e)
        value = {"+": lambda: x + y, "-": lambda: x - y, "*": lambda: x * y, "/": lambda: x // y}[
            op
        ]()
    require(0 <= value <= MAX, e)
    return value


def loop(spec):
    require(
        isinstance(spec.f_loop_type, lal.IterTypeIn)
        and isinstance(spec.f_has_reverse, lal.ReverseAbsent)
        and not spec.f_iter_filter,
        spec,
    )
    return ident(spec.f_var_decl), spec.f_iter_expr


def aspects(parts):
    """Collect all contracts, including those on separate completions."""
    result = {"pre": [], "post": []}
    for part in parts:
        if part.f_aspects:
            for a in part.f_aspects.f_aspect_assocs:
                key, e = spelling(a.f_id), a.f_expr
                if key in ("pre", "post"):
                    if isinstance(e, lal.Aggregate):
                        require(len(e.f_assocs) == 1 and not e.f_ancestor_expr, e)
                        assoc = e.f_assocs[0]
                        require(spelling(assoc.f_designators) == "static", assoc)
                        e = assoc.f_r_expr
                    result[key].append(parens(e))
                else:
                    require(key not in result, a)
                    if key == "annotate":
                        require(spelling(e) == "( gnatprove , logical_equal )", a)
                    elif key == "ghost":
                        require(not e or spelling(e) in ("true", "static"), a)
                    else:
                        require(key in ("inline", "subprogram_variant"), a)
                    result[key] = e
        if isinstance(part, lal.SubpBody):
            # Body-local contract pragmas are outside the specification subset.
            for item in part.f_decls.f_decls:
                if isinstance(item, lal.PragmaNode):
                    require(
                        spelling(item.f_id)
                        not in ("precondition", "postcondition", "contract_cases"),
                        item,
                    )
        p = part.next_sibling
        while isinstance(p, lal.PragmaNode):
            key = spelling(p.f_id)
            if key in ("precondition", "postcondition"):
                require(len(p.f_args) == 1, p)
                arg = p.f_args[0]
                require(not arg.f_name or spelling(arg.f_name) == "static", p)
                result["pre" if key == "precondition" else "post"].append(parens(arg.f_expr))
            else:
                require(key == "annotate", p)
            p = p.next_sibling
    return result


def parts_of(decl):
    if isinstance(decl, lal.SubpDecl):
        body = decl.p_next_part_for_decl()
        if body:
            require(
                isinstance(body, (lal.SubpBody, lal.ExprFunction))
                and spelling(body.f_subp_spec) == spelling(decl.f_subp_spec),
                body,
            )
            return [decl, body]
    return [decl]


def roots(selectors):
    """Each selector names one package-level declaration in a source file."""
    files = []
    for selector in selectors:
        path, sep, name = selector.rpartition(":")
        require(sep and name, selector)
        files.append((Path(path).resolve(), name.lower()))
    paths = {str(p) for folder in {f.parent for f, _ in files} for p in folder.glob("*.ad?")}
    ctx = lal.AnalysisContext(unit_provider=lal.UnitProvider.auto(sorted(paths)))
    for path, name in files:
        unit = ctx.get_from_file(str(path))
        require(not unit.diagnostics, unit.diagnostics)
        pkg = unit.root.f_body.f_item
        if isinstance(pkg, lal.PackageDecl):
            nodes = pkg.f_public_part.f_decls
        else:
            require(isinstance(pkg, lal.PackageBody), pkg)
            nodes = pkg.f_decls.f_decls
        matches = {
            n.p_canonical_part()
            for n in nodes
            if isinstance(n, lal.BasicDecl)
            and n.p_defining_name
            and n.p_defining_name.text.lower() == name
        }
        require(len(matches) == 1, f"missing or ambiguous {path}:{name}")
        yield matches.pop()


@dataclass
class Type:
    name: str
    bounds: tuple | None = None
    fields: dict | None = None
    index: tuple | None = None
    element: "Type | None" = None
    dynamic: bool = False
    modular: bool = False

    def check(self, x):
        lo, hi = self.bounds
        return f"({lo} ≤ {x} ∧ {x} ≤ {hi})"

    def store(self, value):
        if self.bounds:
            lo, hi = self.bounds
            return f"(checked {lo} {hi} {value} (by @check))"
        return value


BOOL = Type("Bool")
BYTE = Type("Byte")
STANDARD = {
    "boolean": BOOL,
    "character": BYTE,
    "natural": Type("Nat", (0, MAX)),
    "positive": Type("Nat", (1, MAX)),
    "string": Type("Ada.Text", index=(1, MAX), element=BYTE, dynamic=True),
}


def named(node):
    require(
        isinstance(node, lal.SubtypeIndication)
        and not node.f_constraint
        and isinstance(node.f_has_not_null, lal.NotNullAbsent),
        node,
    )
    return node.f_name.p_referenced_decl()


def type_decl(d, name, lookup):
    t = Type(name)
    require(not d.p_get_pragma("Predicate"), d)
    if isinstance(d, lal.SubtypeDecl):
        sub = d.f_subtype
        require(not d.f_aspects and isinstance(sub.f_constraint, lal.RangeConstraint), d)
        base = lookup(sub.f_name.p_referenced_decl())
        r = sub.f_constraint.f_range.f_range
        require(base.bounds and binary(r, ".."), d)
        lo, hi = static(r.f_left), static(r.f_right)
        require(base.bounds[0] <= lo <= hi <= base.bounds[1], d)
        t.bounds = lo, hi
        return t, f"abbrev {name} := {{v : Nat // {t.check('v')}}}"
    require(isinstance(d, lal.ConcreteTypeDecl) and not d.f_discriminants, d)
    body = d.f_type_def
    if isinstance(body, lal.ModIntTypeDef):
        modulus = static(body.f_expr)
        bits = modulus.bit_length() - 1
        require(bits > 0 and 2**bits == modulus, d)
        require(not d.f_aspects or spelling(d.f_aspects) == f"with size => {bits}", d)
        t.modular = True
        return t, f"abbrev {name} := BitVec {bits}"
    if isinstance(body, lal.ArrayTypeDef):
        require(not d.f_aspects or spelling(d.f_aspects) == "with pack", d)
        indices = body.f_indices
        t.dynamic = isinstance(indices, lal.UnconstrainedArrayIndices)
        if t.dynamic:
            require(len(indices.f_types) == 1 and not indices.f_types[0].f_lower_bound, d)
            idx = indices.f_types[0].f_subtype_name.p_referenced_decl()
        else:
            require(len(indices.f_list) == 1, d)
            idx = named(indices.f_list[0])
        t.index = lookup(idx).bounds
        t.element = lookup(named(body.f_component_type.f_type_expr))
        require(t.index and not t.element.bounds and not t.element.dynamic, d)
        lo, hi = t.index
        if t.dynamic:
            return t, f"abbrev {name} := Arr {lo} {hi} {t.element.name}"
        require(lo == 0, d)
        return t, f"abbrev {name} := Fin {hi+1} → {t.element.name}"
    require(not d.f_aspects, d)
    if isinstance(body, lal.EnumTypeDef):
        cases = " | ".join(ident(c.p_defining_name) for c in body.f_enum_literals)
        return t, f"inductive {name} where\n  | {cases}\n  deriving DecidableEq"
    require(
        isinstance(body, lal.RecordTypeDef)
        and isinstance(body.f_has_tagged, lal.TaggedAbsent)
        and isinstance(body.f_has_limited, lal.LimitedAbsent),
        d,
    )
    components = body.f_record_def.f_components
    require(not components.f_variant_part, d)
    t.fields = {}
    lines = [f"structure {name} where"]
    for field in components.f_components:
        require(
            isinstance(field, lal.ComponentDecl)
            and not field.f_default_expr
            and not field.f_aspects,
            field,
        )
        ft = lookup(named(field.f_component_def.f_type_expr))
        for x in field.f_ids:
            t.fields[ident(x)] = ft
            ty = f"{{v : Nat // {ft.check('v')}}}" if ft.bounds else ft.name
            lines.append(f"  {x.text} : {ty}")
    return t, "\n".join(lines)
