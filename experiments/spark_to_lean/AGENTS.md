# spark_to_lean

Keep the fragment small. Every accepted expression must be total. Reject an
unsupported dependency even in a dead branch. Resolve declarations through
Libadalang and check the reached units with GNATprove before emitting Lean.

The translator and name resolution are trusted. The Ada example and
handwritten Lean proof live in example/. Generated.lean belongs in the object
directory. Run make test and make prove after changes. Keep the worked
example in guide.html synchronized with the actual export.
