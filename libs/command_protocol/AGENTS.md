# command_protocol

The shared command-description and discovery protocol used by files and display.
Option lookup and help consume the same descriptors. This library emits ISL 2.0
schemas; it does not validate schemas or enforce shell pipeline compatibility.

Pure SPARK with caller-owned buffers. Silver covers runtime safety, flow and
termination. OS I/O and filesystem enumeration belong to the apps. Generic Ion
writing belongs to libs/ion; fix codec shortcomings there.

make prove/flow uses the pinned prover, externally built SPARKlib and
--no-subprojects. Prove libs/ion separately when it changes. make test runs both
clients' protocol tests. Keep the versioned wire format documented in README.md.
