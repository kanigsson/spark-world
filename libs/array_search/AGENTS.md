# array_search

Keep results as counts so a full slice ending at Positive'Last is safe.
The generic assumes monotone classification for the requested key. The
caller proves that property. Run make test prove with the pinned FSF
tools. GNATprove checks the generic via Search_Examples, and Tui.Width
also instantiates it on intervals. Recheck both when contracts change.

Sorting requires a total preorder. Preserve whole records when keys
compare equal. Keep proof-only snapshots out of the executable.
