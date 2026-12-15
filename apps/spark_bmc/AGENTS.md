# spark-bmc

Keep the transition semantics independent of the CNF construction.
Prove both directions for arbitrary traces and keep the shortest-depth
contract on Check. SAT proves separately. The CLI handles unproved I/O
and AIGER parsing. Contract tests must stay small because SAT.Example
enumerates assignments.

The crash_kv example needs Libadalang in BMC_PYTHON. Check changes
to the supported Ada subset with `make test-crash`. Keep faults in
`../../experiments/crash_kv/scripts/mutations.py` so extraction and
Ada replay see the same source. Never mutate the checkout for a
negative test.
