# display

Binary Ion 1.0 to readable Ion text. The codec and rendering are in libs/ion,
including their Silver proof boundary. This app's file descriptors, allocation,
argument parsing and OS errors deliberately remain ordinary Ada.

Input is framed one top-level value at a time; do not read all of stdin before
producing output. Keep malformed input, EOF and resource limits distinct.
Never emit input strings as terminal escape sequences. Text input is deferred.

Use make build, test, prove and flow. Proof delegates to libs/ion and
libs/command_protocol. Help is text; --type emits the shared command_type_v1
contract with ISL 2.0 input types. Named files select file_input and unused stdin;
introspection never opens the file. Specialized renderers come later.
