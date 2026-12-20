# host_io

Keep OS observations and mutations behind narrow trusted operations.
Do not expose a raw descriptor from an owner. Preserve embedded byte data,
reject NUL in OS names and distinguish absence, empty and insufficient
space. Keep tests in a private temporary directory. Run make test prove
with the pinned FSF tools.
