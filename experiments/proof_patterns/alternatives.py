"""Vary proof guidance in the small examples or one API postcondition."""

import re


def alternative(unit, body):
    if unit == "permutations":
        for fragment in [
            "Unique (A, B);",
            "Original : constant String := S\n      with Ghost;",
            "Unique (Original, S);",
        ]:
            if body.count(fragment) != 1:
                raise ValueError(f"unexpected uniqueness proof: {fragment}")
            body = body.replace(fragment, "\n" * fragment.count("\n"))
        return body

    if unit == "suffixes":
        for prop in ["Total = Hits (S, I, X)", "Is_First (S, I, X, Position)"]:
            if body.count(prop) != 1:
                raise ValueError(f"unexpected suffix invariant: {prop}")
            goal = prop.replace(", I,", ", From,")
            body = body.replace(prop, f"if I = From then {goal}")
        return body

    if unit == "searches":
        for interval in ("S'First .. I", "I .. S'Last"):
            direct = f"for all K in {interval} => S (K) /= X"
            if body.count(direct) != 1:
                raise ValueError(f"unexpected search invariant: {direct}")
            body = body.replace(direct, f"not (for some K in {interval} => S (K) = X)")
        return body

    if unit == "overlaps":
        # Leave the second write in place, removing the snapshot and assertion.
        declaration = "declare\n         Middle : constant String := S\n         with Ghost;\n      begin"
        if body.count(declaration) != 2:
            raise ValueError("unexpected intermediate snapshots")
        body = body.replace(declaration, "\n" * declaration.count("\n"))
        body, count = re.subn(
            r"pragma\s+Assert\s*\([^;]*Middle[^;]*;\s+end;",
            lambda m: "\n" * m.group().count("\n"),
            body,
        )
        if count != 2:
            raise ValueError("unexpected intermediate assertions")
        return body

    if unit == "accounting":
        # Remove each lemma call together with its ghost snapshot.
        for fragment, count in [
            ("Before : constant Bitmap := B\n      with Ghost;", 2),
            ("Marked (Before, B, At_Slot);", 1),
            ("Marked (B, Before, Source);", 1),
        ]:
            if body.count(fragment) != count:
                raise ValueError(f"unexpected accounting guidance: {fragment}")
            body = body.replace(fragment, "\n" * fragment.count("\n"))
        return body

    if unit == "sliding":
        # State the same properties in the formal parameters' coordinates.
        edits = [
            ("J in From .. Last", "J in Block'Range"),
            ("J in From .. From - 1 + I", "J in 1 .. I"),
            ("S (J) = A and S (J + Gap) = B", "Left (J) = A and Right (J) = B"),
            ("S (J) in '0' .. '9'", "Field (J) in '0' .. '9'"),
        ]
        for before, after in edits:
            if body.count(before) != 2:
                raise ValueError(f"unexpected sliding helper: {before}")
            body = body.replace(before, after)
        return body

    remove = {
        "witnesses": ["A (Winner) = Best", "A (Where) < A (Where - 1)"],
        "subtotals": ["Natural (Part) <=", "Natural (Used) <="],
        "prefixes": ["Total = Rank", "Best = Peak"],
        "frames": ["if J not in First .. I", "if J > I"],
        "fields": [
            "Y = X / 2**Offset",
            "Y = X / 2**Bits",
            "(Y and Mask) =",
            "Shift_Left (Y, Bits) =",
        ],
    }[unit]
    # Only remove complete pragmas. Leave blank lines for stable diagnostics.
    removed = []

    def drop(match):
        text = match.group()
        found = [key for key in remove if key in text]
        if found:
            removed.extend(found)
            return "\n" * text.count("\n")
        return text

    result = re.sub(r"pragma\s+(?:Loop_Invariant|Assert)\s*\([^;]*?\);", drop, body)
    if sorted(removed) != sorted(remove):
        raise ValueError(f"unexpected {unit} guidance: {removed}")
    return result


FUNCTIONAL = "Model (V) = Append (Model (V)'Old, X)"
PREDICATE = "Is_Append (Model (V)'Old, X, Model (V))"
CONTRACTS = {
    "functional": FUNCTIONAL,
    "predicate": PREDICATE,
    "enriched": f"{FUNCTIONAL}\n       and {PREDICATE}",
}


def push_contract(spec, variant):
    original = f"Post => {FUNCTIONAL};"
    if spec.count(original) != 1:
        raise ValueError("unexpected Push contract")
    return spec.replace(original, f"Post => {CONTRACTS[variant]};")


DELTA = "Model (V) = (Model (V'Old) with delta I => X)"
POINTWISE = """Model (V)'Length = Model (V'Old)'Length
       and then (for all K in Model (V'Old)'Range =>
                   Model (V) (K) = (if K = I then X else Model (V'Old) (K)))"""
UPDATES = {"delta": DELTA, "pointwise": POINTWISE}


def replace_contract(spec, variant):
    original = f"Post => {DELTA};"
    if spec.count(original) != 1:
        raise ValueError("unexpected Replace contract")
    return spec.replace(original, f"Post => {UPDATES[variant]};")


def model_invariant(body):
    """Use model indexing in Fill's invariant, retaining the Element post."""
    prefix, start, loop = body.partition("for I in First .. Last loop")
    if not start:
        raise ValueError("missing Fill loop")
    for vector in ("V", "V'Loop_Entry"):
        call = f"Element ({vector}, K)"
        if loop.count(call) != 1:
            raise ValueError(f"unexpected Fill invariant: {call}")
        loop = loop.replace(call, f"Model ({vector}) (K)")
    return prefix + start + loop


def copy_element(body):
    """Observe the vector through Element in both reads of the invariant."""
    for vector in ("B.V", "B'Loop_Entry.V"):
        read = f"Vectors.Model ({vector}) (K)"
        if body.count(read) != 1:
            raise ValueError(f"unexpected Copy invariant: {read}")
        body = body.replace(read, f"Vectors.Element ({vector}, K)")
    return body


def copy_whole(spec):
    """Expose the model and its observer laws only in the whole-model API."""
    edits = [
        ("private with Vectors;", "with Copy_Models;\nprivate with Vectors;"),
        (
            "   function Length (B : Buffer) return Natural;",
            """   function Model (B : Buffer) return String
   with Ghost, Post => Model'Result'First = 1 and Model'Result'Length <= 100;

   function Length (B : Buffer) return Natural
   with Post => Length'Result = Model (B)'Length;""",
        ),
        (
            "with Pre => K <= Length (B);",
            "with Pre => K <= Length (B), Post => Element'Result = Model (B) (K);",
        ),
        (
            """Length (B) = Length (B'Old)
       and then (for all K in 1 .. Length (B'Old) =>
                   Element (B, K)
                   = (if K >= First and then K - First < S'Length
                      then S (S'First + (K - First))
                      else Element (B'Old, K)));""",
            "Model (B) = Copy_Models.Updated (Model (B'Old), First, S);",
        ),
        (
            "   function Length (B : Buffer) return Natural\n   is",
            """   function Model (B : Buffer) return String is (Vectors.Model (B.V));

   function Length (B : Buffer) return Natural
   is""",
        ),
    ]
    for old, new in edits:
        if spec.count(old) != 1:
            raise ValueError(f"unexpected Copy interface: {old}")
        spec = spec.replace(old, new)
    return spec


MODEL_EQUALITY = "Model (A) = Model (B)"
POINTWISE_EQUALITY = """Model (A)'Length = Model (B)'Length
       and then (for all K in Model (A)'Range =>
                   Model (A) (K) = Model (B) (K))"""
REVERSE_GOALS = {
    "reverse-model": MODEL_EQUALITY,
    "reverse-pointwise": POINTWISE_EQUALITY,
}


def reverse_goal(spec, variant):
    original = f"Post => {MODEL_EQUALITY};"
    if spec.count(original) != 1:
        raise ValueError("unexpected Compare contract")
    return spec.replace(original, f"Post => {REVERSE_GOALS[variant]};")


def sorted_contract(spec, variant):
    """Move only the order guarantee between the type and the operations."""
    if variant not in ("sorted-invariant", "sorted-operations"):
        raise ValueError(f"unknown sorted vector variant: {variant}")
    invariant = (
        "end record\n   with Type_Invariant => Sorted (Vector.Data (1 .. Vector.N));"
    )
    edits = [(invariant, "end record;")]
    for pre, post in [
        (
            "Fits (Contents (V), I, X)",
            "Inserted (Contents (V)'Old, Contents (V), I, X)",
        ),
        ("I <= Contents (V)'Length", "Deleted (Contents (V)'Old, Contents (V), I)"),
    ]:
        edits.append(
            (f"Pre  => {pre},", f"Pre  => Sorted (Contents (V)) and then {pre},")
        )
        edits.append(
            (f"Post => {post};", f"Post => {post} and then Sorted (Contents (V));")
        )
    for old, new in edits:
        if spec.count(old) != 1:
            raise ValueError(f"unexpected sorted vector contract: {old}")
        if variant == "sorted-operations":
            spec = spec.replace(old, new)
    return spec


def omit_order(spec):
    """Remove the premise from the two callers, keeping the model lemmas."""
    premise = "Sorted (Contents (V))\n       and then "
    if spec.count(premise) != 2:
        raise ValueError("unexpected sorted client preconditions")
    return spec.replace(premise, "")


ACCEPTANCE = """Post =>
       Accepted = (Length (V'Old) < Capacity)
       and then (if Accepted
                 then Model (V) = Append (Model (V'Old), X)
                 else Model (V) = Model (V'Old));"""
CAPACITY_CASES = """Contract_Cases =>
       (Length (V) < Capacity =>
          Accepted and then Model (V) = Append (Model (V'Old), X),
        Length (V) = Capacity =>
          not Accepted and Model (V) = Model (V'Old));"""
ATTEMPTS = {"capacity-post": ACCEPTANCE, "capacity-cases": CAPACITY_CASES}


def attempt_contract(spec, variant):
    if spec.count(ACCEPTANCE) != 1:
        raise ValueError("unexpected Try_Push contract")
    return spec.replace(ACCEPTANCE, ATTEMPTS[variant])


RANK_STEP = """   procedure Rank_Step (S : String; N : Positive)
   with
     Ghost,
     Pre  => S'First = 1 and N <= S'Length,
     Post => Rank (S, N) = Rank (S, N - 1) + Boolean'Pos (S (N) = '1');

   procedure Rank_Step (S : String; N : Positive) is null;

"""
PEAK_STEP = """   procedure Peak_Step (S : Samples; N : Natural)
   with
     Ghost,
     Pre  => S'First = 1 and N <= S'Length,
     Post =>
       Peak (S, N) = (if N = 0 then 0 else Natural'Max (Peak (S, N - 1), S (N)));

   procedure Peak_Step (S : Samples; N : Natural) is null;

"""


def prefix_steps(body, *, lemmas, hidden):
    """Vary only the proof of a single step in the two prefix traversals."""
    edits = []
    if lemmas:
        edits.extend(
            [
                ("   function Resume", RANK_STEP),
                ("   function Maximum", PEAK_STEP),
                ("         if S (Done + I)", "         Rank_Step (S, Done + I);\n"),
                ("      for I in S'Range loop", "      Peak_Step (S, 0);\n"),
                ("         if S (I) > Best", "         Peak_Step (S, I);\n"),
            ]
        )
    if hidden:
        for decl, model in [
            ("      Total : Natural", "Rank"),
            ("      Best : Natural", "Peak"),
        ]:
            edits.append(
                (
                    decl,
                    f'      pragma Annotate (GNATprove, Hide_Info, "Expression_Function_Body", {model});\n',
                )
            )
    for anchor, extra in edits:
        if body.count(anchor) != 1 or extra in body:
            raise ValueError(f"unexpected prefix guidance at {anchor}")
        body = body.replace(anchor, extra + anchor)
    return body
