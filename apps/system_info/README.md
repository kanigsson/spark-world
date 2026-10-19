# Structured environment and processes

`ion-env` and `ion-proc` emit binary Ion records and support the shared
`command_help_v1` help and `command_type_v2` discovery protocols. Both are sources:
stdin is unused. `--help` and `--type` validate arguments and exit without
querying environment variables or procfs. `--raw` and `--args` change their
respective output signatures. The [type-system reference](../../docs/ION_TYPES.md)
describes composition and presence constraints.

```sh
make build
make -C ../../apps/display build
make -C ../../apps/ion_tools build
export PATH="$PWD/bin:$PWD/../../apps/display/bin:$PWD/../../apps/ion_tools/bin:$PATH"
ion-env PATH | ion-display
ion-env | ion-where 'name == "LANG"' | ion-display
ion-proc | ion-where 'resident_bytes > 104857600' | ion-display
ion-proc --args | ion-require args | ion-project pid,args | ion-display
ion-check --run ion-env PATH :: ion-project name,value :: ion-display
```

Install after building with `install -m 755 bin/ion-env bin/ion-proc ~/.local/bin/`.
The installed display/manipulation commands are separate projects.

## Environment variables

`ion-env [--raw] [--] [NAME ...]` emits one record per selected binding, sorted
by name. No operands selects all bindings; an empty environment emits an empty
stream. Missing explicit names cause a diagnostic and failure status while
existing selections continue. Empty values are present empty strings/blobs.
Operands cannot be empty or contain `=`; names otherwise need not follow shell
identifier rules. `--` allows selecting names that resemble options.

The default `environment_variable_v1` record has required `name:string` and
`value:string` fields. Both must be valid UTF-8; invalid bindings are diagnosed
and skipped, with nonzero status. `--raw` instead emits
`environment_variable_raw_v1` with required `name:blob` and `value:blob` fields,
preserving Unix environment bytes without conversion. It does not affect the
parent shell's environment.

## Process snapshots

`ion-proc [--args] [--] [PID ...]` reads Linux `/proc` directly. No operands
selects all visible process IDs; explicit operands are positive decimal PIDs.
Output is sorted by PID, with duplicates removed. A process disappearing during
an all-process scan is skipped; an inaccessible or malformed stat is an error.
Missing explicit PIDs are errors. Other valid records continue on stdout.

The `process_v1` record contains:

| Field | Type | Meaning |
| --- | --- | --- |
| `pid`, `ppid` | Int | Process and parent IDs |
| `name_raw` | Blob | Bytes of the kernel `comm` name, which may be truncated by the kernel |
| `name` | optional String | The name when it is valid UTF-8 |
| `state` | Symbol | The kernel state letter, such as `'R'`, `'S'`, or `'Z'` |
| `uid` | optional Int | Real UID, when `/proc/PID/status` is readable |
| `threads` | Int | Thread count |
| `user_ticks`, `system_ticks` | Int | CPU counters in kernel interface clock ticks |
| `start_ticks` | Int | Start time in clock ticks since boot; useful with PID as an identity |
| `virtual_bytes` | Int | Virtual memory size in bytes |
| `resident_pages` | Int | Approximate resident pages reported by procfs |
| `page_size` | Int | Runtime system page size in bytes |
| `resident_bytes` | Int | `resident_pages * page_size`, with checked overflow |

Ticks use the system's `CLK_TCK` units, obtainable through `sysconf(_SC_CLK_TCK)`;
they are not seconds or CPU percentages. Memory counters retain procfs accuracy
and accounting limits. Each record is an observation; scanning processes and
reading their separate files is not atomic. PID reuse remains possible.

`--args` selects the `process_with_args_v1` shape and adds optional
`args:list<{raw:Blob,text?:String}>`. Arguments come from `/proc/PID/cmdline`,
split on NUL. Empty arguments, including a final empty argument, are preserved;
an unterminated last argument is retained. Each argument always has raw bytes
and has text only when valid UTF-8. An unreadable/disappeared command line omits
`args`. A readable empty command line, including a zombie's, emits `args:[]`.
Processes can rewrite the visible command line, so this is an observation of
what procfs exposes rather than an immutable copy of the original exec arguments.

`ion-proc --type --args` describes this optional field without reading any PID.
Use `ion-require args` before an expression that needs it. The `uid` and `name`
fields similarly require an explicit presence guarantee for checked access.

The backend follows the Linux [stat](https://man7.org/linux/man-pages/man5/proc_pid_stat.5.html),
[status](https://man7.org/linux/man-pages/man5/proc_pid_status.5.html), and
[cmdline](https://man7.org/linux/man-pages/man5/proc_pid_cmdline.5.html) interfaces.
It does not invoke or parse the presentation output of `ps`.

## Bounds and verification

Limits are explicit errors: 100,000 selected bindings/process IDs, 1 MiB per
environment name/value or command-line file, 16 MiB of environment payloads,
64 KiB per stat/status read, 2,048 arguments per process and a 4 MiB encoded
record buffer. Overlong command lines report failure while the process's basic
record can still be emitted without `args`. Encoding failure emits no fragment
of the current record; earlier completed values remain valid Ion. Diagnostics
escape terminal controls and never include environment values.

`src/` contains the SPARK unsigned/stat parser, encoders and type/schema builder.
Silver covers runtime safety, initialization, data flow and termination.
Environment/process enumeration, memory allocation, procfs I/O and streaming
are ordinary Ada under `cli/`. Kernel observations and parser semantics are
checked independently rather than covered by a functional proof.

```sh
make test
make test-reference PYTHON=/path/to/reference/venv/bin/python \
  ION_SCHEMA_ORACLE=/path/to/schema_oracle
make prove
make flow
make format-check
```

The OS integration suite requires Linux with procfs mounted. The ordinary
suite uses Python's standard library. The reference suite uses
[Amazon Ion Python](../../libs/ion/tests/requirements.txt) and optionally the
[official schema helper](../../libs/command_protocol/README.md). It checks
controlled environments, arbitrary bytes, typed pipelines, independent numeric
field positions, process names with parentheses/newlines, argument boundaries,
real child processes, zombies and exit races. Tests use fixture environments.
