# SPARK pattern matching

Two Ada 2022 packages implement the public operations of the GNAT
byte-string matchers. Both live in this project. The installed runtime
stays in place.

| GNAT package | Direct name | Use it for |
| --- | --- | --- |
| `GNAT.Regexp` | [Spark_Regexp](src/spark_regexp.ads) | A Boolean test on the whole string, including filename globs |
| `GNAT.Regpat` | [Spark_Regpat](src/spark_regpat.ads) | Ordered substring search, positions, captures and backreferences |

The spelling of the first runtime package is `GNAT.Regexp`. The
[independent GCC patch](patches/README.md) only concerns the two lazy
repetition bugs in `GNAT.Regpat`. Neither replacement needs that patch.

## Use

From a project at the usual depth in spark-world, import
`with "../../libs/spark_patterns/spark_patterns.gpr";`. This permits
using the originals and the replacements in the same executable.

```ada
with Spark_Regexp;
with Spark_Regpat;

procedure Example is
   package R renames Spark_Regexp;
   package P renames Spark_Regpat;
   File_Name : constant R.Regexp := R.Compile ("*.{ads,adb}", Glob => True);
   Tag       : constant P.Pattern_Matcher := P.Compile ("<(.*?)>");
   M         : P.Match_Array (0 .. P.Paren_Count (Tag));
begin
   pragma Assert (R.Match ("parser.adb", File_Name));
   P.Match (Tag, "<one><two>", M);
   pragma Assert (M (0).First = 1 and M (0).Last = 5);
   pragma Assert (M (1).First = 2 and M (1).Last = 4);
end Example;
```

For existing Ada sources using the GNAT names, import
`with "../../libs/spark_patterns/compatibility.gpr";` and rebuild.
This opts into two package renamings. [Via_Gnat](clients/via_gnat.adb)
exercises named arguments, overloads, defaults, matcher
types and both compilation styles. The proof interface adds ghost names.
The replacements have their own types and exceptions. Recompile all
users together. Already-built clients, serialized private data and
interfaces requiring the original `System.Regpat` or `System.Regexp`
types cannot interchange the two representations.

Predefined equality on the private types depends on their representation.
For example, a copy of a compiled Regexp compares equal to the original
here. In the tested GNAT runtime it compares unequal. Both copies accept
the same strings. Use the pattern and flags as a cache key.

For Regpat the explicit-size error and zero-capacity query follow the
package documentation below. The tested GNAT runtime can instead raise
`Expression_Error` in both cases. With either library, pass
`Error_When_Too_Small => False` to query a required capacity portably.

## Behavior

* **Regexp** accepts concatenation, alternatives, grouping, dot, bracket
  classes, quoting and `?`, `+`, `*`. Its glob grammar has `?`, `*`,
  classes, escaping and brace alternatives. In regular mode `^` and
  `$` are ordinary characters. An empty pattern matches every string.
  `Case_Sensitive` defaults to true. An invalid pattern raises
  `Error_In_Regexp`. Using an uninitialized value raises `Constraint_Error`.
* **Regpat** tries input starts from left to right. At one start, it tries
  alternatives in source order. A greedy repeat prefers another copy.
  A lazy repeat prefers the continuation. Both use the same lower and
  upper bounds. All six lazy forms are supported, including `{m,n}?`.
  The grammar also includes `(?:...)`, numbered captures and references,
  POSIX classes, word boundaries, `\A`, `\G`, `^`, `$` and the three
  combinable flags. `Quote` escapes literal strings. As in the GNAT
  specification, NUL in the pattern is outside the supported language.
* In Regpat, match 0 covers the whole success. A capture `(I, I - 1)`
  matched the empty string. `No_Match` means absent. On failure **every**
  requested slot is cleared. The position overload returns
  `Data'First - 1` on failure for ordinary positive string bounds.
  A search window bounds consumption. The start and end anchors still
  refer to the original subject, with line boundaries enabled by
  `Multiple_Lines`. A final empty match is considered when its start
  fits in `Positive`. An unrepresentable capture start gives `No_Match`.
* Regpat supports 255 capture slots, explicit bounds through 32,767 and
  at most 32,767 encoded bytes. Invalid expressions raise
  `Expression_Error`. A too-small explicit buffer raises `Storage_Error`
  by default. Use the `Compile` procedure with `Final_Code_Size` and a
  zero-sized matcher for a size query. Recalculate capacities when
  switching implementations. The bytecode size and `Dump` listing are
  specific to this engine.
* Both packages work on Ada `Character` values. They use Latin-1
  character handling. Matching UTF-8 input operates on individual bytes.
  The implementations follow the specified behavior in preference to
  reproducing runtime bugs, including skipped retries and stale captures.
  In an empty iteration of a repeated group, Regpat stops once the
  minimum is satisfied. This rule matters when a later atom reads a
  capture.

## Algorithms and resources

[Regexp_Syntax](src/regexp_syntax.ads) reduces both whole-string grammars
to a common token stream. [Regexp_Positions](src/regexp_positions.ads)
tracks Glushkov positions in 64-bit words. The compiler groups bytes
with identical predicates, explores reachable sets and
[checks every transition](src/regexp_tables.ads) before retaining a DFA.
The dense table uses one byte per edge through 255 live states and two
bytes thereafter. Table search takes one transition per input byte and
stops on a dead state. The compiler can spend substantially more time
and temporary space than the final table occupies.

The table cache is bounded at 4,095 tokens and 4,095 live states. If
it cannot represent the complete automaton, the matcher keeps the
position program and computes the steps as needed. A plain sequence of
at least 64 unquantified letters goes straight to this representation.

For a sequence with at most one variable-length atom, fixed prefix and
suffix lengths determine exactly how many copies to check. For other
sequences, the simulator updates a packed set of positions in place. It
skips empty ranges and propagates possible transitions through optional
letters. Grouping and alternatives use the general projection algorithm.
These fallbacks can be much slower than a cached DFA, especially with
overlapping alternatives. The cache limit never truncates a pattern or
an answer. The [owner](src/regexp_objects.ads) uses a one-element SPARKlib formal
vector, including its copy and finalization behavior.

Regpat keeps bytecode in the discriminated matcher. It has no mutable
search state. The [search](src/spark_regpat-search.adb) uses an explicit
stack of group frames and saved alternatives. It follows the preferred
path first, retaining a checkpoint for replay on failure. Additional
choices can require heap space proportional to the number of pending
forks times the size of a state. The [failure cache](src/spark_regpat-failures.ads)
can reuse certain failed group choices when no backreference can
distinguish them. Literal, first-byte and suffix filters can skip only
positions proved to fail. A repeated character class normally tests the
32-byte bitmap in the program. If the available run is at least 1,024
bytes and the first 128 match, the matcher expands the bitmap into a
256-entry local table for the rest of that run.

Ambiguous expressions can still take exponential time. Neither matcher
guarantees success under stack or heap exhaustion. Deep Regexp group
traversal can use substantial stack.

## Build and verify

Use matching GNAT, GPRbuild and GNATprove installations, with the
corresponding SPARKlib project directory on `GPR_PROJECT_PATH`. The
repository resolver selects the pinned FSF prover. The default library
build is optimized with Ada checks. `PATTERNS_BUILD=checks` enables
runtime assertions. `PATTERNS_BUILD=fast` also uses `-gnatp` to omit
implicit checks. Explicit API exceptions still apply. Proof targets
use the checked default.

```sh
make build test test-contracts test-fast test-compat
make flow prove prove-client JOBS=8
make test-bridge test-export
make differential
make patch-test
make bench BENCH_MODE=release
make memory BENCH_MODE=release
```

GNATprove checks the library's executable code, ghost models, termination,
declared exceptions and functional contracts. The [Regexp client](tests/verify_regexp.adb)
proves that a copied matcher accepts exactly its source language. The
[Regpat client](tests/verify_regpat.adb) relates all result forms to
`Model.Search`. [Verify_Quote](tests/verify_quote.adb) reduces the result
for a quoted pattern to ordinary literal occurrence. In SPARK code use
assignments for functions marked `Side_Effects` because they may raise
exceptions. The ordinary Ada interface allows the initializers above.

The [position proof](lean/positions/README.md) connects the recurrence
to concatenation, choice and Kleene closure. The [ordered proof](lean/ordered/README.md)
connects the decision machine to the first success in an ordered grammar
with captures. `make prove-lean` runs the [SPARK exporter](lean/README.md)
on the Regexp language and step lemma. It also exports the ghost
[one-position equations](src/regexp_effects.ads) and
[sequence operations](src/regexp_sequences.ads) with
[spark_to_lean](../../experiments/spark_to_lean/README.md). The sequence
model reads tokens, input bytes and frontier bits with checked one-based
indices. Its SPARK expression functions traverse the grammar, build each
frontier and process the input one byte at a time. GNATprove checks
[agreement between the SPARK models](lean/positions/README.md#what-gnatprove-checks-directly)
at every logical position after every valid prefix and on whole-string
acceptance. Lean independently proves agreement between the two exports
and relates the result to the language semantics. The executable matcher
is unchanged. The driver audits axiom dependencies for both engines.
The Regpat correspondence remains manual.
`make test-bridge` adds executable replay for both engines.
`make test-export` checks that unsafe and semantically incorrect edits
are detected. These targets need Lean 4 and Python 3.10 or newer with
Libadalang. Set `LEAN` and `LEAN_PYTHON` to select the executables.
No Lean axiom or test outcome is imported into GNATprove.

The proofs rely on the contracts of the Ada runtime and SPARKlib, the
specified behavior of [the output primitive](src/pattern_output.ads)
used by `Dump`, and sufficient machine resources. Formatting debug
output, testing harnesses and the GCC patch carry no regex semantics
claim. The English GNAT manuals and agreement with the installed
libraries are assessed separately by review and tests.

The [timing driver](tests/bench.py) compares results on every record
before timing compilation and precompiled searches. The [memory driver](tests/memory.py)
requires x86-64 Linux and GNU link wrapping. It reports heap, primary
stack and Ada secondary stack separately. Both benchmark targets
default to `BENCH_MODE=fast`. Use `BENCH_ARGS` or `MEMORY_ARGS` with
`--suite limits` for wider tables, `--suite stress` for adversarial
cases or `--suite fallback` to exceed the table limits. The ordinary
suite reads this project's source files and the checkout's tracked
paths. Use `--corpus DIR` with `source.txt` and
`paths.txt` for a repeatable corpus.
