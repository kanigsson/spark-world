# Byte_IO

Shared blocking descriptor transfers for [ion-display](../../apps/display)
and [Ion tools](../../apps/ion_tools). Pass the descriptor number, the
caller-owned buffer and the byte count already used to `Read_Some`.
The target is the desired total count. Each call reads at most 64 KiB
and stops after one successful read. The caller decides whether EOF at
that position is clean or truncated. `Write_All` loops over short writes
and reports a closed pipe separately when the OS returns EPIPE.

SPARK checks buffer arithmetic, count changes and write loop progress.
Actual data delivery, the correspondence of descriptor numbers to files,
interrupts and blocking are trusted. The internal OS adapter uses Linux
errno values. A failed write can have sent part of the data.

Run `make test prove` with the [pinned tools](../../tools/toolchain.mk).
The pipe test waits for a response before sending the remaining bytes.

`Read_Exact` keeps appending until the target, EOF or failure. Inspect
`Used` even on failure. Bytes outside the appended range are preserved.
`Write_Some` makes one successful transfer at most. The counted overload
of `Write_All` reports how many bytes were sent, even on failure.
