## Motivation

SPARK is SMT-based. Some proofs are hard in SMT. Even agents struggle sometimes for hours to complete a proof that requires some deeper mathematical property. Using a proof assistant such as Lean for that seems natural.

Lean is used here as an interchangeable popular proof assistant.

## What this project provides at a high-level

A pure, total (with exceptions) subset of SPARK is defined. The goal is that SPARK expressions of this language can be translated almost as-is to Lean, e.g. mapping a variable to a variable, a Boolean or arithmetic operator to its Lean counterpart, etc. So the translator can be kept simple, and leads to somewhat natural Lean that's also easy to understand for some-one that knows the original SPARK.

The subset consists of Booleans, enumerations, modular integers, characters, SPARKLib functional sequences and many operations on those types, as well as conditionals, case-statements and similar expression-building constructs. Pure and total functions can be defined using such expressions. 

The command-line tool starts from a named Ada declaration (e.g. a Lemma), pulls all dependencies and translates them to Lean. It fails if any of the required declarations contain unsupported features.

## Alternatives

The design space is quite large. Gnatprove is a pipeline from Ada to Why3ML, then pure Why3 logic, then SMT. One could translate to Lean at any of these stages. This project explores picking the first one. 

One could also explore translating from Lean rather than from SPARK, or from a third language. or TO a third language.

Another alternative is to provide some kind of tactic language in gnatprove itself.

## Partial functions

Sequences require a little more discussion. Accessing a sequence at position I is only valid if the sequence has at least that many elements. The language allows this particular construct even though it is not total. All user functions have to be total, so such functions need to guard the access e.g. with a conditional or a short-circuiting boolean operation. In Lean, the proof of the guard is carried to the site of the sequence access. Automated tactics are used to prove that the index fits into the sequence.

User-defined partial functions could be handled in a similar way, but it could lead to a proliferation of proof terms.

## Evaluation

This repo contains some examples that have been realized with this technique. It does work (e.g. spark_patterns/regexp and `sequence_diff`, as well as `geometry`) and I believe it is sufficiently rich.

## Discussion

The advantages again: The translator is kept simple, the SPARK and Lean are kept conceptionallly as close as possible (I don't see a way to be closer). The goal of proving more complex mathematical properties in Lean is achieved.

Disadvantages: The translator forces a certain style of ghost specification via its supported subset, acting as a *Nadelöhr* (eye of the needle) through which all SPARK and their generated Lean specifications have to fit. This may require either adapting the SPARK model so it fits the subset, or introducing a second model and proving equivalence. And the same might need to be done on the Lean side.

Another disadvantage also comes from the subset: the approach can't be applied to any SPARK project, even those who have a clean ghost spec, as the ghost spec might not fit into the subset defined here.

Another disadvantage is in the approach. By translating only ghost specs, a hard proof that arises in the middle of implementation code can not be handled by this approach. Using this approach would therefore require refactoring to extract the difficult proof into a lemma, whose required definitions all fall into the subset.

## Future work

Functional sets and maps can be easily added and would greatly improve the expressiveness. Making gnatprove accept such external proofs would be necessary for a greater adoption.