# Plan for A practical guide to SPARK proofs

The [handbook](PROOF_GUIDE.md) is for programmers who can read SPARK
contracts and want to choose between several ways to specify or prove
the same computation. Give each chapter a question that carries through
its examples. Keep the [experimental reports](../experiments/proof_patterns/README.md)
available separately for readers who want to check a result.

A check mark means the section is written. Some later chapters already
have material in the [proof notes](PROOF_NOTES.md). The
[investigation tracker](../experiments/proof_patterns/PLAN.md#investigation-tracker)
records the experiments still needed.

## Preface

- [ ] Explain how to read the examples, what a complete proof covers and
  how to interpret step limits, timeouts and inconclusive results. Use
  the bit extraction example to show how a budget changes a conclusion.

## 1. Specifying functional correctness

[Chapter 1](PROOF_SPECIFICATIONS.md) asks which results a contract allows.

- [x] 1.1 Compose two updates with a function. Compare Append and Is_Append.
- [x] 1.2 Prove the descriptions equivalent. Test what a redundant
  conjunction buys the clients.
- [x] 1.3 Specify a complete update with a delta aggregate. Find the
  missing length guarantee in a weaker pointwise description.
- [x] 1.4 Compare whole-model and pointwise equality for reversal.
- [x] 1.5 Characterize sorting by order and multiplicity. Link to
  [the uniqueness proof](PROOF_SORTING.md) and identify where ties
  between distinct records require a separate stability guarantee.

## 2. Designing abstractions and interfaces

Which facts must cross a package boundary?

- [ ] 2.1 Keep a rich model inside [range copy](../experiments/proof_patterns/COPY.md)
  and give clients length and element observations.
- [ ] 2.2 Compare [type invariants and operation contracts](../experiments/proof_patterns/SORTED.md)
  by removing the sorted-input premise from both callers.
- [ ] 2.3 Hide the private part. Recover the missing guarantee through
  the public observer and explain why the calls were still legal.
- [ ] 2.4 Decide who handles a full vector by comparing a guarded Push
  with [Try_Push](../experiments/proof_patterns/CAPACITY.md).
- [ ] 2.5 Drop the flag guarantee and the unchanged-state guarantee
  separately. Identify which client obligations depend on each.
- [ ] 2.6 Compare Contract_Cases with a conditional postcondition, including
  the checks for complete and disjoint cases.

## 3. Constructing loop invariants

What must survive one iteration? Use the [paired examples](../experiments/proof_patterns/README.md#which-proof-annotations-help)
to distinguish initialization, preservation and the final postcondition.

- [ ] 3.1 Generalize the final suffix property to the moving index.
- [ ] 3.2 Connect a running count or maximum to a recursive prefix model.
- [ ] 3.3 Preserve the untouched region in Fill and Redact. Explain why
  Redact needs it before loop exit.
- [ ] 3.4 Bound a modular subtotal to preserve its mathematical value.
- [ ] 3.5 Keep a witness for a maximum or a decreasing pair.
- [ ] 3.6 State properties of slid slices in the caller's coordinates.
- [ ] 3.7 Carry exclusions across nested [substring searches](../experiments/proof_frontiers/GUIDANCE.md#is_utf8-and-substring-search).
- [ ] 3.8 Separate the essential inner bound in Count from removable
  outer bounds in Count and UTF-8 validation.

## 4. Lemmas and intermediate assertions

When does stating an intermediate fact pay for the work of proving it?

- [ ] 4.1 Follow a visible [recursive definition](../experiments/proof_patterns/PREFIX.md)
  directly in a prefix traversal.
- [ ] 4.2 Hide the definition and recover the proof with step equations
  and an appropriate base case.
- [ ] 4.3 Relate one bitmap update to a global count with a
  [prefix lemma](../experiments/proof_patterns/README.md#account-for-a-single-bit).
- [ ] 4.4 Apply the same lemma backwards to account for clearing a bit.
- [ ] 4.5 Revisit Unique from Chapter 1. Separate the cost of proving
  the lemma from its use in agreement and idempotence.
- [ ] 4.6 Split symbolic shifts and masks. Compare the hardest obligation
  and total proof time separately.
- [ ] 4.7 Remove intermediate snapshots and assertions from overlapping
  writes while keeping the operation contracts fixed.
- [ ] 4.8 Investigate the two quantified Count equations in Unique.
  Report the observed effect separately from any explanation of it.

## 5. Writing expressions for automatic proof

What can we change while keeping the same mathematical meaning?

- [ ] 5.1 Establish equivalence on the stated domain and check that
  both expressions are defined, including near index limits.
- [ ] 5.2 Compare local and caller coordinates in the [first-match study](../experiments/proof_frontiers/FORMS.md).
- [ ] 5.3 Show the tie between universal absence and negated existence.
- [ ] 5.4 Test whether matching the callee's observer explains the
  different outcomes in Fill, Copy and In_Place.
- [ ] 5.5 Vary the placement of the conditional in the reversal invariant
  independently of observer choice. The current result is exploratory.
- [ ] 5.6 Recheck [two divisions by ten versus one by a hundred](../experiments/proof_frontiers/CASES.md#a-proof-sensitive-division)
  against the recursive digit model and compare generated code.
- [ ] 5.7 Revisit the shift and mask example at several proof budgets
  to decide when to recommend a split.

## 6. Performance and proof effort

Which implementation would we choose for a given workload and proof budget?

- [ ] 6.1 Compare scalar and blocked [byte counting](../experiments/proof_frontiers/SEARCH.md).
- [ ] 6.2 Count two decimal digits per iteration with the same number
  of invariants as the one-digit version.
- [ ] 6.3 Trade a second row of storage for fewer invariants in
  [Levenshtein distance](../experiments/proof_frontiers/CASES.md).
- [ ] 6.4 Compare direct indexing with sliding slices for first-match search.
- [ ] 6.5 Use the [interactive measurements](../experiments/proof_frontiers/guidance.html)
  to vary input size, early matches and misses.
- [ ] 6.6 Account for helper contracts and proof-only code when comparing
  implementations with the same invariant count.
- [ ] 6.7 Measure the effect of removing annotations. Compare successful
  proofs separately from attempts that exhaust the budget.
- [ ] 6.8 Show how wall and CPU budgets can favor different implementations.

## Supporting material

- [ ] Write a methodology page covering input domains, control experiments,
  native tests, proof coverage, solver budgets and timing under load.
- [ ] Organize the evidence by proof patterns, API comparisons,
  implementation comparisons and performance measurements. Link each
  report back to its discussion in the guide.
- [ ] Add an index by operation and proof obligation, and references.

## Editorial conventions

Use one page per chapter, with numbered sections. Begin with a concrete
program and a client obligation. Show a plausible wrong answer or a
weakened contract where it clarifies the argument. Make the mathematical
reasoning readable independently of the experimental notes.

Set each evidence note as a Markdown quotation with a bold numbered
label, a scoped result and a link to the detailed study. Include ties
and negative controls. State what is still conjectural. Check the linked
Ada sources and render both the Markdown and the site before publication.
