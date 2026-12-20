# command_protocol

The shared discovery protocol for [ion-files](../../apps/files),
[ion-display](../../apps/display), and the [manipulation commands](../../apps/ion_tools).
It encodes help, quantified type schemes and optional
[Ion Schema Language 2.0](https://amazon-ion.github.io/ion-schema/docs/isl-2-0/spec)
validation schemas. The [ecosystem specification](../../docs/ION_TYPES.md)
defines the type calculus and wire vocabulary.

The library is pure SPARK with caller-owned buffers. Silver covers runtime
safety, initialization/data flow and termination. Generic value writing belongs
to [ion](../../libs/ion), inference and schemes to
[stream_types](../../libs/stream_types), and OS I/O to the apps.
Command-specific descriptors and schemas stay in each app. Find and Help use
the same option descriptors, including spellings, defaults and whether an
option changes the normal output type.

## Three-valued settings

Use `command_args.gpr` for the argument scanner and `Command_Choices`
without the Ion packages. [spark-review](../../apps/spark_review) uses
`auto`, `always` and `never` for color and paging. Validate a spelling
with `Valid` before calling `Value`. `Resolve (Setting, Default)` uses
the default only for `Auto`. Negation leaves `Auto` undecided, conjunction
with `Never` yields `Never`, and disjunction with `Always` yields `Always`.

## Scanning arguments

`Command_Options` depends only on Ada. The Ion renderer imports its descriptors.
Start with a default `Cursor` and a stable argument count. While
`Consumed < Total`, pass token `Consumed + 1` to `Step`, then take the
returned `After` cursor. No argument copy or length limit is needed.
The 256-character bound applies to descriptor text.

* `Switch` gives the first matching descriptor index. When its
  `Value_Name` is nonempty, the value is token `After.Consumed`, even
  if that token looks like another option. A missing token gives
  `Missing_Value`. Clients decide how to handle repeated switches.
* `Separator` consumes the first standalone `--`. Every later token is
  an `Operand`. Its original position is `After.Consumed`, and its
  one-based ordinal is `After.Operands`.
* Unknown long spellings yield `Unknown`. Short options match one
  letter exactly. [ion-files](../../apps/files) rejects unknown short
  spellings, including bundles. [ion-env and ion-proc](../../apps/system_info)
  pass `As_Operand` so those strings reach name or PID validation.
  A lone dash is always an operand.

Run `make test-options prove-options` with the
[pinned FSF tools](../../tools/toolchain.mk). The proof covers first-match
lookup, token consumption, classification and the end-of-options rule.
[Option_Order](tests/option_order.adb) checks that collecting operands by
ordinal preserves their original order over a complete argument snapshot.
The OS supplies the actual arguments outside SPARK.

## Type discovery

`--type` emits one binary Ion `command_type_v2` record describing normal
execution under the supplied arguments. Discovery validates arguments without
accessing filesystem inputs or stdin.

```ion
command_type_v2::{
  protocol_version: 2,
  command: "ion-files",
  stdin: {mode: unused},
  stdout: {encoding: ion_binary_1_0, scheme: output},
  scheme: type_scheme_v1::{
    forall: [], aliases: [], stdin: unused,
    stdout: stream::{element: record::{
      fields: [{name:"path",value:record::{
        fields:[{name:"raw",value:blob,presence:required},
                {name:"text",value:string,presence:optional}],rest:closed},presence:required},
        {name:"kind",value:symbol,presence:required}],rest:closed}}
  },
  schemas: [$ion_schema_2_0 /* optional concrete ISL definitions */]
}
```

`stdin.scheme` and `stdout.scheme` refer to the corresponding sides of the
quantified `scheme`, which is authoritative for composition. `stdin.mode` is
`stream` or `unused`; stream transport is `ion_binary_1_0`. A text renderer has
`stdout.encoding:text_utf8` and no Ion output scheme reference. A named ion-display
input sets stdin unused and adds `file_input` with an encoding and concrete
ISL `type:input` reference. Every `--type` result, including ion-display's, is Ion.
Binary output stays stable on terminals.

`schemas` contains a standalone ISL schema document as list elements, beginning
with `$ion_schema_2_0`. Existing ion-files/ion-display schemas describe concrete streams
using ISL's document type. A polymorphic command may provide only the marker:
ISL has no quantification over shared input/output type variables. The original
`Begin_Contract` v1 encoder remains available, but `ion-check` requires v2.

The protocol advertises contracts; arbitrary external programs must honor them.
`ion-check` validates schemes and transport declarations before composition.
There is no general ISL validator inside the commands. Resource limits and
unsupported shared catalogs retain their normal error behavior.

## Help discovery

--help emits command_help_v1 with command, summary, usage, arguments, options
and examples. Every option contains its long spelling, optional short spelling,
summary, default boolean and changes_type boolean. Options taking a value also
include `value_name`, rendered after the option spelling by ion-display. Argument descriptors include
their name, summary, default and whether multiple operands are accepted.
The help envelope shape is fixed by protocol version 1; --type describes the
normal operation rather than this help envelope.

ion-display --help is the plain-text presentation exception. Its text comes from
the same descriptors used to recognize options. Structured help from ion-files is rendered as readable usage, arguments, options
and examples by ion-display. Use ion-display --ion to inspect the original structure.

## Verification

```sh
make build
make prove
make flow
make test
```

The proof target uses SPARK Pro and externally built SPARKlib, leaving
dependencies to their own proof targets. make test runs both clients' integration
tests. No general ISL validator is shipped with this library.

For independent conformance tests, install
[Amazon Ion Python](../../libs/ion/tests/requirements.txt) in a venv. The optional
tests/schema_oracle.rs helper uses Amazon's official ion-schema-rust implementation
to load the emitted ISL and validate whole documents. It is test scaffolding,
with no Rust dependency in the Ada build or shipped commands. Build it as an
example in an external checkout of that project (tested with ion-schema 0.16.1):

```sh
git clone https://github.com/amazon-ion/ion-schema-rust.git /tmp/ion-schema-rust
cp tests/schema_oracle.rs /tmp/ion-schema-rust/ion-schema/examples/schema_oracle.rs
cargo build --manifest-path /tmp/ion-schema-rust/Cargo.toml --package ion-schema --example schema_oracle
make test-reference PYTHON=/path/to/venv/bin/python \
  ION_SCHEMA_ORACLE=/tmp/ion-schema-rust/target/debug/examples/schema_oracle
```

The reference suite checks flat/metadata output, empty documents, non-UTF-8
paths, required/closed fields, duplicate fields, annotation mismatches, invalid
kinds and negative sizes. It also validates ion-display's universal Ion input schema
for both stdin and named-file modes.
