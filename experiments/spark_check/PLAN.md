# spark-check

## Goal

Given a stateful Ada/SPARK API, find a shortest legal sequence of calls
that violates a contract, invariant or run-time check. Emit a small Ada
test that reproduces the failure. If the search finds no violation, say
exactly which initial states, operations, bounds and assumptions it covered.

The first release should work on a circular queue, a small allocator and
both [crash_kv](../../experiments/crash_kv/README.md) backends with **one
translator**. Adding an example may require a contract, a reference model
or an environment description. It must require no special cases for that
package in the translator.

## First user experience

Start with a capacity-two queue. Select its constructor and public operations
in a project, enable checks and search up to six calls. For a faulty head
update, a useful result would include a source location, the first failing
check, and a test like this one.

```ada
declare
   Q : Queue := Empty;
begin
   Push (Q, 12);
   Push (Q, 17);
   Pop (Q);
   Push (Q, 23);
   Pop (Q);
   pragma Assert (First (Q) = 23);
end;
```

The generated test must build against the selected implementation and run
without a solver. Report a replay mismatch separately, with the first
divergent observation. Preserve the inputs and build settings for diagnosis.

## Semantics of a check

One transition executes one API call. Use a finite state containing the
package variables or a designated private object and any explicit environment
state. Fresh inputs select an operation, its arguments and environment choices.
The caller selects the project, scenario variables, API, initialization,
property and call bound. Resolve types and overloads with Libadalang in that
project context.

| Ada construct | Model |
| --- | --- |
| Elaboration or constructor | Initial states and initialization checks |
| Public precondition | Permit calls satisfying it in the entry state |
| Calls made by the implementation | Check the callee's precondition at the call site |
| Parameters and results | Capture entry values, outputs and permitted updates |
| Postcondition and `'Old` | Compare return observations with the saved entry state |
| Type invariant | Check at the applicable Ada boundaries |
| Failed run-time check | Record the check kind and source location as a violation |
| External operation | Use a declared relation over state, results and permitted exits |

Evaluate checks in source order where defined and honor short-circuiting.
A run-time failure in a precondition is itself observable. Prevent invalid
input encodings and disabled calls from creating reachable successors.
Report unreachable operations to expose vacuous results. Check initialization
even when the call bound is zero. Test dead ends where no legal next call exists.

Distinguish a search from initialization from a preservation check over
all states satisfying a candidate invariant. An arbitrary-state witness
can be unreachable. An unbounded claim requires initialization, inductive
preservation and implication of the safety property under the same assumptions.

## Architecture and assurance

1. **Ada front end.** Lower resolved source into a typed transition system
   with explicit checks, input domains, entry snapshots and source locations.
   Diagnose unsupported constructs and missing environment descriptions.
2. **Interpreter.** Give the transition system an executable semantics.
   Compare each step against compiled Ada with assertions enabled.
3. **AIGER backend.** Encode state as latches and choices as inputs. Keep a
   map from bits to typed values, operations and checks. Feed the circuit to
   [spark-bmc](../../apps/spark_bmc/README.md). If a frame observes the
   current call, a search of N positive calls uses bound N minus one.
4. **Witness decoder.** Reconstruct arguments, intermediate observations,
   external outcomes and the first failing check. Replay the trace in the
   interpreter and through a generated Ada driver.

Implement the computational core in SPARK. Prove absence of run-time errors,
then prove the correspondence between typed steps and encoded transitions
in both directions. Every represented violation must describe a legal
failing execution, and every modeled failing execution must have an encoding.
Track the separate argument from Ada source to the typed model. Initially
trust source extraction, project loading, serialization, environment models
and build orchestration. Differential tests exercise those boundaries.

The existing [crash extractor](../../apps/spark_bmc/examples/extract.py)
is a useful comparison point. It assumes known package names, layouts and
operations. Keep it as an independent regression oracle during development.

## Milestones

### 1. Define and interpret the finite subset

Support Booleans, enumerations, bounded integers, modular types, records,
fixed arrays, package state and private objects. Start with sequential,
nonrecursive calls, conditionals and statically bounded loops. Preserve
base-type overflow, subtype checks, modular wraparound, array lower bounds,
initialization and parameter semantics. Reject unresolved aliasing,
ambiguous side effects, unsupported exception handling, tasking and
unbounded storage. Exceeding a configured limit must yield an incomplete
result, never a successful safety check.

**Exit test.** Compare small programs exhaustively against compiled Ada.
Include negative ranges, nonzero array origins, invalid indices, arithmetic
boundaries, disabled operations, nested calls and unsupported syntax.

### 2. Close the queue example end to end

Compare a circular queue with a simple sequence model. Generate legal
histories of push, pop, clear and queries. Check FIFO order, length,
wraparound and empty/full transitions. Seed wrong-index and stale-value
mutations. Compare shortest call counts with explicit breadth-first search
on tiny capacities. Compile and run every generated counterexample.

### 3. Exercise a bounded allocator

Use a small fixed arena with allocation, release and failed requests.
Check bounds, disjoint live allocations, preservation of other live blocks
and behavior on exhaustion. Distinguish invalid client calls excluded by
`Pre` from operations required to report misuse. Generate a shortest trace
reaching fragmentation as a first test-generation query.

### 4. Recover the crash-consistency results

Model writes, flushes, interruption and restart explicitly. Preserve the
operation-entry snapshot across helpers and check `Program_Exit` only on
permitted abnormal exits. Support synchronous, FIFO and reordered persistence.
Reproduce the [eight mutations](../../experiments/crash_kv/README.md#symbolic-checks)
and the six backend/device preservation checks. Compare decoded maps and
durable words with Ada replay. Keep persistence rules outside the translator.

### 5. Evaluate generality and cost

Run the three examples from the same command and project configuration
format. Record state bits, input bits, gates, clauses, call depth, extraction
time, solve time, peak memory and replay result. Vary capacities and depths.
Record unsupported features, timeouts and translation mismatches alongside
successes. Compare the annotations needed for these checks with the ones
needed for deductive proof in GNATprove.

## Follow-up questions

- Can two implementations be compared by driving them with the same calls
  and comparing public observations, including permitted nondeterminism?
- Can contract-only queries expose unreachable cases, inconsistent
  preconditions or postconditions that admit an incorrect result?
- Can reachability queries distinguish a real GNATprove counterexample
  from a state excluded by a missing invariant?
- When do an SMT-LIB backend, k-induction or IC3/PDR justify their cost?
  Use the same transition semantics and replay tests for each backend.
