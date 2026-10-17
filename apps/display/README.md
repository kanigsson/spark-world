# display

Render an Amazon Ion binary 1.0 stream as escaped, indented Ion text:

```sh
bin/display data.ion
producer | bin/display
bin/display --type | bin/display
```

Without a filename, or with `-`, display reads stdin. `--help` prints plain-text
help. `--type` emits a binary Ion record describing the normal input/output
encodings; the shared schema-based command contract is milestone 2.

The renderer handles all supported Ion value kinds, mixed streams and
unfamiliar annotations. Struct fields, repeated names, annotations and numeric
precision survive rendering. Controls are escaped, so input data cannot inject
terminal escape sequences. Non-ASCII text is escaped too. Output is readable
Ion, not a table or a filesystem-specific view; specialized renderers come later.
Ion text input is not yet supported.

Values appear before stdin closes. The adapter buffers one top-level value at
a time, with a 16 MiB limit per encoding and a 1 MiB limit per rendered event.
The stream can contain arbitrarily many values. These are explicit resource
limits, in addition to the [codec limits](../../libs/ion/README.md).

Errors go to stderr and produce a nonzero exit status. Already rendered values
remain on stdout; a rendering error may leave a partial final value. An external
shared symbol table requiring a catalog produces MISSING_SYMBOL_TABLE. File
I/O, allocation and argument parsing are ordinary Ada; the parser and renderer
are in the SPARK Silver proof boundary of libs/ion.

```sh
make build
make test
make prove       # delegates to libs/ion
make flow
make format-check
```

Use a matching toolchain for the app and library; local choices go in the
ignored local.mk. Tests cover the official binary fixtures, errors, limits,
files, version resets and byte-fragmented pipe input. The pipe test verifies
that a value appears while stdin remains open.

For independent round-trip comparisons, install
[the reference dependency](../../libs/ion/tests/requirements.txt) in a venv, then:

```sh
make test-reference PYTHON=/tmp/ion-reference/bin/python
```

Optionally pass `ION_TEST_CORPUS=/path/to/ion-tests` to additionally transcode the
upstream valid text fixtures through the reference library. Text fixtures the
reference rejects are listed explicitly and excluded from validation; they are
not counted as passing.
