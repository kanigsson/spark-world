# Roadmap

The contract is a Boolean answer for search or whole-input matching.
Changes to the representation, compiler or simulator can keep that
contract. A feature that exposes a preferred match needs a richer
specification.

## What is in place

- All six repetition operators accept a lazy suffix. It changes the
  order of the choices in a matcher that reports a span. Existence
  depends only on the available choices, so the grammar records the
  same bounds in both forms.
- Programs can be sized to their instructions and class masks.
  Direct matching, filtering, the length guard and sparse simulation
  are proved against the same byte language. See [PROOF.md](PROOF.md).
- Both CLIs retain a match workspace across records. The recursive
  walker also screens globs by literal fragments, classifies each entry
  once and restores traversal order after parallel searches. Those
  optimizations belong to the CLI. Library and walker measurements
  are separate in [BENCHMARKS.md](BENCHMARKS.md).

## Design references

The [sparse set](https://research.swtch.com/sparse) supports constant-time
clearing and de-duplication. Using a single set for both sides of the
byte step depends on one additional fact here. Reading a state emits
at most one target before the next closure begins.

[Cox's one-pass matcher](https://swtch.com/~rsc/regexp/regexp3.html)
uses a unique next action to avoid active-set simulation. Here the direct
matcher can also speculate through an ambiguous choice. A failed guess
forces a fresh simulation. A work budget bounds the cost of speculation.

[Cox's lazy DFA construction](https://swtch.com/~rsc/regexp/regexp1.html)
caches NFA state sets and their successors. Here the table learns both
the sets and the byte equivalences from the program during a single
call. A row contains all destinations for one byte class. This lets
the processor load it while the previous byte is still determining
the active state. The proof permits a return to sparse simulation
at any interior boundary.

[Barrière and Pit-Claudel, section 4.5](https://arxiv.org/html/2311.17620)
show how expanding each `e+` as `ee*` can cause exponential growth
when pluses nest. Here `+` and `+?` enter the loop body directly. The
proof only needs a Boolean answer, so a nullable body can use the same
instructions for the mandatory and later visits. An outer repetition
can also absorb excess copies when its body is an unbounded repetition.
This transformation would need a separate justification for captures.

In a bounded repetition, every optional split can leave the entire
repeat. Bypassing just the next copy adds many ways to accept the same
count. The [Rust regex Thompson compiler](https://github.com/rust-lang/regex/blob/master/regex-automata/src/nfa/thompson/compiler.rs)
discusses this construction. Here `Optional_Shape` specifies the exit
and both directions of the stopping-path proof check it.

## Opportunities within the Boolean contract

1. **More general counted repetition.** For one fixed-width group
   repeated between fixed-width pieces, a start anchor and a fixed
   or uniquely delimited end determine the count. An optional prefix
   can use the length of a fixed suffix in whole matching and omit all
   iterations in search. Two adjacent repetitions of the same
   byte set can sometimes share a single count. Other finite
   repetitions still expand into copies.
   [Holík et al.](https://arxiv.org/abs/2301.12851) identify a broader
   class with synchronized counting.
   [Berglund, van der Merwe and Sung](https://arxiv.org/abs/2606.26679)
   address the cost of copying sets of counts at branches. An extension
   here needs an equivalence for each accepted span, including empty
   iterations, and a storage budget for simultaneous counts.
2. **Larger ambiguous matches.** The local DFA stores up to 15 sets
   of at most 64 NFA states. Longer cycles can run out of space before
   any transition recurs. A single 4,096-bit set already costs 512
   bytes. A larger table should earn its space on a representative
   workload and preserve exact agreement on every hit.
3. **Better start filters.** The current filters exploit literal bytes,
   small trees of alternatives and mandatory instructions. A richer
   extractor must prove that it never skips a possible witness.
   [Korban, Barrière and Pit-Claudel, §4.4.6](https://arxiv.org/html/2612.28652v1)
   describe prefix acceleration in their derivation of a verified
   PikeVM. Here the byte search itself is inside the SPARK proof.

## Changes to the specification

A span-returning API would have to distinguish `a+` from `a+?` on
`aaa`. Captures would also have to specify which history survives when
threads meet. [Barrière, Deng and Pit-Claudel](https://arxiv.org/abs/2507.13091)
give an ordered semantics and prove a PikeVM against it. A comparable
proof for another dialect would need its own rules for branch order,
repetition and empty matches.

Lookaround is a separate language extension.
[Barrière and Pit-Claudel](https://arxiv.org/abs/2311.17620) describe
linear algorithms for several forms under specific semantic conditions.
Backreferences, Unicode processing and full command-line compatibility
with grep or ripgrep remain outside the scope of this byte matcher.
