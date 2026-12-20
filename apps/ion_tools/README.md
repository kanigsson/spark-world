# Ion manipulation tools

Small streaming programs share one expression and type engine:
`ion-require`, `ion-where`, `ion-project`, `ion-map`, `ion-fold`, and `ion-check`.
The [type-system and protocol specification](../../docs/ION_TYPES.md) is the
cross-project reference. It records the implemented syntax and finite limits.

Build the clients, then put their binaries on the command search path:

```sh
make build
make -C ../../apps/files build
make -C ../../apps/display build
export PATH="$PWD/bin:$PWD/../../apps/files/bin:$PWD/../../apps/display/bin:$PATH"
```

All executables use the `ion-` prefix, including `ion-files` and `ion-display`.
The repository directories and Ada unit names retain their existing names.
To install the complete set after building:

```sh
mkdir -p ~/.local/bin
install -m 755 bin/ion-* ../../apps/files/bin/ion-files \
  ../../apps/display/bin/ion-display ~/.local/bin/
```

```sh
ion-files --metadata . | ion-require size | ion-where 'size > 1048576' | ion-project path,size | ion-display
ion-files --metadata . | ion-require size | ion-map '{path:path, bytes:size + 1}' | ion-display
ion-files --metadata . | ion-require size | ion-fold --init '{bytes:0,count:0}' \
  '{bytes:acc.bytes + size,count:acc.count + 1}' | ion-display
```

`ion-require` discards missing fields but keeps present nulls. `ion-project` preserves
optional fields by omitting them when absent and creates unannotated records.
`ion-where --not` provides rejection. Filters and copied values preserve original
annotations, raw bytes and numeric precision. New records and lists are built
from expressions. Arithmetic is checked signed 64-bit; integer comparison is
arbitrary precision. Exceeding a working limit is an error, never truncation.

Use `--help | ion-display` for structured usage and `--type EXPR | ion-display` for a
quantified signature. `ion-fold` also needs `--init INIT` for type discovery.
Neither mode reads stdin. `ion-display --ion` inspects the underlying Ion values.

```sh
ion-check ion-files --metadata . :: ion-require size :: ion-where 'size > 1048576' :: ion-display
ion-check --run ion-files --metadata . :: ion-require size :: ion-project path,size :: ion-display
```

Checking alone emits a structured result with the composed scheme. `--run`
checks every stage before executing any normal command. It preserves shell
pipeline failure status through Bash pipefail. `ion-check --type --run ...`
describes the composed pipeline without running it. An optional size cannot
satisfy a required integer comparison until a stage establishes presence.

[Host_IO](../../libs/host_io) launches each type query with empty stdin,
inherited stderr and an in-memory stdout limit of 1 MiB. Each query has
a five-second polling deadline and must return exactly one contract.
Normal execution inherits the original standard streams.

The typed profile rejects duplicate field-name text recursively. Each value is
indexed and checked before evaluation. Input/output and accumulator buffers
are bounded to 16 MiB, with at most 8,192 indexed nodes. Empty input emits no
values for filters/mapping and emits the initializer once for folding. Errors
produce failure status and escaped stderr; completed earlier values remain
valid. Process I/O, allocation, argument parsing and spawning are ordinary Ada.

src/ contains the SPARK parser, inference adapter and evaluator. Silver covers
runtime safety, initialization, data flow and termination. Semantic tests and
independent Ion decoding check behavior; logical type-system soundness is a
separate assurance obligation.

```sh
make test
make test-reference PYTHON=/path/to/reference/venv/bin/python
make prove
make flow
make format-check
```

The reference target uses the same Amazon Ion Python dependency as
[libs/ion](../../libs/ion/tests/requirements.txt). Unit and protocol tests cover
row preservation, presence, type errors before execution, arbitrary precision,
annotation preservation, nested duplicates, empty streams, accumulator contexts,
arithmetic failures, argument quoting and output before EOF.
