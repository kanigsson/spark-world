# ion-display

Render Amazon Ion binary 1.0 with readable filesystem and help views:

```sh
bin/ion-display data.ion
bin/ion-display --ion data.ion
producer | bin/ion-display
bin/ion-display --type | bin/ion-display
```

Without a filename, or with `-`, ion-display reads stdin. `--help` prints plain-text
help. `--type` emits the shared command_type_v2 envelope, including a quantified scheme and an ISL 2.0
schema for a document containing arbitrary Ion values. Its stdout description
states text_utf8, since normal rendering is plain text. See the
[command protocol](../../libs/command_protocol/README.md).

Options may appear before or after the optional filename; -- ends option
processing. --help and --type are mutually exclusive. Introspection validates
arguments without reading stdin or opening a named file. For --type with a
filename, the contract reports file_input and unused stdin; an omitted filename
or - reports Ion input from stdin. Thus argument-dependent type discovery also
accounts for the input source. No filesystem observation is needed to describe it.

Default rendering recognizes exactly these versioned top-level shapes:

- filesystem_entry_v1 and filesystem_entry_metadata_v1: one row per entry,
  with kind, quoted path and available size in bytes.
- filesystem_tree_v1 and filesystem_tree_metadata_v1: an ASCII tree, showing
  the operand path at the root and basenames below it. Incomplete directories
  carry an explicit [incomplete] marker.
- command_help_v1: usage, summary, arguments, options and examples.

```text
[directory] "."
|-- [directory] "src"
|   `-- [file] "main.adb"  123 B
`-- [symlink] "link"
```

Unknown annotations, extensions, duplicate fields or incompatible shapes fall
back to escaped, indented Ion text for the complete value. Struct field order
is not significant. Mixed streams can combine all views and arbitrary Ion.
--ion forces generic Ion text for every value, preserving fields, repeated
names, annotations and numeric precision. Use it for inspection or round trips.
Raw filename bytes are authoritative in filesystem views. Paths are quoted;
controls, non-ASCII bytes and help prose controls are escaped, so input cannot
inject terminal escape sequences. Ion text input is not yet supported.

Values appear before stdin closes. The adapter buffers one top-level value at
a time, with a 16 MiB limit per encoding. Specialized views are fully validated
and rendered before any text for that value is sent, with a 1 MiB output limit.
Generic Ion rendering retains its 1 MiB per-event limit and can produce more
than 1 MiB for a large container. The stream can contain arbitrarily many values.
These limits supplement the [codec limits](../../libs/ion/README.md).

Errors go to stderr and produce a nonzero exit status. Already rendered values
remain on stdout; a rendering error may leave a partial final value. An external
shared symbol table requiring a catalog produces MISSING_SYMBOL_TABLE. File
I/O, allocation and argument parsing are ordinary Ada; the generic parser and
renderer are in libs/ion. The app's src/ contains the pure
SPARK specialized renderer and command descriptors; cli/ owns the OS adapter.
Silver proves runtime safety, initialization/data flow and termination; it
does not prove presentation fidelity or filesystem behavior.

```sh
make build
make test
make prove       # proves this core, then libs/ion and libs/command_protocol
make flow
make format-check
```

Use a matching toolchain for the app and library; local choices go in the
ignored local.mk. Tests cover the official binary fixtures, errors, limits,
files, version resets and byte-fragmented pipe input. The pipe test verifies
that a value appears while stdin remains open.
[ion-files' protocol tests](../../apps/files/tests/test_files.py) additionally check
both tools' discovery behavior and validate their ISL with the independent oracle.

For independent round-trip comparisons, install
[the reference dependency](../../libs/ion/tests/requirements.txt) in a venv, then:

```sh
make test-reference PYTHON=/tmp/ion-reference/bin/python
```

Optionally pass `ION_TEST_CORPUS=/path/to/ion-tests` to additionally transcode the
upstream valid text fixtures through the reference library. Text fixtures the
reference rejects are listed explicitly and excluded from validation; they are
not counted as passing.
