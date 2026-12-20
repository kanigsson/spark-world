# Seeded_Random

A deterministic stream for tests and simulations. Use `Start (Seed)`,
then `Draw (G, Value)`. Each call advances the state modulo 2³² and
returns the new state. `Start (Snapshot (G))` resumes at the next draw.
Generators have no shared state.

The recurrence matches the one in the
[suffix-array tests](../../libs/spark-sais/tests/test_induced.adb).
The low bits have short cycles. Keep this generator away from credentials,
security decisions and applications that require statistical guarantees.

Run `make test prove` with the [pinned FSF tools](../../tools/toolchain.mk).

`Draw_Below (G, Bound, Budget, Result)` takes a positive exclusive bound
and consumes at most `Budget` words. Declare `Result : Sample;` so its
discriminant can change. Each result value has the same number of raw
words assigned to it. The incomplete tail is rejected. A successful
call returns the first accepted bucket in `0 .. Bound - 1`.
`Result.Draws` counts all consumed words, including rejects. On exhaustion
`Available` is false and no value is present. A zero budget leaves the
state unchanged. The postcondition relates the final state and every
skipped draw to the input snapshot.
