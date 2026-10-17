# brotli - a Brotli decoder in SPARK

A bounded-memory, no-heap Brotli decoder (RFC 7932), with streaming and
one-shot APIs and a streaming `.br` CLI.

The library is SPARK throughout, and GNATprove proves it free of run-time
errors: no overflow, no out-of-range index, no uninitialized read, and every
loop terminates, whatever bytes it is given. That is the whole proof claim.
That the bytes it produces are the right ones is **tested**, against the
reference decoder, not proved.

## Streaming library

```ada
with Brotli; use Brotli;
with Brotli.Decoding;

type Decoder_Access is access Brotli.Decoding.Decoder;
State : Decoder_Access := new Brotli.Decoding.Decoder;
...
Brotli.Decoding.Reset (State.all);
loop
   Brotli.Decoding.Process
     (State.all, Input, Output, Consumed, Produced, Status);
   --  Deliver Output's first Produced bytes, even on error.
   --  Remove Input's first Consumed bytes, retaining the suffix.
   --  Need_Input: append input to that suffix; at EOF this means truncation.
   --  Need_Output: provide another output buffer and pass the same suffix.
   exit when Status not in Need_Input | Need_Output;
end loop;
--  OK means the stream ended. Any unconsumed input is trailing data.
```

Call `Reset` before first use and to reuse a decoder after completion or an
error. `Process` does not allocate or keep references to caller buffers.
Output buffers can be arbitrarily small (even empty); bytes already delivered
never need to be passed back. Partial commands, dictionary transforms, window
history and distance rings survive calls. Finished and failed states are stable
until reset.

Input consumption is byte-granular. Retain **all** unconsumed bytes, including
any partial byte; do not discard the suffix on `Need_Input`. Fields and
compressed headers are transactional, so `Need_Input` can consume zero bytes.
Grow the accumulated suffix geometrically to avoid quadratic header retries;
2 MiB accommodates every header allowed by the format. Metadata and raw
payloads are skipped/copied incrementally, not buffered as headers.

The decoder occupies about 35 MiB regardless of stream length: the tables and
two maximum-size windows. The second window amortizes linear history
compaction and permits fast bulk LZ copies. History is initialized only as it
is written, not cleared on allocation or reset. Put the decoder on the heap
or at library level, **not on a task stack**. A caller can use, for example,
64 KiB output chunks and a geometrically growing input buffer capped at 2 MiB.

## One-shot library (compatible API)

```ada
with Brotli;          use Brotli;
with Brotli.Decoding;

type Workspace_Access is access Brotli.Decoding.Workspace;
Work : Workspace_Access := new Brotli.Decoding.Workspace;
...
Brotli.Decoding.Decompress
  (Input, Output, Work.all, Consumed, Produced, Status);
```

- `Input` holds the stream from its first byte. `Consumed` is how many bytes
  the stream occupied; anything after it is the caller's.
- `Output` receives `Produced` bytes. A Brotli stream does not record its
  decoded size, so `Output_Too_Small` means "retry with a larger buffer".
- `Work` holds the prefix codes and context maps of a meta-block, about 3 MB.
  It carries nothing between decodes. Put it on the heap or in a library-level
  object, not on a task stack.
- `Status` is `OK`, or names the first rule of the format the stream broke.

There is no heap, no access type, no I/O and no package state in the library.
Its one dependency is `../../libs/ore`.

Not supported: the large-window extension (rejected as
`Invalid_Window_Bits`) and shared dictionaries.

`Decompress` itself needs about 40 KB of stack.

Prefix codes are decoded through two-level lookup tables, and the library
decodes about as fast as the reference CLI on text: 260 to 410 MB/s of output,
against its 300 to 400, on this repository's sources (`make bench`). Binary
data with many literals is slower, at 125 MB/s against 150 to 175.

Streaming batches complete commands through the same handlers used to resume
partial ones. On the fixed benchmark corpus, it now reaches about **90–94% of
one-shot throughput** on text/structured binary, roughly **18–28% faster** than
the first streaming implementation. Exact parity is not reached: the remaining
gap is about 6–10%, and memory-bandwidth-bound long runs remain further behind.
Raw uncompressed data is much faster than the one-shot byte-copy loop.

`make bench-lib` measures just the libraries, with 64 KiB input/output chunks
and reset included in streaming time. `make bench` also measures CLI/reference
throughput; CLI optimization was not part of this library-throughput follow-up.

## CLI

```sh
bin/brotli -d INPUT OUTPUT
```

Like the reference `brotli -d`, it rejects data after the end of the stream.
It reads and writes bounded chunks, without output-size guesses or retries.
On decoding failure the partially written output file is removed.

## Build, test, prove

```sh
make build        # library and bin/brotli
make test         # unit tests on hand-built streams
make test-diff    # differential tests and fuzzing; needs `brotli` on PATH
make bench        # throughput against the reference CLI; needs `brotli`
make bench-lib    # streaming versus one-shot, no CLI timings; needs encoder
make prove
```

`make test-diff` compresses a set of inputs with the reference encoder at every
quality and a spread of window sizes, checks that this decoder restores each
exactly, then damages reference streams and checks that this decoder accepts
exactly the streams the reference accepts, with the same output. `FUZZ=N`
sets the number of damaged streams.
