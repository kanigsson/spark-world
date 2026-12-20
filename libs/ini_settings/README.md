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

## Typed values

`Ini_Settings.Typed.Read (Source, Section, Key, Kind)` returns a
discriminated `Reading`. Use `As_Boolean` for `true` and `false`,
`As_Integer` for signed decimal 64-bit numbers, `As_Choice` for
`never`, `auto` and `always`, or `As_Path` for nonempty bytes without
NUL. All spellings are case sensitive. The choices come from
[Command_Choices](../../libs/command_protocol/args/command_choices.ads).

Check for `Status in Failure` before applying a default. `Syntax_Error`
points to the first malformed line. `Invalid_Value` points to the value
start or the first invalid digit, and `Out_Of_Range` to the digit causing
overflow. A missing digit can be reported at the end of the input.
An empty assignment is invalid for every typed reader.

For example, given `R := Read (Source, "server", "port", As_Integer)`,
`Value_Or (R, 8080)` uses 8080 only when `R.Status = Unset`. A present
`auto` remains distinct from a missing choice. `Path_Or (Source, R, ".")`
for an `As_Path` reading preserves spelling. Pass `Normalize => True` to
normalize the selected path lexically. The caller supplies the same
snapshot for lookup and extraction.
