# spark_to_lean

Keep the fragment small. Every accepted expression must be total. Reject an
unsupported dependency even in a dead branch. Resolve declarations through
Libadalang and check the reached units with GNATprove before emitting Lean.

The translator and name resolution are trusted. The Ada examples and
handwritten Lean proofs live in example/. Generated files belong in the object
directory. Run make test and make prove after changes. Keep the worked
examples in guide.html synchronized with their exports.
