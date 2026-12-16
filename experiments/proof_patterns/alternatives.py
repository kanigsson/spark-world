"""Change proof guidance in bodies only. Keep the public specs identical."""

import re


def alternative(unit, body):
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
