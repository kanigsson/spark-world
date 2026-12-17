# spark_review

A pager-style Git diff reader. The SPARK core uses spark_diff for byte-exact
line comparison and Diff_Hunks for hunk planning. Review_Assembly.Diffs
builds text file blocks from byte paths and Review_Assembly assembles the
message, ordered rows and pager bytes.
Keep row policy in the SPARK models in src/. The CLI supplies Git inputs,
owns the buffers, aligns lexer colours and writes to the terminal. Pager
layout comes from tui. Syntax token choices deliberately have Silver
verification in source_syntax.

Keep the byte-path, anchor policy and shortest-script postconditions in
Text_Diffs.
Lex the complete old and new files independently before selecting hunks.
Never emit raw source control sequences. Styling must preserve glyphs.

Use make test, make prove and make flow. CLI fixture tests inspect both plain
and ANSI output, and PTY tests exercise navigation and terminal restoration.
