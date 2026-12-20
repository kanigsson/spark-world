# host_io

Keep OS observations and mutations behind narrow trusted operations.
Do not expose a raw descriptor from an owner. Preserve embedded byte data,
reject NUL in OS names and distinguish absence, empty and insufficient
space. Keep tests in a private temporary directory. Run make test prove
with the pinned FSF tools.

Host_IO_Owners hides a native scalar behind a trusted SPARK_Mode Off full view.
GNATprove requires an opaque view for this ownership annotation on a
scalar. Keep acquisition, cleanup and mode checks in SPARK. Run
make test-ownership for the negative proof clients. Never run misuse.adb.
