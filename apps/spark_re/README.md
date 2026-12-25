# Spark RE

An allocation-free, byte-oriented Thompson NFA regex library in Ada/SPARK,
with ordinary Ada `spark-grep` and `spark-rg` CLIs. The library has no I/O or
dependencies.

## Build and use

Use a matching Ada 2022 GNAT/GPRbuild and GNATprove installation.

```sh
make build                # library, CLIs, tests
make test                 # library tests, Python re and grep -E oracles
make test-contracts       # same tests with executable library contracts
make flow                 # initialization and dependency analysis
make prove                # safety, termination and pattern-to-match correctness
make prove-generic        # repeat with symbolic node and state limits
make prove-client         # usage through the public contracts
make prove-front          # option parsing and shared CLI decisions
make bench                # compare with GNAT.Regpat and GNAT.Regexp
make format               # reformat with the repository's pinned GNATformat
make format-check         # report unformatted sources, rewriting nothing
printf '%s\n' src/foo.adb src/bar.ads | bin/spark-grep '\.adb$'
bin/spark-grep -n 'procedure|function' src/*.ad?
bin/spark-rg 'procedure|function'
```

`spark_re.gpr` builds the static library. `tools.gpr` builds the CLI
and tests. `alire.toml` publishes the library alone.
Release builds retain runtime checks. `-XSPARK_RE_BUILD=checks` also executes
assertions and uses separate object, library and executable directories.
Tool paths belong in optional, ignored `local.mk`. You can also override
`GPRBUILD`, `GNATPROVE` and `JOBS` on the make command line.
`make format` checks the repository's formatter version pin. The build
does not install tools or change PATH.

A bare `Regex.Program` reserves the full instance budget. For a known
pattern, use `Capacity_For` to reserve just the required instruction and
character-class slots. Both CLIs use this form.

```ada
with Regex;

procedure Example is
   use type Regex.Compile_Status;
   Pattern : constant String := "^a{1,2}?b$";
   Size    : constant Regex.Program_Size := Regex.Capacity_For (Pattern);
   P       : Regex.Program (Size.States, Size.Classes);
   Status  : Regex.Compile_Status;
begin
   Regex.Compile (Pattern, P, Status);
   if Status = Regex.Success then
      pragma Assert (Regex.Search (P, "aab"));
      pragma Assert (not Regex.Search (P, "aaab"));
   end if;
end Example;
```

`Regex` is the default instance of generic `Spark_Re`. Clients can instantiate
`Spark_Re (Max_Nodes => ..., Max_States => ...)` to choose other budgets.
`Capacity_For` parses the pattern without expanding repetitions. `Compile`
parses it again. For a successful compile, the predicted state count is
exact and includes the accepting state. Instructions can store a
literal, its complement, or an inclusive byte range. The default
instance needs no extra space for `[a-z][0-9][a-z]`, `.` or `[^,]`.
For other classes, including ranges whose encoding is reserved for
mask indices, it uses a 32-byte mask. Copies of an atom share that mask.
The compiler reuses a mask if the same set occurs among the preceding
four tests that need masks. For example, `[ac][bd][ca]` uses two masks.
Sizes are capped at the instance limits.
A parse error yields `(1, 0)`. Always check the compile status. Insufficient
space in either array yields `State_Limit`. `Compile` preserves both
capacities on success and failure. Recompile clients after upgrading.
`Program` now has two discriminants with defaults. Existing bare
declarations still work. For whole-object assignment to a constrained
program both discriminants must match.

The library uses no heap. Allow stack space for parser frames, the syntax
tree, recursive compilation and each active matcher. On a long run of
bytes in one class, matching can also use a 256-entry byte table on
the stack. The transition cache for small automata on long inputs is
also local to the call. Pattern and text strings can have arbitrary
lower bounds, including a final index equal to `Integer'Last`. Search
accepts any substring, including an empty one. `Full_Match` requires the entire
string. Anchors always refer to the whole input. An invalid or
default-initialized program never matches.

For repeated matching, declare a workspace after compilation and initialize it
once. Both CLIs retain a workspace across records and files.

```ada
declare
   Capacity : constant Natural := Regex.Workspace_Size (P);
   Work : Regex.Matcher (Capacity);
   Found : Boolean;
begin
   Regex.Initialize (Work);
   Regex.Search_With (P, "src/example.adb", Work, Found);
   Regex.Full_Match_With (P, "src/example.adb", Work, Found);
end;
```

`Workspace_Size` returns zero when the compiler can guarantee direct
matching in both modes. Examples include `procedure|function`,
`[ab]|[cd]`, `^a*?a$` and `a*?a$`. Otherwise it returns `State_Count`.
The full state count is also a valid capacity in either case. Reuse a
workspace with any program for which its capacity is valid. Initialize
it before its first use. Subsequent calls preserve its validity. Each
simultaneous match needs its own workspace. The program stays read-only.
Both reusable procedures are proved equivalent to their one-shot
functions.

## Pattern language

| Syntax | Meaning |
| --- | --- |
| `abc`, `a\+b` | literal bytes (escape punctuation to make it literal) |
| `.`, `[abc]`, `[a-z]`, `[^a-z]` | any byte, sets, inclusive byte ranges, negation |
| `(ab)`, `a\|b` | grouping, alternation |
| `a*`, `a+`, `a?` | zero or more, one or more, optional |
| `a{n}`, `a{n,m}`, `a{n,}` | exact, bounded, unbounded repetition |
| `a*?`, `a+?`, `a??`, `a{n}?`, `a{n,m}?`, `a{n,}?` | lazy forms with the same bounds |
| `^`, `$` | start and end of the entire input |

Concatenation binds more tightly than alternation. Postfix repetition binds
most tightly. Empty patterns, groups, and alternatives accept the empty string.
The optional lazy suffix changes search preference in engines that
report a span. This API answers only whether a match exists, so both
forms compile to the same automaton. For example, `^a{1,2}?b$` rejects
`aaab`, and `^a*?a$` accepts `aa`. A second quantifier or a second lazy
suffix is an error. `]` is literal when first in a class.
`-` is literal first or last, and a range separator otherwise. Backslash escapes
the next byte inside a class. Outside classes only regex punctuation and `-`
may be escaped. Ranges use Character byte order. Dot includes NUL and newline.

No backreferences, lookaround, capture extraction, Unicode
normalization, locale folding, POSIX named classes, collating elements, or
escape shorthands such as `\d` are part of this language. These constructs are
rejected when syntactically recognizable. Use actual bytes for newline/tab.

The default instance allows 65,535 pattern bytes, 512 syntax nodes and
4,096 NFA states. Joining 256 leaves takes 255 more nodes, so a table
of 256 class masks covers every pattern that fits. The frame stack
also uses the node limit, so up to 511 nested groups fit. Repetition
bounds range from 0 to 255. Compilation may visit at most 65,536 nodes
during expansion, including empty repetitions. `Compile_Status`
distinguishes syntax, pattern length, node, state and expansion errors.
Failure leaves an invalid program.

## Matching and resource use

The parser uses a temporary array of small syntax nodes and stores
byte sets separately. In a partial buffer a bracket class needs at
least three source bytes, so the parser can reserve less space for
sets than for nodes. A full buffer reserves a slot for each node.
Entering a group saves only the completed expression and term.
The current atom has already been joined to the term. This temporary
storage is released when sizing or compilation returns.

The compiler shares the last required copy of an unbounded
repetition with its loop. For example, `(ab)+?` has just one `ab`.
The first visit must pass through both byte tests. The split that
follows them can either stop or go back to the same tests. Each
nested plus adds at most one split beyond its body.

If the body is itself an unbounded repetition, it can absorb further
copies. For example, `(a+?)+?` needs the same three states as `a+`,
including acceptance. `(a{2,}){3,255}?` needs only three groups, each
of which still has a minimum of two. A zero outer minimum may require
an empty alternative, as in `(a{2,}){0,3}?`. The only allowed lengths
there are zero and every length from two onwards.

The compiler can also combine adjacent repetitions of the same byte
set. Looking back past any final byte tests and anchors, it considers
one adjacent pair. For example, `^a{0,64}?[a]{0,64}b$` becomes
`^a{0,128}b$`. The new minimum and any finite maximum must fit
the repetition limit. The parser still charges the original nodes.

The compiler usually expands other finite repetitions into required and
optional copies. When both ends are anchored and a repeated byte has
a fixed-width prefix and suffix, the input length determines its count.
For example, `^a{1,2}?b$` requires two or three bytes in total. The
compiler can check that length and use a single loop for the `a` bytes.
This also works for `^a{1,2}?b` without the end anchor. The first `b`
determines the count, and a `b` after the first three bytes is too late.
For `^a{1,2}?a`, the suffix can occur inside the run, so the bounds
stay in the automaton.

A zero-minimum prefix has another shortcut. In a search for
`a{0,64}?[bc]d`, the suffix alone suffices. A whole match must still
check every byte and the repetition limit. The compiler uses one
loop and checks the length only for whole-input matching. The example
takes five states, including acceptance. This works when the repeated
part has fixed positive width and the suffix has only byte tests or
end anchors.

The same length check works for groups of fixed width, including
equal-width alternatives. `^(ab){1,48}?c$` keeps one copy of `ab`
in a loop. The matcher checks the length and each byte test.
Different copies of a class can match different bytes, so
`^([a-z][0-9]){2}?$` accepts `a1b2`.

Some unbounded groups simplify further. `^([ab][ab])*c$` requires
an even number of bytes before the `c`, whereas `^(a|aa)*b$` accepts
any number of `a` bytes before the `b`.

A direct scan handles many matches without constructing a set of states.
For example, in `^a*?a$` the last byte must match the final `a`. The
remaining bytes must match the repetition. In a search for `a*?bc`
the matcher can start directly at `b`. Every match must pass that
point and the prefix can be empty. For `a+?bc` a direct search can
find a `b` and try the preceding position. Any longer run of `a`
bytes contains a match starting at its last `a`. Similarly, a search
for `.*?(cat|dog)` can start at the choice. A whole match still needs
to check the prefix.

For `^ *(pragma|type) ` the matcher can reject a line as soon as it
finds that the first non-space byte is neither `p` nor `t`. This
works because neither alternative can start with a space. The filter
inspects up to 32 bytes, then leaves the entire input available to
the matcher.

For `cat|dog` the scanner looks for either `ca` or `do` before trying a
match. For `c(at|ow)` it looks for `ca` or `co`. A wildcard loop such
as `^.*?z` can advance to the first `z` without testing the loop at
every byte. The matcher can also check a mandatory literal of up to
eight bytes or use the next byte to select a branch. For a list of
alternatives, it can inspect up to eight more splits before guessing.
A successful path proves existence. If more than one path was viable
and the chosen path fails, the full NFA simulator starts again on
the original input.

The simulator follows all active paths, visiting each state at most once
per epsilon closure. A single sparse set holds the queue and its inverse
index. Each state has at most one byte successor, so the next set fits
in the space already read. A reset takes constant time.
A one-shot call reserves that workspace only if it needs the simulator.
A reusable `Matcher` reserves it once. When only the restart state
survives a byte step, the simulator can skip bytes excluded by the
initial closure. It still checks the final boundary for end anchors.

For up to 64 states and at least 96 input bytes, the simulator can
reuse interior transitions. It assigns numbers to sets of active
states and to classes of interchangeable bytes. Two bytes share a
number only if every consuming instruction treats them alike. The
table holds up to 15 state sets and 15 byte classes. When the table
fills or 32 transitions have been computed, sparse simulation continues
at the current byte. The final step always checks end assertions.
A long anchored loop over a group can go straight to this simulator.
If the cache fills early, one direct attempt can still decide the
answer. An inconclusive attempt leaves the simulator at its saved
position. Literal runs and fixed-end blocks keep their direct scans.

For `s` compiled states and `n` input bytes the worst-case time is
`O((n + 1) * s)` and matching needs `O(s)` workspace. Unanchored
attempts start with a budget of `s` instructions, raised to at least 64
for the first candidate and well-separated starts. Only within the
last 64 bytes can a forced run replenish that budget. A fixed start
allows a fresh budget after each byte. Once the matcher guesses an
ambiguous branch it has at most `s` steps left before falling back.
[Measurements](docs/BENCHMARKS.md) cover matching, compilation and memory.

## CLI

`bin/spark-grep [OPTIONS] PATTERN [FILE ...]` reads stdin when files are omitted;
`-` names stdin. Supported flags can be combined:

- `-E` extended regex (default), `-F` literal text, `-e PATTERN` (one pattern).
- `-n` record numbers, `-v` invert, `-x` whole-record matching.
- `-c` selected-record counts, `-l` matching filenames, `-q` quiet/early exit.
- `-h` suppress filename prefixes, `-H` force them, `-z` NUL-delimited records.
- `--`, `--help`, `--version`.

Unknown flags fail with status 2 and an error naming the option. Exit status
is 0 for selected records, 1 for none, 2 for errors encountered. Quiet takes
precedence over listing, which takes precedence over counting. Files after a
quiet match are not opened. Multiple files otherwise continue after read/open
errors. Missing final record delimiters are accepted; selected records are
printed with a delimiter. Empty input has no records. Counts and filename lists
end in newline even with `-z`. NUL/CR bytes are preserved; there is no binary-file
heuristic. Literal mode escapes a single pattern and uses the same budgets.

### Recursive search

`bin/spark-rg [OPTIONS] PATTERN [PATH ...]` searches directories itself instead
of being handed a file list, in the manner of ripgrep. `PATH` defaults to the
current directory; a `PATH` naming a file is searched directly, and `-` is
stdin. Directory entries are visited in sorted order, so output is reproducible.

By default it honours every `.gitignore` file it passes, skips `.git`, skips
names beginning with a dot, skips files with a NUL byte near the start, and does
not descend through symbolic links. Filenames and record numbers are shown, as a
recursive search reports matches from many files.

- All of `spark-grep`'s flags, plus `-N` to drop record numbers, which are on
  by default here.
- `-g GLOB` restricts paths, repeatable; a leading `!` excludes. Globs are
  matched against the path as it is reported.
- `--no-ignore`, `--hidden`, `-L`/`--follow`, `--binary` each turn off one of
  the defaults above; `--max-depth N` bounds traversal as ripgrep counts it,
  with zero visiting nothing.
- `-j N`/`--threads N` sets how many files are searched at once, defaulting to
  the core count capped at sixteen. Files are handed to a crew of tasks and
  their output is written back in traversal order, so the result does not
  depend on `N` or on which file finished first. `-j1` and a `-` path both use
  a single task and no queue.

Before a glob's automaton runs, the path is tested against the leading and
trailing runs of bytes the glob emits literally, which every path it accepts
must carry. The test costs two comparisons, rejects almost every path, and is a
necessary condition rather than a decision, so the automaton still settles every
path that reaches it. Rules are examined from the last, since the last
applicable rule decides and no earlier one can change that.

Ignore handling covers nested `.gitignore` files, `!` negation, last-rule-wins
ordering, anchoring by an interior separator, directory-only `/` rules, `**`
segments, character classes and escaped blanks. Ignore globs are translated into
this library's own pattern language and matched by the proved engine, so no
second matching implementation exists to disagree with the first; only the
translation has to be trusted. Untranslatable or oversized rules are reported on
stderr and skipped, costing precision rather than the traversal. Global excludes,
`core.excludesFile` and `.git/info/exclude` are not consulted; like ripgrep,
neither is the index, so a tracked file matching an ignore rule is still
skipped. Glob rules use a smaller instance with 128 syntax nodes and 512
states. Each rule stores a program sized for its translated expression.

The `common/spark_cli` library uses [Ore](../../libs/ore/README.md) for
proved delimiter scanning. Stream reads, early stop and dynamically
growing record storage are outside proof. The regex kernel is
independent of both. The CLI supports a subset of grep and ripgrep.

`common/grep_front` defines the shared option letters, record-selection
rule, record prefix, literal escapes and exit status. `make prove-front`
proves those decisions independently of the regex library. `Grep_Diag`
has a SPARK specification and an ordinary Ada body for standard error.

## Verification

GNATprove checks run-time safety, initialization, global dependencies,
termination and functional correctness of the default `Regex` instance.
The parser proves agreement with an independent byte grammar. A valid
pattern cannot yield `Syntax_Error`. For a valid pattern within the byte
limit, `Parser_Requirement` gives the minimum `Max_Nodes` for parsing.
This proof function counts a leaf for each byte test, anchor and empty
alternative. The tree needs twice the leaf count plus one per quantifier
minus one. The parser also needs one frame plus the maximum group depth,
so the requirement is the larger of these two numbers. The static
predicate `Compilable` includes the later state and expansion limits.
`Compile` succeeds exactly when that predicate holds and the supplied
program has the capacities returned by `Capacity_For` or larger.
Successful `Compile` establishes
`Compiled_From (P, Pattern)`. For any later text, a SPARK client can
use the following static proof step.

```ada
Regex.Lemma_Compiled_Match (P, Pattern, Text, False);
pragma Assert
  (Static => Regex.Search (P, Text)
             = Regex.Pattern_Accepts (Pattern, Text, False));
```

Use `True` and `Full_Match` for whole matching.
[Verify_Client](tests/verify_client.adb) shows the complete sequence
from sizing to matching in either mode. Both the fast paths and the
sparse simulator refine the same NFA model. The compiler preserves
the span semantics of every tree constructor, including nullable
repetition and absolute anchors. [PROOF.md](docs/PROOF.md) states the
theorems, assumptions and evidence.

Semantic models and certificates use the `Static` ghost level. They are
checked by GNATprove and erased in both build modes. Ordinary executable
contracts run in checks builds. A second proof, `make prove-generic`,
checks the implementation using two arbitrary positive constants as
storage limits. The [proof notes](docs/PROOF.md#symbolic-parser-checks)
give the per-path command that discharged three parser checks where
the default generic run timed out. Clients still have to prove their
own calls and supply enough physical storage. Shared front-end
decisions have a separate proof. CLI adapters, I/O, glob translation
and the recursive walker are outside the library proof.

The Ada tests cover all byte values, high string bounds, empty cycles,
resource limits, program reuse and stale workspace indices. The CLI suite
compares 294 patterns in both search modes with Python `re` and GNU
`grep -aE` in locale C, and 289 lazy patterns with Python. A separate
check strips the required suffix and counts repetitions for 96 lazy
patterns on all 127 binary strings of length 0 through 6 in both modes.
The walker and matcher suites also use Git, ripgrep and GNU grep.
