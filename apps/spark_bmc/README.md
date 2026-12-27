# spark-bmc

Find a shortest execution that makes a Boolean circuit's bad signal true,
or establish safety through a given number of transitions. Time zero counts.
Build with `make build` in this directory.

```sh
bin/spark-bmc 5 <<'AAG'
aag 1 0 1 1 0
2 3
2
AAG
```

The single latch starts at zero and toggles at every step. Its value is
also the bad signal.

```text
unsafe at 1
frame 0 inputs= latches=0
frame 1 inputs= latches=1
```

With bound 0 the answer is `safe through 0`. Both answers exit with status
zero. A nonzero exit means there is no usable answer. Bits in each group
follow declaration order. Inputs on the final frame can affect the property.

Pass `--external` before the bound to [check external proofs](../../libs/solver_io/README.md)
at consecutive depths. `BMC.Query` supplies the CNF and `BMC.Validate`
proves the result at a single depth against the circuit. The CLI drives
the loop and returns `unknown at D` with exit 1 on the first failed check.
The original `BMC.Check` retains its proved shortest-depth contract.

## Crash consistency

The [crash_kv](../../experiments/crash_kv/README.md) experiment turns
the Ada shadow and journal backends into AIGER circuits. The example
and `make test` require Python 3.11 or newer with the Libadalang Python
bindings. Set `BMC_PYTHON` in an ignored `local.mk` to use a dedicated
interpreter. The checker itself has no Python dependency.

```sh
make crash ARGS='--fault skip_checkpoint --replay'
make crash ARGS='--backend shadow --fault early_publish --replay'
make crash ARGS='--device reorder --fault no_log_flush --replay'
make crash ARGS='--arbitrary --transactions --device reorder --emit obj/journal.aag'
make test-crash
```

One frame chooses a call and an interruption within it. The next frame
starts from its durable image after restart. Each call can be a fresh
`Put` (including deletion), `Recover`, or, with `--transactions`, a
`Commit` of any three values. Successful returns require a valid image
with exactly the requested map. Crashes allow the incoming or target
map, and recovery requires the incoming map in both cases.

- `--calls N` searches up to N calls from empty (default three). Since
  the property observes the call in the current frame, the AIGER bound
  is N minus one. Witnesses minimize calls. For the chosen final call
  the example also checks earlier cuts with the same persistence choices.
- `--arbitrary` checks one call from every valid disk, including stale
  inactive data. The extractor also checks that the empty disk is valid.
  Passing these checks gives an induction argument for any sequence of
  calls with restart between them in this finite model. A failure may
  start from an unreachable disk. Use `--calls` to find a reachable trace.
- `--device sync` makes each word durable immediately. With `fifo` any
  prefix of writes since the last flush can survive. With `reorder` any
  subset can survive. A completed flush makes all prior writes durable.
  An interrupted flush can leave any of the pre-completion outcomes.
  The example allows up to four writes per group and 14 events per call.

[extract.py](examples/extract.py) follows the Store bodies, resolves
the local helper calls and evaluates the Valid and Decode expression
functions from the selected backend. It handles the concrete control
flow and addresses of this experiment, positional map aggregates, simple
bounded expressions and selected array operations. It assumes the
crash_kv package names, word widths, layouts and meaning of `Updated`.
It uses syntax trees without Ada name resolution. Unsupported statements on
explored paths raise errors. The extraction, storage model and replay are
trusted Python code outside the SPARK proof. The proof starts at the
Boolean circuit supplied to BMC.

`--replay` builds a temporary Ada driver from the same optionally mutated
source. Trace line numbers refer to that source. For synchronous cuts the
driver exits at the selected write. For buffered cuts the driver records
the actual event stream and Python applies the survival choices to its
prefix before restarting Ada. Replay checks the events, durable words,
decoded views and contract violation. These are simulated device outcomes.
There is no claim about an actual power cut, write tearing or I/O errors.

`make test-crash` also compares the original and early-clear journal
on the same schedule. See [the experiment results](../../experiments/crash_kv/README.md#symbolic-checks)
for the eight mutations and proof boundaries.

## Input

`bin/spark-bmc BOUND [FILE.aag|-]` reads standard input by default. It
accepts a dense, topologically ordered subset of
[ASCII AIGER](https://fmv.jku.at/aiger/FORMAT) with
[1.9 latch initialization and bad properties](https://fmv.jku.at/hwmcc11/beyond1.pdf).

- Use `aag M I L O A [B [C [J [F]]]]`. Exactly one output or one bad
  property is required. Constraint, justice and fairness counts must be zero.
- Number the inputs, latches and AND gates consecutively from 1 in that
  order. The property line comes after the latches and before the gates.
  Each gate can refer only to earlier nodes. Latch updates may refer to
  any node. The reader stops after the definitions, ignoring symbols and comments.
- Literals 0 and 1 are false and true. Literals `2*i` and `2*i+1` are
  node `i` and its negation. Latch lines give the current literal, next
  literal and optional reset. Reset defaults to 0, can be 1, or can be
  the current literal for an arbitrary initial bit.

## Ada API and proof

```ada
with BMC; use BMC;
with SAT;
procedure Toggle is
   S : constant Circuit := (Last => 1, Nodes => [1 => (Latch, 3, Zero)], Bad => 2);
   T : SAT.Assignment (1 .. Length (S, 5));
   Found : Boolean;
   Depth : Natural;
begin
   Check (S, 5, Found, Depth, T);
   pragma Assert (Found and then Depth = 1);
end Toggle;
```

Check `Valid (S)` and `Fits (S, Bound)` first for external data. On success,
the counterexample occupies the first `Length (S, Depth)` bits. Node `I`
at time `D` has index `D * (S.Last + 1) + 1 + I`, including node zero.
`Counterexample` checks the initial state, all gate equations, simultaneous
latch updates and the final property.

Each depth gets a fresh [SAT](../../libs/spark_sat/README.md) problem.
Each wire at each time has a Boolean variable. Three clauses constrain each
variable, and one unit clause requires the final bad signal. The core proves
that the clauses hold exactly for legal violating traces. `Completeness`
relates **any** such trace to the solver's existential specification.
`Check` excludes every smaller depth on a hit and every depth through
the requested bound on a miss. It makes no claim about later depths.

The limit is 65,536 cells, counting `(M + 1) * (BOUND + 1)`. Proof assumes
sufficient memory including stack for recursive SAT search. Search can be
exponential. The AIGER reader, trace formatting and Python models are
outside the proof.

Run `make test` for explicit-state comparisons, trace replay, malformed
inputs and the journal demonstration. `make test-contracts` runs small
cases because assertions execute exhaustive SAT specifications. Run
`make flow prove format-check` for the core and
`make -C ../../libs/spark_sat prove` for the underlying solver.
