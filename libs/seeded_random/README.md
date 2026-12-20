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
