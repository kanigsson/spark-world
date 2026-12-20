# ion-files

List filesystem entries or nested trees as binary Amazon Ion:

```sh
make build
make -C ../../apps/display build
bin/ion-files --metadata . | ../../apps/display/bin/ion-display
bin/ion-files --tree --metadata . | ../../apps/display/bin/ion-display
bin/ion-files --help | ../../apps/display/bin/ion-display
bin/ion-files --metadata --type | ../../apps/display/bin/ion-display
```

No operands means `.`. A directory operand lists its direct children; a file,
symlink or special-file operand reports that entry itself. Directory entries are
sorted by raw name bytes. Multiple operands keep their supplied order. Paths
retain operand spelling: listing `.` produces `./name`; an explicit `name`
operand produces `name`. The default listing stays flat; --tree includes each
operand as a nested root.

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

--tree emits filesystem_tree_v1 nodes, or filesystem_tree_metadata_v1 with
--metadata. Every node carries the same path/kind fields as a flat entry.
Directories also carry children (a list of nodes of the same type) and complete
(a boolean). Leaves have neither field. Each directory sorts its children by
raw name bytes; an empty directory has children:[] and complete:true.
Symlinks remain leaves, including a link back to an ancestor.

```ion
filesystem_tree_v1::{
  path: {raw: {{Lg==}}, text: "."}, kind: directory,
  children: [
    filesystem_tree_v1::{
      path: {raw: {{Li9h}}, text: "./a"}, kind: file
    }
  ],
  complete: true
}
```

A read/inspection error or traversal limit makes affected directories and their
ancestors complete:false, with a diagnostic and nonzero exit status. A missing
entry is omitted. complete describes traversal; a failed optional size lookup
still reports an error and omits size. The type schema describes recursive
children and requires children/complete on directories only.

--help/-h emits structured command_help_v1 data. --type emits a command_type_v2
contract with a structural type scheme and ISL 2.0 schemas for the selected
normal output mode. See the [type-system specification](../../docs/ION_TYPES.md)
for row and presence polymorphism.
--all changes values but not the schema; --metadata and --tree change the
schema. Their combination has its own node type.
Introspection validates every argument and never accesses operands or stdin.
--help and --type are mutually exclusive. See the
[shared protocol](../../libs/command_protocol/README.md) for the wire format.

Only Ion data goes to stdout; diagnostics are escaped plain text on stderr.
Failures set a nonzero exit status while processing continues with other entries
or operands where possible. Even an empty successful listing is a valid binary
Ion stream. Directory sorting buffers at most 1,000,000 names; directory names
are limited to 4095 bytes and longer names fail the listing.
Flat records and symbol tables have 64 KiB output buffers. Tree output buffers
one operand at a time, since binary Ion container lengths precede their contents.
Each tree is limited to 16 MiB, 100,000 discovered nodes and 48 levels including
its root. Pending sibling names share the same node budget as visited entries.
At the depth limit a directory is emitted with empty children and complete:false.
If a directory's names exceed the remaining node budget, its children are empty
and incomplete; already buffered siblings continue.
If encoding exceeds the byte budget, the entire operand's tree is omitted; later
operands continue. No partial encoded value reaches stdout. Resource limits
always produce diagnostics and failure status.

src/ contains the SPARK Silver record/schema encoder and option descriptors.
cli/ uses [Host_IO](../../libs/host_io) for metadata and directory cursors and
[Byte_IO](../../libs/byte_io) for output. Ordinary Ada handles sorting, arguments and
I/O. Proof covers runtime safety, initialization/data flow and termination of
the core, while integration/reference tests check filesystem and protocol
behavior. The shared dependencies have separate proof targets.

The proof target checks only this app's SPARK sources and uses installed
SPARKlib contracts. Filesystem traversal, including its bounded recursion,
is outside the Silver claim.

```sh
make test
make prove
make flow
make format-check
```

The default suite uses Python's standard library and the ion-display app. Install
[the reference dependency](../../libs/ion/tests/requirements.txt) in a venv for
independent Ion decoding, then use make test-reference PYTHON=/path/to/python.
Set ION_SCHEMA_ORACLE to the
[official-schema test helper](../../libs/command_protocol/README.md) to validate
whole output streams against their advertised types, including negative cases.

Run `python3 tests/test_files.py --limits` after building to exercise the real
node, encoded-tree and ion-display output limits; it creates over 100,000 temporary
files. The normal suite includes depth and directory-permission failures.
