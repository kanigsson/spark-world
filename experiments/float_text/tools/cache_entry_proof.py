"""Fill in the local names and table arguments from a GNATprove Coq VC."""

import re
from pathlib import Path


def temporary_rewrites(context):
    axioms = re.findall(r"Axiom (temp___result_\d+'def\d*) :\s*(.*?)\.\n", context, re.S)
    rules = []
    for name, body in axioms:
        if body.startswith("forall"):
            arity = len(re.findall(r"\([^)]*:[^)]*\)", body.split(",", 1)[0]))
            variables = " ".join(f"x{i}" for i in range(arity))
            projection = f"(fun {variables} => proj1 ({name} {variables}))"
        else:
            projection = f"(proj1 {name})"
        rules.append("rewrite " + projection)
    return "Ltac temps := repeat first [" + " | ".join(rules) + "].\n"


def table_arguments(context, template):
    definition = context.split("Axiom table__def_axiom :", 1)[1].split("Axiom def_axiom :", 1)[0]
    aggregate = definition.split(" in\n", 1)[1]
    records = re.findall(
        r"\(us_rep'mk\s+\(us_split_fields'mk\s+\(of_rep (rliteral\d*)\)\s+"
        r"\(of_rep1 (rliteral\d*)\)\s+(rliteral\d*)\s+Init.Datatypes.(true|false)\s+"
        r"Init.Datatypes.(true|false)\)\)", aggregate)
    if len(records) != 667:
        raise ValueError("unexpected number of Why3 aggregate arguments")
    arguments = ["(us_rep'mk (us_split_fields'mk (of_rep %s) (of_rep1 %s) %s %s %s))" % row
                 for row in records]
    rows = "pose proof (def_axiom " + "\n".join(arguments) + ") as Rows."
    axioms = re.findall(r"Axiom (rliteral_axiom\d*) : \(\((t'int1?) (rliteral\d*)\) =", context)
    literals = "Ltac literal := lazymatch goal with\n" + "\n".join(
        f"| |- {view} {word} = _ => exact {axiom}" for axiom, view, word in axioms) + "\nend."
    return template.replace("@ROWS@", rows).replace("@LITERALS@", literals)


def proof_body(context, name):
    directory = Path(__file__).resolve().parents[1] / "coq"
    template = (directory / f"{name}.proof").read_text()
    normalized = (directory / "normalized.proof").read_text()
    if "Axiom numerator__def_axiom1 :" in context:
        normalized = normalized.replace("rewrite numerator__def_axiom,", "rewrite numerator__def_axiom1,")
    if name == "cache_entry":
        template = table_arguments(context, template)
    modules = "ZArith Lia Bool CacheRow CacheBounds CachePacking FloorSum"
    if name == "all_words":
        modules += " AllScales"
    if name in ("window", "recovery"):
        modules += " FormatterProjection FormatterGrid RoundingWindow"
        template = template.replace("@LOG@", normalized.split("assert (Round", 1)[0])
        for fragment in ("floor", "num", "word", "code", "boundary"):
            part = (directory / f"{fragment}.proof").read_text()
            template = template.replace(f"@{fragment.upper()}@", part)
    if name == "recovery":
        modules += " ParserGrid ParserCell DecimalUnits"
        names = "MB More Raw Skew Ulp Grid Exponent Kmin Coeff Lmax Digits Inside Normalized Shift Restore S Min WhenNormal Exact Result".split()
        pattern = "Mag"
        for part in names:
            pattern = f"[{pattern} {part}]"
        template = template.replace("@INTRO@", f"intros {pattern}.")
        hidden = re.search(r"Axiom (temp___result_\d+'def) :\s*\(temp___result_\d+ = \(hidden p\)\)", context)[1]
        template = template.replace("@HIDDEN@", f"destruct {hidden} as [E H]. now rewrite E in H.")
    aliases = "Local Notation bv_equal := bool_eq.\n" if name == "recovery" else ""
    return (aliases + f"Require Import {modules}.\nOpen Scope Z_scope.\n"
            + temporary_rewrites(context) + template.replace("@ROUND@", normalized))
