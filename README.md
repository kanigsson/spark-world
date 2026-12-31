# spark-world

spark-world is a research platform for studying the verification of efficient
software in SPARK. **How fast can we make a program while keeping it easy to
prove, and how does that trade-off change as SPARK evolves?**

We use the programs and libraries below to explore three questions.

- **Performance and proof.** Given the same functional specification and a
  fixed proof budget, which implementations run fastest on each workload?
- **Proof patterns.** Which invariants, lemmas and ways of writing code make
  proofs easier, and when do those techniques carry over to another program?
- **Tool evolution.** Which proofs become easier or harder when we replay
  unchanged sources across GNATprove releases?

The [research plan](docs/RESEARCH.md) starts with byte counting and substring
search in [Fast_Strings](libs/fast_strings/README.md). It describes how to
compare implementations, measure proof costs and turn findings into executable
examples. Each project documents its own verification scope and limitations.

Read the [practical guide to SPARK proofs](https://kanigsson.github.io/spark-world/)
or [browse the Markdown](docs/PROOF_GUIDE.md). The guide connects common
proof problems to worked examples, controlled comparisons and counterexamples.

Explore the [Fast_Strings results](experiments/proof_frontiers/GUIDANCE.md)
and [interactive plot](experiments/proof_frontiers/guidance.html) for Count,
byte and substring Find and Reverse_Find, May_Match, ASCII_Prefix and Is_UTF8.
Open the HTML file locally to switch workloads, proof costs and releases.

Run `make -C tools/research` to replay the studies. The [research
runner](tools/research/README.md) keeps local proof results so you can add a
GNATprove release and compare it with earlier builds.
Use `make -C tools/research time OPTIONS="--only forms"` to measure
[wall time and CPU time](experiments/proof_frontiers/FORMS.md) across releases.

## Tools

- [slotrun](apps/slotrun/README.md) runs batch commands with time and memory limits and shares concurrency slots across independent callers.
- [spark_auth](apps/spark_auth/README.md) protects one HTTPS site per instance with Caddy and a proved SPARK session and login policy.
- [spark-bmc](apps/spark_bmc/README.md) checks Boolean circuits for shortest counterexamples and replays crash-consistency failures.
- [spark-smt](apps/smt_cli/README.md) checks SMT-LIB scripts over integer differences or uninterpreted functions and prints models.
- [spark-sat](apps/sat_cli/README.md) solves DIMACS CNF formulas and prints a model or UNSAT.
- [spark-impact](apps/spark_impact/README.md) selects affected spark-world components in dependency order, explains each selection and can run their Make targets.
- apps/fuzzy: A fuzzy matcher that can be used as a replacement for fzf
- apps/git_view: a git history viewer
- [shx](apps/shx/README.md) is a Helix-style terminal editor with a SPARK editing core and recovery drafts.
- [spark-review](apps/spark_review/README.md) is a pager-style Git diff viewer with proved histogram comparison and syntax highlighting.
- [repo](apps/repo/README.md) searches changed lines and edits versioned byte ranges.
- apps/spark_re: A regex implementation with tools spark-rg and spark-grep
- [spark_diff](apps/spark_diff/README.md) ships unified diff generation, strict single-file and directory patch application, and three-way text merge. Its SPARK core proves byte-level reconstruction.
- apps/inflate: A decompression tool
- apps/brotli: A Brotli decompressor
- apps/display: ion-display renders binary Amazon Ion streams as readable text
- apps/ion_tools: ion-require, ion-where, ion-project, ion-map, ion-fold and ion-check
- apps/files: ion-files lists filesystem entries and nested trees as typed Amazon Ion records
- apps/system_info: ion-env and ion-proc emit typed environment and Linux process records

## Libraries

- [fast_strings](libs/fast_strings/README.md) provides proved byte search,
  translation tables, ASCII case-insensitive ordering and hashing, lexical
  Unix paths, streaming literal replacement, UTF-8 validation and UTF-16 conversion.
- [spark_simd](libs/spark_simd/README.md) provides integer SIMD operations
  with SPARK contracts for SSSE3, SSE4.1 and AVX2.
- [spark_binary_search](libs/spark_binary_search/README.md) implements all
  three `GNAT.Binary_Search` generics, including full-range discrete indices.
- [spark_patterns](libs/spark_patterns/README.md) implements the
  `GNAT.Regexp` and `GNAT.Regpat` interfaces in SPARK, including filename
  globs, ordered search, captures and backreferences.
- [text_templates](libs/text_templates/README.md) formats positional fields
  with integer and Boolean conversion, padding and escaped braces.
- [ini_settings](libs/ini_settings/README.md) reads INI sections and typed
  settings from a supplied snapshot. Missing keys can use defaults.
- [array_search](libs/array_search/README.md) sorts arrays in place and
  finds lower and upper bounds. Sorting preserves element multiplicities.
- [seeded_random](libs/seeded_random/README.md) provides reproducible
  32-bit streams, snapshots and bounded sampling with a retry budget.
- [civil_time](libs/civil_time/README.md) provides Gregorian dates,
  checked millisecond arithmetic and a fixed ISO 8601 timestamp format
  that preserves unknown offsets.
- [spark_smt](libs/spark_smt/README.md) proves Boolean search with integer difference constraints and congruence closure for ground terms.
- [spark_sat](libs/spark_sat/README.md) proves SAT and UNSAT results for Boolean CNF formulas.
- [persistent_btree](libs/persistent_btree/README.md) stores ordered 32-bit
  key/value pairs in a packed B+ tree with proved atomic snapshot commits
  under an explicit storage model.
- [directed_graphs](libs/directed_graphs/README.md) proves strongly connected
  components, topological sorting, unweighted shortest paths, and impact queries.
- [vcdiff](libs/vcdiff/README.md) makes and applies binary patches, using
  spark-sais to find source ranges reused in the target.
- [reed_solomon](libs/reed_solomon/README.md) recovers two known erasures or
  locates and corrects one unknown corrupt shard, with end-to-end SPARK proofs.
- [spark-sais](libs/spark-sais/README.md) builds suffix arrays and LCP arrays
  and implements the classical and bijective Burrows–Wheeler transforms.
- git_changes: A library to access git information
- json: json parser
- [ore](libs/ore/README.md) provides bounded byte and bit operations, ASCII
  classification, signed number conversion in bases 2–36, Base64 quartets
  and record scanning.
- [byte_io](libs/byte_io/README.md) handles short reads and writes on blocking
  file descriptors. Its OS calls are trusted.
- [host_io](libs/host_io/README.md) provides Linux process observations,
  clocks, owned files and directory cursors, buffered lines, metadata,
  bounded traversal, filesystem changes, advisory locks, random bytes,
  bounded subprocess capture, mixed polling, IP addresses, host and
  service lookup, and owned Linux stream and datagram sockets.
- tui: TUI helpers
- [source_syntax](libs/source_syntax/README.md): shared lexical highlighting for Ada/SPARK, Python and OCaml
- unicode_text: A unicode string library
- ion: Binary Amazon Ion 1.0 codec and text writer, with SPARK Silver proofs
- [command_protocol](libs/command_protocol/README.md) shares three-valued settings,
  option parsing, structured help and quantified Ion command contracts.
- stream_types: Bounded row/presence-polymorphic types and scheme unification

### Checking shared library operations

Select the FSF compiler pinned in [tools/toolchain.mk](tools/toolchain.mk)
on PATH. The proof driver resolves the matching GNATprove release. Run
these checks from the repository root.

```sh
make -C libs/ore test-text prove-text
make -C libs/byte_io test prove
make -C libs/command_protocol test-options prove-options
make -C libs/fast_strings test-bytes prove-bytes
make -C libs/array_search test prove
make -C libs/seeded_random test prove
make -C libs/civil_time test prove
make -C libs/fast_strings test-transform prove-transform
make -C libs/text_templates test prove
make -C libs/ini_settings test prove
make -C libs/host_io test prove test-ownership
```

The command protocol's full Ion integration still needs the SPARK Pro
Unicode units. The focused option checks have no Ion dependency.

## Experiments

- [proof_frontiers](experiments/proof_frontiers/README.md) replays a
  [search over block widths and loop invariants](experiments/proof_frontiers/SEARCH.md)
  across GNATprove installations and compares [three more operations](experiments/proof_frontiers/CASES.md)
  under shared contracts.

- [proof_patterns](experiments/proof_patterns/README.md) shows which
  annotations help with modular arithmetic, slices, array updates, bit
  operations and recursive models. Each example has a replayable alternative.

- [spark-check](experiments/spark_check/README.md) searches for sequences of
  Ada API calls that fail a check and generates Ada reproducers.

- [sequence_diff](experiments/sequence_diff/README.md) compares sequences
  using edit distances, edit scripts, common subsequences and alignments.
- [float_text](experiments/float_text/README.md) explores decimal conversion
  algorithms for IEEE binary32 and binary64 values.

- [crash_kv](experiments/crash_kv/README.md) proves atomic updates on shadow
  and journal stores and checks their persistence ordering with spark-bmc.

- [geometry](experiments/geometry/README.md) implements exact integer predicates,
  convex hulls, Delaunay triangulations, and closest-pair and polygon queries.

- [BWT](experiments/BWT/README.md) contains the original proof notes, corpus
  benchmarks, and reference comparisons for the algorithms shipped in spark-sais.
- [roaring](experiments/roaring/README.md) implements 32-bit bitmaps with proved
  set operations and a portable Roaring codec.

The structured-shell ecosystem and its type system are documented in
[docs/ION_TYPES.md](docs/ION_TYPES.md).
