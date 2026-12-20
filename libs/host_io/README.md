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
