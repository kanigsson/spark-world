# command_protocol

The shared command-description and discovery protocol used by ion-files, ion-display and ion_tools.
Option lookup and help consume the same descriptors. This library emits ISL 2.0
schemas and quantified v2 signatures. Inference and scheme semantics belong to
libs/stream_types; checked execution belongs to apps/ion_tools.

Pure SPARK with caller-owned buffers. Silver covers runtime safety, flow and
termination. OS I/O and filesystem enumeration belong to the apps. Generic Ion
writing belongs to libs/ion; fix codec shortcomings there.

make prove/flow uses SPARK Pro, externally built SPARKlib and
--no-subprojects. Prove libs/ion separately when it changes. make test runs both
clients' protocol tests. Keep the versioned wire format documented in README.md.

Keep the command_args.gpr units in args/ independent of Ion. Run make test-options prove-options
with the pinned FSF tools for the scanner, then test the consuming CLIs
with their usual Unicode-capable toolchain.
