# unicode_text

Clients import `unicode_text_lib.gpr`. Use `make test` for the runtime
suites, including exhaustive scalar round trips, and `make prove` for the library
and all proof clients at level 2.
The bounded-string proof client instantiates the generic so its body is covered.

Use the environment's SPARK Pro and matching SPARKlib for builds and proof.
The local `sparklib.gpr` puts dependency objects under `obj/sparklib`. The
proof target builds them first and uses the installed contracts. Static ghost
models are erased from executable builds.

Keep the codec, spans, cursors, comparison and common scalar model tied to
`SPARK.Strings.Unicode`. This project adds search, split iterators, bounded
storage and proof relations for clients including JSON and Ion.

Keep the plain and bounded representations heap-free. Pool-specific allocation
and explicit reclamation belong to `Owned`. Its hidden private part is in
SPARK, so GNATprove checks both the reclamation annotation and clients using
the public contract. Run `make test-reclamation` to check missing releases and a live observer.

The milestones and compatibility policy live in `docs/design.md`. Update its
status line when a milestone lands.
