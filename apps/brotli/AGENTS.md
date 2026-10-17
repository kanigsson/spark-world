# brotli

A streaming and one-shot Brotli (RFC 7932) decoder in SPARK and a streaming
CLI. `src/` is SPARK; `cli/`, `tests/` and `scripts/` are ordinary Ada and Python.

## What is proved, and what only the tests cover

- **Proved:** absence of run-time errors, termination and data flow, over all
  of `src/` except the body of `Brotli.Dictionary_Data` (below). No unproved
  checks, no justifications.
- **Tested, not proved:** that the output is the right one, and with it that
  each prefix code's lookup table agrees with the canonical code it is built
  from. `make test-diff` checks the output against the reference decoder, on
  every quality and a spread of windows, and on damaged streams. Do not write
  that up as proved.

## Generated files: do not hand-edit

`src/brotli-dictionary_data.ads`, `src/brotli-dictionary_data.adb` and
`src/brotli-rfc_tables.ads` are written by `scripts/gen_tables.py` from the
text of RFC 7932 (`make tables RFC7932=path/to/rfc7932.txt`). The generator
checks every table against the length and CRC-32 the RFC publishes for it.
Change the generator, not its output.

## The dictionary is behind `SPARK_Mode => Off`, on purpose

The 122,784-byte dictionary is a constant in the body of
`Brotli.Dictionary_Data`, reached through `Byte_At`. Declared in a SPARK
spec, the aggregate crashes GNATprove's front end with a stack overflow (a
standalone reproducer exists outside this repository). No proof
needs the contents, since absence of run-time errors depends only on where a
word is. Put the data back in a SPARK spec only once that crash is fixed.

## Defensive checks that no input reaches

Two, each returning a status instead of carrying a proof that nothing here
needs:

- `Build` in `Brotli.Prefix_Codes` guards the symbol index against the
  alphabet size. Each symbol has one length, so it never trips; saying so
  would take a count of the lengths seen so far.
- `Max_Stalled_Commands` in `Brotli.Decoding` bounds commands that neither
  read a bit nor write a byte, which is what makes the command loop's
  termination provable. The comment at the constant explains why no command
  can stall.

The lookup table of a prefix code has defensive gaps of another kind, which
return nothing: a code that overflows its length stops the fill, and a
second-level table that does not fit in `Sub_Size` is not made. Neither
happens for the complete codes the readers accept. An entry left at zero is
decoded by walking the canonical code, so a gap costs speed and never changes
a result -- which is why the fill needs no Kraft argument. Keep the walk as
long as that is so.

## Structure worth knowing before changing the proof

- A tree is valid relative to an alphabet size (`Valid (T, Limit)`), and the
  distance alphabet changes per meta-block. That is why `Decode_Compressed`
  clears every distance tree before reading a meta-block's, while literal and
  command trees, whose alphabets are fixed, are cleared once per decode.
- Context-map entries are any `Tree_Index`. A map entry naming a tree the
  meta-block did not read is harmless for the proof, because every tree in a
  group is valid, read or not. Do not narrow that to "only the trees read are
  valid" without adding the map invariant that would then be needed.
- Streaming lives in the `Process` subunit. `Advance` has both a validity
  and a lexicographic progress contract; keep the format case separate from
  the driver's compaction/flush loop, or proof paths multiply dramatically.
  Its explicit `Step` parameter and `Inline_Always` let `Commands` specialize
  the shared handlers to constant phases, eliminating the hot jump table.
- `Stream_Cursor` separates control state from history, tables and the pending
  dictionary word. `Commands` works on a local cursor, committed once on return,
  including errors/input/output pauses. Do not put the word buffer back in it:
  its escaping byte-array address costs the compiler's scalar optimizations.
  The distance ring stays in the cursor; moving it out was measured and lost.
- `Complete_Copy` specializes a whole back-reference fitting the output chunk;
  it still calls the shared `Copy_Back`. Oversized/partial copies use `Advance`.
- History uses `Relaxed_Initialization`, with the initialized prefix in
  `Valid_Cursor` (wrapped by `Valid_State`). This avoids clearing 32 MiB at
  startup. `Copy_Back` proves
  prefix initialization AND preserves full initialization when its input was
  fully initialized (needed by the one-shot caller). Neither is a suppression.
- Incomplete headers roll back their bit position, not their workspace.
  Retried readers overwrite the relevant tables, and failed trees remain
  valid. Command/distance reads roll back mutable block counters too; batched
  literals commit completed symbols and roll back only the last failed one.
- Each loop that reads input carries `Position >= Position'Loop_Entry`, and
  every reader states the same as a postcondition. The meta-block loop's
  variant rests on `Read_Header` reading at least one bit.

## Speed: what the measurements rest on

`make bench` compares throughput with the reference `brotli` CLI. Each of
these was measured, and undoing it costs a visible share:

- The bit reader has no accumulator. The bit position is its whole state and
  every field is one 64-bit load, which keeps every contract -- and any later
  decode model -- stated over a bit position. An accumulator would be faster
  still, at the price of an invariant tying it to that position.
- `Window` copies the eight bytes into a local with constant bounds before
  assembling them. GCC merges that into one load; it does not merge loads
  taken from `Input` directly.
- The release build inlines across units (`-gnatn`), and `Decode_Commands`
  carries `No_Inline`. Either alone is slower than neither, both together
  about a third faster.
- Back-references are copied in block moves, doubling through an overlap, and
  only short overlapping copies byte by byte. The byte loop is slow because
  each load waits on the store before it.

Streaming additionally batches literals, defers output copies until a flush,
and keeps the CLI's retained input in place until refill. Keeping `Advance`
out of line was measured and rejected (roughly 30% slower); the new `Commands`
hot loop, conversely, benefits from `No_Inline`. Keep the literal reader inlined.

`make bench-lib` compares the libraries without CLI timings. On the fixed
corpus, the streaming library is now about 18–28% faster than its first version
and reaches about 90–94% of one-shot throughput on text/structured binary.
Long runs remain memory-bandwidth limited; raw data is faster than one-shot.
Do not quote one-shot/reference or streaming/one-shot results as CLI parity.

Two proof-side consequences. `Copy_Back` is a subprogram of its own so that
the command loop's proof reasons with its contract only: written inline in the
loop, the copy doubled the time to prove `Brotli.Decoding`. And `Valid` is
completed in the private part of `Brotli.Prefix_Codes`, so that clients see it
as an opaque predicate, not as quantifiers over every table entry.

## Build, test, prove

```sh
make build
make test         # unit tests; no reference decoder needed
make test-diff    # needs the reference `brotli` CLI on PATH
make bench        # needs the reference `brotli` CLI on PATH
make prove        # --level=2, -j8, --no-subprojects
```

`make prove` runs the pinned GNATprove (FSF 16), at level 2 and `-j8`:
1,578 checks, all proved, no justifications.
`make test` also exercises tiny input/output chunks, offset buffers, reset and
stable terminal states. `make test-diff` uses the streaming CLI, including
outputs exceeding the history buffer and metadata exceeding the header buffer.

## Dependencies

`../../libs/ore/ore_lib.gpr` only: the byte types and the bit cursor's bounds
check, `Fits`. Reading is this project's own, as Ore's `Bit_Cursors` spec
says a reader whose throughput matters should be. Nothing from
`apps/inflate` — the prefix-code machinery here is this project's own.
