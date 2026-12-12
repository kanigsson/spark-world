# DIMACS CNF

`SAT.DIMACS.Parse` takes the file bytes as a one-based string. For example,

```text
c Two clauses
p cnf 3 2
1 -2 0
3 0
```

returns three variables, literals `[1, -2, 3]` and clause ends `[2, 3]`.
Only the slices `1 .. Literal_Count` and `1 .. Clause_Count` on `Success`
are solver inputs. Both buffers are caller-owned and one-based. Each can be
sized to half the input length plus one, capped at the corresponding
library limit. A null buffer with bounds `1 .. 0` is valid.

## Accepted syntax

- A single header line `p cnf N M` declares the number of variables and
  clauses. Fields are separated by spaces or tabs. Leading and trailing
  spaces and tabs are allowed. Line endings can be LF, CRLF or CR.
- Blank lines and lines whose first nonblank byte is `c` are ignored,
  including before the header and after the last clause. Inline comments
  are invalid. The last line can end at EOF.
- Body integers are separated by spaces, tabs or line endings. A clause
  can span lines and one line can contain several clauses. Every clause
  ends with a zero. Exactly M clauses must be present.
- Numbers use ASCII decimal digits. Leading zeroes are allowed. Only a
  nonzero literal can have a minus sign. A plus sign is invalid.
  Literal magnitudes must be in `1 .. N`. Variables can go unused.
- Duplicates and complementary literals are preserved. Zero clauses
  represent true. A zero with no preceding literals in its clause
  represents an empty disjunction and makes the formula false.

`Invalid_Input` indicates a syntax or range error. `Capacity_Exceeded`
indicates that a number exceeds the library limit, the header requires
more clause slots than supplied, or another literal would exceed the
available storage or library limit. Parsing stops on the first detected
error. A capacity error makes no claim about the rest of the input.

## Proof boundary

The grammar is defined by the pure header reader and single-token transition
in [the parser](src/sat-dimacs.adb). Both the parser and the ghost
specification use these functions. Decimal values are specified as a
base-ten fold and comment skipping as a character-by-character state
machine. The `Describes` postcondition replays the input independently of
the output buffers. It relates each nonzero token to the corresponding
literal, each zero to the cumulative literal count, and the stopping step
to the returned counts and status. Successful output also satisfies
`SAT.Valid`.

The production parser scans once and initializes both supplied buffers.
With executable contracts enabled, ghost code repeatedly replays prefixes
and uses recursion. Keep those tests small. File I/O and buffer allocation
belong to the client.
