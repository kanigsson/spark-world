# Which bounds does Count need?

Keep the bound on the byte subtotal. The outer bound on the number of
characters processed was removable at every setting that proved the
original. That takes the block loop from five invariants to four while
preserving its functional contract, helper contract and termination proof.

The search also found two useful block widths beyond the [first
comparison](WIDTHS.md). At 127 bytes a 96-byte block beat the simple loop.
At 223 bytes a 192-byte block beat both 128 and 224. The shipped library
is unchanged.

## Proof results

Each entry counts successful widths out of seven. Both repetitions had
to prove all checks, including the nested `Tally` body. The simple loop
proved in every configuration. At 7,000 steps the FSF 16 releases
proved 14 blocked variants each. FSF 15 proved only the simple loop.

| GNATprove | Alt-Ergo steps | Both bounds | Drop Done | Drop Part | Drop both |
| --- | ---: | ---: | ---: | ---: | ---: |
| FSF 15.0 | 5,000 and 7,000 | 0 | 0 | 0 | 0 |
| FSF 16.1.0 and 16.2.0 | 5,000 | 0 | 0 | 0 | 0 |
| Pro 27.1rc (20261210) and 28.0w (20261215) | 5,000 | 7 | 7 | 0 | 0 |
| Both FSF 16 and both Pro builds | 7,000 | 7 | 7 | 0 | 0 |

FSF 15 reported unrecognized Alt-Ergo answers on every blocked variant.
The zeros count complete proofs. The [runner](../../tools/research/README.md)
classifies these outcomes as inconclusive when comparing releases. At
7,000 steps the remaining checks included the tail invariant, the result
range and the postcondition. Removing Part also left the subtotal
equation open.

For one diagnostic, we saved the 224-byte loop's subtotal preservation
obligation with `--debug-save-vcs --limit-line=fast_strings.adb:32`.
The bundled Alt-Ergo 2.6.0 reported `Step_limit_reached` at 5,000 steps
when run directly on that file and proved it in 5,475 steps with a
7,000-step allowance. That explains one unrecognized answer.

The four newer installations gave the following results.

- **Part** means `Natural (Part) <= J`. All 224 runs without it reached
  the step limit on preservation of the subtotal equation. This agrees
  with the [smaller examples](../proof_patterns/README.md#bound-the-subtotal).
- **Done** means `Done <= S'Length`. Removing it preserved every passing
  proof. It did have a measurable effect on some failing proofs. At
  5,000 steps the FSF 16 builds left an additional outer invariant open at
  widths 32 and 128 when this bound was absent.
- At 5,000 steps both FSF 16 builds left a range check and the postcondition
  of Count open on every blocked variant. Changing the width alone never
  moved a proof across the budget threshold. The comparison concerns
  complete tool distributions. It cannot isolate the cause of a difference.

## Time and guidance

At 5,000 steps on FSF and at 7,000 on FSF 15, only the simple loop qualifies.
The plot covers the other six configurations. The suffix `-done` denotes
the omitted bound. The simple loop remains on every frontier because it
needs just one invariant. The best blocked loop earns a place only when
it is faster. Its helper contract and loop variant are common to all
blocked candidates and are excluded from the invariant count.

![Count frontiers by input size and number of loop invariants](count-frontier.svg)

These are median ns/call and observed ranges over five runs. The first
two rows show the newly competitive widths. At 4 KiB the ranges overlap,
so the ordering by median deserves a repeat on another machine.

| Bytes | Lowest median | Range | Runner-up | Range |
| ---: | --- | --- | --- | --- |
| 127 | 96 at 13.77 | 13.32–13.97 | simple at 14.95 | 14.78–15.32 |
| 223 | 192 at 13.97 | 13.46–14.27 | 96 at 16.05 | 15.66–16.30 |
| 4,096 | 224 at 60.52 | 59.18–85.89 | 192 at 63.65 | 61.47–64.99 |
| 1,048,576 | 224 at 14,399.88 | 14,290.18–14,549.91 | 192 at 15,005.03 | 14,605.64–15,625.36 |

## Replay

Use the [Count setup](README.md#replay), including GNU objdump. Set
`PROVERS` in the desired comparison order and run `make search WORKERS=12`.
Lower the concurrency on smaller machines. The 2026-12-16 run used an
AMD Ryzen 9 3950X and GCC 16.2.1 (20261214) with native optimization.

1. [Generate](count.py) the simple body from `0d8e5a7` and seven blocked
   bodies from `dcbe2de`, in 32-byte increments from 32 through 224.
   Enumerate all four subsets of the two bounds at each width. Keep all
   three prefix equations fixed. This search establishes the minimum
   within those subsets only.
2. Test all 29 full builds (398,911 checks each). Verify identical Count
   disassembly across the four annotation sets before sharing measurements.
   Time the eight implementations on aligned, warm strings with one match
   every eight bytes. Use the original benchmark's best of three batches,
   alternating the order over five runs before starting proofs.
3. [Prove](proof.py) every candidate twice at both budgets on every
   installation, using fresh directories, no result cache, a five-second
   timeout and counterexamples disabled. The original 464 trials and
   116 additional FSF 15 trials agreed across repetitions. None timed out.
4. [Generate](search.py) the Markdown tables and SVG plots from the
   recorded samples. The runner keeps the input hashes, raw measurements,
   proof diagnostics and tool identities outside Git. Only complete
   repeated outcomes qualify for the release comparison.
