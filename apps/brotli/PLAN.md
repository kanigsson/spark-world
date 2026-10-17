# Brotli decoder: implementation plan

## Library-throughput follow-up (2026-10-16)

The next target was streaming versus one-shot **library** throughput, not CLI
throughput. A constant-phase command batch, a local control cursor separate
from the dictionary buffer, and a complete-copy specialization improve text /
structured-binary throughput by about 18–28% over the first streaming version.
It reaches about 90–94% of one-shot throughput; exact parity remains unfinished.
`make bench-lib` isolates this comparison. Silver remains clean: 1,578 checks,
all proved, with the existing boundary/differential tests still passing.

## Streaming update (2026-10-16)

Streaming is now implemented and Silver proofs restored: 1,496 checks, all
proved under pinned GNATprove FSF 16. `Reset` / `Process` complement the
unchanged one-shot API; the CLI uses bounded buffers. See `README.md` for the
current API and its retained-input protocol. Tests cover tiny chunks and
history compaction, with 1,649 unit checks and 6,168 differential checks.

Reference performance parity remains unfinished for streaming: the CLI is
about 1.8–2.4 times slower on text/structured binary, though faster on raw data
and long runs. The scope and implementation plan below describe the original
one-shot work, not the current streaming API.

## Status (2026-10-14)

All phases are done. The decoder is complete and proves clean under the
pinned GNATprove FSF 16, as under the development build: 655 checks, no
unproved checks and no justifications, at `--level=2`. It decodes all 22 vectors of the
reference repository's `tests/testdata`, and `make test-diff` agrees with the
reference CLI on a 1,152-stream quality-by-window matrix and on 20,000
damaged streams.

Since then the "later step" on speed below has been taken: a word-load bit
reader and two-level lookup tables, with the proof unchanged in kind. `make
bench` measures it against the reference CLI; `AGENTS.md` says what the
numbers rest on.

Departures from the plan below, each recorded in `AGENTS.md`:

- **The dictionary went behind `SPARK_Mode => Off`.** The phase 1 spike found
  that GNATprove's front end overflows its stack on the aggregate. Hiding the
  bytes costs the proof nothing.
- **There are two defensive checks**, both unreachable. One guards the tree
  builder. The other bounds commands that make no progress, which is what lets
  the command loop's termination be proved.
- **The format rules marked "settle against the reference" are settled.** A
  meta-block may end after an insert, in which case the copy and its distance
  are not read, as the RFC says. Distance code 0 and dictionary references do
  not update the ring. The uppercase transforms follow the RFC and never touch
  a byte outside the word.

## Scope

A one-shot Brotli decoder (RFC 7932) in SPARK, proved free of run-time errors,
plus a CLI that decompresses `.br` files.

Proved: absence of run-time errors (AoRTE), termination, and
initialization/data-flow over the whole library.

Out of scope:

- an encoder;
- functional correctness against a decode model. Agreement with the
  reference decoder is established by **testing**, the way `apps/inflate`
  treats its agreement with C zlib;
- streaming / resumable decoding;
- the large-window extension and shared dictionaries. Both are later additions
  to RFC 7932 and are rejected with a status;
- speed comparable to C Brotli. A correct, proved decoder comes first. A faster
  table-driven path can be a later step if it is wanted.

## Tier: `apps/brotli`, a library inside an app

It ships a program, so it belongs in `apps/` and carries its own library, as
`apps/inflate` does with DEFLATE:

- **`brotli.gpr`** is a static library project: pure SPARK, no I/O, no heap,
  no OS.
- **`brotli_cli.gpr`** builds `bin/brotli`, ordinary Ada that does the file
  I/O.

The library/CLI split costs nothing and keeps the proof boundary clean. It
does not make the project a `libs/` candidate. That changes only when a second
client appears.

**No dependency on `apps/inflate`.** An app reaching into another app's
internals is the wrong shape, and under the promotion rule it would make
Brotli the second client that forces a promotion. Besides, Brotli's prefix
codes differ enough that sharing would not help much: codes must be complete,
there are simple codes, alphabets go up to 704 symbols, and there can be up
to 256 trees per category.

The only dependency is **`../../libs/ore/ore_lib.gpr`**, for `Byte`,
`Byte_Array` and the bit cursor. If Ore lacks something (say an accumulator
bit reader, which its bit-cursor spec says it deliberately does not provide
yet), add it to Ore in the same commit rather than working around it here.

## Library API

```ada
procedure Decompress
  (Input    : Byte_Array;
   Output   : in out Byte_Array;
   Work     : in out Workspace;
   Consumed : out Natural;
   Produced : out Natural;
   Status   : out Status_Type)
with
  Global => null,
  Post   => Consumed <= Input'Length and then Produced <= Output'Length;
```

- **`Workspace`** is a limited record, passed in by the caller and sized for
  the worst case: up to 256 trees in each of the three categories, plus the
  context maps (literal 64 × 256 bytes, distance 4 × 256). With canonical
  decoding (below) that is about 1 MB. It must not be a local of
  `Decompress`. The `apps/inflate` CLI's stack overflow on large inputs is
  exactly the failure to avoid. The CLI allocates the workspace on the heap.
- **Unknown output size.** A Brotli stream has no total-size field, and a
  meta-block's length is only known once decoding reaches it. On
  `Output_Too_Small`, the CLI grows the output buffer and retries, as the
  `apps/inflate` CLI does. That is acceptable for a one-shot decoder.
- **The window still matters.** The decoder writes straight into `Output`, so
  there is no ring buffer. But a distance larger than
  `min (window size, bytes produced)` is a **static-dictionary reference**, not
  an error and not a back-reference. The window size taken from WBITS
  therefore stays part of the semantics even in one-shot mode.
- **`Status_Type`** has one value per distinct RFC violation, like
  `Inflate.Status_Type`, so that test failures point at the first rule
  violated.

## Prefix-code decoding strategy

Decode canonically, in the style of zlib's `puff`: per tree, keep a count of
codes for each length (1–15) and the symbols sorted by code. Decode bit by bit.

The alternative is zlib/C-Brotli-style two-level lookup tables. Building
those tables needs Kraft-sum and table-fill invariants. Canonical decoding
needs only bounded counts and offsets, which keeps proof effort where the
format is hard rather than on a speed optimization. Per-tree storage is
16 counts plus up to 704 symbols as `Word16`.

Brotli requires complete codes (except single-symbol codes). The check is an
exact equality on the Kraft sum, done once while the tree is read. After that,
canonical decoding of a complete code cannot fall off the end. That fact can
stay a defensive status return rather than a proved invariant: AoRTE does not
need it.

## Static dictionary

- **The data.** 122,784 bytes, plus the transform table: 121 entries of
  (prefix, transform type, suffix).
- **Generated, not hand-written.** A script under `scripts/` reads the
  dictionary from the RFC 7932 appendix or `google/brotli`'s
  `c/common/dictionary.bin` (MIT), checks a recorded hash, and writes
  `src/brotli-dictionary_data.ads`. Mark that file "do not hand-edit" in
  `AGENTS.md`.
- **Representation is a spike, done first** (phase 1). Neither GNAT's nor
  gnatprove's behaviour on a 122k-element constant is known. Candidates:
  - one `Byte_Array` aggregate;
  - a `String` literal converted at elaboration;
  - per-length sub-arrays.

  The criteria are compile time, `gnatprove` time and memory, and whether
  proofs still see the length/offset tables (`NDBITS` for word lengths 4–24,
  and the offsets derived from them) as constants.
- **Proof target.** A reference with word length 4–24, word index below
  `2**NDBITS (len)` and transform index below 121 lies within the data. The
  transformed word fits in the meta-block's remaining length, or the
  decoder returns a status.

## Phases

Each phase ends with `make prove` clean (or every unproved check recorded in
`AGENTS.md`) and `make test` green.

### 0. Scaffolding

- `brotli.gpr`, `brotli_cli.gpr`, a `Makefile` that starts with
  `include ../../tools/project.mk`, and a `debug.adc` like inflate's.
- `README.md`, `AGENTS.md` and `tests/` with a project that withs
  `tools/testing` (`Test_Checks`).
- An empty `Decompress` returning a status, so the proof and test pipelines
  run from day one.
- Choose a proof level (start at `--level=2`, raise it only when needed)
  and a bounded `-j`.

### 1. Dictionary spike

The generator, the representation choice (above), and the `NDBITS` and
offset tables. Prove one lookup function into the data in bounds. Record the
build and proof cost in `AGENTS.md`.

### 2. Stream framing

- The bit reader on top of `Ore.Bit_Cursors.Take_Bits`.
- WBITS, rejecting the reserved large-window pattern.
- The meta-block header: ISLAST, ISLASTEMPTY, MNIBBLES, and MLEN without
  leading zero nibbles.
- Metadata blocks: the reserved bit, MSKIPBYTES, skipping.
- Uncompressed meta-blocks: not allowed when ISLAST, zero padding, byte copy.

Test with hand-made streams and with reference-encoder output for
incompressible input.

### 3. Prefix codes

- Simple codes: NSYM 1–4, plus the tree-select bit when NSYM = 4.
- Complex codes:
  - HSKIP;
  - the code-length code read in its fixed order
    (1,2,3,4,0,5,17,6,16,7,8,9,10,11,12,13,14,15) with its fixed
    variable-length code;
  - repeat codes 16 and 17, where consecutive repeats compound;
  - stopping when the code space is used up;
  - the completeness check.
- Canonical decode.

All of this is unit-tested in isolation. This is the densest proof work in
the project.

### 4. The command loop, one block type per category

- Insert-and-copy codes: the 704 symbols, their insert/copy length tables
  and extra bits.
- Literals.
- Distances: NPOSTFIX and NDIRECT, the 16 short codes relative to the ring of
  the last four distances, `max_distance`, and the overlapping copy.

  Bound the distance arithmetic explicitly. With NPOSTFIX = 3 and up to 24
  extra bits, intermediate values reach roughly 2**29. That fits in
  `Natural`, but only just, so it needs a stated bound rather than luck.

Test with reference output at qualities 0–1, which emit single block types.

### 5. Block switching and context modelling

- NBLTYPES per category with the block-type code: 0 means the previous type,
  1 means the current type + 1, and n means n − 2.
- Block counts, with their 26 length prefixes.
- Literal context modes, 2 bits per block type: LSB6, MSB6, UTF8, Signed.
- Distance context from the copy length.
- Context maps: VarLenUint8 tree counts, RLEMAX zero runs, inverse
  move-to-front.

Test with reference output at qualities 2–11, on text and on binary input.

### 6. Static-dictionary references

Turn the spike into the real thing:

- the word ID derived from `distance − max_distance − 1`;
- the transform index;
- the prefix, transform and suffix;
- the UTF-8-aware uppercase transforms (`UppercaseFirst`, `UppercaseAll`);
- the `OmitFirst` and `OmitLast` transforms.

Test with reference output on English text at high quality, which uses the
dictionary heavily.

### 7. CLI, differential testing, bench

- `bin/brotli -d in.br out` with the grow-and-retry loop.
- A Python driver using `tools/clitest.py`.
- Differential testing against the reference decoder, on:
  - the `google/brotli` `tests/testdata` vectors;
  - a generated corpus over every quality and window size;
  - mutated and truncated streams, where the check is that we reject
    exactly when the reference rejects.
- `make bench` optional, against libbrotlidec.

### 8. Pin the prover

Once the run is clean under GNATprove FSF 16, set
`GNATPROVE ?= $(SPARK_WORLD_PROVE)` in the `Makefile`, and update
`docs/STATUS.md`.

## Rules of the format that are easy to get wrong

Check each against RFC 7932 while implementing, and give each its own test:

- **The distance ring** starts as 4, 11, 15, 16 (last first).
- **What updates the ring:**
  - distance code 0 does not;
  - a static-dictionary reference does not;
  - insert-and-copy symbols 0–127 imply distance code 0, so they read no
    distance symbol and do not count against the distance block count.
- **Block-type history** starts at "last" = 0 and "second last" = 1. It resets
  every meta-block.
- **State that persists across meta-blocks:** the ring and the two previous
  bytes used for literal context. That includes the bytes written by an
  uncompressed meta-block. At stream start, both previous bytes are 0.
- **Meta-block length bounds:** a copy must not run past the meta-block's
  MLEN. Whether the decoder may end a meta-block after an insert without
  reading the copy's distance should be settled against the reference
  decoder, not inferred.
- **Distance context ID** is computed from the copy length: 2, 3, 4, and 5 or
  more.

## Testing prerequisites

Neither the `brotli` CLI nor the Python `brotli` module is installed on this
machine. `make test` must not need either: commit the test vectors (`.br`
plus expected output, or their hashes) under `tests/corpus/`, generated once
by a script. Only the differential and fuzzing steps need the reference
implementation at run time, and they say so in their `Makefile` comments.

## Risks

- **Dictionary size versus the toolchain.** The phase 1 spike exists to find
  out early.
- **Proof effort in the header readers** (phase 3 and the context maps in
  phase 5). Many small nested loops with interacting bounds. Expect most of
  the loop-invariant work here, not in the command loop.
- **Workspace size.** About 1 MB is fine for a CLI. If an embedded-style
  client ever appears, a variant that bounds the tree counts at the API
  becomes worth a look. Not before.
