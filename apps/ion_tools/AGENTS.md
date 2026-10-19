# ion_tools

Shared expression/runtime core for ion-require, ion-where, ion-project, ion-map and ion-fold.
src/ is the SPARK boundary. cli/ owns process spawning, allocation, streams and
argument parsing. Type schemes belong to libs/stream_types. Generic Ion support
belongs to libs/ion; fix codec shortcomings there.
Reject duplicate field names recursively in the typed profile, comparing symbol
text. Preserve opaque values exactly. Newly constructed records have no inherited
schema-identifying annotations. Int arithmetic must never overflow silently.
