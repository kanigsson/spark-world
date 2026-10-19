# display (ion-display)

Binary Ion 1.0 to file rows, nested trees, help and generic Ion text.
The codec/generic renderer are in libs/ion; src/ holds this app's SPARK
presentation policy and Silver boundary. cli/ holds the ordinary-Ada adapter:
file descriptors, allocation, argument parsing and OS errors.

Input is framed one top-level value at a time; do not read all of stdin before
producing output. Keep malformed input, EOF and resource limits distinct.
Never emit input strings as terminal escape sequences. Text input is deferred.

Use make build, test, prove and flow. Proof checks display_core.gpr, then
delegates to libs/ion and libs/command_protocol. Help is text; --type emits the shared command_type_v2
contract with ISL 2.0 input types. Named files select file_input and unused stdin;
introspection never opens the file. Validate an entire known value (including
SIDs) before pretty output. Unknown/extended shapes fall back as a whole;
--ion always preserves generic rendering. Do not assume struct field order.
Use caller-owned buffers and iterative traversal in the SPARK core.
