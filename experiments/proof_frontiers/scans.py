"""Frozen implementations for the reverse and ASCII scan experiments."""

from count import OLD, snapshot

FAMILIES = {
    "reverse-scalar": ("suffix",),
    "reverse-block": ("contains", "range", "skipped", "suffix"),
    "ascii-scalar": ("prefix",),
    "ascii-block": ("chunk", "range", "skipped", "prefix"),
}


def region(text, start, end):
    first = text.index(start)
    return text[first : text.index(end, first) + len(end)]


def implementation(name, spec, body, isolated):
    reverse = name.startswith("reverse-")
    scalar = name.endswith("-scalar")
    header = spec[: spec.index("   function Find")]
    if reverse:
        start = "   function Reverse_Find (S :"
        if scalar:
            old = snapshot("src/fast_strings.adb", OLD)
            body = body.replace(
                region(body, start, "   end Reverse_Find;"),
                region(old, start, "   end Reverse_Find;"),
            )
        header += region(spec, start, "S (J) /= Item)));") + "\n"
        code = region(body, start, "   end Reverse_Find;")
        if not scalar:
            code = region(body, "   Scan_Size", "   end Contains;") + "\n\n" + code
    else:
        header = header.replace("Pure,", "Pure, Elaborate_Body,")
        if scalar:
            body = body.replace(
                region(body, "   function ASCII_Chunk", "   end ASCII_Chunk;\n\n"), ""
            )
            prefix = region(body, "   function ASCII_Prefix", "   end ASCII_Prefix;")
            start = region(
                prefix, "      Start : Integer", "      for I in Start .. S'Last loop"
            )
            body = body.replace(
                prefix, prefix.replace(start, "   begin\n      for I in S'Range loop")
            )
        code = region(body, "   function ASCII_Prefix", "   end ASCII_Prefix;")
        if not scalar:
            code = (
                region(body, "   Scan_Size", ";")
                + "\n\n"
                + region(body, "   function ASCII_Chunk", "   end ASCII_Chunk;")
                + "\n\n"
                + code
            )
    if isolated:
        spec = header + "end Fast_Strings;\n"
        body = body[: body.index("   --  Reduce")] + code + "\nend Fast_Strings;\n"
    return spec, body


# Change only the skipped region invariant, or give the prover a cut
# between testing the current block and updating the boundary.
EDITS = {
    "reverse-block": {
        "original": "for all J in S'Range => (if J > Stop then S (J) /= Item)",
        "exists": "not (for some J in S'Range => J > Stop and then S (J) = Item)",
        "bounds": "if Stop < S'Last then (for all J in Stop + 1 .. S'Last => S (J) /= Item)",
        "advance": "         Stop := Stop - Scan_Size;",
        "assert": "for all J in Stop - (Scan_Size - 1) .. S'Last => S (J) /= Item",
    },
    "ascii-block": {
        "original": "for all J in S'First .. Start - 1 => S (J) <= ASCII.DEL",
        "exists": "not (for some J in S'First .. Start - 1 => S (J) > ASCII.DEL)",
        "bounds": "for all J in S'Range => (if J < Start then S (J) <= ASCII.DEL)",
        "advance": "         Start := Start + Scan_Size;",
        "assert": "for all J in S'First .. Start + (Scan_Size - 1) => S (J) <= ASCII.DEL",
    },
}


def reformulate(code, base, form):
    edit = EDITS[base]
    if base == "ascii-block" and form == "bit":
        old = "((Bits < 128)"
        new = "(((Bits and 16#80#) = 0)"
    elif form == "assert":
        old = edit["advance"]
        new = "         pragma Assert (" + edit["assert"] + ");\n" + old
    else:
        old = edit["original"]
        new = edit[form]
    if code.count(old) != 1:
        raise ValueError(f"expected a unique {old} in {base}")
    return code.replace(old, new)


def fragments(code, base):
    # Scan_Size and the helper are not always adjacent to the operation.
    # Replace only complete subprograms, leaving other clients untouched.
    if base.startswith("reverse-"):
        helper, op = "Contains", "Reverse_Find"
    else:
        helper, op = "ASCII_Chunk", "ASCII_Prefix"
    for unit in [helper, op] if base.endswith("-block") else [op]:
        yield region(code, "   function " + unit + " ", "   end " + unit + ";")
