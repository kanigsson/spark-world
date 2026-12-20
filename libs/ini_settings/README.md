# Ini_Settings

`Lookup (Source, Section, Key)` searches an immutable String. The empty
section name selects entries before the first section. Names are case
sensitive. Repeated sections are allowed and the last matching assignment
wins. A malformed line anywhere in the snapshot takes precedence over
a match.

- Lines end at LF or at end of input. Space, tab and CR are trimmed at
  both ends of lines, names and values. CRLF works without conversion.
- Empty lines and lines starting with `#` or `;` after trimming are ignored.
  A section header encloses a nonempty name in brackets. Nested brackets
  and trailing text are errors.
- The first `=` separates a nonempty key from its value. Subsequent
  delimiters, quotes and comment markers are ordinary data.
- On `Found`, use `Text (Source, Result.Value)` on the same snapshot.
  An empty string is a present value. `Missing` has no value. On
  `Malformed`, `Error_Offset` counts bytes before the first bad line.

Each lookup walks the snapshot once. The contracts relate it to a fold
over the line grammar. For a custom single-pass reader, `Decode` accepts
a byte span and returns the kind and field spans of one line. Input
and output offsets start at zero even for slices.

Run `make test prove` with the [pinned tools](../../tools/toolchain.mk).
The parser shares delimiter scanning with [Ore](../../libs/ore) and
byte operations with [Fast_Strings](../../libs/fast_strings).
