# command_protocol

The shared discovery protocol for [files](../../apps/files) and
[display](../../apps/display). The library encodes command descriptions and
[Ion Schema Language 2.0](https://amazon-ion.github.io/ion-schema/docs/isl-2-0/spec)
contracts. It is pure SPARK, with caller-owned buffers and Silver proofs of
runtime safety, initialization/data flow and termination. Generic value writing
belongs to [ion](../../libs/ion); OS I/O belongs to the apps.

The two apps are the library's clients from its introduction. Command-specific
descriptors and schemas stay in each app. Find and Help use the same option
descriptors, including spellings, defaults and whether an option changes the
normal output type.

## Type discovery

--type emits one binary Ion record, annotated command_type_v1. It describes
normal execution under the other supplied arguments, including argument-driven
type changes. It does not describe introspection's own output.

```ion
command_type_v1::{
  protocol_version: 1,
  command: "files",
  stdin: {mode: unused},
  stdout: {encoding: ion_binary_1_0, type: output},
  schemas: [
    $ion_schema_2_0,
    // ... type definitions for filesystem entries ...
    type::{name: output, type: document, element: filesystem_entry_v1}
  ]
}
```

schemas contains an entire ISL schema document as an Ion list. Extracting its
elements in order yields a standalone schema, beginning with $ion_schema_2_0.
The type symbols in stdin/stdout/file_input refer to named definitions there.
ISL's document type describes a stream of zero or more top-level values; it is
distinct from one enclosing Ion list. No network schema imports are needed.

The stdin mode is stream with an encoding and type, or unused. display's
stdout has encoding text_utf8, with no Ion-value type. Its default/- input has
stdin mode stream; an explicit filename instead adds file_input with the Ion
encoding and input type, and sets stdin to unused. All --type output, including
display --type, remains Ion. Argument validation precedes discovery, and no
filesystem input or stdin is accessed. Binary encoding stays stable on terminals.

The protocol advertises shapes; it does not impose a general schema validator
inside the commands or add pipeline checking to the user's shell. Transport
resource limits and unsupported shared catalogs retain their normal error
behavior. Closed record fields and exact version annotations make changes to
those record shapes explicit protocol-version decisions.

## Help discovery

--help emits command_help_v1 with command, summary, usage, arguments, options
and examples. Every option contains its long spelling, optional short spelling,
summary, default boolean and changes_type boolean. Argument descriptors include
their name, summary, default and whether multiple operands are accepted.
The help envelope shape is fixed by protocol version 1; --type describes the
normal operation rather than this help envelope.

display --help is the plain-text presentation exception. Its text comes from
the same descriptors used to recognize options. Structured help from files can
already be read through display's generic renderer; specialized help rendering
is deferred with the other presentation work.

## Verification

```sh
make build
make prove
make flow
make test
```

The proof target uses the pinned prover and externally built SPARKlib, leaving
dependencies to their own proof targets. make test runs both clients' integration
tests. No general ISL validator is shipped with this library.

Validated on 2026-10-18: all 109 checks in this library's sources proved with
no assumptions or justifications; the scoped aggregate reported 3,290 proved
checks. The flow target passed.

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
kinds and negative sizes. It also validates display's universal Ion input schema
for both stdin and named-file modes.
