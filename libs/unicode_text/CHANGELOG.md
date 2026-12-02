# Changelog

All notable changes to this project will be documented in this file. Releases
follow [Semantic Versioning](https://semver.org/).

## [Unreleased]

- Add caller-buffer scalar append, scoped reads on owned strings, and scalar-range
  replacement on caller buffers, bounded strings and fixed or growing owners.
  Forward and reverse scalar search now traverse the input in linear time.

- Add a limited UTF-8 owner with explicit reclamation, buffer adoption,
  independent cloning, in-place append and optional geometric growth.

- Use SPARK Pro and its `SPARK.Strings.Unicode` packages for the scalar types,
  ghost model and UTF-8 operations. Client code that relied on a package
  `use` clause for operators on those types may need a `use type` clause.

## [0.6.0] - 2026-08-28

### Added

- Allocation-free scalar and nonempty-substring split iterators returning
  source-relative byte spans.
- Leading, trailing, and adjacent delimiter handling with explicit empty
  segments and non-overlapping substring matches.
- Public delimiter-free and split-step model relations that specify exact
  source reconstruction without exposing UTF-8 byte arithmetic.
- Arbitrary-source proof clients for scalar and substring reconstruction,
  delimiter absence, progress, and termination.
- Runtime coverage for empty, missing, repeated, overlapping, shifted-bound,
  and mixed-width split cases.

### Changed

- Retained the existing level-2, 30-second ordinary proof budget after all
  2,595 checks proved without split-specific exceptions.

## [0.5.0] - 2026-07-22

### Added

- Validated byte spans and code-point-to-byte span mapping for ordinary and
  bounded strings.
- Byte-span and code-point slicing with byte-preservation, UTF-8 validity, and
  scalar-model slice contracts.
- Forward scalar search, reverse scalar search, substring search, and
  containment for ordinary and bounded strings.
- First-occurrence, last-occurrence, and match-at model relations, plus a
  reusable slice-extension lemma.
- ASCII validity/length proof support and ordinary, bounded, and repeated-search
  proof clients.
- Runtime coverage for slicing and search, including empty needles, offsets,
  mixed-width text, and bounded wrappers.

### Changed

- Search operates over scalar indices directly, making byte-search and
  model-search equivalence available compositionally to clients.

## [0.4.0] - 2026-07-22

### Added

- Generic fixed-byte-capacity bounded strings, including zero-capacity empty
  instances and a private valid-UTF-8 active-prefix invariant.
- Empty and ordinary-string construction, copying conversion, clearing,
  byte/code-point length, indexed access, and scalar, string, and bounded-string
  append operations.
- Model-based bounded equality and source-safe forward cursor iteration.
- Runtime coverage for capacity boundaries, all append forms, unused-storage
  independence, and mixed-width iteration.
- Proof clients for exact-capacity append and repeated append, which also prove
  the instantiated generic implementation.

## [0.3.1] - 2026-07-22

### Added

- Lower-bound-independent `Same_Bytes` and `Is_Byte_Concatenation` ghost
  relations with focused range, prefix, and whole-string lemmas.
- A reusable canonical-encoding injectivity theorem and a model-concatenation
  bridge for initialized result buffers.
- Proof clients for equality of active storage prefixes and model
  concatenation after appending valid UTF-8 text.

### Changed

- The plain-string equality bridge now derives byte equality through the
  shared encoding proof layer.
- Ghost model contracts and assertions use the static assertion level while
  executable contracts and assertions remain enabled at runtime.

## [0.3.0] - 2026-07-22

### Added

- Code-point length and indexed scalar access for valid ordinary strings.
- Source-safe forward cursors with byte offsets, model indices, strict
  progress, and model-order contracts.
- Plain-string prefix, suffix, and scalar-value lexicographic comparison.
- Equality, prefix, suffix, and comparison bridge lemmas connecting concrete
  strings to the shared text model.
- Public-only cursor proof clients and mixed-width runtime coverage.

### Changed

- GNATprove now uses all available provers with a 30-second timeout.

## [0.2.0] - 2026-07-21

### Added

- Strict UTF-8 sequence classification, validation, and zero-based error
  offsets.
- Single-scalar encoding and decoding with proved width and scalar bounds.
- Ghost mapping from valid Ada strings to the common text model, with a public
  byte/model relation and scalar round-trip theorem.
- Exhaustive scalar round-trip tests and systematic malformed-input coverage.

## [0.1.0] - 2026-07-21

### Added

- Unicode code-point and scalar-value types.
- Shared ghost text model based on functional scalar sequences.
- Prefix, append, concatenation, slice, and containment model relations.
- Associativity support and initial client proof-scaling experiments.
- Versioning and compatibility policy.
- Apache License 2.0 with LLVM Exceptions.
