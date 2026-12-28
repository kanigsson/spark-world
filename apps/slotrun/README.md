# slotrun

Run one batch command with optional resource limits and shared concurrency
control. Each invocation supervises its own child. Programs launched by
different shells or build tools can share a pool without starting a server.

```sh
make
bin/slotrun --wall 30 --cpu 10 --memory 512 -- python3 tests/test_slotrun.py
```

For example, to let two commands run concurrently across multiple shells,
create a pool **once** and pass its path to all participants.

```sh
printf xx > jobs.pool
bin/slotrun --pool jobs.pool -- sleep 2 &
bin/slotrun --pool jobs.pool -- sleep 2 &
bin/slotrun --pool jobs.pool -- echo "A slot opened"
wait
```

Any two commands can win the first two slots. For a shared pool across
directories use an absolute path to the same file. Use a local filesystem
with byte-range locking. Leave the file and its size unchanged during use.
A runner holds its byte through child cleanup. The OS releases locks on
process exit. Contending runners scan from different starting offsets
and wait 1 ms longer after each full scan, up to 50 ms. There is no FIFO guarantee.
Avoid nesting commands in the same saturated pool. A child that waits for
its parent's slot can deadlock.

## Command line

```text
slotrun [OPTIONS] -- COMMAND [ARG ...]
```

Give each option at most once, with a separate value. Limits accept decimal
integers from 0 through 4294967295. Omitted or zero limits are unlimited
subject to the host's own restrictions.

| Option | Effect |
| --- | --- |
| `--pool FILE` | Use one slot per byte in an existing nonempty, writable file. Without this option the command runs independently. |
| `--wall SEC` | Limit elapsed time starting at process launch. Waiting for a slot and final cleanup are outside this budget. |
| `--cpu SEC` | Limit CPU seconds per process. |
| `--memory MIB` | Limit virtual address space on Unix or per-process committed memory on Windows. |
| `--parent PID` | Cancel if the caller dies. Supply the actual launching process's PID. |
| `--cancel FILE` | Cancel while waiting or running when this marker exists. Leave it present until the runner exits. |
| `--input FILE` | Read stdin from this file. |
| `--output FILE` | Create a new file combining stdout and stderr. |
| `--status FILE` | Create a new JSON Lines event log. |

The command inherits the working directory, environment and standard streams
unless redirected. Use pipes or files for input. On Unix the command runs in
a separate process group and cannot read interactively from a foreground
terminal. Windows uses the C runtime argument quoting convention. Shells
can have their own parsing rules.

Use distinct filenames for the options. The caller owns all files, including
on cancellation. Existing status and output files are never overwritten.

## Results

The runner returns the command's low eight exit bits on normal exit.
Use the event log to distinguish a command that itself returned a reserved
code from a supervisor decision.

```sh
bin/slotrun --wall 1 --status run.jsonl -- sleep 30
cat run.jsonl
```

A typical log looks like this.

```json
{"event":"started"}
{"event":"finished","reason":"wall","code":0,"cpu_seconds":0.001239}
```

The optional `started` event means the OS created a child. On Unix, setup or
`exec` can still fail. A cancellation before launch has only a final record.
Read complete lines, wait for the runner to exit and treat a missing final
record as a failed observation.

| Final reason | Runner exit | Meaning of `code` |
| --- | --- | --- |
| `exit` | low 8 bits | Full child exit code |
| `signal` | 128 + signal | Unix signal number |
| `cpu` | 124 | CPU limit signal or platform quota code, zero for a sampled limit |
| `wall` | 124 | Zero |
| `cancelled` | 130 | Zero, including a handled interrupt |
| `parent-lost` | 130 | Zero |
| `error` | 125 | Zero, supervisor or launch failure |

Invalid arguments and failure to create a log also return 125. A child
exiting before an observed deadline takes precedence. Cancellation and
wall expiry retain their own reasons when cleanup kills the child.
Memory pressure can cause an allocation error, a signal or an ordinary
exit. The runner reports the observed outcome. On Unix a configured CPU
limit uses SIGXCPU with a hard ceiling up to one second later. With that
limit enabled, any fatal SIGXCPU yields `cpu`. The wait status cannot
distinguish a manually sent SIGXCPU from kernel enforcement. A caught
SIGXCPU followed by SIGKILL is reported as a signal. Windows reports native
exit codes, including exceptions. CPU seconds are the OS measurement for
the waited child. No aggregate process-tree budget is enforced.

## Implementation and verification

```sh
make test
make flow
make prove
make format-check
```

`make test` exercises the result policy for both platforms, including
simultaneous events, failed cleanup and ambiguous CPU limit evidence.
On Linux, it repeats the native launch cycle in one process to check for
stale state and leaked descriptors. A separate test binary injects signal
and wait errors and checks the CLI exit code, diagnostics and status log.

The [Windows workflow](../../.github/workflows/slotrun.yml) builds with
GPRbuild and runs the policy and CLI tests on a native Windows host. It tests
Job Object memory and CPU enforcement, parent death, descendant cleanup,
argument quoting and shared slots. Wine can exercise the launch protocol
but does not establish that the Windows kernel enforces quotas.

The build uses Ada 2022, GPRbuild and a matching C compiler with assertions
enabled. GNATprove checks the SPARK driver against the imported contracts
in [native.ads](src/native.ads). This covers argument bounds, Windows
escaping of backslashes and quotes, slot scan arithmetic, time budgets,
and the ordering of admission, launch, stop, reap and release.

The native wait reports an observation. [Collect](src/collect.adb) sequences
cleanup in SPARK. It checks both Unix signal attempts or the Windows job
termination, the leader wait, descendant cleanup and resource release.
A failed step cannot become a successful collection when a later step
succeeds. On Linux, only ECHILD completes the group wait. On Windows,
closing the job after a denied termination leaves cleanup unverified.

SPARK proves how [the policy](src/policy.ads) combines the observation
and cleanup result into the reported reason and code. A failed cleanup
overrides an observed command exit. An earlier wall, cancellation or
parent-loss decision survives a cleanup failure.
A Windows quota exit code counts as a CPU timeout only with a configured
limit and a final measurement at or above it.

The C bindings and OS observations are trusted. GNATprove assumes the Ada
runtime's `Set_Exit_Status` terminates and has no effect on the modeled state.

Linux waits for signals with `pselect`, including a parent-death notification
when requested. Other Unix hosts check parent identity periodically.
Windows waits on process and interrupt handles. With a CPU limit it samples
the direct child's user and kernel CPU time every 10 ms. The Job Object
also limits each process's user time. Descendants rely on that kernel
check alone, which can run several seconds late. Use a wall limit too
when elapsed time matters. A cancellation file adds a 20 ms check
while running. Platform scheduling and cleanup can delay return. If the OS
denies termination, the runner can wait indefinitely for a live command
or descendant and holds its slot during that wait.

Unix cleanup targets the direct child and its original process group.
Linux also reaps adopted descendants in that group. Descendants can
escape cleanup by changing groups or outliving a force-killed supervisor.
Windows assigns the command to a Job Object during creation, requiring
Windows 10 or newer. Use for cooperative batch work. The runner provides
no security isolation.

Derived from the Why3 `mr/kanig/why3direct-spark` branch at `785b0aaa0`,
with a new CLI and status format. See the [upstream license](LICENSE)
retained for this application.
