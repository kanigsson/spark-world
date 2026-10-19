# system_info

ion-env and Linux ion-proc. src/ is the SPARK Silver boundary: bounded parsing,
record encoding and discovery. cli/ owns environment enumeration, procfs,
allocation and streams. Snapshot fields are observations, not an atomic view.
Preserve raw bytes; add text only for valid UTF-8. Environment text mode rejects
invalid UTF-8; --raw is lossless. /proc stat comm may contain spaces, parentheses
and newlines: delimit it before scanning numeric fields. Vanished processes in
an all-process scan are expected; missing explicit PIDs are errors. Optional
status/arguments may be unreadable. Never include environment values in
diagnostics or test logs. Use matching toolchains; no suppressed unproved checks.
