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

## Crash consistency

Run `python3 examples/journal.py --replay` after building. The example
models the [journal in crash_kv](../../experiments/crash_kv/README.md)
and the `early_clear` mutation from its negative tests. One symbolic
`Put` starts from an empty image, with all three keys and all eight
values possible. A step performs one atomic durable word write or idles
after completion. A fresh input decides whether to crash immediately
after the write. Crashing drops the program counter and recovery retries
the checkpoint if the journal is valid.

The model checks the recovered map after crashes and checkpoint completion.
Publication commits the requested update. Before that write, recovery must
give the empty map. Recovery overlays a valid entry on the three home words.

The example checks through seven steps. The original checkpoint copies the
value home before clearing the journal. Swapping these writes admits a
four-step failure.

1. Write the journal key.
2. Write a nonzero value.
3. Publish the journal. The recovered map now includes the new value.
4. Clear the valid bit and crash. The home word is still zero.

A crash after step 3 is also possible. The trace shows the actual choices.
Replay builds the original driver and a modified copy in a temporary
directory. It uses the driver's crash cuts, compares the six durable words
to the faulty execution and reads the map before and after the interruption
on both implementations. A further recovery checks whether the loss persists.

This is a bounded, hand-written model of one operation and recovery, with
the experiment's atomic word assumption. The Ada replay tests the link to
the implementation on the reported path. The existing SPARK contracts in
crash_kv cover the general case separately.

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
