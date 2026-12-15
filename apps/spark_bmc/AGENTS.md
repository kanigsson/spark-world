# spark-bmc

Keep the transition semantics independent of the CNF construction.
Prove both directions for arbitrary traces and keep the shortest-depth
contract on Check. SAT proves separately. The CLI handles unproved I/O
and AIGER parsing. Contract tests must stay small because SAT.Example
enumerates assignments.

The journal example replays the early_clear mutation in a temporary
copy of crash_kv. Never mutate the checkout for a negative test.
