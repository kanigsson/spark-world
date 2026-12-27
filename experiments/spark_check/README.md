# spark-check

Search a finite Ada API for the shortest call sequence that fails a check.
A witness comes with a solver-free Ada reproducer. The search starts with
elaboration and an optional constructor. A separate mode checks one call
from every state satisfying an explicit invariant.

## Try it

Use the repository toolchain and Python 3.11 or later with Libadalang.
Set `CHECK_PYTHON` in an ignored `local.mk` if the bindings live in a
virtual environment. Run these commands in this directory.

```sh
make check ARGS='examples/queue.toml --fault wrong_index'
make check ARGS='examples/queue.toml --calls 6'
make check ARGS='examples/allocator.toml --target Arena.Fragmented'
make check ARGS='examples/store.toml -XBACKEND=journal --arbitrary --policy reorder'
make check ARGS='examples/store.toml -XBACKEND=shadow --fault early_publish --operations Put,Recover'
```

Add `--external` to check [external SAT certificates](../../libs/solver_io/README.md)
for both violations and operation reachability. A rejected certificate
ends the search as incomplete. The normal Ada replay still checks hits.

The faulty pop leaves the head in place. Two pushes with different values
and one pop violate the private type invariant. `--fault stale_value`
stores zero instead of the argument and needs only one push. The test
compares both lengths with an independent breadth-first traversal at
capacities two and three. The allocator can reach fragmentation in four
calls. Allocate two single cells, release the first, then request three
contiguous cells in the four-cell arena.

The command prints the artifact directory. Use `--out DIR` for a new
directory of your choice. After a hit, run `sh DIR/run.sh` to rebuild
and run `reproduce.adb` against the selected project with checks enabled.
A reproduced violation terminates with the expected Ada exception.
No solver, interpreter or Python process participates in that rerun.
For mutations and capacity changes both extraction and replay use the
same disposable project copy. Otherwise the original project must still
be available.

- `settings.json` records project, scenario, bounds and query. `map.json`
  records the logical references, scalar types, argument variants,
  ordered checks, reset values and latch updates. The `inverted` nodes
  have opposite polarity in `model.aag`.
- `solver-inputs.json` keeps the original input and latch rows.
  `inputs.json` keeps the replay rows after minimizing a final crash cut.
  `trace.json` contains the decoded calls and observations. Arithmetic
  after a failed check has no execution meaning. Only the first failure
  and preceding observations count. The Ada stream is in `ada.log`.
- `result.json` includes the scope, initial values, argument domains,
  limits, unreachable operations and measurements. Pass `--json` for
  this detail on standard output. Exit 0 means a completed search,
  including a replayed hit. Exit 1 means incomplete. Exit 2 identifies
  a replay mismatch, with the first divergent observation when available.

## Describe another API

Start from [queue.toml](examples/queue.toml) for a private object or
[allocator.toml](examples/allocator.toml) for package variables. Paths
are relative to the TOML file. Select public subprograms of one package
in `operations`. For an overload, append a comma-separated profile of
fully qualified formal types, e.g.
`Change(Finite.Small,Finite.Color,Finite.Counter)`. The optional
`scenario` table and `-XNAME=value` select sources in the GPR project.
Libadalang resolves referenced declarations, body completions, attributes
and types in that context.

A nullary `constructor` designates one object. Each operation can take
it once. List other mutable objects in `state` using fully qualified
names, with packages in elaboration order. Their initializers and the
selected package bodies' elaboration statements run before any call.
Dependencies outside these packages must be pure or modeled externally.
A nullary Boolean `invariant` names the state predicate to check on
initialization and on each outcome. The default query combines executable
contracts, invariant checks, assertions and run-time errors. Use
`--target Package.Flag` to also find the first successful call that sets
a Boolean state component true. `--operations A,B` restricts the API.

The accepted subset consists of GNAT signed integer ranges up to 64 bits,
modular integers, Booleans, enumeration literals, records and nonempty
fixed one-dimensional integer-indexed arrays. Scalar fields use little-endian
bits, two's complement for negative ranges and positions for enumeration
literals. Expressions include comparisons, membership in a subtype,
integer arithmetic, conditional and quantified expressions, short circuit
operators, aggregates, indexed updates, bounds, `'Old` and `'Result`.
Procedures use positional calls, simple local declarations, assignments,
conditionals and static for loops. Functions are pure expression functions.
Use one name per formal and explicit initializers for package objects.
Nested writable actuals must be distinct local identifiers. The private
type invariant is checked on constructor results and public outputs.
Internal calls check their preconditions at the call site.

This is a restricted extractor for well-formed Ada. It assumes normal
GNAT overflow and assertion checking, predefined scalar operators, and
no hidden mutable state, side effects in expressions or asynchronous
activity. It does not model arbitrary representation clauses, dispatch,
access types, exception handlers, recursion, dynamic allocation, tasking
or arbitrary Ada evaluation orders. Unsupported syntax and unresolved
bindings encountered during lowering are errors. An explicit environment
is required for permitted abnormal exits. Only the included persistence
adapter has been exercised. Treat project files, adapters and compiled
drivers as trusted code.

## What a result means

Initialization checks run even at `--calls 0`. Each positive frame
observes the current call, so N calls use bound N minus one in
[spark-bmc](../../apps/spark_bmc/README.md). An operation tag selects a
variant of a shared argument tuple. Invalid tags or arguments and false
public preconditions have no legal successor. An error evaluating a
precondition can itself be the hit. Once a prefix is disabled or fails,
its live latch stays false. A legal dead end therefore needs no extra
transition to expose a failure. The checker also asks the solver which
operations can be enabled within the bound.

The default result is bounded by the selected initial state, domains,
environment choices and number of calls. `--arbitrary` instead admits
every type-correct package state satisfying the selected predicate,
including unreachable images. A preservation argument requires the same
predicate initially, after every permitted outcome, and sufficient for
the claimed property under the same assumptions. No general unbounded
claim is inferred from a bounded miss.

The TOML limits `unroll` and `nodes` default to 64 iterations per static
range and 65,535 nodes. The solver admits at most 65,536 cells including
node zero across all frames. `--timeout` defaults to 60 seconds per solver
request. Large instances can be exponential. A limit or a failed build
does not establish safety.

## Assurance

1. [lower.py](lower.py), [model.py](model.py) and [machine.py](machine.py)
   extract resolved source into a bit-sliced transition program. They
   unroll calls and loops, introduce checks with source locations, save
   entry values, and lower operations on scalar and composite values.
   This is the trusted Ada-to-model translation. Constant folding and
   interval propagation can resolve a check during extraction.
2. [Transitions](src/transitions.ads) interprets this program and lowers
   Boolean instructions to AND gates and complemented edges. The final
   three instructions combine the live latch, admission, failure and
   query. `Step_Equivalence` proves the logical and circuit equations
   equivalent for arbitrary corresponding valuations, including all
   updates and observations. `Convert` flips the OR outputs in either
   direction. `Scalars.Same_Value` proves the resulting field equality
   preserves signed and unsigned decoded values. Identical sources,
   resets and updates allow the step relation to compose across frames.
3. The separate BMC and [SAT](../../libs/spark_sat/README.md) proofs cover
   solving and shortest depth. Project loading, serialization, the text
   adapter, environment relations and driver generation remain trusted.
   Compiled differential tests exercise this boundary. The proof starts
   at the extracted program and cannot establish that every Ada feature
   was extracted correctly.

## Persistence

[store.toml](examples/store.toml) selects the unchanged
[crash_kv](../../experiments/crash_kv/README.md) project. The translator
follows the actual Store bodies and the expressions in KV_Model and
Recovery. The [environment adapter](examples/persistence.py) specializes
the tag and, only when needed, the key over their finite domains. It
retains all ten words, including inactive data. It requires concrete
external control flow and addresses after this split.

Each write updates live memory. A synchronous write is durable immediately.
For FIFO any prefix of the pending group may survive. Reordering admits any
subset. A completed flush persists the whole group. One cut counts completed
events, including flushes. Zero means interruption before the first event,
a larger code than the event count means normal return, and an operation
without events has no crash point. There are at most 14 events and four
buffered writes per group. Only the final unflushed group needs survival
bits. The next call always starts from the durable image after restart.

Each active helper has its own entry snapshot. The enclosing contract
retains the public operation's entry view. Interruption checks the active
`Program_Exit` policies. Return checks `Post` against the restarted image.
For replay the generated project overrides the external Device body with
an Ada simulator. It executes the selected Store code up to the cut, logs
events and independently applies the persistence choices. The driver checks
the durable words, decoded views and restart policy. It uses a generated
assertion for the exit policy because GNAT does not execute `Program_Exit`.
This assumes atomic words, no torn writes, no concurrent writers and no
unmodeled I/O errors.

## Validation and cost

```sh
make build test flow prove format-check
make bench
make -C ../../apps/spark_bmc test-crash
```

The [measurements](measurements.csv) are individual runs. Regenerate them
in `obj/bench.csv` with `make bench`. A blank call bound denotes preservation
from every valid image. State bits include the live latch. Clause counts
refer to the last BMC query at the reported depth, including node zero
and the final unit clause. Extraction includes writing the model. Solve
time includes serialization and the shortest-depth search, excluding
separate operation coverage queries and replay. Peak KiB is the larger
of the CLI's peak resident set and its largest child on Linux. The
timings depend on host load.

The 2026-12-15 run found no violation through six queue calls at capacity
two, or four allocator calls at capacities three and four. For both
backends the three-call synchronous search and all six one-call preservation
checks passed, with Put, Recover and Commit enabled. All eight mutations
matched the [independent oracle's results](../../experiments/crash_kv/README.md#symbolic-checks).
The snapshot mutation enabled Commit. The other mutations used Put and
Recover. Each witness built and reproduced in Ada. The tests also compare
222 calls over complete small argument domains with a compiled driver,
including signed arithmetic, modular wrap, a negative array origin,
invalid indices, nested preconditions and integer overflow.

One earlier journal search timed out at 60 seconds. Widening a key to
a word discarded the key's interval, leaving redundant membership
conditions across frames. Retaining the narrower interval makes those
conditions constant on legal arguments. An earlier replay ran past a
failing crash prefix and encountered a live postcondition. The current
decoder tries cuts in order on the final call, keeping the same inputs
and persistence choices. A deliberate divergent-state test verifies the
mismatch diagnostic.

### Comparison with deductive proof

Both approaches use the same FIFO sequence model, allocator ownership
predicate and Ada contracts. Bounded initialization fixes the starting
queue and arena. GNATprove also checks default initialization and public
calls independently. The deductive run needed a defined default queue,
a private invariant helper and an explicit valid-arena entry condition
on all three operations. At these sizes GNATprove unrolled the loops
without loop invariants. The proof target covers the default capacities.
The fragmentation flag and operation coverage queries are search goals.

The synchronous crash proof additionally needs Device's write frame
and Checkpoint's physical readiness postcondition. The search follows
the helper implementation directly, but needs explicit device choices,
cut bounds and a replay adapter for weaker persistence. The GNATprove
proof of the synchronous device contract does not extend to reordered
storage.

### Open questions

The follow-ups in [PLAN.md](PLAN.md) remain research directions. A comparison
of implementations needs shared client choices and a specified relation
between environment outcomes. Contract-only and GNATprove witness queries
need a way to distinguish admissible states from reachable states. Comparing
other solvers would require retaining the same transition semantics and
replaying their witnesses with the same tests.
