# brotli

A one-shot Brotli (RFC 7932) decoder in SPARK and a CLI around it. `src/` is
SPARK; `cli/`, `tests/` and `scripts/` are ordinary Ada and Python.

## What is proved, and what only the tests cover

- **Proved:** absence of run-time errors, termination and data flow, over all
  of `src/` except the body of `Brotli.Dictionary_Data` (below). No unproved
  checks, no justifications.
- **Tested, not proved:** that the output is the right one. `make test-diff`
  checks it against the reference decoder, on every quality and a spread of
  windows, and on damaged streams. Do not write that up as proved.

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

## Structure worth knowing before changing the proof

- A tree is valid relative to an alphabet size (`Valid (T, Limit)`), and the
  distance alphabet changes per meta-block. That is why `Decode_Compressed`
  clears every distance tree before reading a meta-block's, while literal and
  command trees, whose alphabets are fixed, are cleared once per decode.
- Context-map entries are any `Tree_Index`. A map entry naming a tree the
  meta-block did not read is harmless for the proof, because every tree in a
  group is valid, read or not. Do not narrow that to "only the trees read are
  valid" without adding the map invariant that would then be needed.
- Each loop that reads input carries `Position >= Position'Loop_Entry`, and
  every reader states the same as a postcondition. The meta-block loop's
  variant rests on `Read_Header` reading at least one bit.

## Build, test, prove

```sh
make build
make test         # unit tests; no reference decoder needed
make test-diff    # needs the reference `brotli` CLI on PATH
make prove        # --level=2, -j8, --no-subprojects
```

`make prove` runs the pinned GNATprove (FSF 16): 655 checks, all proved, in
about 400 s at `-j8`.

GNATprove warns that it assumes Ore's `Take_Bits` terminates; that is an
Ore gap, recorded in `libs/ore/FEEDBACK.md`.

## Dependencies

`../../libs/ore/ore_lib.gpr` only: the byte types and the bit cursor. Nothing
from `apps/inflate` — the prefix-code machinery here is this project's own.
