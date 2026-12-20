# text_templates

Keep parsing byte-oriented and independent of I/O. The executable loop
scans each token once. Its postcondition uses the separate Renders model
and reports the first unrendered token. Keep the model and tests in sync
when changing the grammar. Use make test prove with the pinned FSF tools.
