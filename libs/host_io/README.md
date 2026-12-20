# Host_IO

Linux services with SPARK contracts. Select the [pinned FSF tools](../../tools/toolchain.mk)
and run `make test prove`. Each operation reports a single observation.
Callers must allow the outside world to change between calls.

`Host_IO.Process` reads arguments and environment variables into a
caller-owned byte buffer. Argument zero names the program. On success
use the first `Length` bytes. On `No_Space` the buffer is unchanged and
`Length` reports the required capacity. Empty values succeed. Missing
values and invalid names have separate results. Do not mutate the process
environment concurrently. The Ada runtime bindings and their contracts
are trusted. The bounded buffer copy is proved.

`Host_IO.Clocks` separates wall time in UTC from monotonic millisecond
samples. Only differences of successful monotonic samples are meaningful.
`From_Unix` and `To_Unix` map signed Unix milliseconds to and from
[Civil_Time](../../libs/civil_time). The conversion rejects out-of-range
dates and floors sub-millisecond fractions, including before 1970.
The native clock read is trusted. Sample validation and integer arithmetic
are in SPARK.

`Host_IO.Files.File` is a limited private owner. A default value is
reclaimed. On successful `Open` or exclusive `Create`, call `Close` on
every exit path. Linux close errors are reported and consume the handle.
Opening an existing file preserves its contents. The final component may
not be a symlink. Intermediate components use normal Linux path resolution.
The library reserves descriptors 0 through 2 for borrowed standard streams.

`make prove` also checks a client that closes correctly. Run
`make test-ownership` to check that GNATprove diagnoses a leaked file,
reopening a live file, double close and use after close.

Transfers borrow a live file. Use `Readable` or `Writable` to check its
mode. `Read_Some` and `Read_Exact` append to a buffer up to a target
count. `Write_Some` and `Write_All` report the length sent. Keep the
counts even after EOF or error. See [Byte_IO](../../libs/byte_io) for
the underlying transfer guarantees. `Position`, `Seek` and `Size` use
zero-based byte offsets. Data, positions and blocking depend on the OS.
