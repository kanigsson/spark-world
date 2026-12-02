# Unicode Text

`Unicode_Text` works with UTF-8 bytes in ordinary Ada strings and with
fixed-capacity bounded strings. Byte offsets are zero-based relative to the
start of the input, including when the Ada string has a lower bound other
than 1. Scalar positions are one-based.

| Package | Operations |
| --- | --- |
| `Unicode_Text` | Unicode code points and scalar values. The scalar subtype excludes surrogates. |
| `Unicode_Text.UTF_8` | Strict UTF-8 validation with the byte offset of the first malformed sequence, ASCII detection, encoded widths, single-scalar encoding and decoding. |
| `Unicode_Text.UTF_8` | Byte and scalar lengths, indexed scalar access, forward cursors, half-open byte spans, and slices by span or scalar range. Prefix and suffix tests and lexicographic comparison use scalar values. |
| `Unicode_Text.UTF_8` | Forward and reverse scalar search, forward substring search, and containment. Split on a scalar or a nonempty UTF-8 delimiter and iterate over spans in the original string. Leading, trailing and adjacent delimiters preserve empty fields. |
| `Unicode_Text.Bounded` | Generic strings with a fixed byte capacity. Construct, convert, clear, append a scalar or string, compare for equality, traverse, slice and search. |
| `Unicode_Text.Models` | Ghost sequences of scalars and proof relations for concatenation, slices, search and split reconstruction. The UTF-8 operations connect the byte representation to this model. |

The codec, text model, spans, cursors and comparison use the
`SPARK.Strings.Unicode` packages shipped with SPARK Pro. Search, splitting,
bounded storage and additional proof lemmas live here. The public units expose
SPARKlib's scalar, width, span, cursor and comparison types as subtypes.
In clients, `use type Unicode_Text.Scalar_Value;` makes the scalar operators
visible. The same Ada rule applies to the other subtypes.

## Build, test and prove

Use a matching GNAT, GPRbuild and SPARK Pro environment, with its SPARKlib
projects on `GPR_PROJECT_PATH`. Run these targets from this directory.

```sh
make build
make test
make flow
make prove
```

Clients import `unicode_text_lib.gpr`. The proof project `unicode_text.gpr`
also includes the proof clients. The three runtime suites cover every Unicode
scalar value, malformed UTF-8, plain strings, and bounded strings.

The current version is `0.7.0-dev`. See the [design](docs/design.md),
[change history](CHANGELOG.md) and [license](LICENSE).
