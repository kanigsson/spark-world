"""UTF-8 and bidirectional substring experiments on the frozen library."""

from collections import Counter

from count import snapshot

# Only the new operation-specific guidance varies. Keep the four invariants
# of ASCII_Prefix and its helper and the eight byte-search/filter invariants.
FAMILIES = {
    "utf8-scalar": ("prefix",),
    "utf8-block": ("valid", "range", "prefix"),
    "substring-scalar": ("prefix", "suffix"),
    "substring-block": ("window", "outside", "anchor", "shrink", "excluded"),
}

UTF8 = """   function Is_UTF8 (S : String) return Boolean is
   begin
      if not Complete (S) then
         return False;
      end if;
      for I in S'Range loop
         if not Valid_At (S, I) then
            return False;
         end if;
         pragma Loop_Invariant (for all J in S'First .. I => Valid_At (S, J));
      end loop;
      return True;
   end Is_UTF8;
"""

SUBSTRING = """   function Find (S, Pattern : String) return Natural is
   begin
      if Pattern'Length = 0 or else Pattern'Length > S'Length then
         return 0;
      end if;
      for I in S'First .. S'Last - (Pattern'Length - 1) loop
         if S (I .. I + (Pattern'Length - 1)) = Pattern then
            return I;
         end if;
         pragma
           Loop_Invariant
             (for all J in S'First .. I => not Matches (S, Pattern, J));
      end loop;
      return 0;
   end Find;

   function Reverse_Find (S, Pattern : String) return Natural is
   begin
      if Pattern'Length = 0 or else Pattern'Length > S'Length then
         return 0;
      end if;
      for I in reverse S'First .. S'Last - (Pattern'Length - 1) loop
         if S (I .. I + (Pattern'Length - 1)) = Pattern then
            return I;
         end if;
         pragma
           Loop_Invariant
             (for all J in I .. S'Last => not Matches (S, Pattern, J));
      end loop;
      return 0;
   end Reverse_Find;
"""


def region(text, start, stop):
    i = text.index(start)
    return text[i : text.index(stop, i)]


def implementation(base, isolated):
    spec = snapshot("src/fast_strings.ads")
    body = snapshot("src/fast_strings.adb")
    head = spec[: spec.index("   function Find")]
    top = body[: body.index("   --  Reduce")]
    if base.startswith("utf8-"):
        if base == "utf8-scalar":
            body = body.replace(
                region(body, "   function Valid_Block", "   --------------------"),
                UTF8 + "\n",
            )
        if isolated:
            spec = head + region(spec, "   --  Every byte", "   --  Change only")
            deps = ""
            if base == "utf8-block":
                deps = region(body, "   Scan_Size", "   function Contains") + region(
                    body, "   function ASCII_Chunk", "   function Is_ASCII"
                )
            body = (
                top
                + deps
                + region(body, "   --  A lead byte", "   --------------------")
            )
    else:
        if base == "substring-scalar":
            body = body.replace(
                region(body, "   --  Test a block", "   -----------"), SUBSTRING + "\n"
            )
        if isolated:
            if base == "substring-scalar":
                spec = head + region(
                    spec, "   --  An empty pattern", "   --  Reference count"
                )
                body = top + SUBSTRING
            else:
                spec = spec[: spec.index("   --  Reference count")]
                body = region(body, "with Interfaces", "   -----------\n   -- Count --")
    if isolated:
        spec += "end Fast_Strings;\n"
        body = body.rstrip() + "\nend Fast_Strings;\n"
    return {
        "src/fast_strings.ads": spec,
        "src/fast_strings.adb": body,
        "fast_strings.gpr": snapshot("fast_strings.gpr"),
    }


def frozen(base):
    return {"utf8-block": 4, "substring-block": 8}.get(base, 0)


def safety_checks(op, base, variants):
    """Require the checks common to every deletion for this body."""
    index = {"VC_INDEX_CHECK"}
    bounds = {"VC_OVERFLOW_CHECK", "VC_RANGE_CHECK"}
    calls = {"VC_PRECONDITION", "VC_RANGE_CHECK"}
    if op in ("Search", "Valid_Block", "ASCII_Prefix", "May_Match"):
        return index | bounds | calls
    if op in ("Find", "Reverse_Find"):
        if base == "substring-scalar":
            return bounds
        # Only the byte overloads have a loop variant in this package.
        return index | bounds | calls if variants else {"VC_RANGE_CHECK"}
    if op == "Is_UTF8":
        return calls | bounds if base == "utf8-block" else calls
    if op in ("Contains", "ASCII_Chunk", "Valid_At", "Byte_At"):
        return index
    return {
        "May_Match.Possible": index | bounds,
        "Matches": bounds,
        "Complete": index | {"VC_OVERFLOW_CHECK"},
        "Valid_UTF8": calls,
        "Needs_Trail": set(),
        "Allowed": set(),
    }[op]


def inspect(data, base, kept):
    from research import gnat

    # One entry per body. Overloads share a name in .spark, so compare a
    # multiset of per-entity obligations instead of merging checks by name.
    if base.startswith("utf8-"):
        entries = [
            (op, 0, 0, 0)
            for op in (
                "Byte_At",
                "Needs_Trail",
                "Allowed",
                "Valid_At",
                "Valid_UTF8",
                "Complete",
            )
        ]
        entries.append(("Is_UTF8", 1, len(kept - {"valid"}), int(base == "utf8-block")))
        if base == "utf8-block":
            entries.extend(
                [
                    ("ASCII_Prefix", 1, 3, 1),
                    ("ASCII_Chunk", 1, 1, 0),
                    ("Valid_Block", 1, int("valid" in kept), 0),
                ]
            )
    else:
        entries = [
            ("Matches", 0, 0, 0),
            ("Find", 1, int("prefix" in kept), 0),
            ("Reverse_Find", 1, int("suffix" in kept), 0),
        ]
        if base == "substring-block":
            entries.extend(
                [
                    ("Find", 1, 3, 1),
                    ("Reverse_Find", 1, 3, 1),
                    ("Contains", 1, 1, 0),
                    ("Search", 1, len(kept), 2),
                    ("May_Match", 1, 0, 0),
                    ("May_Match.Possible", 1, 1, 0),
                ]
            )
    names, checks = gnat.checked_unit(
        data, {"Fast_Strings"} | {"Fast_Strings." + e[0] for e in entries}
    )
    observed = []
    for n, kind in data["spark"].items():
        op = names[int(n)]
        if op == "Fast_Strings" or kind != "all":
            continue
        rules = Counter(c["rule"] for c in checks if c["entity"] == int(n))
        if (
            rules["SUBPROGRAM_TERMINATION"] != 1
            or rules["VC_LOOP_INVARIANT_INIT"] != rules["VC_LOOP_INVARIANT_PRESERV"]
        ):
            raise ValueError(f"incomplete termination or invariant checks for {op}")
        op = op.removeprefix("Fast_Strings.")
        required = safety_checks(op, base, rules["VC_LOOP_VARIANT"])
        if required - rules.keys():
            raise ValueError(f"{op} missing {required - rules.keys()}")
        observed.append(
            (
                op,
                rules["VC_POSTCONDITION"],
                rules["VC_LOOP_INVARIANT_INIT"],
                rules["VC_LOOP_VARIANT"],
            )
        )
    if Counter(entries) != Counter(observed):
        raise ValueError(
            f"missing {Counter(entries)-Counter(observed)}, extra {Counter(observed)-Counter(entries)}"
        )
    return len(checks), gnat.unproved(names, checks)


def rewrite(body, base):
    """Keep the line count fixed so GNAT's exception paths stay comparable."""
    if base == "utf8-block":
        old = """(for all J in S'Range =>
                (if J - S'First < Done then Valid_At (S, J)))"""
        new = """(for all J in S'First .. S'First - 1 + Done =>
                Valid_At (S, J))"""
        if body.count(old) != 1:
            raise ValueError("unexpected validated prefix")
        return body.replace(old, new)
    if base == "substring-block":
        old = "(if J not in Lo .. Hi then not Matches (S, Pattern, J))"
        if body.count(old) != 2:
            raise ValueError("expected both search windows")
        return body.replace(
            old, "(if J < Lo or J > Hi then not Matches (S, Pattern, J))"
        )
    raise ValueError(base)


def target(body, base):
    """The same source region is present in the proof and library builds."""
    if base == "substring-block":
        return region(body, "   function Search ", "   function Find (S, Pattern")
    if base == "substring-scalar":
        start, end = "   function Find (S, Pattern", "   end Reverse_Find;"
    else:
        start = (
            "   function Valid_Block" if base == "utf8-block" else "   function Is_UTF8"
        )
        end = "   end Is_UTF8;"
    i = body.index(start)
    return body[i : body.index(end, i) + len(end)]
