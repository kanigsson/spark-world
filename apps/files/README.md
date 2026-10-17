# files

List direct directory children as a stream of binary Amazon Ion records:

```sh
make build
make -C ../../apps/display build
bin/files --metadata . | ../../apps/display/bin/display
bin/files --help | ../../apps/display/bin/display
bin/files --metadata --type | ../../apps/display/bin/display
```

No operands means `.`. A directory operand lists its direct children; a file,
symlink or special-file operand reports that entry itself. Directory entries are
sorted by raw name bytes. Multiple operands keep their supplied order. Paths
retain operand spelling: listing `.` produces `./name`; an explicit `name`
operand produces `name`. Traversal is flat in this milestone; --tree is deferred.

Symlinks, including dangling links and links to directories, are reported without
descending. By default hidden directory children are omitted. --all/-a includes
them, always excluding `.` and `..`. Explicit hidden operands are still reported.
Use -- before operands beginning with a dash. Options may precede or follow
ordinary operands; short-option bundles are not supported.

Each record has the annotation filesystem_entry_v1 and fields:

```ion
filesystem_entry_v1::{
  path: {raw: {{Li9SRUFETUUubWQ=}}, text: "./README.md"},
  kind: file
}
```

path.raw is authoritative and lossless, including non-UTF-8 Unix filenames.
path.text is present exactly when those bytes are valid UTF-8. kind is one of
file, directory, symlink or special. This release targets Linux/Unix.

--metadata changes the annotation/type to filesystem_entry_metadata_v1 and
adds available regular-file sizes in bytes as nonnegative Ion integers. It
does not open file contents. Directories, symlinks and special files omit size.
If size lookup fails, the field is absent and the command reports an error.
Results are observations of a changing filesystem, not a consistent snapshot.

--help/-h emits structured command_help_v1 data. --type emits a command_type_v1
contract with ISL 2.0 schemas for exactly the selected normal output mode.
--all changes values but not the schema; --metadata changes the schema.
Introspection validates every argument and never accesses operands or stdin.
--help and --type are mutually exclusive. See the
[shared protocol](../../libs/command_protocol/README.md) for the wire format.

Only Ion data goes to stdout; diagnostics are escaped plain text on stderr.
Failures set a nonzero exit status while processing continues with other entries
or operands where possible. Even an empty successful listing is a valid binary
Ion stream. Directory sorting buffers at most 1,000,000 names; directory names
use a 4 KiB read buffer and a full buffer is rejected to prevent truncation.
Each encoded record and its symbol table have a 64 KiB output buffer. Resource
limits are errors, never silent truncation.

src/ contains the SPARK Silver record/schema encoder and option descriptors.
cli/ contains ordinary Ada for filesystem access, sorting, argument parsing and
I/O. Proof covers runtime safety, initialization/data flow and termination of
the core, while integration/reference tests check filesystem and protocol
behavior. The shared dependencies have separate proof targets.

Validated on 2026-10-18: all 57 checks in this app's SPARK sources proved with
no assumptions or justifications; the scoped aggregate reported 3,353 proved
checks. The flow target passed.

```sh
make test
make prove
make flow
make format-check
```

The default suite uses Python's standard library and the display app. Install
[the reference dependency](../../libs/ion/tests/requirements.txt) in a venv for
independent Ion decoding, then use make test-reference PYTHON=/path/to/python.
Set ION_SCHEMA_ORACLE to the
[official-schema test helper](../../libs/command_protocol/README.md) to validate
whole output streams against their advertised types, including negative cases.
