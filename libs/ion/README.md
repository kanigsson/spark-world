# ion

Amazon Ion binary 1.0 reader and writer, plus an escaped, indented text writer.
This is the transport library for shell commands exchanging structured values;
the first client is [ion-display](../../apps/display).

The library is SPARK. Silver proof covers absence of runtime errors,
initialization/data flow and termination. It does not prove format conformance
or round-trip equivalence; independent tests cover those properties. There are
no proof assumptions or justified unproved checks in the codec.

## Data model and encoding

All Ion value kinds are supported: typed nulls, booleans, arbitrary-precision
integers and decimals, IEEE binary32/binary64 floats (including signed zero,
infinities and NaNs), timestamps, strings, symbols, blobs, clobs, lists,
S-expressions and structs. Repeated fields and ordered annotations are retained.
Text input is deferred. The APIs use String as an array of bytes, not a locale
encoding. UTF-8 validation comes from [unicode_text](../../libs/unicode_text).
Timestamp validation uses the Gregorian month lengths from
[civil_time](../../libs/civil_time). Ion retains its own timestamp
precision and fractional digits.

`Ion.Binary.Next` is the wire cursor: it emits container boundaries, scalars
and version markers, with scalar payloads described by offsets into the caller's
stable input. It validates encoding structure and scalar representations.
`Ion.Reader.Next` adds symbol semantics and returns only user events: it applies
local symbol tables, appends, resets and unknown local slots, checks SIDs, and
hides system values. Use this layer when consuming user data.

`Ion.Binary.Write` appends one value from its raw binary representation, checking
it before reporting success. Container payloads are encoded children; struct
fields consist of a VarUInt SID followed by an encoded value. Integer payloads
are unsigned big-endian magnitudes; the Negative flag supplies their sign.
Decimal and timestamp payloads follow the
[Ion binary specification](https://amazon-ion.github.io/ion-docs/docs/binary.html).
Numbers
are not narrowed to machine integers. `Ion.Binary.Annotate` wraps exactly one
unannotated value; it rejects padding and nested annotation wrappers.

`Ion.Symbols.Intern` assigns/reuses the first known SID, including system
symbols. `Write_Table` serializes the local table, ready to precede values using
those SIDs. Write `Ion.Version_Marker` at the beginning of each binary stream.
For example, a string value with no local symbols needs only:

```ada
Ion.Buffers.Append (Buffer, Used, Ion.Version_Marker, Status);
Ion.Binary.Write (Ion.String_Kind, "hello", Buffer, Used, Status);
```

`Ion.Builders` adds a convenience writer for nested containers and ordinary
string/blob/symbol/unsigned-integer/boolean values. The caller provides the
buffer and state; field names and symbols are interned automatically. Open and
Close containers, then write the state's symbol table before values using new
SIDs. Clear retains symbols between records. The lower-level binary API remains
available for every scalar representation and arbitrary annotation sequences.

`Ion.Text.Write_Event` converts reader events to readable, valid Ion text.
Strings and symbols escape controls and non-ASCII scalars, and clobs escape raw
bytes. Floats are rendered through an exact integer calculation, preserving
their value without an unchecked conversion or a decimal precision guess.

`Ion.Documents` indexes one stable top-level binary value for bounded field and
subtree navigation. It retains offsets into caller-owned bytes. Its typed
profile option recursively rejects duplicate field-name text and unknown field
names. `Copy_Value` preserves scalar payloads and annotations while translating
symbol IDs into another builder's symbol context, including unknown local slots.
The index holds at most 8,192 nodes; malformed input and exhaustion are statuses.

## Streaming and limits

The core has no heap, recursion, OS dependency or mutable package state.
The caller owns input/output buffers and parser state. The input stays stable
while a value is being walked; offsets are zero based. Stop after any error.
After End_Stream at depth zero, `Reader.Refill` accepts a new top-level encoding
while retaining symbols and the active version. Binary.Write and Binary.Annotate
roll back Used on failure; bytes past Used are scratch space. Builder clients
stop after an error and Clear before restarting a record, retaining the symbol
context.

`Binary.Encoded_Length` incrementally recognizes a top-level header before the
body is available. The ion-display adapter uses it to buffer one top-level value
at a time. The stream itself has no total-size limit. Ion binary 1.0 container
lengths precede contents, so nested values must be sized or buffered by writers.

The explicit core bookkeeping limits are 128 nested containers, 32 annotations
per value, 4,096 local symbols and 262,144 bytes of local symbol text. Structural
lengths and SIDs fit Natural. Exact scalar text conversion has a 32,768-digit
scratch limit; timestamp components use years 1..9999 and a Natural-sized
fraction exponent. Caller-provided output capacity also bounds rendering.
Exceeding a limit reports Resource_Limit; it never rounds a number to fit.

There is currently no external shared-symbol-table catalog. Imports that need
one report Missing_Symbol_Table. Empty, nameless and system-table imports are
ignored as specified. Unknown *local* symbol slots are preserved as symbol zero.

## Build and verification

Use one matching compiler/prover installation for the project and dependencies.
Developer-specific binary locations belong in an ignored local.mk. The
formatter version comes from [toolchain.mk](../../tools/toolchain.mk).

```sh
make build
make test
make prove
make flow
make format-check
```

Builds and tests keep runtime checks and contracts enabled. The proof target
uses SPARK Pro from the environment and analyzes this library; dependencies
retain their own proof targets. No codec source is outside SPARK.
SPARKlib is treated as externally built, using its installed contracts, as in
unicode_text's proof target. A whole-dependency analysis currently includes
three unproved range checks in SPARKlib's own floating-point lemmas; these are
outside this library's Silver claim.

Validated on 2026-10-18: all checks in the Ion sources proved, including
termination, with no assumptions or justifications. The scoped aggregate run
reported 3,304 proved checks and no unproved checks. The flow target passed.

The ordinary suite needs Python's standard library only. It includes Ada API
checks, writer/framing checks and hashes for 183 vendored official binary
fixtures. [ion-display's tests](../../apps/display/tests/test_display.py) execute
those fixtures through the OS adapter: 86 valid fixtures succeed, the remaining
valid fixture explicitly requires a missing catalog, and 96 malformed fixtures
are rejected. The fixture revision, hashes and license are in tests/fixtures.

Independent comparisons use the pinned test dependency in tests/requirements.txt:

```sh
python3 -m venv /tmp/ion-reference
/tmp/ion-reference/bin/pip install -r tests/requirements.txt
make test-reference PYTHON=/tmp/ion-reference/bin/python
```

This checks generated writer output with Amazon Ion Python. The ion-display suite
also compares rendered values, including both float widths, duplicate fields,
annotations, large numbers, typed nulls and timestamps. Its reference reader
falls back to Python when native numeric limits are exceeded.
