# brotli - a Brotli decoder in SPARK

A one-shot, no-heap decoder for Brotli streams (RFC 7932), and a CLI that
decompresses `.br` files.

The library is SPARK throughout, and GNATprove proves it free of run-time
errors: no overflow, no out-of-range index, no uninitialized read, and every
loop terminates, whatever bytes it is given. That is the whole proof claim.
That the bytes it produces are the right ones is **tested**, against the
reference decoder, not proved.

## Library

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
`Invalid_Window_Bits`), shared dictionaries, and streaming.

`Decompress` itself needs about 40 KB of stack.

Prefix codes are decoded through two-level lookup tables, and the library
decodes about as fast as the reference CLI on text: 260 to 410 MB/s of output,
against its 300 to 400, on this repository's sources (`make bench`). Binary
data with many literals is slower, at 125 MB/s against 150 to 175.

## CLI

```sh
bin/brotli -d INPUT OUTPUT
```

Like the reference `brotli -d`, it rejects data after the end of the stream.

## Build, test, prove

```sh
make build        # library and bin/brotli
make test         # unit tests on hand-built streams
make test-diff    # differential tests and fuzzing; needs `brotli` on PATH
make bench        # throughput against the reference CLI; needs `brotli`
make prove
```

`make test-diff` compresses a set of inputs with the reference encoder at every
quality and a spread of window sizes, checks that this decoder restores each
exactly, then damages reference streams and checks that this decoder accepts
exactly the streams the reference accepts, with the same output. `FUZZ=N`
sets the number of damaged streams.
