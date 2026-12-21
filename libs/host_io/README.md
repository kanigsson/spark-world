# Host_IO

Linux services with SPARK contracts. Select the [pinned FSF tools](../../tools/toolchain.mk)
and run `make test prove test-ownership`. The tests need a temporary
directory on a filesystem that supports anonymous files. The process tests
use Python 3 and standard Linux utilities. The socket tests need IPv4
and IPv6 loopback, Unix sockets, and local entries for `localhost` and the
`http` service. They use ephemeral ports and a private working directory.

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
that polls and closes sockets, closes files and waits for children. `make test-ownership` verifies
that GNATprove diagnoses leaked resources, invalid pipe direction and
incorrect lifecycle operations, including a kill without a wait
and writing after a successful socket half-close.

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

The three-pipe overload of `Host_IO.Polling.Wait` watches one writer
and two readers at once.
Pass reclaimed ends for unused slots. A timeout of zero probes immediately.
Readiness includes hangup, so finish with an actual transfer. Recompute
the wait after interruption (`Would_Block`) using `Remaining` and a fixed
monotonic `Deadline`. Both use milliseconds and saturate at their limits.

## Mixed polling

Use the [array overload of Wait](src/host_io-polling.ads) to mix up to
64 pipes, files, standard streams, listeners, streams and datagrams.
The flag at each index belongs to the corresponding request. Here
`Server` is an open listener and `Log` is a writable file.

```ada
declare
   Items  : Polling.Requests (1 .. 3);
   Events : Polling.Flags (Items'Range);
   Result : Status;
begin
   Sockets.Streams.Watch (Server, Items (1));
   Files.Watch (Log, Writing, Items (2));
   Polling.Watch (Polling.Standard_Input, Items (3));
   Polling.Wait (Items, 100, Events, Result);
   --  On Ok, inspect every flag and perform the indicated operations.
end;
```

Fill the slots immediately before the wait. Keep each owner open from
`Watch` through return from `Wait`. This lifetime rule is the caller's
responsibility. A request holds a descriptor number internally and the
OS can reuse that number after a close. Wait ignores unfilled slots
and clears every selection on return. An error or hangup also wakes
a descriptor. The wait can return `Interrupted`, `Timed_Out` or
`IO_Error` with all flags clear.

## Addresses and sockets

[Network_Addresses](src/network_addresses.ads) parses IPv4 decimal
octets and IPv6 groups, including `::` compression and a final dotted
IPv4 address. Supply the IPv6 scope separately. `Image` uses decimal
IPv4 or eight lowercase hexadecimal IPv6 groups. `Contains` compares
the leading bits of addresses in the same family. SPARK checks the byte
and index bounds and the mapping from decoded bytes to the address.
The tests check syntax and round trips against Python's `ipaddress`.
There is no general proof that parsing inverts formatting.

[Host_IO.Sockets](src/host_io-sockets.ads) constructs Internet endpoints
from an address, port and optional IPv6 scope. Bind port zero to let the
OS choose, then query `Local_Address`. IPv6 binds default to IPv6 only.
`Local` takes a Unix filesystem path of 1 to 107 bytes without NUL.
The caller manages permissions and removal of the path, including after
an unsuccessful listen following a successful bind. An unnamed Unix peer
has an empty path. Abstract namespace addresses are unsupported.

[Host_IO.Resolution.Lookup](src/host_io-resolution.ads) takes a host and
a TCP or UDP service. Use up to 64 slots. On `Ok` or `No_Space`, take the
first `Count` entries in resolver order. `No_Space` means some entries
did not fit. The host limit is 1024 bytes and the service limit is 255.
Numeric services must fit a port. System lookup is synchronous and can
block independently of any connection deadline. For strict literal input
use `Network_Addresses.Parse` and `Parse_Port` directly.

Listeners, streams and datagrams are distinct limited private owners.
Acquisition failure leaves the destination reclaimed. Close each success
once, even after I/O failure. Close consumes the owner even on error.
The Linux bindings handle address layout, socket options, nonblocking
and close-on-exec flags, the resolver, native readiness and transfers.
SPARK checks the owner transitions, buffer bounds, counts and deadline
arithmetic against those trusted calls.

- [Streams](src/host_io-sockets-streams.ads) offers `Listen`, `Connect`
  and `Accept_Connection`. Only a completed connection yields a stream.
  `Read` and `Write` perform one nonempty transfer. Expect short counts,
  `Would_Block` or `Interrupted`. A successful `Shutdown_Write` leaves the
  read side available. A peer's orderly shutdown yields `End_Of_Input`
  after queued data has been read.
- Use `Clocks.Monotonic` and `Polling.Deadline` to supply one absolute
  millisecond deadline to `Connect`, `Accept_Until`, `Read_Exact_Until`
  and `Write_All_Until`. Retries share the budget. Check `Count` even
  after timeout, EOF or error. Only the received prefix changes. Empty
  exact transfers succeed immediately. A deadline bounds waiting and
  cannot guarantee real-time scheduling.
- [Datagrams](src/host_io-sockets-datagrams.ads) offers `Bind`, `Send_To`
  and `Receive_From`. An empty message succeeds. `Truncated` consumes the
  whole message and reports the original `Size`, the copied `Count` and
  the peer. An unsupported sender address can cause an error after data
  has been copied. Only use the peer on `Ok` or `Truncated`.

See the [stream](tests/test_streams.adb), [deadline](tests/test_deadlines.adb)
and [datagram](tests/test_datagrams.adb) exchanges for complete examples.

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
