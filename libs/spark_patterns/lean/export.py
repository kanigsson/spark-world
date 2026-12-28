"""Export a closed set of SPARK equations, never the imperative bodies.

The interface below specifies the supported representation and contracts.
Changes outside the expression subset require explicit review. Run directly
to inspect the generated Lean file.
"""

from dataclasses import dataclass
from pathlib import Path
import re

try:
    import libadalang as lal
except (ImportError, OSError) as exc:
    raise SystemExit(f"Set LEAN_PYTHON to a Python with Libadalang ({exc})") from exc

SRC = Path(__file__).resolve().parents[1] / "src"

# These declarations are represented in Ada.lean. Check positional layouts,
# index origins, equality predicates and the constants used by the equations.
LAYOUT = """
type Kind is (Letter, Open, Bar, Close);
type Multiplier is (Once, Maybe, Star, Plus);
type Symbol is record Op : Kind; Repeat : Multiplier; Bytes : Byte_Set; end record;
type Symbols is array (Positive range <>) of Symbol;
Width : constant := 64;
subtype Bit is Natural range 0 .. Width - 1;
subtype Chunk is Natural range 0 .. Natural'Last / Width;
type Mask is array (Bit) of Boolean with Pack;
Zero : constant Mask := [others => False];
Initial_Mask : constant Mask := [0 => True, others => False];
type Frontier is array (Chunk range <>) of Mask;
type Effect is record Nullable : Boolean; First : Mask; Marked_Last : Boolean; Targets : Mask; end record;
type Fragment is record Value : Effect; Through : Natural; end record;
function Identical (X, Y : Mask) return Boolean is (X = Y) with Annotate => (GNATprove, Logical_Equal), Inline;
function Fits (Code : Symbols; A : Frontier) return Boolean is (Code'First = 1 and A'First = 0 and A'Last = Code'Length / Width) with Inline;
function Same (X, Y : Fragment) return Boolean is (X.Through = Y.Through and X.Value.Nullable = Y.Value.Nullable and X.Value.Marked_Last = Y.Value.Marked_Last and Identical (X.Value.First, Y.Value.First) and Identical (X.Value.Targets, Y.Value.Targets)) with Ghost => Static, Annotate => (GNATprove, Logical_Equal);
"""

# Signature, precondition, and result constraints. Symbols and Frontier carry
# the First and Fits constraints in their types. The remaining scalar and
# indexing obligations become explicit proof parameters at every call.
FIRST = "Code'First = 1"
FITS = "Fits (Code, A)"
CHUNK = FITS + " and then B in A'Range"
CURSOR = FITS + " and B in A'Range and Offset <= Code'Length"
INTERFACE = [
    ("Epsilon return Effect", ""),
    ("None return Effect", ""),
    ("Choose (X, Y : Effect) return Effect", ""),
    ("Join (X, Y : Effect) return Effect", ""),
    ("Multiply (X : Effect; Q : Multiplier) return Effect", ""),
    ("Eligible (E : Effect; Start : Boolean) return Mask", ""),
    ("Final (E : Effect; Start : Boolean) return Boolean", ""),
    ("Intersect (X, Y : Mask) return Mask", ""),
    ("Test (Code : Symbols; C : Character; B : Chunk; J : Bit) return Boolean", ""),
    ("Letters (Code : Symbols; C : Character; B : Chunk) return Mask", ""),
    ("Leaf (I : Positive; A : Frontier; B : Chunk) return Effect", "I / Width in A'Range"),
    (
        "Denotation (Code : Symbols; A : Frontier; B : Chunk; Offset : Natural; Sum, Term : Effect) return Fragment",
        CURSOR,
    ),
    ("Group (Code : Symbols; A : Frontier; B : Chunk; Offset : Natural) return Fragment", CURSOR),
    ("Project (Code : Symbols; A : Frontier; B : Chunk) return Effect", CHUNK),
    ("Start (Code : Symbols) return Frontier", FIRST),
    ("Delta_Word (Code : Symbols; A : Frontier; C : Character; B : Chunk) return Mask", CHUNK),
    ("Move (Code : Symbols; A : Frontier; C : Character) return Frontier", FITS),
    (
        "Reached (Code : Symbols; Text : String; N : Natural) return Frontier",
        FIRST + " and N <= Text'Length",
    ),
    ("Accepting (Code : Symbols; A : Frontier) return Boolean", FITS),
    ("Language (Code : Symbols; Text : String) return Boolean", FIRST),
]
ENUMS = "Letter Open Bar Close Once Maybe Star Plus".split()
TYPES = {
    "String": "Ada.Text",
    "Character": "Byte",
    "Boolean": "Bool",
    "Chunk": "Nat",
    "Bit": "Nat",
    "Natural": "Nat",
    "Positive": "Nat",
    "Frontier": "Frontier (Code.data.length / 64)",
    "Fragment": "Fragment Offset Code.data.length",
}
BOUNDS = {
    "Bit": "{x} < 64",
    "Positive": "1 ≤ {x} ∧ {x} ≤ maxInt",
    "Chunk": "{x} ≤ maxInt / 64",
    "Offset": "Offset ≤ Code.data.length",
    "N": "N ≤ Text.data.length",
}


def require(ok, where):
    if not ok:
        raise ValueError(f"unsupported Ada at {where}")


def tokens(node):
    return [t.text for t in node.tokens if not t.is_trivia]


def spelling(node):
    return " ".join(tokens(node))


def schema(text):
    return re.findall(r"\w+|:=|=>|\.\.|<>|<=|\S", text)


def check(node, expected):
    # Preserve token boundaries. This is a schema check, not a parser.
    actual = tokens(node) if node else []
    require(actual == schema(expected), f"{node!r}, expected {expected!r}, got {' '.join(actual)}")


def typ(node):
    return node.p_expression_type.p_defining_name.text


def parens(node):
    while isinstance(node, lal.ParenExpr):
        node = node.f_expr
    return node


def declarations(ctx, path):
    unit = ctx.get_from_file(str(path))
    require(not unit.diagnostics, unit.diagnostics)
    pkg = unit.root.f_body.f_item
    if isinstance(pkg, lal.PackageDecl):
        return list(pkg.f_public_part.f_decls)
    return list(pkg.f_decls.f_decls)


def check_pragmas(part, post=False):
    # A pragma can add a contract even when the aspect list is empty.
    p = part.next_sibling
    if post:
        require(isinstance(p, lal.PragmaNode) and p.f_id.text == "Postcondition", part)
        p = p.next_sibling
    while isinstance(p, lal.PragmaNode):
        require(p.f_id.text == "Annotate", p)
        p = p.next_sibling


@dataclass
class Function:
    parts: list
    aspects: dict
    header: str
    checks: int


def check_standard(node):
    # A local subtype with the same spelling could introduce range checks.
    for ident in node.findall(lal.Identifier):
        if ident.text in ("Natural", "Positive", "Boolean", "String", "Character", "True", "False"):
            decl = ident.p_referenced_decl()
            require(decl and Path(decl.unit.filename).name == "__standard", ident)


def interface(nodes):
    layouts = [tokens(n) for n in nodes]
    for line in LAYOUT.strip().splitlines():
        expected = schema(line)
        require(layouts.count(expected) == 1, line)
        check_standard(nodes[layouts.index(expected)])
        if line.startswith("function"):
            check_pragmas(nodes[layouts.index(expected)])
    funcs = {}
    for sig, pre in INTERFACE:
        name = sig.split()[0]
        parts = [
            n
            for n in nodes
            if isinstance(n, (lal.ExprFunction, lal.SubpDecl, lal.SubpBody))
            and n.f_subp_spec.f_subp_name.text == name
        ]
        require(1 <= len(parts) <= 2, name)
        result = parts[0].f_subp_spec.f_subp_returns.text
        imperative = isinstance(parts[-1], lal.SubpBody)
        separate_post = imperative and result in ("Frontier", "Fragment")
        aspects = {}
        for part in parts:
            check(part.f_subp_spec, "function " + sig)
            check_standard(part.f_subp_spec)
            check_pragmas(part, separate_post and part == parts[0])
            if part.f_aspects:
                for assoc in part.f_aspects.f_aspect_assocs:
                    key = assoc.f_id.text
                    require(
                        key in ("Pre", "Post", "Ghost", "Inline", "Subprogram_Variant")
                        and key not in aspects,
                        assoc,
                    )
                    aspects[key] = assoc.f_expr
        check(aspects.get("Pre"), pre)
        spec = parts[0].f_subp_spec
        params = [
            (x.text, p.f_type_expr.text) for p in spec.findall(lal.ParamSpec) for x in p.f_ids
        ]
        if result == "Frontier":
            check(aspects.get("Post"), f"Fits (Code, {name}'Result)")
        elif result == "Fragment":
            check(aspects.get("Post"), f"{name}'Result.Through in Offset .. Code'Length")
        elif not imperative:
            check(aspects.get("Post"), "")
        require(imperative or isinstance(parts[-1], lal.ExprFunction), name)
        checks = []
        args = []
        standalone_row = "Code" not in dict(params) and "Frontier" in dict(params).values()
        if standalone_row:
            args.append("{last : Nat}")
        for x, t in params:
            ty = "Frontier last" if standalone_row and t == "Frontier" else TYPES.get(t, t)
            args.append(f"({x} : {ty})")
            if t in ("Positive", "Natural", "Chunk", "Bit"):
                bound = BOUNDS[x if t == "Natural" else t].format(x=x)
                if t == "Chunk" and pre in (CURSOR, CHUNK):
                    bound = f"{x} ≤ Code.data.length / 64"
                checks.append(bound)
        if pre == "I / Width in A'Range":
            checks.extend(["last ≤ maxInt / 64", "I / 64 ≤ last"])
        for i, bound in enumerate(checks):
            args.append(f"(_h{i} : {bound})")
        header = f"def {name} {' '.join(args)} : {TYPES.get(result, result)} :="
        funcs[name] = Function(parts, aspects, header, len(checks))
    return funcs


class Export:
    def __init__(self, funcs):
        self.funcs = funcs

    @staticmethod
    def builtin(e):
        op = e.f_op.p_referenced_decl()
        require(op is None or isinstance(op, lal.SyntheticSubpDecl), e)

    def condition(self, e):
        e = parens(e)
        if isinstance(e, lal.RelationOp) and e.f_op.text == "=":
            self.builtin(e)
            return f"({self.expr(e.f_left)} = {self.expr(e.f_right)})"
        if isinstance(e, lal.MembershipExpr):
            require(e.f_op.text == "in", e)
            x = self.expr(e.f_expr)
            choices = list(e.f_membership_exprs)
            if len(choices) == 1 and isinstance(choices[0], lal.AttributeRef):
                check(choices[0], "Code'Range")
                return f"(1 ≤ {x} ∧ {x} ≤ Code.data.length)"
            require(all(c.text in ENUMS for c in choices), e)
            return "(" + " ∨ ".join(f"{x} = {self.expr(c)}" for c in choices) + ")"
        return f"({self.expr(e)} = true)"

    def call(self, e):
        require(all(not p.f_designator for p in e.f_suffix), e)
        args = [self.expr(p.f_r_expr) for p in e.f_suffix]
        name = e.f_name.text
        if name == "Pattern_Bytes.Contains":
            predicate = e.f_name.p_referenced_decl()
            require(isinstance(predicate, lal.ExprFunction), e)
            check(
                predicate.f_subp_spec,
                "function Contains (Set : Byte_Set; C : Character) return Boolean",
            )
            check_standard(predicate.f_subp_spec)
            check(predicate.f_aspects, "with Inline")
            check_pragmas(predicate)
            require(len(args) == 2, e)
            return f"({args[0]} {args[1]})"
        if name in self.funcs:
            fn = self.funcs[name]
            require(e.f_name.p_referenced_decl() in fn.parts, e)
            if name == self.name:
                self.recursive = True
            return "(" + " ".join([name, *args] + ["(by ada_bounds)"] * fn.checks) + ")"
        require(len(args) == 1, e)
        index = args[0]
        base = self.expr(e.f_name)
        array = typ(e.f_name)
        if array in ("Symbols", "String"):
            return f"({base}.get {index} (by ada_bounds))"
        require(array in ("Frontier", "Mask"), e)
        return f"({base} ⟨{index}, by ada_bounds⟩)"

    def expr(self, e, tail=False):
        e = parens(e)
        if isinstance(e, lal.Identifier):
            x = e.text
            decl = e.p_referenced_decl()
            if x in ENUMS:
                require(isinstance(decl, lal.EnumLiteralDecl), e)
                return "." + x
            if x in ("True", "False"):
                check_standard(e)
                return x.lower()
            if x in self.funcs and decl in self.funcs[x].parts:
                return x
            if x in ("Zero", "Initial_Mask", "Width"):
                require(Path(decl.unit.filename).name == "regexp_positions.ads", e)
            else:
                require(
                    isinstance(decl, (lal.ParamSpec, lal.ForLoopVarDecl))
                    or (isinstance(decl, lal.ObjectDecl) and decl in self.locals),
                    e,
                )
            return x
        if isinstance(e, lal.IntLiteral):
            require(e.text.isdecimal() and int(e.text) <= 2147483647, e)
            return e.text
        if isinstance(e, lal.DottedName):
            require(isinstance(e.f_suffix.p_referenced_decl(), lal.ComponentDecl), e)
            return f"{self.expr(e.f_prefix)}.{e.f_suffix.text}"
        if isinstance(e, lal.AttributeRef):
            require(e.text in ("Code'Length", "Text'Length", "Text'First"), e)
            if e.f_attribute.text == "First":
                return f"({self.expr(e.f_prefix)}.originAt (by ada_bounds))"
            return self.expr(e.f_prefix) + ".data.length"
        if isinstance(e, (lal.MembershipExpr, lal.RelationOp)):
            require(isinstance(e, lal.MembershipExpr) or e.f_op.text == "=", e)
            return f"(decide {self.condition(e)})"
        if isinstance(e, lal.BinOp):
            op = spelling(e.f_op)
            self.builtin(e)
            y = self.expr(e.f_right)
            if op == "and then":
                # Each later operand is in the scope of all earlier guards.
                left = parens(e.f_left)
                while isinstance(left, lal.BinOp) and isinstance(left.f_op, lal.OpAndThen):
                    y = f"(if _h : {self.condition(left.f_right)} then {y} else false)"
                    left = parens(left.f_left)
                return f"(if _h : {self.condition(left)} then {y} else false)"
            if op == "or else":
                return f"(if _h : {self.condition(e.f_left)} then true else {y})"
            x = self.expr(e.f_left)
            if op in ("and", "or"):
                if typ(e) == "Mask":
                    return f"({'maskAnd' if op == 'and' else 'maskOr'} {x} {y})"
                require(typ(e) == "Boolean", e)
                return f"({x} {'&&' if op == 'and' else '||'} {y})"
            if op in ("/", "mod"):
                check(e.f_right, "Width")
                return f"({x} {'/' if op == '/' else '%'} 64)"
            require(op in ("+", "-", "*"), e)
            fn = {"+": "add", "-": "sub", "*": "mul"}[op]
            return f"({fn} {x} {y} (by ada_bounds))"
        if isinstance(e, lal.CallExpr):
            call = self.call(e)
            if tail and typ(e) == "Fragment":
                return f"({call}.widen (by ada_bounds))"
            return call
        if isinstance(e, lal.IfExpr):
            require(len(e.f_alternatives) == 0 and e.f_else_expr, e)
            return (
                f"(if _h : {self.condition(e.f_cond_expr)} then {self.expr(e.f_then_expr, tail)}"
                f" else {self.expr(e.f_else_expr, tail)})"
            )
        if isinstance(e, lal.CaseExpr):
            arms = []
            for arm in e.f_cases:
                require(arm.f_choices.text in ENUMS, arm)
                arms.append(f"| .{arm.f_choices.text} => {self.expr(arm.f_expr, tail)}")
            return f"(match {self.expr(e.f_expr)} with\n      " + "\n      ".join(arms) + ")"
        if isinstance(e, lal.DeclExpr):
            lets = []
            for d in e.f_decls:
                require(isinstance(d, lal.ObjectDecl) and len(d.f_ids) == 1, d)
                x, t = d.f_ids.text, d.f_type_expr.text
                require(
                    x not in self.funcs
                    and x not in ENUMS
                    and x not in ("Code", "Text", "Width", "Offset", "Zero", "Initial_Mask"),
                    d,
                )
                check_standard(d.f_type_expr)
                self.locals.append(d)
                check(d, f"{x} : constant {t} := {spelling(d.f_default_expr)};")
                require(t in ("Positive", "Symbol", "Fragment"), d)
                value = self.expr(d.f_default_expr)
                if t == "Positive":
                    value = f"positive {value} (by ada_bounds)"
                lets.append(f"let {x} := {value};")
                if t == "Fragment":
                    self.results.append(x)
                    lets.append(f"have _upper := {x}.bounds.2;")
                    lets.append(
                        f"have _lower : Offset ≤ {x}.Through := "
                        f"Nat.le_trans (by ada_bounds) {x}.bounds.1;"
                    )
            return "(" + "\n        ".join(lets) + "\n        " + self.expr(e.f_expr, tail) + ")"
        if isinstance(e, lal.BracketAggregate):
            (assoc,) = e.f_assocs
            check(assoc.f_spec, "I in 0 .. Code'Length / Width")
            require(not assoc.f_key_expr, assoc)
            return f"(fun i => let I := i.val; {self.expr(assoc.f_r_expr)})"
        if isinstance(e, lal.Aggregate):
            require(not e.f_ancestor_expr, e)
            require(all(len(a.f_designators) == 0 for a in e.f_assocs), e)
            values = [self.expr(a.f_r_expr) for a in e.f_assocs]
            require(typ(e) in ("Effect", "Fragment"), e)
            if typ(e) == "Fragment":
                values.append("by ada_bounds")
            return "⟨" + ", ".join(values) + "⟩"
        raise ValueError(f"unsupported expression {e!r}")

    def equation(self, expr, lhs, domain=None):
        """A scalar equality, or one equation per index of the result."""
        e = parens(expr)
        if isinstance(e, lal.QuantifiedExpr):
            spec = e.f_loop_spec
            var = spec.f_var_decl.text
            require(domain is not None, spec)
            check(spec, f"{var} in {domain}")
            check(e, f"for all {spelling(spec)} => {spelling(e.f_expr)}")
            body = self.equation(e.f_expr, f"{lhs} ({var})")
            return f"(fun idx => let {var} := idx.val; {body})"
        if isinstance(e, lal.RelationOp):
            self.builtin(e)
            check(e.f_op, "=")
            check(e.f_left, lhs)
            return self.expr(e.f_right)
        if isinstance(e, lal.UnOp):
            self.builtin(e)
            check(e, "not " + lhs)
            return "false"
        # Same and Identical are the two checked logical equalities.
        require(isinstance(e, lal.CallExpr) and e.f_name.text in ("Same", "Identical"), e)
        require(
            spelling(e.f_name.p_referenced_decl())
            in [
                " ".join(schema(line))
                for line in LAYOUT.splitlines()
                if line.startswith("function")
            ],
            e,
        )
        rhs = e.f_suffix[1].f_r_expr
        check(e, f"{e.f_name.text} ({lhs}, {spelling(rhs)})")
        return self.expr(rhs)

    def contract(self, decl, aspects):
        # No choice of witnesses. Check the whole formula, including the
        # quantifier domain or the exhaustive list of record components.
        result = decl.f_subp_spec.f_subp_returns.text
        if result in ("Frontier", "Fragment"):
            post = decl.next_sibling
            expr = post.f_args[0].f_expr
            check(post, f"pragma Postcondition (Static => {spelling(expr)});")
        else:
            post = aspects["Post"]
            expr = post.f_assocs[0].f_r_expr
            check(post, f"(Static => {spelling(expr)})")
        lhs = self.name + "'Result"
        if result != "Effect":
            domain = {"Frontier": "A'Range", "Mask": "Bit"}.get(result)
            return self.equation(expr, lhs, domain)
        # The only record-valued contract in the fragment.
        fields = {}
        for field in ("First", "Targets", "Marked_Last"):
            require(isinstance(expr, lal.BinOp) and isinstance(expr.f_op, lal.OpAnd), expr)
            self.builtin(expr)
            domain = "Bit" if field in ("First", "Targets") else None
            fields[field] = self.equation(expr.f_right, lhs + "." + field, domain)
            expr = expr.f_left
        fields["Nullable"] = self.equation(expr, lhs + ".Nullable")
        return "{" + ", ".join(f"{k} := {v}" for k, v in fields.items()) + "}"

    def definition(self, name):
        self.name, self.recursive, self.results = name, False, []
        self.locals = []
        fn = self.funcs[name]
        body = fn.parts[-1]
        if isinstance(body, lal.ExprFunction):
            value = self.expr(body.f_expr, True)
        else:
            value = self.contract(fn.parts[0], fn.aspects)
        params = [x.text for p in fn.parts[0].f_subp_spec.findall(lal.ParamSpec) for x in p.f_ids]
        source = fn.parts[0] if isinstance(body, lal.SubpBody) else body
        location = f"{Path(source.unit.filename).name}:{source.sloc_range.start.line}"
        lines = [f"-- {location}", fn.header]
        if "Code" in params:
            lines.append("  have _size := Code.bounded")
        if "Text" in params:
            lines.extend(["  have _origin := Text.positive", "  have _end := Text.bounded"])
        lines.append("  " + value)
        if self.recursive:
            variant = fn.aspects.get("Subprogram_Variant")
            require(variant, f"missing variant on {name}")
            left, direction, arrow, x, right = tokens(variant)
            require((left, arrow, right) == ("(", "=>", ")") and x in params, variant)
            require(direction in ("Increases", "Decreases"), variant)
            measure = x if direction == "Decreases" else f"maxInt - {x}"
            steps = [
                f"exact Nat.sub_lt_sub_left (by ada_bounds) {v}.bounds.1" for v in self.results
            ]
            tactic = "first | " + " | ".join(steps + ["ada_bounds"]) if steps else "ada_bounds"
            lines.extend([f"termination_by {measure}", f"decreasing_by all_goals {tactic}"])
        return "\n".join(lines)


def generate(src=SRC):
    paths = [str(p) for p in src.glob("*.ad?")]
    ctx = lal.AnalysisContext(unit_provider=lal.UnitProvider.auto(paths))
    nodes = [
        n
        for f in ("regexp_syntax.ads", "regexp_positions.ads", "regexp_positions.adb")
        for n in declarations(ctx, src / f)
    ]
    export = Export(interface(nodes))
    return "\n\n".join(
        [
            "import Ada\n\nnamespace Ada",
            "def Zero : Mask := fun _ => false\n"
            "def Initial_Mask : Mask := fun j => decide (j.val = 0)",
            *(export.definition(name) for name in export.funcs),
            "end Ada\n",
        ]
    )


if __name__ == "__main__":
    print(generate(), end="")
