# source_syntax

Shared by git_view and spark_review. The lexical policy is deliberately Silver:
prove safety and termination, and test token choices. It is not a full parser.
Lex complete old and new files separately before selecting diff hunks, so
multiline state is independent on the two sides. Unknown files stay plain.

The compatibility name Git_View_Syntax remains in git_view. Keep existing
callers building when changing this interface. OS and terminal I/O belong to
clients; this library only reads bytes and returns token classifications.
