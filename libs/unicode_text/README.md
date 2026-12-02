# Unicode Text

`Unicode_Text` works with UTF-8 bytes in ordinary Ada strings and with
fixed-capacity bounded strings. It also provides an owning string with explicit
reclamation and optional automatic growth. Byte offsets are zero-based relative to the
start of the input, including when the Ada string has a lower bound other
than 1. Scalar positions are one-based.

| Package | Operations |
| --- | --- |
| `Unicode_Text` | Unicode code points and scalar values. The scalar subtype excludes surrogates. |
| `Unicode_Text.UTF_8` | Strict UTF-8 validation with the byte offset of the first malformed sequence, ASCII detection, encoded widths, single-scalar encoding and decoding, and scalar append into a caller-provided buffer. |
| `Unicode_Text.UTF_8` | Byte and scalar lengths, indexed scalar access, forward cursors, half-open byte spans, and slices by span or scalar range. Prefix and suffix tests and lexicographic comparison use scalar values. |
| `Unicode_Text.UTF_8` | Linear forward and reverse scalar search, forward substring search, and containment. Split on a scalar or a nonempty UTF-8 delimiter and iterate over spans in the original string. Leading, trailing and adjacent delimiters preserve empty fields. |
| `Unicode_Text.UTF_8.Editing` | Count the bytes in a scalar range and insert, delete or replace it in caller-provided storage. |
| `Unicode_Text.Bounded` | Generic strings with a fixed byte capacity. Construct, convert, clear, append a scalar or string, compare for equality, traverse, slice, search and replace a scalar range. |
| `Unicode_Text.Owned` | Create a run-time-sized owner, adopt a heap buffer, append or replace a scalar range in place, clear while retaining capacity, clone independently, export to `String`, and destroy. |
| `Unicode_Text.Owned.Growing` | Reserve a minimum byte capacity or append and replace with geometric growth on the same owner. |
| `Unicode_Text.Read_Owned` | Apply a client query to the active UTF-8 slice without copying it. |
| `Unicode_Text.Models` | Ghost sequences of scalars and proof relations for concatenation, slices, search and split reconstruction. The UTF-8 operations connect the byte representation to this model. |

The codec, text model, spans, cursors and comparison use the
`SPARK.Strings.Unicode` packages shipped with SPARK Pro. Search, splitting,
bounded storage and additional proof lemmas live here. The public units expose
SPARKlib's scalar, width, span, cursor and comparison types as subtypes.
In clients, `use type Unicode_Text.Scalar_Value;` makes the scalar operators
visible. The same Ada rule applies to the other subtypes.

## Owning UTF-8 buffers

```ada
declare
   S : Unicode_Text.Owned.Owned_String;
begin
   Unicode_Text.Owned.Create (S, Byte_Capacity => 4);
   Unicode_Text.Owned.Append (S, Unicode_Text.Scalar_Value'(16#1F600#));
   Unicode_Text.Owned.Growing.Append (S, Unicode_Text.Scalar_Value'(16#21#));
   Unicode_Text.Owned.Destroy (S);
end;
```

Capacities are measured in bytes. The first append above fits exactly and
writes in place. The second grows the allocation to eight bytes. `Reserve`
grows to the requested capacity when needed. Use `To_String` for an independent,
one-based UTF-8 string that can be passed to the search, slice and split APIs.

`Adopt (S, Buffer, Used)` transfers an existing `Owned.Buffer_Access` and
clears the caller's pointer. Only the first `Used` bytes must be valid UTF-8.
The buffer may have arbitrary Ada bounds. A zero-length allocation is freed
immediately. `Create`, `Adopt` and the destination of `Clone` require a
reclaimed owner. `Clear` retains storage for reuse. Call `Destroy` on every
return path to release it. The functional and reclamation proofs assume that
requested allocations succeed.

## Reading and editing

Instantiate `Unicode_Text.Read_Owned` with a result type and a function on
ordinary strings. The function receives only the active bytes, with lower
bound one even for adopted storage. For example, this query returns the
position of the first line feed.

```ada
function Find_LF (Bytes : String) return Natural is
  (Unicode_Text.UTF_8.Find (Bytes, 10))
with Pre => Unicode_Text.UTF_8.Is_Valid_UTF_8 (Bytes);

function First_LF is new Unicode_Text.Read_Owned (Natural, Find_LF);
```

For direct access to the backing array, `Owned.Views.Constant_Reference`
returns a read-only observer. It is null for a reclaimed owner. The first
`Byte_Length (S)` bytes hold the text. The rest is spare storage. SPARK
requires the observation to end before the owner can be mutated or destroyed.

`UTF_8.Append (Buffer, Used, Value)` adds one scalar to a valid prefix in
caller-provided storage. `UTF_8.Editing.Replace_Slice (Buffer, Used, First,
Count, Item)` replaces `Count` scalars starting at the one-based `First`
and updates the byte count. A zero count inserts at a boundary, including
the end. An empty item deletes the selected range. Only the active prefix
and the replacement need to be valid UTF-8.

Bounded and owned strings provide the same edit through
`Replace_Slice (S, First, Count, Item)`. `Byte_Count (S, First, Count)`
gives the number of bytes the edit releases. Fixed storage requires the
result to fit. The growing variant uses the same capacity rule as append
and retains its allocation after deletion.

## Build, test and prove

Use a matching GNAT, GPRbuild and SPARK Pro environment, with its SPARKlib
projects on `GPR_PROJECT_PATH`. Run these targets from this directory.

```sh
make build
make test
make flow
make prove
make test-reclamation
```

Clients import `unicode_text_lib.gpr`. The proof project `unicode_text.gpr`
also includes the proof clients. The runtime suites cover every Unicode
scalar value, malformed UTF-8, plain strings, bounded strings, and owning
buffers. `test-reclamation` requires GNATprove to detect both deliberately
omitted releases and an attempt to destroy an observed owner.

The current version is `0.7.0-dev`. See the [design](docs/design.md),
[change history](CHANGELOG.md) and [license](LICENSE).
