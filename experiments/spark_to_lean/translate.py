"""Translate SPARK expression functions, lemma contracts and their dependencies to Lean."""

import argparse
import json
import os
from pathlib import Path
import subprocess
import sys

import libadalang as lal


class Unsupported(Exception):
    pass


def location(node):
    pos = node.sloc_range.start
    return f"{Path(node.unit.filename).name}:{pos.line}:{pos.column}"


def require(ok, node, reason):
    if not ok:
        raise Unsupported(f"{location(node)}: {reason}")


def check_unit(unit):
    if unit.diagnostics:
        raise Unsupported(f"{unit.filename}: {unit.diagnostics[0]}")


def entry_point(project, context, selector):
    source, sep, name = selector.rpartition(":")
    if not sep or not name:
        raise Unsupported("expected FILE:NAME")
    path = Path(source).resolve()
    if path not in map(Path, project.source_files()):
        raise Unsupported(f"{source} is not a source of this project")
    unit = context.get_from_file(str(path))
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


def identifier(name):
    # Avoid Lean keywords and generated names such as mk and rec.
    require(
        isinstance(name.f_name, lal.Identifier) and name.text.isascii(),
        name,
        "expected ASCII identifier",
    )
    return name.text + "'"


CONTRACT_PRAGMAS = ("pre", "post", "precondition", "postcondition", "contract_cases")


def aspects(decl, lemma=False, *, function=False):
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
                    ghost is not None and ghost.unit == value.p_standard_unit
                    # Standard.Static is synthetic and can have empty source text.
                    and (
                        ghost.p_defining_name.text.lower() == "true"
                        or isinstance(ghost, lal.AssertionLevelDecl)
                    ),
                    item,
                    "expected Ghost",
                )
        elif function and key == "subprogram_variant":
            require(
                isinstance(value, lal.Aggregate)
                and not value.f_ancestor_expr
                and len(value.f_assocs) == 1,
                item,
                "expected a single numeric Subprogram_Variant",
            )
            require(item.p_resolve_names, item, "variant resolution failed")
        elif lemma and key in ("pre", "post"):
            require(
                value is not None and item.p_resolve_names, item, "contract resolution failed"
            )
        elif key != "spark_mode":
            require(False, item, f"unsupported aspect {item.f_id.text}")
        require(key not in result, item, "duplicate aspect")
        result[key] = value

    # Pragmas may supply additional contracts even when aspects are present.
    for key in (*CONTRACT_PRAGMAS, "import", "subprogram_variant"):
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


BIG_TYPES = {
    "big_integer": "Int",
    "valid_big_integer": "Int",
    "big_natural": "Nat",
    "big_positive": "SparkPositive",
}
RELATIONS = {"=": "=", "/=": "≠", "<": "<", "<=": "≤", ">": ">", ">=": "≥"}


def is_modular(decl):
    return isinstance(decl, lal.ConcreteTypeDecl) and isinstance(
        decl.f_type_def, lal.ModIntTypeDef
    )


def modular_width(expr):
    """Keep static evaluation confined to literal powers of two."""

    def unwrap(e):
        while isinstance(e, lal.ParenExpr):
            e = e.f_expr
        return e

    e = unwrap(expr)
    if isinstance(e, lal.IntLiteral):
        m = e.p_denoted_value
        if m > 1 and m & (m - 1) == 0:
            return m.bit_length() - 1
    elif isinstance(e, lal.BinOp) and isinstance(e.f_op, lal.OpPow):
        base, exponent = unwrap(e.f_left), unwrap(e.f_right)
        op = e.f_op.p_referenced_decl()
        if (
            op is not None
            and op.p_is_predefined_operator
            and isinstance(base, lal.IntLiteral)
            and base.p_denoted_value == 2
            and isinstance(exponent, lal.IntLiteral)
            and exponent.p_denoted_value > 0
        ):
            return exponent.p_denoted_value
    require(False, expr, "expected a power-of-two modulus given as a literal or 2 ** N")


def numeric_operation(member, args, prop, site, modular=False):
    """Lean's Int and BitVec share arithmetic notation and differ on overflow."""
    op = member.strip('"')
    if len(args) == 1:
        x = args[0]
        if op == "+":
            return x
        if op == "-":
            return f"(-{x})"
        if modular and op == "not":
            return f"(~~~{x})"
        if not modular and op == "abs":
            return f"(Int.natAbs {x} : Int)"
    if len(args) == 2:
        x, y = args
        if op in ("+", "-", "*"):
            return f"({x} {op} {y})"
        if modular and op in ("and", "or", "xor"):
            symbol = {"and": "&&&", "or": "|||", "xor": "^^^"}[op]
            return f"({x} {symbol} {y})"
        if not modular and op in ("min", "max"):
            return f"({op} {x} {y})"
        if op in RELATIONS:
            relation = f"({x} {RELATIONS[op]} {y})"
            return relation if prop else f"(decide {relation})"
    kind = "modular" if modular else "big integer"
    require(False, site, f"unsupported {kind} operation {member}")


SEQUENCES = "spark.containers.functional.infinite_sequences"


def sequence_operation(member, typ, args, prop, site):
    if member == "empty_sequence" and not args:
        return f"([] : {typ})"
    if member == "first" and not args:
        return "(1 : Int)"
    if member in ("length", "last") and len(args) == 1:
        return f"(Int.ofNat (List.length {args[0]}))"
    if member == "add" and len(args) == 2:
        return f"({args[0]} ++ [{args[1]}])"
    if member in ('"="', '"/="') and len(args) == 2:
        op = lal.OpEq if member == '"="' else lal.OpNeq
        return f"({args[0]} {OPS[op][prop]} {args[1]})"
    if member in ('"<"', '"<="') and len(args) == 2:
        left, right = args
        relation = f"(List.IsPrefix {left} {right})"
        if member == '"<"':
            relation = f"({relation} ∧ List.length {left} < List.length {right})"
        return relation if prop else f"(decide {relation})"
    require(False, site, f"unsupported sequence operation {member} with {len(args)} arguments")


# The full one-based contract matters. Int.toNat alone would also accept
# nonpositive positions in a nonempty list, mapping them to the first item.
GET_SUPPORT = """private abbrev sparkGet (s : List α) (i : Int)
    (h : 1 ≤ i ∧ i ≤ (s.length : Int)) : α :=
  s[(i - 1).toNat]'(by omega)

local macro "spark_bounds " site:str : tactic => do
  let msg := Lean.quote (site.getString ++ ": unproved Get bounds")
  `(tactic| first
    | (try simp +zetaDelta only [Bool.and_eq_true, Bool.or_eq_true,
        Bool.not_eq_true, Bool.not_eq_false, Bool.or_eq_false_iff,
        Bool.and_eq_false_iff, decide_eq_true_eq, decide_eq_false_iff_not,
        bne_iff_ne, List.ne_nil_iff_length_pos, Int.ofNat_eq_natCast,
        List.length_append, List.length_cons, List.length_nil] at *) <;>
      (first | omega | (split at * <;> first | contradiction | omega))
    | fail $msg)"""


# Int.toNat truncates negative values. Check the SPARK entry obligation
# before conversion, independently of any guards in the function body.
RANK_SUPPORT = "private abbrev sparkRank (v : Int) (_ : 0 ≤ v) : Nat := v.toNat"


POSITIVE_TYPE = "abbrev SparkPositive := { n : Nat // 0 < n }"
NARROW_SUPPORT = """local macro "spark_narrow " msg:str : tactic =>
  `(tactic| first | omega | (simp_all <;> omega) | grind | fail $msg)"""
NARROWING = {
    "Nat": (
        "Big_Natural",
        "sparkNat",
        "private abbrev sparkNat (z : Int) (_ : 0 ≤ z) : Nat := z.toNat",
    ),
    "SparkPositive": (
        "Big_Positive",
        "sparkPos",
        """private abbrev sparkPos (z : Int) (h : 0 < z) : SparkPositive :=
  ⟨z.toNat, by omega⟩""",
    ),
}


class Translation:
    def __init__(self, project):
        self.project = project
        self.big_packages = set()
        self.sequences = {}
        self.element_types = {}
        self.uses_positive = False
        self.narrowings = set()
        self.active = []
        self.names = {}
        self.definitions = {}
        self.sources = set()
        self.fields = {}
        self.widths = {}
        self.used_locals = set()
        self.uses_quantifiers = False
        # Lexical ancestors only. A caller never supplies facts to a callee.
        self.with_get = set()
        self.with_narrowing = set()
        self.with_recursion = set()
        self.recursive = {}
        self.uses_rank = False

    def needs_guard(self, expr):
        return (
            expr in self.with_get or expr in self.with_recursion or expr in self.with_narrowing
        )

    def convert(self, e, value, source, target):
        """Widen exactly and prove any narrower predicate at the point of use."""
        if source == target:
            return value
        if source == "SparkPositive":
            value = f"{value}.val"
            source = "Nat"
        if source == "Nat":
            if target == "Nat":
                return value
            value = f"(↑{value} : Int)"
            source = "Int"
        if target not in NARROWING:
            return value
        require(source == "Int", e, "expected big integer value")
        self.with_narrowing.update(e.parents())
        self.narrowings.add(target)
        name, constructor, _ = NARROWING[target]
        msg = json.dumps(f"{location(e)}: unproved {name} predicate")
        return f"({constructor} {value} (by spark_narrow {msg}))"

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

    def big_member(self, decl):
        """Recognize declarations by their resolved library unit and source."""
        if decl is None:
            return None
        package = decl.p_parent_basic_decl
        if not isinstance(package, lal.PackageDecl) or not package.p_is_compilation_unit_root:
            return None
        unit = package.p_canonical_fully_qualified_name
        if package not in self.big_packages:
            if unit == "ada.numerics.big_numbers.big_integers":
                # Full SPARK.Big_Integers renames this runtime unit.
                modes = lal.SourceFilesMode
                sources = set(self.project.source_files(modes.whole_project_with_runtime))
                sources.difference_update(self.project.source_files(modes.whole_project))
            elif unit == "spark.big_integers":
                # The light profile declares its own ghost type and operations.
                light = lal.GPRProject("sparklib_light_internal.gpr")
                sources = light.source_files(lal.SourceFilesMode.root_project)
            else:
                return None
            require(
                str(Path(decl.unit.filename).resolve()) in sources,
                decl,
                "unrecognized Big_Integers source",
            )
            self.big_packages.add(package)
        # The implicit "/=" has no source text for its defining name.
        return decl.p_canonical_fully_qualified_name.removeprefix(unit + ".")

    def sequence_type(self, instance):
        if instance in self.sequences:
            return self.sequences[instance]
        generic = instance.p_designated_generic_decl.p_get_uninstantiated_node
        source = Path(generic.unit.filename).resolve()
        profile = "light_" if source.parent.name == "light" else ""
        library = lal.GPRProject(f"sparklib_{profile}internal.gpr")
        require(
            str(source) in library.source_files(lal.SourceFilesMode.root_project),
            instance,
            "unrecognized Infinite_Sequences source",
        )
        if instance.p_is_compilation_unit_root:
            check_unit(instance.unit)
            # A library-level instantiation takes SPARK_Mode from configuration
            # pragmas. The aspect itself cannot be placed on this declaration.
            modes = instance.unit.root.p_config_pragmas("spark_mode")
            require(
                modes
                and all(not m.f_args or m.f_args[0].f_expr.text.lower() == "on" for m in modes),
                instance,
                "SPARK_Mode On required",
            )
            self.sources.add(Path(instance.unit.filename).name)
        else:
            self.check_part(instance)
        aspects(instance)
        require(instance.p_resolve_names, instance, "instance resolution failed")
        for i, assoc in enumerate(instance.f_params):
            key = assoc.f_designator
            if (not key and i == 0) or (key and key.text.lower() == "element_type"):
                continue
            arg = assoc.f_r_expr
            require(
                key
                and key.text.lower() == "use_logical_equality"
                and isinstance(arg, lal.Name)
                and arg.p_referenced_decl()
                and arg.p_referenced_decl().unit == arg.p_standard_unit
                and arg.p_expression_type == arg.p_bool_type,
                assoc,
                "expected default sequence comparisons and lemmas",
            )
        # Even omitted "=" can bind to an overload visible at the instance.
        params = instance.p_inst_params
        element, equality = params[0].actual, params[1].actual
        require(
            isinstance(element, (lal.Identifier, lal.DottedName)),
            instance,
            "expected a named sequence element type",
        )
        decl = element.p_referenced_decl()
        typ = self.type_name(decl, element)
        require(
            isinstance(equality, lal.DefiningName)
            and (
                (
                    isinstance(equality, lal.SyntheticDefiningName)
                    and equality.p_basic_decl == decl
                )
                or self.big_member(equality.p_basic_decl) == '"="'
            ),
            instance,
            "expected structural element equality",
        )
        result = f"List {typ}"
        self.element_types[result] = typ
        self.sequences[instance] = result
        return result

    def sequence_member(self, decl):
        if decl is None or not decl.p_generic_instantiations:
            return None
        instances = decl.p_generic_instantiations
        original = decl.p_get_uninstantiated_node
        owner = original.p_parent_basic_decl
        if (
            len(instances) != 1
            or not isinstance(owner, lal.GenericPackageDecl)
            or owner.p_canonical_fully_qualified_name != SEQUENCES
        ):
            return None
        member = original.p_canonical_fully_qualified_name.removeprefix(SEQUENCES + ".")
        # Check the resolved overload before translating any position argument.
        if isinstance(original, lal.SubpDecl):
            require(
                member == "get" or not original.p_has_aspect("pre"),
                decl,
                f"unsupported sequence operation {member} with precondition",
            )
        return member, self.sequence_type(instances[0])

    def type_name(self, decl, site):
        if decl == site.p_bool_type:
            return "Bool"
        if decl == site.p_std_char_type:
            return "(Fin 256)"
        big = self.big_member(decl)
        if big in BIG_TYPES:
            if big == "big_positive":
                self.uses_positive = True
            return BIG_TYPES[big]
        seq = self.sequence_member(decl)
        if seq and seq[0] == "sequence":
            return seq[1]
        require(
            isinstance(decl, lal.ConcreteTypeDecl)
            and decl.unit != site.p_standard_unit
            and isinstance(
                decl.f_type_def, (lal.EnumTypeDef, lal.RecordTypeDef, lal.ModIntTypeDef)
            )
            and decl == decl.p_canonical_part(),
            site,
            "expected Standard.Boolean, Character, a supported big integer, sequence, enumeration, modular type or plain record",
        )
        return self.visit(decl)

    def subtype(self, t):
        require(
            isinstance(t, lal.SubtypeIndication) and not t.f_constraint,
            t,
            "expected unconstrained type name",
        )
        return self.type_name(t.f_name.p_referenced_decl(), t)

    def type_definition(self, decl, name):
        require(
            not decl.f_discriminants and not decl.f_aspects,
            decl,
            "type aspects and discriminants are unsupported",
        )
        for key in (
            "predicate",
            "static_predicate",
            "dynamic_predicate",
            "invariant",
            "type_invariant",
            "default_initial_condition",
        ):
            pragma = decl.p_get_pragma(key)
            require(not pragma, pragma, f"unsupported pragma {key}")

        # The predefined equality of an enclosing record can implicitly invoke
        # a component type's user-defined equality.
        for op in decl.p_get_primitives():
            require(op.p_defining_name.text != '"="', op, "user-defined equality")

        t = decl.f_type_def
        if isinstance(t, lal.ModIntTypeDef):
            width = modular_width(t.f_expr)
            self.widths[decl] = width
            return f"abbrev {name} := BitVec {width}"
        if isinstance(t, lal.EnumTypeDef):
            lines = [f"inductive {name} where"]
            for literal in t.f_enum_literals:
                lines.append(f"  | {identifier(literal.p_defining_name)}")
        else:
            lines = [f"structure {name} where"]
            fields = self.record_fields(t)
            self.fields[decl] = fields
            for field, typ in fields.items():
                lines.append(f"  {identifier(field)} : {typ}")
        lines.append("  deriving DecidableEq")
        return "\n".join(lines)

    def record_fields(self, t):
        require(
            isinstance(t.f_has_tagged, lal.TaggedAbsent)
            and isinstance(t.f_has_limited, lal.LimitedAbsent)
            and isinstance(t.f_has_abstract, lal.AbstractAbsent),
            t,
            "expected plain record",
        )
        record = t.f_record_def
        if isinstance(record, lal.NullRecordDef):
            return {}
        require(
            isinstance(record, lal.RecordDef) and not record.f_components.f_variant_part,
            record,
            "expected fixed components",
        )
        fields = {}
        for group in record.f_components.f_components:
            require(
                isinstance(group, lal.ComponentDecl)
                and not group.f_default_expr
                and not group.f_aspects
                and isinstance(group.f_component_def.f_has_aliased, lal.AliasedAbsent),
                group,
                "expected plain components without defaults",
            )
            typ = self.subtype(group.f_component_def.f_type_expr)
            for field in group.f_ids:
                fields[field] = typ
        return fields

    def parameters(self, spec):
        result = {}
        groups = []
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
                typ = self.subtype(group.f_type_expr)
                if not groups or groups[-1][0] != typ:
                    groups.append((typ, []))
                for name in group.f_ids:
                    result[name] = identifier(name)
                    groups[-1][1].append(result[name])
        binders = " ".join(f"({' '.join(names)} : {typ})" for typ, names in groups)
        return result, binders

    def constant(self, decl, env):
        require(
            isinstance(decl.f_has_constant, lal.ConstantPresent)
            and isinstance(decl.f_has_aliased, lal.AliasedAbsent)
            and len(decl.f_ids) == 1
            and decl.f_default_expr
            and not decl.f_renaming_clause,
            decl,
            "expected a single initialized constant",
        )
        aspects(decl)
        typ = self.subtype(decl.f_type_expr)
        return typ, self.expr(decl.f_default_expr, env, target=typ)

    def declare_expr(self, e, env, prop, target):
        scope = env.copy()
        bindings = []
        for decl in e.f_decls:
            require(
                isinstance(decl, lal.ObjectDecl) and not decl.f_aspects,
                decl,
                "expected a plain local constant",
            )
            # Check even unused initializers, before introducing the new name.
            typ, value = self.constant(decl, scope)
            name = decl.p_defining_name
            scope[name] = identifier(name)
            bindings.append((name, typ, value))
        body = self.expr(e.f_expr, scope, prop, target)
        lets = []
        for name, typ, value in bindings:
            binder = scope[name] if name in self.used_locals else "_"
            lets.append(f"let {binder} : {typ} := {value}; ")
        return f"({''.join(lets)}{body})"

    def quantified_expr(self, e, env, prop):
        loop = e.f_loop_spec
        require(
            isinstance(loop, lal.ForLoopSpec)
            and isinstance(loop.f_loop_type, lal.IterTypeIn)
            and isinstance(loop.f_has_reverse, lal.ReverseAbsent)
            and not loop.f_var_decl.f_id_type
            and not loop.f_iter_filter
            and isinstance(loop.f_iter_expr, lal.Expr),
            loop,
            "expected a plain sequence index iterator",
        )
        domain = loop.f_iter_expr
        seq = self.sequence_member(domain.p_expression_type)
        require(seq and seq[0] == "sequence", domain, "expected an Infinite_Sequences value")
        sequence = self.expr(domain, env)

        # Fin carries the upper bound. Only the body sees the one-based index.
        name = loop.f_var_decl.p_defining_name
        binder = identifier(name)
        scope = env | {name: f"((↑{binder}.val : Int) + 1)"}
        # Keep executable predicates Boolean. Lean cannot in general infer
        # Decidable for a proposition computed by a case expression.
        body = self.expr(e.f_expr, scope, prop)
        if not prop:
            body = f"({body} = true)"
        if name not in self.used_locals:
            binder = "_"
        symbol = "∀" if isinstance(e.f_quantifier, lal.QuantifierAll) else "∃"
        claim = f"({symbol} {binder} : Fin (List.length {sequence}), {body})"
        self.uses_quantifiers = True
        return claim if prop else f"(decide {claim})"

    def variant(self, aspect, env):
        assoc = aspect.f_assocs[0]
        require(
            isinstance(assoc, lal.AggregateAssoc)
            and len(assoc.f_designators) == 1
            and isinstance(assoc.f_designators[0], lal.Identifier),
            assoc,
            "expected a numeric variant",
        )
        direction = assoc.f_designators[0].text.lower()
        require(
            direction in ("decreases", "increases"), assoc, "expected Decreases or Increases"
        )
        increasing = direction == "increases"
        expr = assoc.f_r_expr
        typ = expr.p_expression_type
        big = self.big_member(typ)
        if big in BIG_TYPES:
            require(not increasing, assoc, "Big_Integer variant must decrease")
            if BIG_TYPES[big] in NARROWING:
                return self.expr(expr, env, target="Nat")
            value = self.expr(expr, env)
            self.uses_rank = True
            msg = json.dumps(f"{location(expr)}: unproved variant nonnegativity")
            return f"sparkRank {value} (by first | omega | grind | fail {msg})"
        value = self.expr(expr, env)
        if typ == expr.p_std_char_type:
            return f"255 - {value}.val" if increasing else f"{value}.val"
        if is_modular(typ):
            rank = f"{value}.toNat"
            return f"2^{self.widths[typ]} - 1 - {rank}" if increasing else rank
        if typ == expr.p_bool_type:
            return (
                f"(if {value} then 0 else 1 : Nat)"
                if increasing
                else f"(if {value} then 1 else 0 : Nat)"
            )
        require(
            isinstance(typ, lal.ConcreteTypeDecl)
            and isinstance(typ.f_type_def, lal.EnumTypeDef),
            expr,
            "expected a discrete or Big_Integer variant",
        )
        literals = typ.f_type_def.f_enum_literals
        arms = []
        for i, literal in enumerate(literals):
            score = len(literals) - 1 - i if increasing else i
            arms.append(f"| .{identifier(literal.p_defining_name)} => {score}")
        return f"(match {value} with {' '.join(arms)} : Nat)"

    def definition(self, decl, name):
        self.check_part(decl)
        if isinstance(decl, lal.ConcreteTypeDecl):
            return self.type_definition(decl, name)
        if isinstance(decl, lal.ObjectDecl):
            typ, value = self.constant(decl, {})
            return f"def {name} : {typ} :=\n  {value}"

        spec = decl.f_subp_spec
        lemma = isinstance(spec.f_subp_kind, lal.SubpKindProcedure)
        require(not lemma or len(self.active) == 1, decl, "procedure dependency")
        contract = aspects(decl, lemma, function=not lemma)
        env, binders = self.parameters(spec)
        body = decl.p_next_part_for_decl() if isinstance(decl, lal.SubpDecl) else decl
        if lemma and body:
            require(
                isinstance(body, (lal.SubpDecl, lal.SubpBody, lal.NullSubpDecl)),
                body,
                "unsupported procedure completion",
            )
        if body and body != decl:
            self.check_part(body)
            completion = aspects(body, function=not lemma)
            if "subprogram_variant" in completion:
                require("subprogram_variant" not in contract, body, "duplicate variant")
                contract["subprogram_variant"] = completion["subprogram_variant"]

        if lemma:
            prefix = f"∀ {binders}, " if env else ""
            pre = self.expr(contract["pre"], env, prop=True) if "pre" in contract else None
            post = self.expr(contract["post"], env, prop=True)
            if pre:
                prefix += (
                    f"∀ (_pre : {pre}), " if self.needs_guard(contract["post"]) else f"{pre} → "
                )
            return f"def {name} : Prop :=\n  {prefix}{post}"

        result = self.subtype(spec.f_subp_returns)
        require(isinstance(body, lal.ExprFunction), decl, "expected an expression function")
        if body != decl:
            self.subtype(body.f_subp_spec.f_subp_returns)
            body_env, binders = self.parameters(body.f_subp_spec)
            # A specification and its completion have distinct formal nodes.
            require(len(env) == len(body_env), body, "incompatible completion parameters")
            env = dict(zip(env, body_env.values())) | body_env
        annotation = contract.get("subprogram_variant")
        if annotation:
            # A variant cannot call the function whose termination it justifies.
            measure = self.variant(annotation, env)
            self.recursive[decl] = name
        args = f" {binders}" if binders else ""
        value = self.expr(body.f_expr, env, target=result)
        source = f"def {name}{args} : {result} :=\n  {value}"
        if annotation:
            require(body in self.with_recursion, annotation, "variant without recursive call")
            msg = json.dumps(f"{location(annotation)}: unproved recursive decrease for {name}")
            source += f"\ntermination_by {measure}\ndecreasing_by all_goals first | grind | fail {msg}"
        return source

    def record_update(self, e, typ, env):
        fields = self.fields[e.p_expression_type]
        base = self.expr(e.f_ancestor_expr, env)
        updates = {}
        for assoc in e.f_assocs:
            require(
                isinstance(assoc, lal.AggregateAssoc) and assoc.f_designators,
                assoc,
                "expected named record update",
            )
            for choice in assoc.f_designators:
                require(isinstance(choice, lal.Identifier), choice, "expected a direct field")
                field = choice.p_referenced_defining_name()
                require(
                    field in fields and field not in updates, choice, "invalid record update"
                )
                updates[field] = self.expr(assoc.f_r_expr, env, target=fields[field])
        items = ", ".join(f"{identifier(k)} := {v}" for k, v in updates.items())
        return f"({{ {base} with {items} }} : {typ})"

    def aggregate(self, e, typ, env):
        fields = self.fields[e.p_expression_type]
        if isinstance(e, lal.NullRecordAggregate):
            require(not fields, e, "expected null record")
            return f"({{}} : {typ})"
        require(not e.f_ancestor_expr, e, "extension aggregate")
        # LAL maps positional, named and grouped choices to defining names.
        # Check both sides so that no explicit initializer can disappear.
        pairs = e.p_aggregate_params
        values = {a.param: a.actual for a in pairs}
        require(
            len(pairs) == len(fields)
            and set(values) == set(fields)
            and set(values.values()) == {a.f_r_expr for a in e.f_assocs},
            e,
            "expected a complete record aggregate",
        )
        items = []
        for field in fields:
            value = values[field]
            require(not isinstance(value, lal.BoxExpr), value, "defaulted component")
            items.append(
                f"{identifier(field)} := {self.expr(value, env, target=fields[field])}"
            )
        return f"({{ {', '.join(items)} }} : {typ})"

    def case_expr(self, e, env, prop, target):
        subject = self.expr(e.f_expr, env)
        typ = e.f_expr.p_expression_type
        require(
            isinstance(typ, lal.ConcreteTypeDecl)
            and isinstance(typ.f_type_def, lal.EnumTypeDef),
            e.f_expr,
            "expected an enumeration case selector",
        )
        character = typ == e.p_std_char_type
        if character:
            # Libadalang represents Standard.Character with a synthetic literal.
            subject = f"{subject}.val"
            remaining = set(range(256))
        else:
            remaining = set(typ.f_type_def.f_enum_literals)
        arms = []
        for arm in e.f_cases:
            value = self.expr(arm.f_expr, env, prop, target)
            patterns = []
            for choice in arm.f_choices:
                if isinstance(choice, lal.OthersDesignator):
                    # Ada allows a redundant others. Check its expression
                    # above, but omit a pattern Lean would reject as unreachable.
                    if remaining:
                        patterns.append("_")
                    remaining.clear()
                elif character:
                    code = self.character_literal(choice)
                    require(code in remaining, choice, "duplicate character")
                    remaining.remove(code)
                    patterns.append(str(code))
                else:
                    require(
                        isinstance(choice, (lal.Identifier, lal.DottedName))
                        and choice.p_referenced_decl() in remaining,
                        choice,
                        "expected a distinct enumeration literal",
                    )
                    remaining.remove(choice.p_referenced_decl())
                    patterns.append(self.reference(choice, [], env))
            if patterns:
                arms.append(f"| {' | '.join(patterns)} => {value}")
            else:
                require(arm.f_expr not in self.with_get, arm, "Get in redundant case arm")
                require(
                    arm.f_expr not in self.with_narrowing,
                    arm,
                    "subtype check in redundant case arm",
                )
                require(
                    arm.f_expr not in self.with_recursion,
                    arm,
                    "recursive call in redundant case arm",
                )
        require(not remaining, e, "incomplete enumeration case")
        guard = "_h : " if self.needs_guard(e) else ""
        return f"(match {guard}{subject} with {' '.join(arms)})"

    @staticmethod
    def character_literal(e):
        require(
            isinstance(e, lal.CharLiteral) and e.p_expression_type == e.p_std_char_type,
            e,
            "expected Standard.Character literal",
        )
        code = ord(e.p_denoted_value)
        require(code < 256, e, "character outside Latin-1")
        return code

    def character_position(self, e, pos, env, target):
        # This particular intermediate Integer is necessarily in 0 .. 255.
        attr = pos.f_name
        require(
            attr.f_attribute.text.lower() == "pos"
            and attr.f_prefix.p_referenced_decl() == e.p_std_char_type
            and isinstance(pos.f_suffix, lal.AssocList)
            and len(pos.f_suffix) == 1
            and isinstance(pos.f_suffix[0], lal.ParamAssoc)
            and not pos.f_suffix[0].f_designator,
            pos,
            "expected To_Big_Integer (Character'Pos (C))",
        )
        c = self.expr(pos.f_suffix[0].f_r_expr, env)
        return self.convert(e, f"{c}.val", "Nat", target)

    def big_operation(self, e, member, operands, env, prop, target):
        # These operations preserve nonnegativity. In particular Max can
        # combine two natural offsets directly, even during recursion.
        natural = (
            target == "Nat"
            and member.strip('"') in ("min", "max", "+", "*")
            and all(
                isinstance(x, lal.IntLiteral)
                or BIG_TYPES.get(self.big_member(x.p_expression_type)) in NARROWING
                for x in operands
            )
        )
        domain = "Nat" if natural else "Int"
        args = [self.expr(x, env, target=domain) for x in operands]
        value = numeric_operation(member, args, prop, e)
        return self.convert(e, value, domain, target)

    def arguments(self, e, decl, seq, actuals, env):
        targets = ["Int"] * len(actuals)
        if seq:
            if seq[0] == "add" and len(actuals) == 2:
                targets[1] = self.element_types[seq[1]]
        elif isinstance(decl, (lal.ExprFunction, lal.SubpDecl)):
            # Check narrow formals even if the callee ignores the parameter.
            pairs = e.p_call_params
            require([p.actual for p in pairs] == actuals, e, "expected complete argument list")
            targets = [self.subtype(p.param.p_basic_decl.f_type_expr) for p in pairs]
        return [self.expr(x, env, target=t) for x, t in zip(actuals, targets)]

    def expr(self, e, env, prop=False, target="Int"):
        # LAL reports universal_integer for literals and their surrounding
        # parentheses. Only accept a literal in a supported numeric context.
        if isinstance(e, lal.ParenExpr):
            return self.expr(e.f_expr, env, prop, target)
        if isinstance(e, lal.IntLiteral):
            expected = e.p_expected_expression_type
            if is_modular(expected):
                typ = self.type_name(expected, e)
                value = e.p_denoted_value
                require(
                    value.bit_length() <= self.widths[expected],
                    e,
                    "modular literal out of range",
                )
                return f"({value} : {typ})"
            require(
                self.big_member(expected) in BIG_TYPES,
                e,
                "expected a Big_Integer literal or a modular literal",
            )
            if target == "Nat":
                return f"({e.p_denoted_value} : Nat)"
            return self.convert(e, f"({e.p_denoted_value} : Int)", "Int", target)
        if isinstance(e, lal.CharLiteral):
            return f"({self.character_literal(e)} : Fin 256)"
        ref = e.f_name if isinstance(e, lal.CallExpr) else e
        args = []
        if isinstance(ref, (lal.Identifier, lal.DottedName, lal.StringLiteral)):
            decl = ref.p_referenced_decl()
            seq = self.sequence_member(decl)
            if isinstance(e, lal.CallExpr):
                require(isinstance(e.f_suffix, lal.AssocList), e, "expected argument list")
                for a in e.f_suffix:
                    require(
                        isinstance(a, lal.ParamAssoc) and not a.f_designator,
                        a,
                        "expected positional argument",
                    )
                member = self.big_member(decl)
                if member == "to_big_integer" and len(e.f_suffix) == 1:
                    pos = e.f_suffix[0].f_r_expr
                    if isinstance(pos, lal.CallExpr) and isinstance(
                        pos.f_name, lal.AttributeRef
                    ):
                        return self.character_position(e, pos, env, target)
                if member in BIG_TYPES:
                    require(len(e.f_suffix) == 1, e, "expected big integer conversion")
                    typ = self.type_name(decl, e)
                    value = self.expr(e.f_suffix[0].f_r_expr, env, target=typ)
                    return self.convert(e, value, typ, target)
                actuals = [a.f_r_expr for a in e.f_suffix]
                if member:
                    return self.big_operation(e, member, actuals, env, prop, target)
                args = self.arguments(e, decl, seq, actuals, env)
            if seq and seq[0] == "get":
                require(len(args) == 2, ref, "expected Get (Sequence, Position)")
                self.with_get.update(e.parents())
                site = json.dumps(location(ref), ensure_ascii=False)
                value = f"(sparkGet {args[0]} {args[1]} (by spark_bounds {site}))"
                return (
                    f"({value} = true)"
                    if prop
                    else self.convert(e, value, self.element_types[seq[1]], target)
                )
            if seq:
                if target == "Nat" and seq[0] in ("length", "last") and len(args) == 1:
                    return f"(List.length {args[0]})"
                return self.convert(e, sequence_operation(*seq, args, prop, ref), "Int", target)

        typ = self.type_name(e.p_expression_type, e)
        require(not prop or typ == "Bool", e, "expected Boolean expression")
        if isinstance(e, lal.DeclExpr):
            return self.declare_expr(e, env, prop, target)
        if isinstance(e, lal.QuantifiedExpr):
            return self.quantified_expr(e, env, prop)
        if isinstance(e, lal.QualExpr):
            require(
                e.f_prefix.p_referenced_decl() == e.p_expression_type,
                e,
                "subtype qualification",
            )
            value = self.expr(e.f_suffix, env, prop, typ)
            return self.convert(e, value, typ, target)
        if isinstance(e, lal.BracketAggregate):
            seq = self.sequence_member(e.p_expression_type)
            require(
                seq and seq[0] == "sequence" and not e.f_ancestor_expr,
                e,
                "expected a sequence aggregate",
            )
            elements = []
            for a in e.f_assocs:
                require(
                    isinstance(a, lal.AggregateAssoc) and len(a.f_designators) == 0,
                    a,
                    "expected a positional sequence element",
                )
                elements.append(self.expr(a.f_r_expr, env, target=self.element_types[typ]))
            return f"([{', '.join(elements)}] : {typ})"
        if isinstance(e, (lal.Aggregate, lal.NullRecordAggregate, lal.DeltaAggregate)):
            require(e.p_expression_type in self.fields, e, "expected record aggregate")
            if isinstance(e, lal.DeltaAggregate):
                return self.record_update(e, typ, env)
            return self.aggregate(e, typ, env)
        if isinstance(e, (lal.UnOp, lal.BinOp)):
            op = e.f_op
            decl = op.p_referenced_decl()
            operands = [e.f_expr] if isinstance(e, lal.UnOp) else [e.f_left, e.f_right]
            seq = self.sequence_member(decl)
            if seq:
                return sequence_operation(*seq, [self.expr(x, env) for x in operands], prop, op)
            member = self.big_member(decl)
            if member:
                return self.big_operation(e, member, operands, env, prop, target)
            # Built-in Boolean, character and modular operators have no declaration.
            require(decl is None, op, "overloaded operator")
            modular = is_modular(e.p_expression_type)
            if op.text in ("<", "<=", ">", ">="):
                # Ordering has a Boolean result. A literal on the left gets
                # its modular type from the context of the comparison.
                modular = is_modular(
                    e.f_left.p_expected_expression_type or e.f_left.p_expression_type
                )
            if modular or (
                op.text in ("<", "<=", ">", ">=")
                and e.f_left.p_expression_type == e.p_std_char_type
            ):
                require(not isinstance(op, lal.OpPow), op, "unsupported modular operation **")
                return numeric_operation(
                    op.text.lower(),
                    [self.expr(x, env) for x in operands],
                    prop,
                    op,
                    modular=modular,
                )
            if isinstance(op, lal.OpNot):
                return f"({'¬ ' if prop else '!'}{self.expr(e.f_expr, env, prop)})"
            require(type(op) in OPS, op, f"unsupported operator {op.text}")
            symbol = OPS[type(op)][prop]
            logical = symbol in ("∧", "∨")
            left = self.expr(e.f_left, env, logical)
            right = self.expr(e.f_right, env, logical)
            # Only short-circuit operators guard their right operand.
            if self.needs_guard(e.f_right):
                if isinstance(op, lal.OpAndThen):
                    return f"(if _h : {left} then {right} else {'False' if prop else 'false'})"
                if isinstance(op, lal.OpOrElse):
                    return f"(if _h : {left} then {'True' if prop else 'true'} else {right})"
            return f"({left} {symbol} {right})"
        if isinstance(e, lal.CaseExpr):
            return self.case_expr(e, env, prop, target)
        if isinstance(e, lal.IfExpr):
            tail = (
                self.expr(e.f_else_expr, env, prop, target)
                if e.f_else_expr
                else ("True" if prop else "true")
            )
            for arm in reversed([e, *e.f_alternatives]):
                test = self.expr(arm.f_cond_expr, env)
                value = self.expr(arm.f_then_expr, env, prop, target)
                guard = "_h : " if self.needs_guard(e) else ""
                tail = f"(if {guard}{test} then {value} else {tail})"
            return tail

        value = self.reference(ref, args, env)
        if not prop:
            return self.convert(e, value, typ, target)
        return value.capitalize() if value in ("true", "false") else f"({value} = true)"

    def reference(self, ref, args, env):
        require(
            isinstance(ref, (lal.Identifier, lal.DottedName)),
            ref,
            f"unsupported expression {ref.kind_name}",
        )
        d = ref.p_referenced_decl()
        require(d is not None, ref, f"unresolved name {ref.text}")
        if isinstance(d, lal.EnumLiteralDecl):
            if d.unit == ref.p_standard_unit:
                return d.p_defining_name.text.lower()
            typ = self.type_name(d.p_parent_basic_decl, ref)
            return f"{typ}.{identifier(d.p_defining_name)}"
        if isinstance(d, lal.ComponentDecl) and isinstance(ref, lal.DottedName):
            prefix = self.expr(ref.f_prefix, env)
            return f"{prefix}.{identifier(ref.p_referenced_defining_name())}"
        if isinstance(d, (lal.ObjectDecl, lal.ForLoopVarDecl)) and d.p_defining_name in env:
            self.used_locals.add(d.p_defining_name)
            return env[d.p_defining_name]
        if isinstance(d, lal.ParamSpec):
            formal = ref.p_referenced_defining_name()
            require(formal in env, ref, "unexpected formal")
            value = env[formal]
        elif isinstance(d, (lal.ExprFunction, lal.SubpDecl, lal.ObjectDecl, lal.SubpBody)):
            target = d.p_canonical_part()
            if target == self.active[-1] and target in self.recursive:
                self.with_recursion.update(ref.parents())
                value = self.recursive[target]
            else:
                value = self.visit(target)
            if args:
                value = f"({value} {' '.join(args)})"
        else:
            require(False, ref, f"unsupported reference {ref.text}")
        return value


def translate(project_file, selector, *others):
    project = lal.GPRProject(project_file)
    # A single context gives shared declarations the same identity across roots.
    context = project.create_context()
    module = Translation(project)
    for item in (selector, *others):
        root = entry_point(project, context, item)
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
            # A legality pass would replace the project's proof report.
            "--subdirs=spark_to_lean",
            "-q",
            "-u",
            *sorted(module.sources),
        ],
        stdout=sys.stderr,
    )
    if check.returncode:
        raise Unsupported("GNATprove SPARK legality check failed")
    source = "\n\n".join(module.definitions.values())
    if module.uses_rank:
        source = RANK_SUPPORT + "\n\n" + source
    if module.with_get:
        source = GET_SUPPORT + "\n\n" + source
    if module.narrowings:
        source = NARROW_SUPPORT + "\n\n" + source
    for typ in sorted(module.narrowings):
        source = NARROWING[typ][2] + "\n\n" + source
    if module.uses_positive:
        source = POSITIVE_TYPE + "\n\n" + source
    if module.with_get or module.recursive or module.with_narrowing or module.uses_quantifiers:
        # Do not export a module with outstanding safety obligations.
        lean = subprocess.run(
            [os.environ.get("LEAN", "lean"), "-DwarningAsError=true", "--stdin"],
            input=source,
            text=True,
            capture_output=True,
        )
        if lean.returncode:
            checks = []
            if module.with_get:
                checks.append("Get requires 1 ≤ position ≤ Length (S)")
            if module.with_narrowing:
                checks.append("big integer subtype predicates must hold")
            if module.recursive:
                checks.append("recursion requires a strictly decreasing natural rank")
            if module.uses_quantifiers:
                checks.append("sequence quantifiers range over valid positions")
            raise Unsupported(
                "Lean check failed ("
                + ", ".join(checks)
                + ")\n"
                + (lean.stdout + lean.stderr).rstrip()
            )
    return source


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("-P", required=True, metavar="PROJECT")
    parser.add_argument("entry", nargs="+", metavar="FILE:NAME")
    args = parser.parse_args()
    try:
        print(translate(args.P, *args.entry))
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
