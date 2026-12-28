# slotrun

Keep policy and lifecycle ordering in SPARK. The imported contracts in
`src/native.ads` describe the C state in `src/run*.c`. Keep their record
layout, enum order and runtime queries in sync. The native OS behavior needs
real subprocess tests. Never reap the Unix leader before group termination
or release a slot before cleanup. Preserve the JSON Lines protocol and
distinguish supervisor decisions from the signal used for cleanup.

The Windows backend needs the job-list process attribute. Cross-building
and Wine smoke tests leave native Windows resource enforcement unverified.
The Unix tests exercise Linux specifically.
Run the same Python CLI tests on Windows. The path-filtered GitHub Actions
job uses native Windows to check quotas, parent death, and argument encoding.
