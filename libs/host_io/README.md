# Host_IO

Linux services with SPARK contracts. Select the [pinned FSF tools](../../tools/toolchain.mk)
and run `make test prove test-ownership`. The tests need a temporary
directory on a filesystem that supports anonymous files. The process tests
use Python 3 and standard Linux utilities.

SPARK checks ownership, argument packing, transfer counts, conversion
arithmetic, traversal and capture bounds against trusted bindings.
These include the C calls, Linux errno mapping, Ada process queries
and the representation of native handles. OS calls can block, and the
filesystem can change between calls. This library targets Linux with
32-bit C int and 64-bit file offsets.

## Process and time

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

## File ownership and transfers

`Host_IO.Files.File` is a limited private owner. A default value is
reclaimed. On successful `Open` or exclusive `Create`, call `Close` on
every exit path. Linux close errors are reported and consume the handle.
Opening an existing file preserves its contents. File names cannot end
in a slash or refer to a final symlink. Intermediate components use
normal Linux path resolution.
The library reserves descriptors 0 through 2 for borrowed standard streams.

`make prove` also checks a [client](tests/ownership/proper_use.adb)
that closes files and waits for children. `make test-ownership` verifies
that GNATprove diagnoses leaked resources, invalid pipe direction and
incorrect lifecycle operations, including a kill without a wait.

Transfers borrow a live file. Use `Readable` or `Writable` to check its
mode. `Read_Some` and `Read_Exact` append to a buffer up to a target
count. `Write_Some` and `Write_All` report the length sent. Keep the
counts even after EOF or error. See [Byte_IO](../../libs/byte_io) for
the underlying transfer guarantees. `Position`, `Seek` and `Size` use
zero-based byte offsets. Data, positions and blocking depend on the OS.

## Text

`Host_IO.Files.Text.Get_Line` borrows a readable file or standard input.
Keep one limited `Reader` per stream. It reads ahead. Discard buffered
bytes before switching streams or after seeking. The returned length is
a count. `Ok` consumes the LF, `No_Space` returns a full fragment to be
continued, and `End_Of_Input` can include a final unterminated fragment.
CR, NUL and other bytes are preserved. The proof checks fragment copying,
delimiter consumption and buffer bounds. `Put_Line` writes the data and
LF separately and can leave partial output. Format fields before writing,
for example with [Text_Templates](../../libs/text_templates).

```ada
Put_Line (Output, Text_Templates.Pad (Text_Templates.Arg (-42), 5).Value, R);
```

## Directory entries and traversal

`Host_IO.Metadata.Inspect` reports kind, Unix mode bits, byte size and
modification time from one stat call. Specify whether to follow the final
link. With following disabled a trailing slash on a link still reports a
link. A dangling link is visible. On failure the record is `Unknown`.

`Host_IO.Directories` uses the same ownership rule for a cursor, including
after EOF. `Next` skips dot and dot-dot. Choose whether to include hidden
names. On `No_Space` it consumes that entry and reports the required length.
`Walk` visits entries in filesystem order, depth first, to a specified
number of levels. It reports the visited prefix and distinguishes a caller
stop, an entry limit and an OS failure. It closes each cursor on all normal
returns. The callback must return normally. Entries may change while
walking. Child lookups are relative to the open parent and never descend
through links. Root path prefixes use normal Linux lookup.

## Changes and temporary files

`Host_IO.Files.Changes` creates private directories, removes empty
directories, unlinks individual names and renames without replacement.
`Files.Temporary` creates an anonymous read/write file. Closing it drops
the storage. The filesystem must support Linux `O_TMPFILE`. A failed
acquisition leaves the owner reclaimed.

`Changes.Copy` reads up to a byte limit and probes for EOF. It stages
data in an anonymous file in the destination directory, synchronizes the
data, then links the completed file without replacing an existing name.
`Written` counts staged bytes. `Published` records successful linking
even if the final close fails. The source can change during copying.
This copies bytes only and gives no directory durability guarantee.
Publication needs Linux support for linking an anonymous file. On older
kernels this can require access to `/proc/self/fd`.

## Entropy

`Host_IO.Entropy.Fill` reads Linux random bytes. Check the status and
filled count before use. The OS provides the bytes and their quality.
SPARK verifies the count, progress and bounds across short reads.

## Advisory locks

`Host_IO.Files.Locks.Acquire` creates a regular lock file if needed.
It uses Linux advisory locks on a dedicated open file description.
The default is a nonblocking attempt. Contention returns `Would_Block`
without an owner. Specify `Wait => True` to wait. Call `Release` exactly
once on success. Leave the file in place so cooperating callers lock
the same inode. Replacing the name breaks that coordination.

## Pipes

`Host_IO.Pipes.Open` returns two independently owned `Host_IO.Pipe_End`
values or leaves both reclaimed. Choose nonblocking mode separately for
each end. `Read` and `Write` perform one transfer and return its count.
A nonblocking or interrupted operation can return `Would_Block`.
Reading after the last writer closes returns buffered bytes before
`End_Of_Input`. Writing to a closed reader returns `Broken_Pipe`.
Close both ends, including after transfer failures. Pipe operations borrow the owner and hide the descriptor.

`Host_IO.Polling.Wait` watches one writer and two readers at once.
Pass reclaimed ends for unused slots. A timeout of zero probes immediately.
Readiness includes hangup, so finish with an actual transfer. Recompute
the wait after interruption (`Would_Block`) using `Remaining` and a fixed
monotonic `Deadline`. Both use milliseconds and saturate at their limits.

## Children

Build a bounded `Host_IO.Processes.Vector` with `Append`. Its capacity
counts bytes including a terminator per argument. Empty arguments are
preserved. Embedded NUL and insufficient space leave the vector unchanged.
Pass the executable separately to `Spawn`. A name without a slash uses
the parent's PATH. An empty directory inherits the working directory.
The default environment is inherited. For a replacement environment,
append `NAME=value` entries to a positive-capacity vector.

The Linux backend uses glibc spawn actions for changing directory,
redirecting standard streams and closing all other descriptors in the
child. It needs [glibc 2.34](https://sourceware.org/pipermail/libc-alpha/2021-August/129718.html)
or later. Reclaimed ends inherit the standard stream. Close the parent's
copies of child ends after spawning.

A successful spawn creates an owned `Child`. `Wait` reaps only that child
and distinguishes exit code, signal and unavailable status. Nonblocking
wait can also return `Running`. `Kill` sends SIGKILL and leaves the wait
obligation in place. With `New_Group`, it targets the child's process
group. Do not use a competing reaper or automatic child reaping. Keep
the parent environment and current directory stable during launch.

## Capture

`Host_IO.Processes.Capture.Run` supplies bounded input, closes stdin and
drains stdout and stderr concurrently. Use the first `Received` and
`Diagnostics` bytes of the corresponding caller buffers. Bytes outside
these prefixes stay unchanged. Truncation sets a flag per stream and
reports `Limit_Exceeded` after draining.
Choose `Stop_On_Overflow` to terminate early, or `Inherit_Errors` to
leave stderr connected to the parent's stream. Inspect `Sent` for early
input closure and `Finish` for the exit code or signal, even on failure.

The monotonic timeout bounds the polling loop. Timeout and early abort
request termination of the dedicated process group and reap the direct
child. Launch, scheduling and final reaping can take additional time.
Descendants that leave the group are outside that cleanup guarantee.

See [ion-check](../../apps/ion_tools/cli/ion_check.adb) for a client
that limits discovery time and output before decoding a contract.
[The capture tests](tests/test_capture.adb) also exercise simultaneous
input and output, early closure and a child that closes its output
streams before exiting.

## Network addresses

[Network_Addresses](src/network_addresses.ads) is pure SPARK. It parses
strict dotted decimal IPv4 and IPv6, including `::` and dotted tails,
and returns network-order bytes. IPv6 output uses eight four-digit
lowercase groups. Scope identifiers and brackets are outside the literal
grammar. `Contains` compares the specified number of leading bits and
rejects mismatched families and out-of-range prefixes. `Parse_Port`
accepts decimal values from zero through 65535.
