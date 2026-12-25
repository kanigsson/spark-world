# spark_re

The kernel in `src/` is a byte-oriented Thompson NFA library. The
two Ada programs in `cli/` use it for record selection and recursive
search. The license is `Apache-2.0 WITH LLVM-exception`. Do not copy
implementation code from GPL-only projects.

## Changing the proof

Read [docs/PROOF.md](docs/PROOF.md) before changing `src/` and keep
it in step. The caller relies on the result for the original pattern
and **any** input. `Compile` establishes `Compiled_From`.
`Lemma_Compiled_Match` connects it to the independent byte grammar
and span semantics. [Verify_Client](tests/verify_client.adb) exercises
this contract through the public interface.

- The children of `Spark_Re_Trees` share the syntax tree. Keep parsing
  independent of NFA instructions and matching independent of pattern
  syntax. `Reduced` gives the compiler equivalent bounds for nested
  repetition. `Coalescing` combines adjacent byte repetitions and
  `Counted` proves the length guard. The facade composes the proofs.
- Greedy and lazy quantifiers have the same Boolean language. Change
  the lexical model, scanner and tests together. The proof makes no
  claim about span priority or capture histories.
- An inconclusive fast path must preserve every possible match.
  A failed direct guess restarts simulation on the original input.
  Within simulation the local DFA hands back the exact sparse state
  at its current offset. Exercise both cases at high string bounds.
- Keep the kernel free of I/O, heap allocation and global state.
  The constrained parser result is built in place. Check secondary
  stack use before changing its return type.
- Semantic models use the `Static` ghost level. GNATprove checks them
  and neither build executes them. Keep the big integer dependency
  inside `Spark_Re_Proof` so it adds no runtime elaboration.
  Keep proof failures visible. The library project checks the default
  `Regex` instance. `make prove-generic` checks an instance with
  symbolic budgets. Its two argument functions must stay opaque to the
  proof of the instance. The 60-second target timed out on three calls
  in `Lemma_Frame_Syntax_Frame` with GNATprove FSF 16.1.0. A separate
  per-path run proved all 12 checks of that lemma. Keep any failures
  visible and use [the replay command](docs/PROOF.md#symbolic-parser-checks)
  to distinguish those timeouts from a new failure.

## Front ends

`common/spark_cli` owns record framing and I/O. `common/grep_front`
owns shared options, selection, prefixing, literal escaping and exit
status. Keep program-specific letters in their respective programs.
In particular `spark-grep -i` and `spark-grep -P` must fail. The
shared front end has its own dependency-free SPARK project. Adding
a project dependency can bring all its proof obligations into that
run. Pass already formatted counts and line numbers to the front end.

`Grep_Diag` has a SPARK specification over an ordinary Ada body that
names standard error. CLI adapters, glob translation, filesystem
operations and task scheduling remain outside the proof. Keep both
vendored crates here until another project uses them.

## Verification

```sh
make test             # release library, front end, CLI, walker and matcher
make test-contracts   # both build-mode switches must change together
make flow
make prove            # pinned GNATprove, level 4
make prove-generic    # symbolic node and state budgets, level 4
make prove-client     # public contract, separate object directory
make prove-front      # shared front-end decisions, level 2
make bench            # release engines, per-record agreement before timing
make format-check
```

Use [docs/BENCHMARKS.md](docs/BENCHMARKS.md) to reproduce comparisons
on a fixed corpus. Changes to `src/` change the default benchmark input.
`GNAT.Regexp` matches entire strings. Use equivalent whole-string
patterns for that column and keep tests of the two faulty `GNAT.Regpat`
lazy cases separate from timings. See [docs/ROADMAP.md](docs/ROADMAP.md)
for the algorithm choices and references.
