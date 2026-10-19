# files (ion-files)

Flat and nested binary-Ion listings. src/ is the SPARK Silver boundary:
record/schema encoding and option descriptors. cli/ is deliberately ordinary
Ada: directory enumeration, sorting, argument parsing and OS errors. Tree
traversal uses bounded recursion here, outside the proof claim.

Keep raw filename bytes authoritative; text is present only for valid UTF-8.
Paths retain operand spelling. Symlinks, including dangling links, are entries;
do not descend through them. --metadata adds available sizes for regular files.
Failures set a nonzero exit status while valid records continue on stdout.
A tree directory requires children and complete; propagate incomplete traversal
to ancestors. Encoding failure drops a whole operand, never a partial Ion value.
Keep tree bounds (depth/nodes/bytes) explicit and documented.

The same option descriptors drive lookup and structured help. --type validates
arguments without accessing paths or stdin. Shared command envelopes and ISL
building belong to libs/command_protocol; generic encoding belongs to libs/ion.

make build/test/prove/flow use the repository conventions. Prove libs/ion and
libs/command_protocol separately when changed. No check may be suppressed.
