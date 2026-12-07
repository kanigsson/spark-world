# spark_review

A pager-style Git diff reader. The computational core is SPARK: byte-exact
histogram comparison comes from spark_diff, hunk planning from Diff_Hunks,
terminal text escaping and navigation live in src/, and pager layout comes
from tui. Syntax token choices deliberately have Silver verification in
source_syntax. Git, allocation, document ownership, event-loop callbacks and
terminal writes are adapters in cli/, outside the functional theorem.

Keep the byte-path and histogram-policy postconditions in Text_Diffs, rather
than accepting a runtime patch roundtrip as a proof of histogram behavior.
Lex the complete old and new files independently before selecting hunks.
Never emit raw source control sequences. Styling must preserve glyphs.

Use make test, make prove and make flow. CLI fixture tests inspect both plain
and ANSI output, and PTY tests exercise navigation and terminal restoration.
